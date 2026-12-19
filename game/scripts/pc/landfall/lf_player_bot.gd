class_name LfPlayerBot
extends RefCounted
## A stand-in human for Landfall (tests and tools only, never in play). It
## plays player 1 through the same calls the screen uses (attack with a
## slider share, truce_ask, accept_offer, build, boat) at human speed, with its
## own random generator so it never disturbs the match's.
##   cautious: looks every 1.5 to 3 s, grows into empty land, keeps a store,
##             fights only with a clear edge, asks for peace when squeezed,
##             takes every truce offered and puts a fort on a front under attack.
##   greedy:   looks every second and throws 75% at whatever is nearest; never
##             builds, turns down offers.
##   casual:   looks every 2 to 6 s, sends 30 to 50% at whatever looks good,
##             sometimes picks badly, now and then builds a camp and takes
##             half the offers.
##   eager:    a new player tapping whenever it can: every 2 to 4 s it sends
##             half at open land, else at the weakest bordering rival; ignores
##             offers and gold.
##   skilled:  waits until the store is over 55% full, then sends 30 or 50% at
##             open land or the weakest rival (the half-full rule); builds
##             when rich (cities, factories, a port on the big maps, a bombard
##             at a rival border) and forts when hit, shells good targets,
##             sinks enemy boats, sails to islets when the land runs out, asks
##             for peace when squeezed and an alliance of a truce partner, and
##             in a team game hits the enemy its mates hit and helps a mate.
## 1.12: with a sim in the spawn pick phase every style ends it (skilled and
## cautious pick a decent start first; the rest keep the one they have).
## Casual builds an occasional city or port and never shells; cautious adds
## factories; greedy and eager never build.

var style := "casual"
var rng := RandomNumberGenerator.new()
var _next := 0


func _init(style_: String = "casual", seed: int = 1) -> void:
	style = style_
	rng.seed = seed * 7919 + 13
	_next = rng.randi_range(5, 15)


func act(sim: LfSim) -> void:
	if sim.over() or not sim.alive(1):
		return
	if sim.picking():
		_pick(sim)
		return
	if sim.tick < _next:
		return
	match style:
		"cautious":
			_next = sim.tick + rng.randi_range(15, 30)
			_cautious(sim)
		"greedy":
			_next = sim.tick + 10
			_greedy(sim)
		"eager":
			_next = sim.tick + rng.randi_range(20, 40)
			_eager(sim)
		"skilled":
			_next = sim.tick + rng.randi_range(20, 40)
			_skilled(sim)
		_:
			_next = sim.tick + rng.randi_range(20, 60)
			_casual(sim)


## The spawn pick phase: a careful player looks for a roomy start with no rival
## close and moves there; the others keep the start they were given. Always
## ends the phase.
func _pick(sim: LfSim) -> void:
	if style == "skilled" or style == "cautious":
		var best := -1
		var bv := -1e9
		var tries := 0
		var seen := 0
		while seen < 40 and tries < 600:
			tries += 1
			var c := rng.randi_range(0, sim.w * sim.h - 1)
			if not sim.can_spawn(c):
				continue
			seen += 1
			var v := _spawn_value(sim, c)
			if v > bv:
				bv = v
				best = c
		if best >= 0 and bv > _spawn_value(sim, _own_cell(sim)):
			sim.move_spawn(best)
	sim.begin()


func _own_cell(sim: LfSim) -> int:
	var i := sim._head[1]
	return i if i >= 0 else 0


## Open land around the cell counts for it, rival land against it, a town a
## little extra (radius 6).
func _spawn_value(sim: LfSim, c: int) -> float:
	var R := 6
	var cz := c / sim.w
	var cx := (c % sim.w) - (cz - (cz & 1)) / 2
	var v := 0.0
	for dx in range(-R, R + 1):
		for dz in range(maxi(-R, -dx - R), mini(R, -dx + R) + 1):
			var r := cz + dz
			if r < 0 or r >= sim.h:
				continue
			var col := cx + dx + (r - (r & 1)) / 2
			if col < 0 or col >= sim.w:
				continue
			var i := r * sim.w + col
			if sim.terrain[i] == LfSim.SEA:
				continue
			var o := sim.owner[i]
			if o == 0:
				v += 1.0 + (1.0 if sim.terrain[i] == LfSim.TOWN else 0.0)
			elif o == 1:
				v += 0.5
			elif sim.allied(1, o):
				v -= 0.2
			else:
				v -= 1.5
	return v


func _rivals(sim: LfSim) -> Array:
	var out := []
	for q in range(2, sim.player_count() + 1):
		if sim.alive(q) and sim.borders(1, q) and not sim.truce_between(1, q) and not sim.allied(1, q):
			out.append(q)
	return out


