extends SceneTree
## Landfall's rival brains and player bots (1.12, PLAN_1.12.md): allies and
## team mates are never targeted, team bots focus one enemy and help a mate,
## rivals use every building over a match, a strike never hits an ally or a
## truce partner, ports sink enemy boats in range, rivals ask truce partners
## (never the human) for alliances, the player bots use the new tools like a
## person of their style, a bot ends the spawn pick phase, and one fixed-seed
## win-rate band on the island (wide, so it catches a broken balance without
## flaking). Pure rules, no screen. Fast: fixed seeds only.
##   $G --headless --path . -s res://tests/landfall_ai_test.gd
## The full balance numbers come from tests/landfall_bots.gd.

var fails := 0
var Sim: GDScript
var Bot: GDScript
var Ai: GDScript


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _initialize() -> void:
	create_timer(240.0).timeout.connect(func():
		print("FAIL  test timed out")
		quit(1))
	_run.call_deferred()


func _run() -> void:
	Sim = load("res://scripts/pc/landfall/lf_sim.gd")
	Bot = load("res://scripts/pc/landfall/lf_player_bot.gd")
	Ai = load("res://scripts/pc/landfall/lf_ai.gd")
	var t0 := Time.get_ticks_msec()
	_allies_not_targeted()
	_alliance_holds()
	_team_focus()
	_rivals_build_everything()
	_strikes_spare_friends()
	_sink_trade_boat()
	_alliance_asks()
	_traitor_marks()
	_player_bot_tools()
	_pick_phase()
	_win_band()
	print("landfall_ai_test: %d s" % ((Time.get_ticks_msec() - t0) / 1000))
	print("ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(0 if fails == 0 else 1)


## Lambdas copy plain numbers, so counters live in a dictionary.
func _inc(d: Dictionary, key: String, by := 1) -> void:
	d[key] = int(d.get(key, 0)) + by


## Gives a and b a shared border (one neutral cell next to a goes to b).
func _make_border(s, a: int, b: int) -> bool:
	if s.borders(a, b):
		return true
	for i in s.owner.size():
		if s.owner[i] == a:
			for j in s.neighbours(i):
				if s.terrain[j] != Sim.SEA and s.owner[j] == 0:
					s._set_owner(j, b)
					return s.borders(a, b)
	return false


## Rivals' gold is topped up so builds and strikes happen early and often.
func _rich(s, gold := 4000.0) -> void:
	for p in range(2, s.player_count() + 1):
		s._gold[p] = maxf(s._gold[p], gold)


## Steps `n` ticks; `each` (a Callable taking the sim) runs after every tick.
func _run_ticks(s, n: int, each: Callable = Callable()) -> void:
	for k in n:
		if s.over():
			return
		s.step()
		s.take_dirty()
		if each.is_valid():
			each.call(s)


# ---- allies are never targeted ---------------------------------------------------

func _allies_not_targeted() -> void:
	var bad := 0
	var checks := 0
	var idle := 0
	for seed in [11, 12, 13]:
		var s = Sim.new(seed, "hard", 6, "small", {"map": "continent", "teams": 2, "allies": 2})
		var bot = Bot.new("skilled", seed)
		for k in 1500:
			if s.over():
				break
			bot.act(s)
			s.step()
			s.take_dirty()
			if k % 10 == 0:
				for p in range(2, s.player_count() + 1):
					if not s.alive(p):
						continue
					for q in Ai._targets(s, p, s.elapsed()):
						checks += 1
						if q > 0 and s.allied(p, q):
							bad += 1
				for a in s.attacks():
					if a.to > 0 and s.allied(a.from, a.to):
						bad += 1
		# Rivals still fight (they did not idle for want of a target).
		var fights := 0
		for p in range(2, s.player_count() + 1):
			fights += s.stats(p).taken
		if fights < 5:
			idle += 1
	_ok(checks > 100 and bad == 0, "team rivals never list an ally as a target and never attack one (%d checks, %d bad)" % [checks, bad])
	_ok(idle == 0, "team rivals still take land (no idling for want of a target)")


## An alliance outside team games: the two never fight and each skips the other.
func _alliance_holds() -> void:
	var s = Sim.new(21, "hard", 5)
	var a := 2
	var b := 3
	_ok(_make_border(s, a, b), "two neighbouring rivals to ally")
	s._start_ally(a, b)
	var c := {}
	_run_ticks(s, 1200, func(sim):
		if sim.attacking(a, b) or sim.attacking(b, a):
			_inc(c, "bad")
		if sim.attack_count(a) + sim.attack_count(b) > 0:
			_inc(c, "busy"))
	_ok(s.allied(a, b) and int(c.get("bad", 0)) == 0 and int(c.get("busy", 0)) > 10, "allied rivals never attack each other over two minutes (and keep fighting others)")


# ---- team focus ---------------------------------------------------------------------

func _team_focus() -> void:
	var s = Sim.new(5, "hard", 6, "small", {"map": "continent", "teams": 2, "allies": 1})
	var bot = Bot.new("skilled", 5)
	var agree := 0
	var seen := 0
	for k in 4000:
		if s.over():
			break
		bot.act(s)
		s.step()
		s.take_dirty()
		if k % 10 != 0:
			continue
		# Who do the team mates hit hardest? Every mate's focus is that enemy.
		for team in [2]:
			var mates := []
			for p in range(2, s.player_count() + 1):
				if s.alive(p) and s.team_of(p) == team:
					mates.append(p)
			var w := {}
			for m in mates:
				for a in s.attacks_of(m):
					if a.to > 0 and s.team_of(a.to) != team:
						w[a.to] = float(w.get(a.to, 0.0)) + float(a.troops)
			if w.is_empty() or mates.size() < 2:
				continue
			var top := -1
			for q in w:
				if top < 0 or float(w[q]) > float(w[top]):
					top = int(q)
			seen += 1
			var ok := true
			for m in mates:
				ok = ok and Ai._focus(s, m) == top
			if ok:
				agree += 1
	_ok(seen >= 3 and agree == seen, "every team mate focuses the enemy the team hits hardest (%d of %d looks)" % [agree, seen])
	# A mate under attack: the other mates see the attacker as one to help against.
	var h = Sim.new(6, "hard", 6, "small", {"map": "continent", "teams": 2, "allies": 2})
	for p in range(2, h.player_count() + 1):
		h._next_think[p] = 1 << 30
	# Team 1: you, 2 and 3. Enemy 4 (team 2) hits your mate 2.
	_make_border(h, 4, 2)
	h._tr[4] = 200.0
	var hit: bool = h.attack(4, 2, 0.5)
	_ok(hit and h.attacking(4, 2) and Ai._helps_mate(h, 3, 4) and Ai._helps_mate(h, 1, 4) and not Ai._helps_mate(h, 5, 4) and not Ai._helps_mate(h, 3, 5), "an enemy hitting a mate is one to help against (only for the mate's team)")
	# Fixed fronts: a bot's focus is never an ally, whatever the state.
	var clean := true
	for p in range(2, s.player_count() + 1):
		var f: int = Ai._focus(s, p)
		clean = clean and (f == 0 or not s.allied(p, f))
	_ok(clean, "a focus is never an ally")


# ---- every building over a match ---------------------------------------------------------

func _rivals_build_everything() -> void:
	var kinds := {}
	var by_kind := {}
	var cnt := {}
	for seed in [31, 32]:
		var s = Sim.new(seed, "hard", 6, "small", {"map": "archipelago"})
		_run_ticks(s, 4500, func(sim):
			if sim.tick % 100 == 0:
				_rich(sim, 1500.0)
			for e in sim.events():
				if e.t == "built" and e.p > 1:
					kinds[e.kind] = int(kinds.get(e.kind, 0)) + 1
					by_kind[String(sim.players[e.p].kind) + ":" + String(e.kind)] = true
				elif e.t == "struck":
					_inc(cnt, "struck"))
	var all := true
	for k in Sim.BUILD_KINDS:
		all = all and int(kinds.get(k, 0)) > 0
	_ok(all, "rivals build every kind over a match: %s" % str(kinds))
	_ok(int(cnt.get("struck", 0)) >= 2, "rivals' bombards fire (%d strikes)" % int(cnt.get("struck", 0)))
	_ok(by_kind.has("raider:bombard") and by_kind.has("builder:city") and by_kind.has("seafarer:port"), "personalities use the buildings that suit them (raiders bombard, builders cities, seafarers ports)")
	# Poor rivals (no gold) build nothing and so never strike: a quick guard that gold is what pays.
	var poor = Sim.new(31, "hard", 6, "small", {"map": "archipelago"})
	for p in range(2, poor.player_count() + 1):
		poor._gold[p] = 0.0
	var spent := {}
	_run_ticks(poor, 40, func(sim):
		for e in sim.events():
			if e.t == "built" and e.p > 1:
				_inc(spent, "n"))
	_ok(int(spent.get("n", 0)) == 0, "no gold, no building")


# ---- strikes never hit friends -----------------------------------------------------------

func _strikes_spare_friends() -> void:
	# A direct check: a bombard cannot shell an ally's or a truce partner's land, and the AI never picks one.
	var s = Sim.new(41, "normal", 5)
	var a := 2
	var b := 3
	_make_border(s, a, b)
	for p in range(2, s.player_count() + 1):
		s._next_think[p] = 1 << 30
	s._gold[a] = 5000.0
	var spot := -1
	# A bombard on a's cell that touches b.
	for i in s.owner.size():
		if s.owner[i] == a and (s.terrain[i] == Sim.PLAIN or s.terrain[i] == Sim.HILL):
			for j in s.neighbours(i):
				if s.owner[j] == b:
					spot = i
					break
		if spot >= 0:
			break
	_ok(spot >= 0 and s.build(a, "bombard", spot), "a bombard is built at the border")
	s._strike_cd[a] = 0
	var target := -1
	for i in s.owner.size():
		if s.owner[i] == b and s.terrain[i] != Sim.SEA and s.can_strike(a, i):
			target = i
			break
	_ok(target >= 0, "an enemy cell is in reach")
	s._start_truce(a, b)
	var cell_ok := true
	for i in s.owner.size():
		if s.owner[i] == b and s.can_strike(a, i):
			cell_ok = false
	var pick: int = Ai.best_shell(s, a, 999.0)
	_ok(cell_ok and (pick < 0 or s.owner[pick] != b), "no strike at a truce partner (the sim refuses and the AI does not choose)")
	var before: int = s.cells(b)
	_ok(not s.strike(a, target) and s.cells(b) == before, "strike() at a truce partner is refused")
	s._end_truce(a, false)
	s._truce_cd[a] = 0
	s._start_ally(a, b)
	_ok(not s.strike(a, target), "strike() at an ally is refused")
	# And in live matches: every shell's landing leaves allied and truce-partner land alone.
	var cnt := {}
	for seed in [42, 43]:
		var g = Sim.new(seed, "hard", 6, "small", {"map": "continent", "teams": 2, "allies": 1})
		var bot = Bot.new("skilled", seed)
		var snap := {}
		_run_ticks(g, 4000, func(sim):
			bot.act(sim)
			if sim.tick % 50 == 0:
				_rich(sim, 1500.0)
				sim._gold[1] = maxf(sim._gold[1], 1500.0)
			var live := {}
			for sh in sim.shells():
				live[str(sh.from) + ":" + str(sh.to) + ":" + str(sh.p)] = sh
			for key in snap:
				if not live.has(key):
					var sh: Dictionary = snap[key]["sh"]
					_inc(cnt, "landed")
					for c in snap[key]["cells"]:
						var o: int = snap[key]["cells"][c]
						# A shell leaves land neutral; an ordinary attack hands it to the attacker.
						if o > 0 and o != sh.p and (sim.allied(sh.p, o) or sim.truce_between(sh.p, o)) and sim.owner[c] == 0:
							_inc(cnt, "bad")
			snap.clear()
			for sh in sim.shells():
				var cs := {}
				for c in [sh.to] + Array(sim.neighbours(sh.to)):
					cs[c] = sim.owner[c]
				snap[str(sh.from) + ":" + str(sh.to) + ":" + str(sh.p)] = {"sh": sh, "cells": cs})
	_ok(int(cnt.get("landed", 0)) >= 3 and int(cnt.get("bad", 0)) == 0, "live team matches: %d shells landed, none took friendly land (%d bad)" % [int(cnt.get("landed", 0)), int(cnt.get("bad", 0))])


# ---- ports sink boats ----------------------------------------------------------------------

func _sink_trade_boat() -> void:
	var s = Sim.new(3, "hard", 4, "large")
	for p in range(2, s.player_count() + 1):
		s._next_think[p] = 1 << 30
	s._gold[2] = 5000.0
	s._gold[3] = 5000.0
	var ports := {}
	for p in [2, 3]:
		for c in s.coast_cells():
			if s.owner[c] == p and s.building(c) == 0 and (s.terrain[c] == Sim.PLAIN or s.terrain[c] == Sim.HILL) and s.build(p, "port", c):
				ports[p] = c
				break
	_ok(ports.size() == 2, "two rivals have a port each")
	var sunk := false
	var seen_boat := false
	for k in 3000:
		s.step()
		s.take_dirty()
		var bs: Array = s.boats()
		for i in bs.size():
			if bool(bs[i].trade):
				var by: int = 3 if int(bs[i].from) == 2 else 2
				if s.can_sink(by, i):
					seen_boat = true
					for tries in 30:
						Ai._sink(s, by, 999.0)
						if s.boats().size() < bs.size():
							sunk = true
							break
					break
		if sunk:
			break
	_ok(seen_boat, "a trade boat sails into a port's reach")
	_ok(sunk, "the rival's port sinks the enemy trade boat in range")


# ---- alliances ---------------------------------------------------------------------------------

func _alliance_asks() -> void:
	var s = Sim.new(51, "normal", 5)
	var a := 2
	var b := 3
	_make_border(s, a, b)
	s._start_truce(a, b)
	var made := false
	for k in 400:
		s._ally_cd[a] = 0
		Ai._diplomacy(s, a, "schemer", s.troops(a))
		if s.ally_with(a) != 0:
			made = true
			break
	_ok(made and s.ally_with(a) == b, "a rival asks its truce partner for an alliance (and may get it)")
	# Never the human: a truce with you is never turned into an alliance by a rival.
	var h = Sim.new(52, "normal", 5)
	var rival := 2
	_make_border(h, 1, rival)
	h._start_truce(1, rival)
	for k in 400:
		h._ally_cd[rival] = 0
		Ai._diplomacy(h, rival, "schemer", h.troops(rival))
	_ok(rival > 0 and h.ally_with(1) == 0 and h.ally_with(rival) == 0, "rivals never ask the human for an alliance")
	# Not in team games.
	var t = Sim.new(53, "normal", 5, "small", {"teams": 2, "allies": 1})
	_make_border(t, 3, 4)
	t._start_truce(3, 4)
	for k in 200:
		t._ally_cd[3] = 0
		Ai._diplomacy(t, 3, "schemer", t.troops(3))
	_ok(t.truce_between(3, 4) and t.ally_with(3) == 0, "no alliances in a team game")


# ---- traitor marks -----------------------------------------------------------------------------------

## A rival picks between two equal neighbours: the one marked a traitor (an ally
## breaker) is chosen clearly more often, like an oath breaker.
func _traitor_marks() -> void:
	var marked := 0
	var plain := 0
	var control_a := 0
	var control_b := 0
	for k in 80:
		for mode in ["traitor", "oath", "control"]:
			var s = Sim.new(100 + k, "hard", 5)
			for p in range(2, s.player_count() + 1):
				s._next_think[p] = 1 << 30
			_make_border(s, 2, 3)
			_make_border(s, 2, 4)
			for i in s.owner.size():
				if s.owner[i] != 0 or s.terrain[i] == Sim.SEA:
					continue
				s._set_owner(i, 5)
			s._tr[3] = 30.0
			s._tr[4] = 30.0
			s._tr[5] = 20000.0        # the rest of the land: too dear to be a choice
			s._tr[2] = 400.0
			if mode == "traitor":
				s._traitor_end[3] = s.tick + 600
			elif mode == "oath":
				s._oath_end[3] = s.tick + 600
			s.rng.seed = 7 + k
			Ai.think(s, 2)
			for a in s.attacks_of(2):
				if a.to == 3:
					if mode == "control":
						control_a += 1
					else:
						marked += 1
				elif a.to == 4:
					if mode == "control":
						control_b += 1
					else:
						plain += 1
	_ok(marked > plain * 1.4 and marked >= 10, "a rival hits the traitor or oath breaker far more than an equal neighbour (%d against %d; unmarked %d against %d)" % [marked, plain, control_a, control_b])


# ---- the player bots ------------------------------------------------------------------------------

func _player_bot_tools() -> void:
	# Casual: an occasional city or port, never a bombard, a factory or a strike.
	var cc := {}
	for seed in [61, 62, 63]:
		var s = Sim.new(seed, "normal", -1, "small", {"map": "archipelago"})
		var bot = Bot.new("casual", seed)
		_run_ticks(s, 3000, func(sim):
			bot.act(sim)
			if sim.tick % 100 == 0:
				sim._gold[1] = maxf(sim._gold[1], 800.0)
			for e in sim.events():
				if e.t == "struck" and e.p == 1:
					_inc(cc, "bad")
				if e.t == "built" and e.p == 1:
					_inc(cc, "built")
					if not (e.kind in ["city", "port"]):
						_inc(cc, "bad"))
	_ok(int(cc.get("built", 0)) >= 2 and int(cc.get("bad", 0)) == 0, "casual builds the odd city or port and never a bombard, factory or strike (%d built)" % int(cc.get("built", 0)))
	# Skilled: uses the whole kit and shells.
	var kinds := {}
	var sk := {}
	for seed in [64, 65]:
		var s = Sim.new(seed, "normal", 6, "small", {"map": "archipelago"})
		var bot = Bot.new("skilled", seed)
		_run_ticks(s, 5000, func(sim):
			bot.act(sim)
			if sim.tick % 100 == 0:
				sim._gold[1] = maxf(sim._gold[1], 1200.0)
			for e in sim.events():
				if e.t == "built" and e.p == 1:
					kinds[e.kind] = true
				elif e.t == "struck" and e.p == 1:
					_inc(sk, "strikes")
				elif e.t == "sunk" and e.p == 1:
					_inc(sk, "sunk"))
	_ok(kinds.has("city") and kinds.has("factory") and kinds.has("bombard") and kinds.has("port"), "skilled builds cities, factories, ports and bombards: %s" % str(kinds.keys()))
	_ok(int(sk.get("strikes", 0)) >= 1, "skilled shells good targets (%d strikes)" % int(sk.get("strikes", 0)))
	# Greedy and eager never build.
	var any := {}
	for st in ["greedy", "eager"]:
		var s = Sim.new(66, "normal", -1, "small")
		var bot = Bot.new(st, 66)
		_run_ticks(s, 1500, func(sim):
			bot.act(sim)
			sim._gold[1] = 5000.0
			for e in sim.events():
				if e.t == "built" and e.p == 1:
					_inc(any, "n"))
	_ok(int(any.get("n", 0)) == 0, "greedy and eager never build")
	# Team games: no bot style attacks its own team (attack() would refuse; the bots must not idle on them either).
	var tb := {}
	for st in ["casual", "cautious", "skilled", "greedy", "eager"]:
		var s = Sim.new(71, "normal", 6, "small", {"map": "continent", "teams": 2, "allies": 2})
		var bot = Bot.new(st, 71)
		_run_ticks(s, 4000, func(sim):
			bot.act(sim)
			for q in bot._rivals(sim):
				if sim.allied(1, q):
					_inc(tb, "bad")
			for a in sim.attacks_of(1):
				if a.to > 0:
					_inc(tb, "hits"))
	_ok(int(tb.get("bad", 0)) == 0 and int(tb.get("hits", 0)) > 0, "player bots list no team mate as a rival and do attack the other team (%d attack looks)" % int(tb.get("hits", 0)))


# ---- the spawn pick phase ------------------------------------------------------------------------------

func _pick_phase() -> void:
	var ended := true
	var kept := true
	for st in ["casual", "cautious", "greedy", "eager", "skilled"]:
		for seed in [81, 82, 83]:
			var s = Sim.new(seed, "normal", -1, "small", {"map": "continent", "pick": true})
			var bot = Bot.new(st, seed)
			var before: int = s.cells(1)
			bot.act(s)
			ended = ended and not s.picking()
			kept = kept and s.cells(1) == before and s.owner[s._starts[1]] == 1
	_ok(ended, "every style ends the spawn pick phase in one look")
	_ok(kept, "a bot's start is still a whole start blob after it picks")
	# A skilled bot picks a start at least as roomy as the one it was given (and moves most of the time).
	var moved := 0
	var better := 0
	var n := 0
	for seed in range(90, 100):
		var s = Sim.new(seed, "normal", -1, "small", {"map": "continent", "pick": true})
		var bot = Bot.new("skilled", seed)
		var start: int = s._starts[1]
		var v0: float = bot._spawn_value(s, start)
		bot.act(s)
		var v1: float = bot._spawn_value(s, s._starts[1])
		n += 1
		if s._starts[1] != start:
			moved += 1
		if v1 >= v0:
			better += 1
	_ok(better == n and moved >= 3, "skilled picks a start no worse than its first (and moved %d of %d)" % [moved, n])
	# The match is playable after a pick: step and it runs.
	var g = Sim.new(84, "normal", -1, "small", {"pick": true})
	var b2 = Bot.new("skilled", 84)
	b2.act(g)
	var t0: int = g.tick
	_run_ticks(g, 50)
	_ok(g.tick == t0 + 50, "the clock runs after the pick")


# ---- one fixed-seed band -------------------------------------------------------------------------------

func _win_band() -> void:
	var wins := 0
	var early := 0
	var n := 40
	for k in n:
		var s = Sim.new(9000 + k, "normal", -1, "small", {"map": "island"})
		var bot = Bot.new("casual", 9000 + k)
		while not s.over():
			bot.act(s)
			s.step()
			s.take_dirty()
		var r: Dictionary = s.result()
		if r.place == 1 and not r.out:
			wins += 1
		if s.elapsed() < 60.0:
			early += 1
	var rate := wins / float(n)
	_ok(rate >= 0.3 and rate <= 0.9 and early == 0, "island Normal casual wins %.0f%% of %d fixed matches (band 30 to 90%%), none over in a minute" % [rate * 100.0, n])
