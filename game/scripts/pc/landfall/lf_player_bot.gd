class_name LfPlayerBot
extends RefCounted
## A stand-in human for Landfall (tests and tools only, never in play). It
## plays player 1 through the same calls the screen uses (attack, truce_ask)
## at human speed, with its own random generator so it never disturbs the
## match's.
##   cautious: looks every 1.5 to 3 s, grows into empty land, keeps a store,
##             fights only with a clear edge, asks for peace when squeezed.
##   greedy:   looks every second and throws 75% at whatever is nearest.
##   casual:   looks every 2 to 6 s, sends half at whatever looks good, and
##             sometimes picks badly.
##   eager:    a new player tapping whenever it can: every 2 to 4 s it sends
##             half at open land, else at the weakest bordering rival.
##   skilled:  waits until the store is over 55% full, then sends a quarter
##             or a half at open land or the weakest rival (the half-full rule).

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


func _cautious(sim: LfSim) -> void:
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
	var q := _weakest(sim, qs)
	if q < 0:
		return
	var per := LfSim.COST_BASE + LfSim.COST_DENS * sim.density(q)
	if t * 0.5 / per >= 8.0 and t > sim.troops(q) * 1.2:
		sim.attack(1, q, 0.5)


func _greedy(sim: LfSim) -> void:
	var t := sim.troops(1)
	if t / maxf(1.0, sim.cap(1)) < 0.2:
		return
	if _can_neutral(sim):
		sim.attack(1, 0, 0.75)
	var q := _weakest(sim, _rivals(sim))
	if q > 0:
		sim.attack(1, q, 0.75)


func _casual(sim: LfSim) -> void:
	var t := sim.troops(1)
	var fill := t / maxf(1.0, sim.cap(1))
	var qs := _rivals(sim)
	var poor := rng.randf() < 0.2
	if fill < 0.4 and not poor:
		return
	if rng.randf() < 0.05 and not qs.is_empty() and sim.truce_with(1) == 0:
		sim.truce_ask(1, _strongest(sim, qs))
	var frac: float = LfSim.SENDS[rng.randi_range(0, 2)] if poor else 0.5
	if _can_neutral(sim) and (qs.is_empty() or rng.randf() < 0.85):
		sim.attack(1, 0, frac)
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
	if sim.troops(1) / maxf(1.0, sim.cap(1)) <= 0.55:
		return
	var frac := 0.25 if rng.randf() < 0.5 else 0.5
	if _can_neutral(sim):
		sim.attack(1, 0, frac)
		return
	var q := _weakest(sim, _rivals(sim))
	if q > 0:
		sim.attack(1, q, frac)