func _weakest(sim: LfSim, qs: Array) -> int:
	var best := -1
	for q in qs:
		if best < 0 or sim.density(q) < sim.density(best):
			best = q
	return best


func _strongest(sim: LfSim, qs: Array) -> int:
	var best := -1
	for q in qs:
		if best < 0 or sim.troops(q) > sim.troops(best):
			best = q
	return best


func _can_neutral(sim: LfSim) -> bool:
	return sim.neutral_left() > 0 and sim.borders(1, 0)


func _hit_now(sim: LfSim) -> int:
	var by := sim.last_hit_by(1)
	return by if by > 0 and sim.attacking(by, 1) and not sim.allied(1, by) else 0


func _camp(sim: LfSim, chance: float) -> void:
	_build_one(sim, "city", chance)


## Builds `kind` (spot by kind) when affordable, with a chance.
func _build_one(sim: LfSim, kind: String, chance: float) -> bool:
	if sim.gold(1) < sim.build_cost(1, kind) or rng.randf() >= chance:
		return false
	var c := -1
	match kind:
		"city", "factory":
			c = sim.build_spot(1, 0, rng)
			if c < 0:
				c = sim.build_spot(1, -1, rng)
		"port":
			var seen := 0
			for k in sim.coast_cells():
				if sim.owner[k] == 1 and sim.building(k) == 0 and (sim.terrain[k] == LfSim.PLAIN or sim.terrain[k] == LfSim.HILL):
					seen += 1
					if rng.randi_range(1, seen) == 1:
						c = k
		"bombard":
			var foe := _foe(sim)
			c = sim.build_spot(1, foe if foe > 0 else -1, rng)
		_:
			c = sim.build_spot(1, -1, rng)
	return c >= 0 and sim.build(1, kind, c)


## The enemy with the longest shared front (0 if none).
func _foe(sim: LfSim) -> int:
	var best := 0
	var bl := 0
	for q in range(2, sim.player_count() + 1):
		if sim.alive(q) and not sim.allied(1, q):
			var l := sim.border_len(1, q)
			if l > bl:
				bl = l
				best = q
	return best


func _fort(sim: LfSim, chance: float) -> void:
	var by := _hit_now(sim)
	if by > 0 and sim.gold(1) >= sim.build_cost(1, "fort") and rng.randf() < chance:
		var c := sim.build_spot(1, by, rng)
		if c >= 0:
			sim.build(1, "fort", c)


## A boat at open islet land (the Archipelago, once the land runs out).
func _sail(sim: LfSim, frac: float) -> bool:
	if sim.size != "large" or sim.boat_count(1) >= sim.boat_limit(1):
		return false
	var pick := -1
	var seen := 0
	for c in sim.coast_cells():
		if sim.owner[c] == 0 and sim.on_islet(c):
			seen += 1
			if rng.randi_range(1, seen) == 1:
				pick = c
	return pick >= 0 and sim.boat(1, pick, frac)


func _cautious(sim: LfSim) -> void:
	if sim.offer() != 0:
		sim.accept_offer()
	_fort(sim, 0.6)
	var t := sim.troops(1)
	var fill := t / maxf(1.0, sim.cap(1))
	var qs := _rivals(sim)
	# Squeezed by a bigger neighbour: ask it for peace.
	if sim.truce_with(1) == 0 and sim.truce_cooldown(1) <= 0.0:
		for q in qs:
			if sim.attacking(q, 1) and sim.troops(q) > t:
				sim.truce_ask(1, q)
				break
	if fill < 0.5:
		return
	if _can_neutral(sim):
		sim.attack(1, 0, 0.5 if fill > 0.75 else 0.25)
		return
	if not _build_one(sim, "city", 0.3):
		_build_one(sim, "factory", 0.15)
	var q := _weakest(sim, qs)
	if q < 0:
		return
	var per := LfSim.COST_BASE + LfSim.COST_DENS * sim.density(q)
	if t * 0.5 / per >= 8.0 and t > sim.troops(q) * 1.2:
		sim.attack(1, q, 0.5)


func _greedy(sim: LfSim) -> void:
	if sim.offer() != 0:
		sim.decline_offer()
	var t := sim.troops(1)
	if t / maxf(1.0, sim.cap(1)) < 0.2:
		return
	if _can_neutral(sim):
		sim.attack(1, 0, 0.75)
	var q := _weakest(sim, _rivals(sim))
	if q > 0:
		sim.attack(1, q, 0.75)


