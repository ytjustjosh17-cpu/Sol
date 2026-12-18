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
##             camps when rich and forts when hit, sails to islets when the
##             land runs out and takes an offer when squeezed.

var style := "casual"
var rng := RandomNumberGenerator.new()
var _next := 0


func _init(style_: String = "casual", seed: int = 1) -> void:
	style = style_
	rng.seed = seed * 7919 + 13
	_next = rng.randi_range(5, 15)


func act(sim: LfSim) -> void:
	if sim.over() or not sim.alive(1) or sim.tick < _next:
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


func _rivals(sim: LfSim) -> Array:
	var out := []
	for q in range(2, sim.player_count() + 1):
		if sim.alive(q) and sim.borders(1, q) and not sim.truce_between(1, q):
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
	return by if by > 0 and sim.attacking(by, 1) else 0


func _camp(sim: LfSim, chance: float) -> void:
	if sim.gold(1) >= sim.build_cost(1, "camp") and rng.randf() < chance:
		var c := sim.build_spot(1, 0, rng)
		if c < 0:
			c = sim.build_spot(1, -1, rng)
		if c >= 0:
			sim.build(1, "camp", c)


func _fort(sim: LfSim, chance: float) -> void:
	var by := _hit_now(sim)
	if by > 0 and sim.gold(1) >= sim.build_cost(1, "fort") and rng.randf() < chance:
		var c := sim.build_spot(1, by, rng)
		if c >= 0:
			sim.build(1, "fort", c)


## A boat at open islet land (the Archipelago, once the land runs out).
func _sail(sim: LfSim, frac: float) -> bool:
	if sim.size != "large" or sim.boat_count(1) >= LfSim.BOATS:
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
	_camp(sim, 0.3)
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
	_camp(sim, 0.15)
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
	if sim.troops(1) / maxf(1.0, sim.cap(1)) <= 0.55:
		return
	_camp(sim, 0.4)
	var frac := 0.3 if rng.randf() < 0.5 else 0.5
	if _can_neutral(sim):
		sim.attack(1, 0, frac)
		return
	if rng.randf() < 0.3 and _sail(sim, 0.3):
		return
	var q := _weakest(sim, _rivals(sim))
	if q > 0:
		sim.attack(1, q, frac)