func _casual(sim: LfSim) -> void:
	if sim.offer() != 0 and rng.randf() < 0.5:
		sim.accept_offer()
	var t := sim.troops(1)
	var fill := t / maxf(1.0, sim.cap(1))
	var qs := _rivals(sim)
	var poor := rng.randf() < 0.2
	if not _build_one(sim, "city", 0.15) and sim.size == "large":
		_build_one(sim, "port", 0.05)
	if fill < 0.4 and not poor:
		return
	if rng.randf() < 0.05 and not qs.is_empty() and sim.truce_with(1) == 0:
		sim.truce_ask(1, _strongest(sim, qs))
	var frac := rng.randf_range(0.2, 0.8) if poor else (0.3 + 0.1 * rng.randi_range(0, 2))
	if _can_neutral(sim) and (qs.is_empty() or rng.randf() < 0.85):
		sim.attack(1, 0, frac)
		return
	if not _can_neutral(sim) and rng.randf() < 0.15 and _sail(sim, frac):
		return
	if qs.is_empty():
		return
	var q: int = qs[rng.randi_range(0, qs.size() - 1)] if (poor or rng.randf() < 0.25) else _weakest(sim, qs)
	sim.attack(1, q, frac)


func _eager(sim: LfSim) -> void:
	if _can_neutral(sim):
		sim.attack(1, 0, 0.5)
		return
	var q := _weakest(sim, _rivals(sim))
	if q > 0:
		sim.attack(1, q, 0.5)


func _skilled(sim: LfSim) -> void:
	var by := _hit_now(sim)
	if sim.offer() != 0 and by > 0 and sim.troops(by) > sim.troops(1):
		sim.accept_offer()
	_fort(sim, 0.5)
	_sink(sim)
	_shell(sim)
	_diplomacy(sim)
	if sim.troops(1) / maxf(1.0, sim.cap(1)) <= 0.55:
		return
	_skilled_build(sim)
	var frac := 0.3 if rng.randf() < 0.5 else 0.5
	if _can_neutral(sim):
		sim.attack(1, 0, frac)
		return
	if rng.randf() < 0.3 and _sail(sim, 0.3):
		return
	var qs := _rivals(sim)
	var q := _weakest(sim, qs)
	if q > 0 and (sim.teams() > 0 or sim.ally_with(1) != 0):
		# With mates: the enemy they hit, or one hitting a mate, unless it is much dearer than the weakest.
		var cap_d := sim.density(q) * 1.4 + 1.0
		var f := LfAi._focus(sim, 1)
		if f > 0 and qs.has(f) and sim.density(f) <= cap_d:
			q = f
		for r in qs:
			if LfAi._helps_mate(sim, 1, r) and sim.density(r) <= cap_d:
				q = r
	if q > 0:
		sim.attack(1, q, frac)


## Spends gold in a sensible order: a city, a factory, a bombard at a border
## (and a port on the big maps), then more of the same. Saves for the next.
func _skilled_build(sim: LfSim) -> void:
	var own := sim.buildings_of(1)
	var left := sim.time_left()
	var order := []
	if int(own.city) < 1:
		order.append("city")
	if int(own.factory) < 1 and left > 120.0:
		order.append("factory")
	if int(own.bombard) < 1 and _foe(sim) > 0 and left > 60.0:
		order.append("bombard")
	if int(own.port) < 1 and sim.size == "large" and left > 90.0:
		order.append("port")
	if int(own.city) < 3 and left > 60.0:
		order.append("city")
	if int(own.factory) < 2 and left > 150.0:
		order.append("factory")
	if int(own.bombard) < 2 and _foe(sim) > 0 and left > 60.0:
		order.append("bombard")
	if order.is_empty():
		return
	_build_one(sim, String(order[0]), 0.5)


func _shell(sim: LfSim) -> void:
	if sim.buildings_of(1).bombard <= 0 or sim.strike_reload(1) > 0.0 or sim.gold(1) < LfSim.STRIKE_GOLD:
		return
	var c := LfAi.best_shell(sim, 1, sim.elapsed())
	if c >= 0 and rng.randf() < 0.8:
		sim.strike(1, c)


## A port in reach of an enemy boat sinks it.
func _sink(sim: LfSim) -> void:
	if sim.buildings_of(1).port <= 0:
		return
	var bs := sim.boats()
	for i in bs.size():
		if sim.can_sink(1, i):
			sim.sink(1, i)
			return


## Asks for peace when two attack at once, and an alliance of a truce partner
## (free for all only; in a team game the sim refuses both).
func _diplomacy(sim: LfSim) -> void:
	var tw := sim.truce_with(1)
	if tw != 0:
		if sim.teams() == 0 and sim.ally_with(1) == 0 and rng.randf() < 0.25:
			sim.ally_ask(1, tw)
		return
	if sim.truce_cooldown(1) > 0.0:
		return
	var foes := []
	for q in range(2, sim.player_count() + 1):
		if sim.alive(q) and sim.attacking(q, 1) and not sim.allied(1, q):
			foes.append(q)
	if foes.size() >= 2 and rng.randf() < 0.5:
		sim.truce_ask(1, _strongest(sim, foes))
