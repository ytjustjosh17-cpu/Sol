class_name LfSim
extends RefCounted
## Landfall's rules (1.11, PLAN_1.11.md; names fixed by the shared contract).
##
## Pure and deterministic: no nodes, no Game, no Kit, no drawing, no clock.
## One RandomNumberGenerator from the seed makes the island, the starts and
## every rival choice, so the same seed and the same player moves give the
## same match. The view calls advance(dt) with real time; tests call step().
##
## Troops grow every second from land: best at a middle troop fill (logistic
## in troops / cap, with a per-difficulty floor for the human) and with diminishing returns in cells, so a huge thin
## empire is not automatically best. Towns raise the cap. An attack sends a
## share of a player's troops across a shared border; it creeps a few cells
## a tick from the border inwards until its troops run out, paying more for
## hills, towns and a dense defender. Neutral land costs a flat price.
##
## Rival brains live in LfAi; the island maker in LfMap.

const TICK_S := 0.1            # one step
const MATCH_S := 360.0         # 6 minutes
const MATCH_TICKS := 3600
const WIN_SHARE := 0.7
const SEA := 0
const PLAIN := 1
const HILL := 2
const TOWN := 3
const SENDS := [0.25, 0.5, 0.75]
const TRUCE_S := 45.0
const TRUCE_CD_S := 15.0       # after a refused or ended truce, before asking again
const ATTACK_CAP := 3          # attacks at once per player (a second send at the same target joins it)
const MAX_STEPS := 10          # advance() runs at most this many ticks a call
const MIN_SEND := 2.0          # troops

const START_CELLS := 5
const START_TROOPS := 30.0
const CAP_BASE := 20.0
const CAP_CELL := 4.0
const CAP_TOWN := 50.0
const GROW_K := 0.35            # troops a second at peak for one cell (scaled by cells^GROW_EXP)
const GROW_EXP := 0.72
const GROW_FLOOR := 0.15       # share of the peak growth at an empty or full-ish store
const NEUTRAL_COST := 3.0      # flat, any terrain
const COST_BASE := 4.0
const COST_DENS := 0.8
const DEF_LOSS := 0.8          # the defender loses this many times its density per cell lost
const TERRAIN_COST := [0.0, 1.0, 1.7, 2.4]   # by terrain: sea, plain, hill, town
const SPEED_BASE := 0.5        # cells a tick an attack takes...
const SPEED_PER := 0.004       # ...plus this per troop still in it
const SPEED_MAX := 1.5

const NAMES := ["Ash", "Brine", "Cinder", "Dune", "Ember", "Fern", "Gale", "Heath"]
const KINDS := ["builder", "raider", "schemer", "seafarer"]

const MATCH_LARGE_S := 600.0   # 10 minutes on the Archipelago
const SEND_MIN := 0.05
const SEND_DEFAULT := 0.3
const RETREAT_LOSS := 0.25
const BUILD_KINDS := ["camp", "fort"]
const CAP_CAMP := 40.0
const FORT_R := 2
const FORT_COST := 2.5
const START_GOLD := 30.0
const BOATS := 2
const BOAT_SPEED := 5.0        # sea cells a second
const OFFER_S := 15.0
const OATH_S := 30.0
const OATH_COST := 0.6
const DISTRUST_S := 120.0
const HIST_S := 5.0

## Per difficulty. think: seconds between rival choices; slip: chance a choice
## is a mistake; gang: rivals pile on the leader; safe: seconds the rivals
## leave the human alone; space: how far rivals start from the human (higher
## is farther); grow: rival growth; yes: truce acceptance shift; brk: chance a
## rival breaks a truce when it sees an opening; hold: the store fill a rival
## waits for before it sends (Normal and Hard play the half-full rule too);
## floor: the human's growth at an empty store, as a share of the peak (a
## softer curve where the rivals play the half-full rule, so a player who
## sends often is not left far behind); mercy: rivals leave the human alone
## while its store is under this fill (Easy: a new player who sends
## everything is not finished off for it).
const DIFF := {
	"easy": {"think": 4.5, "slip": 0.35, "gang": false, "safe": 120.0, "space": 1.8, "grow": 0.92, "yes": 0.15, "brk": 0.0, "human_w": 0.6, "hold": 0.0, "floor": 0.15, "mercy": 0.15},
	"normal": {"think": 2.2, "slip": 0.25, "gang": false, "safe": 45.0, "space": 1.0, "grow": 0.92, "yes": 0.0, "brk": 0.0, "human_w": 0.7, "hold": 0.55, "floor": 0.3, "mercy": 0.0},
	"hard": {"think": 1.8, "slip": 0.2, "gang": true, "safe": 30.0, "space": 1.0, "grow": 0.93, "yes": -0.1, "brk": 0.12, "human_w": 0.85, "hold": 0.7, "floor": 0.5, "mercy": 0.0},
}


## Balance tools only: values merged over DIFF for every new match.
static var tune := {}


class Atk:
	var from: int
	var to: int
	var pool: float
	var acc := 0.0
	var q := PackedInt32Array()
	var qi := 0


var w: int
var h: int
var terrain: PackedByteArray
var owner: PackedByteArray
var players: Array
var tick := 0
var paused := false
var difficulty := "normal"
var diff: Dictionary
var rng := RandomNumberGenerator.new()
var nb: PackedInt32Array           # neighbour table, n*6
var seed_n := 0

var _n := 0
var _np := 0                        # players including neutral slot 0
var _land := 0
var _cells := PackedInt32Array()    # by owner, 0 = neutral land
var _towns := PackedInt32Array()
var _tr := PackedFloat64Array()     # troops
var _bord := PackedInt32Array()     # _np*_np shared edges between owners (0 = neutral land)
var _atk: Array = []                # Atk
var _truce := PackedInt32Array()    # partner by player
var _truce_end := PackedInt32Array()
var _truce_cd := PackedInt32Array() # tick before which the player may not ask
var _next_think := PackedInt32Array()
var _hit_by := PackedInt32Array()   # last attacker by player (AI memory: who hit me)
var _dirty := PackedInt32Array()
var _dirty_mark := PackedByteArray()
var _events: Array = []
var _acc := 0.0
var _over := false
var _reason := ""
var _winner := 0
var _leader := 0


var size := "small"


func _init(seed: int, difficulty_: String = "normal", rivals := -1, size_ := "small") -> void:
	seed_n = seed
	size = "large" if size_ == "large" else "small"
	difficulty = difficulty_ if DIFF.has(difficulty_) else "normal"
	diff = (DIFF[difficulty] as Dictionary).duplicate()
	diff.merge(tune, true)
	rng.seed = seed
	w = LfMap.W
	h = LfMap.H
	_n = w * h
	nb = LfMap.neighbour_table(w, h)
	terrain = LfMap.make(rng, w, h, nb)
	owner = PackedByteArray()
	owner.resize(_n)
	_dirty_mark.resize(_n)
	for i in _n:
		if terrain[i] != SEA:
			_land += 1
	var nr := rivals if rivals > 0 else rng.randi_range(3, 5)
	nr = clampi(nr, 1, NAMES.size())
	_np = nr + 2
	_cells.resize(_np)
	_towns.resize(_np)
	_tr.resize(_np)
	_bord.resize(_np * _np)
	_truce.resize(_np)
	_truce_end.resize(_np)
	_truce_cd.resize(_np)
	_next_think.resize(_np)
	_hit_by.resize(_np)
	players = [{"name": "", "kind": "neutral", "troops": 0.0, "cells": 0, "alive": false, "out_at": -1.0}]
	players.append({"name": "You", "kind": "you", "troops": START_TROOPS, "cells": 0, "alive": true, "out_at": -1.0})
	var names := NAMES.duplicate()
	for k in nr:
		var ni := rng.randi_range(0, names.size() - 1)
		var nm: String = names[ni]
		names.remove_at(ni)
		var kind: String = KINDS[(k + rng.randi_range(0, 2)) % 3] if k >= 3 else KINDS[k]
		players.append({"name": nm, "kind": kind, "troops": START_TROOPS, "cells": 0, "alive": true, "out_at": -1.0})
	_place_starts()
	for p in range(1, _np):
		_tr[p] = START_TROOPS
		_next_think[p] = int(diff.think / TICK_S * (0.5 + 0.5 * rng.randf()))
	# Count land per owner and shared edges.
	for i in _n:
		if terrain[i] == SEA:
			continue
		var o := owner[i]
		_cells[o] += 1
		if terrain[i] == TOWN:
			_towns[o] += 1
		for k in 6:
			var j := nb[i * 6 + k]
			if j >= 0 and terrain[j] != SEA and owner[j] != o:
				_bord[o * _np + owner[j]] += 1
	_sync()
	_dirty.clear()
	_dirty_mark.fill(0)
	_leader = leader()


# ---- starts ----------------------------------------------------------------

func _place_starts() -> void:
	var lands := PackedInt32Array()
	for i in _n:
		if terrain[i] == PLAIN or terrain[i] == HILL:
			if not _coast(i):
				lands.append(i)
	if lands.is_empty():
		for i in _n:
			if terrain[i] == PLAIN or terrain[i] == HILL:
				lands.append(i)
	# The human first, somewhere roomy, then each rival as far as it can get
	# from everyone (from the human more so on Easy).
	var hs := -1
	var hs_score := -1.0
	for tries in 12:
		var c := lands[rng.randi_range(0, lands.size() - 1)]
		var d := LfMap.land_dist(c, terrain, nb)
		var room := 0.0
		for i in lands:
			if d[i] >= 0 and d[i] <= 4:
				room += 1.0
		room += rng.randf()
		if room > hs_score:
			hs_score = room
			hs = c
	var starts := PackedInt32Array([hs])
	var dists: Array = [LfMap.land_dist(hs, terrain, nb)]
	var space: float = diff.space
	for p in range(2, _np):
		var best := -1
		var best_s := -1.0
		for i in lands:
			var m := INF
			for k in starts.size():
				var dk: int = (dists[k] as PackedInt32Array)[i]
				if dk < 0:
					continue
				var v := float(dk) / (space if k == 0 else 1.0)
				m = minf(m, v)
			if m == INF:
				continue
			var s := m + rng.randf() * 1.5
			if s > best_s:
				best_s = s
				best = i
		if best < 0:
			best = lands[rng.randi_range(0, lands.size() - 1)]
		starts.append(best)
		dists.append(LfMap.land_dist(best, terrain, nb))
	for k in starts.size():
		_grab_blob(k + 1, starts[k])


func _coast(i: int) -> bool:
	for k in 6:
		var j := nb[i * 6 + k]
		if j < 0 or terrain[j] == SEA:
			return true
	return false


func _grab_blob(p: int, c: int) -> void:
	var q := PackedInt32Array([c])
	var qi := 0
	var got := 0
	while qi < q.size() and got < START_CELLS:
		var i := q[qi]
		qi += 1
		if owner[i] != 0 or (terrain[i] == TOWN and got > 0):
			continue
		owner[i] = p
		got += 1
		for k in 6:
			var j := nb[i * 6 + k]
			if j >= 0 and terrain[j] != SEA and owner[j] == 0:
				q.append(j)


# ---- reading ---------------------------------------------------------------

func land_cells() -> int:
	return _land


func player_count() -> int:
	return _np - 1


func neighbours(i: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for k in 6:
		var j := nb[i * 6 + k]
		if j >= 0:
			out.append(j)
	return out


static func hex_center(i: int, w_: int) -> Vector2:
	return LfMap.center(i, w_)


func elapsed() -> float:
	return tick * TICK_S


func match_s() -> float:
	return MATCH_LARGE_S if size == "large" else MATCH_S


func time_left() -> float:
	return maxf(0.0, match_s() - elapsed())


func troops(p: int) -> float:
	return _tr[p] if p > 0 and p < _np else 0.0


func cells(p: int) -> int:
	return _cells[p] if p >= 0 and p < _np else 0


func alive(p: int) -> bool:
	return p > 0 and p < _np and bool(players[p].alive)


func cap(p: int) -> float:
	if p <= 0 or p >= _np:
		return 0.0
	return CAP_BASE + CAP_CELL * _cells[p] + CAP_TOWN * _towns[p]


## Troops a second now (0 at or over the cap).
func growth(p: int) -> float:
	if not alive(p) or _cells[p] <= 0:
		return 0.0
	if p == 1:
		return grow_rate(_cells[p], _tr[p], cap(p), float(diff.floor))
	return grow_rate(_cells[p], _tr[p], cap(p)) * float(diff.grow)


## The growth curve on its own: peaks at half the cap, with diminishing returns
## in cells. `base` is the share of the peak at an empty or full-ish store.
static func grow_rate(c: int, t: float, cp: float, base := GROW_FLOOR) -> float:
	if c <= 0 or cp <= 0.0:
		return 0.0
	var f := t / cp
	if f >= 1.0:
		return 0.0
	f = maxf(f, 0.0)
	return GROW_K * pow(float(c), GROW_EXP) * (base + (1.0 - base) * 4.0 * f * (1.0 - f))


func share(p: int) -> float:
	return float(cells(p)) / float(maxi(1, _land))


## Troops per cell (how dear p's land is to take).
func density(p: int) -> float:
	if p <= 0 or p >= _np or _cells[p] <= 0:
		return 0.0
	return _tr[p] / _cells[p]


func borders(p: int, target: int) -> bool:
	if p < 0 or p >= _np or target < 0 or target >= _np or p == target:
		return false
	return _bord[p * _np + target] > 0


## Shared cell edges between two owners (0 = neutral land).
func border_len(p: int, target: int) -> int:
	if p < 0 or p >= _np or target < 0 or target >= _np or p == target:
		return 0
	return _bord[p * _np + target]


## What taking one cell of `target` costs now (neutral: flat).
func cell_cost(target: int, i: int) -> float:
	if target == 0:
		return NEUTRAL_COST
	return TERRAIN_COST[terrain[i]] * (COST_BASE + COST_DENS * density(target))


func attacks_of(p: int) -> Array:
	var out := []
	for a in _atk:
		if a.from == p:
			out.append({"to": a.to, "troops": a.pool})
	return out


func attack_count(p: int) -> int:
	var n := 0
	for a in _atk:
		if a.from == p:
			n += 1
	return n


## Troops of all attacks aimed at p.
func incoming(p: int) -> float:
	var s := 0.0
	for a in _atk:
		if a.to == p:
			s += a.pool
	return s


func attacking(p: int, target: int) -> bool:
	for a in _atk:
		if a.from == p and a.to == target:
			return true
	return false


func truce_with(p: int) -> int:
	if p <= 0 or p >= _np:
		return 0
	return _truce[p]


func truce_left(p: int) -> float:
	if truce_with(p) == 0:
		return 0.0
	return maxf(0.0, (_truce_end[p] - tick) * TICK_S)


## Seconds before p may ask for a truce again.
func truce_cooldown(p: int) -> float:
	if p <= 0 or p >= _np:
		return 0.0
	return maxf(0.0, (_truce_cd[p] - tick) * TICK_S)


func truce_between(a: int, b: int) -> bool:
	return a > 0 and b > 0 and a < _np and b < _np and _truce[a] == b


func take_dirty() -> PackedInt32Array:
	var out := _dirty
	_dirty = PackedInt32Array()
	for i in out:
		_dirty_mark[i] = 0
	return out


func events() -> Array:
	var out := _events
	_events = []
	return out


func over() -> bool:
	return _over


func result() -> Dictionary:
	return {"over": _over, "reason": _reason, "winner": _winner if _over else leader(),
		"place": place_of(1), "share": share(1), "out": not alive(1), "players": _np - 1}


## Alive players by cells (then troops), then the knocked-out by how late they went.
func place_of(p: int) -> int:
	var place := 1
	for q in range(1, _np):
		if q != p and _ahead(q, p):
			place += 1
	return place


func _ahead(a: int, b: int) -> bool:
	var la := alive(a)
	var lb := alive(b)
	if la != lb:
		return la
	if la:
		if _cells[a] != _cells[b]:
			return _cells[a] > _cells[b]
		if _tr[a] != _tr[b]:
			return _tr[a] > _tr[b]
		return a < b
	var oa: float = players[a].out_at
	var ob: float = players[b].out_at
	if oa != ob:
		return oa > ob
	return a < b


func leader() -> int:
	var best := 0
	for p in range(1, _np):
		if alive(p) and (best == 0 or _ahead(p, best)):
			best = p
	return best


# ---- acting ----------------------------------------------------------------

## Sends `frac` of p's troops at `target` (0 = neutral land) along the shared
## border. A second send at the same target joins the running attack.
func attack(p: int, target: int, frac: float) -> bool:
	if _over or not alive(p) or target < 0 or target >= _np or target == p:
		return false
	if target != 0 and not alive(target):
		return false
	if target == 0 and _cells[0] <= 0:
		return false
	if not borders(p, target) or truce_between(p, target):
		return false
	var send := _tr[p] * clampf(frac, 0.0, 1.0)
	if send < MIN_SEND:
		return false
	for a in _atk:
		if a.from == p and a.to == target:
			a.pool += send
			_tr[p] -= send
			players[p].troops = _tr[p]
			return true
	if attack_count(p) >= ATTACK_CAP:
		return false
	var a := Atk.new()
	a.from = p
	a.to = target
	a.pool = send
	_fill_queue(a)
	if a.q.is_empty():
		return false
	_tr[p] -= send
	_atk.append(a)
	_sync()
	if target > 0:
		_hit_by[target] = p
	return true


## p asks `rival` for a truce. One at a time; the rival may refuse.
func truce_ask(p: int, rival: int) -> bool:
	if _over or not alive(p) or not alive(rival) or p == rival:
		return false
	if _truce[p] != 0 or _truce[rival] != 0 or tick < _truce_cd[p]:
		return false
	var yes := 0.6 + float(diff.yes)
	var kind: String = players[rival].kind
	if kind == "raider":
		yes -= 0.3
	elif kind == "builder":
		yes += 0.1
	if share(rival) > share(p):
		yes -= 0.25          # winning: less need of peace
	if attacking(rival, p):
		yes -= 0.15
	if attacking(p, rival) or incoming(rival) > _tr[rival] * 0.5:
		yes += 0.15          # under pressure: glad of a pause
	yes = clampf(yes, 0.05, 0.95)
	if rng.randf() >= yes:
		_truce_cd[p] = tick + int(TRUCE_CD_S / TICK_S)
		_events.append({"t": "truce_no", "p": rival})
		return false
	_start_truce(p, rival)
	_sync()
	_events.append({"t": "truce_yes", "p": rival})
	return true


func _start_truce(a: int, b: int) -> void:
	_truce[a] = b
	_truce[b] = a
	var end := tick + int(TRUCE_S / TICK_S)
	_truce_end[a] = end
	_truce_end[b] = end
	# Attacks between them stop; the rest goes home.
	for k in range(_atk.size() - 1, -1, -1):
		var at: Atk = _atk[k]
		if (at.from == a and at.to == b) or (at.from == b and at.to == a):
			_end_attack(k, true)


func _end_truce(p: int, broken: bool) -> void:
	var q := _truce[p]
	if q == 0:
		return
	_truce[p] = 0
	_truce[q] = 0
	var cd := tick + int(TRUCE_CD_S / TICK_S)
	_truce_cd[p] = cd
	_truce_cd[q] = cd
	if broken:
		_events.append({"t": "truce_broken", "p": p, "with": q})     # p broke it
	else:
		_events.append({"t": "truce_end", "p": maxi(p, q), "with": mini(p, q)})   # p: the rival when it is you


## A rival breaks its truce (Hard only).
func break_truce(p: int) -> void:
	_end_truce(p, true)


func step() -> void:
	if paused or _over:
		return
	tick += 1
	_grow()
	_sweep_out()
	_run_attacks()
	for p in range(1, _np):
		if _truce[p] != 0 and p < _truce[p] and tick >= _truce_end[p]:
			_end_truce(p, false)
	for p in range(2, _np):
		if alive(p) and tick >= _next_think[p]:
			var gap: float = diff.think / TICK_S
			_next_think[p] = tick + int(gap * (0.75 + 0.5 * rng.randf()))
			LfAi.think(self, p)
	_sweep_out()
	_check_end()
	if tick % 10 == 0:
		var ld := leader()
		if ld != _leader and ld != 0:
			_leader = ld
			_events.append({"t": "lead", "p": ld})
	_sync()


func advance(dt: float) -> void:
	if paused or _over:
		return
	_acc += maxf(dt, 0.0)
	var n := 0
	while _acc >= TICK_S - 1e-9 and n < MAX_STEPS and not _over:
		_acc -= TICK_S
		step()
		n += 1
	if _acc > TICK_S:
		_acc = TICK_S        # never build a backlog


# ---- inside ----------------------------------------------------------------

func _sync() -> void:
	for p in range(1, _np):
		var d: Dictionary = players[p]
		d.troops = _tr[p]
		d.cells = _cells[p]


func _grow() -> void:
	for p in range(1, _np):
		if not players[p].alive:
			continue
		var cp := cap(p)
		if _tr[p] > cp:
			_tr[p] -= (_tr[p] - cp) * 0.02      # over the cap (a town lost): drift down
		else:
			_tr[p] = minf(cp, _tr[p] + growth(p) * TICK_S)


func _run_attacks() -> void:
	var k := 0
	while k < _atk.size():
		var a: Atk = _atk[k]
		if not alive(a.from) or (a.to != 0 and not alive(a.to)):
			_end_attack(k, alive(a.from))
			continue
		a.acc += minf(SPEED_MAX, SPEED_BASE + a.pool * SPEED_PER)
		var done := false
		while a.acc >= 1.0:
			var c := _next_cell(a)
			if c < 0:
				done = true
				break
			var cost := cell_cost(a.to, c)
			if a.pool < cost:
				done = true
				break
			a.pool -= cost
			if a.to != 0:
				var loss := density(a.to) * DEF_LOSS
				_tr[a.to] = maxf(0.0, _tr[a.to] - loss)
			_set_owner(c, a.from)
			for m in 6:
				var j := nb[c * 6 + m]
				if j >= 0 and owner[j] == a.to and terrain[j] != SEA:
					a.q.append(j)
			a.acc -= 1.0
			if a.to != 0 and _cells[a.to] <= 0:
				_knock_out(a.to, a.from)
				done = true
				break
		if done:
			_end_attack(k, true)
			continue
		k += 1


func _end_attack(k: int, refund: bool) -> void:
	var a: Atk = _atk[k]
	if refund and alive(a.from):
		_tr[a.from] += a.pool
	_atk.remove_at(k)


func _touches(c: int, p: int) -> bool:
	for m in 6:
		var j := nb[c * 6 + m]
		if j >= 0 and owner[j] == p and terrain[j] != SEA:
			return true
	return false


func _next_cell(a: Atk) -> int:
	for pass_n in 2:
		while a.qi < a.q.size():
			var c := a.q[a.qi]
			a.qi += 1
			if owner[c] == a.to and terrain[c] != SEA and _touches(c, a.from):
				return c
		if pass_n == 0:
			_fill_queue(a)
	return -1


## Every target cell on the border, in a shuffled order (the wave starts there).
func _fill_queue(a: Atk) -> void:
	var q := PackedInt32Array()
	if _bord[a.from * _np + a.to] > 0:
		for i in _n:
			if owner[i] == a.to and terrain[i] != SEA and _touches(i, a.from):
				q.append(i)
	for k in range(q.size() - 1, 0, -1):
		var j := rng.randi_range(0, k)
		var t := q[k]
		q[k] = q[j]
		q[j] = t
	a.q = q
	a.qi = 0


func _set_owner(i: int, nw: int) -> void:
	var od := owner[i]
	if od == nw:
		return
	for k in 6:
		var j := nb[i * 6 + k]
		if j < 0 or terrain[j] == SEA:
			continue
		var o := owner[j]
		if o != od:
			_bord[od * _np + o] -= 1
			_bord[o * _np + od] -= 1
		if o != nw:
			_bord[nw * _np + o] += 1
			_bord[o * _np + nw] += 1
	owner[i] = nw
	_cells[od] -= 1
	_cells[nw] += 1
	if terrain[i] == TOWN:
		_towns[od] -= 1
		_towns[nw] += 1
		_events.append({"t": "town", "p": nw, "from": od, "cell": i})
	if _dirty_mark[i] == 0:
		_dirty_mark[i] = 1
		_dirty.append(i)


## Anyone left with no land is out (attacks knock out on the spot; this
## catches any other way of losing the last cell).
func _sweep_out() -> void:
	for p in range(1, _np):
		if _cells[p] <= 0 and players[p].alive:
			_knock_out(p, 0)


func _knock_out(p: int, by: int) -> void:
	if not players[p].alive:
		return
	players[p].alive = false
	players[p].out_at = elapsed()
	_tr[p] = 0.0
	if _truce[p] != 0:
		var q := _truce[p]
		_truce[p] = 0
		_truce[q] = 0
	# Its own attacks die with it (dropped by _run_attacks, nothing refunded).
	_events.append({"t": "out", "p": p, "by": by})


func _check_end() -> void:
	if _over:
		return
	if not alive(1):
		_finish("out", leader())
		return
	for p in range(1, _np):
		if alive(p) and share(p) >= WIN_SHARE:
			_finish("share", p)
			return
	if tick >= MATCH_TICKS:
		_finish("time", leader())


func _finish(reason: String, winner: int) -> void:
	_over = true
	_reason = reason
	_winner = winner
	for k in range(_atk.size() - 1, -1, -1):
		_end_attack(k, true)
	_events.append({"t": "over", "reason": reason, "p": winner})


# ---- for the AI and bots ---------------------------------------------------

func last_hit_by(p: int) -> int:
	return _hit_by[p] if p > 0 and p < _np else 0


func neutral_left() -> int:
	return _cells[0]


# ---- contract additions (skeleton) ------------------------------------------

func attacks() -> Array:
	var out := []
	for a in _atk:
		if a.from > 0 and a.from < _np and a.to >= 0 and a.to < _np:
			out.append({"from": a.from, "to": a.to, "troops": a.pool, "at": _front_at(a)})
	return out


func _front_at(a: Atk) -> Vector2:
	var s := Vector2.ZERO
	var n := 0
	for k in range(a.qi, mini(a.q.size(), a.qi + 6)):
		s += LfMap.center(a.q[k], w)
		n += 1
	return s / n if n > 0 else Vector2.ZERO


func retreat(p: int, target: int) -> bool:
	for k in _atk.size():
		var a: Atk = _atk[k]
		if a.from == p and a.to == target:
			a.pool *= 1.0 - RETREAT_LOSS
			_end_attack(k, true)
			_events.append({"t": "retreat", "p": p, "to": target})
			return true
	return false


func estimate(p: int, target: int, frac: float) -> int:
	if p <= 0 or p >= _np or target < 0 or target >= _np:
		return 0
	var send := _tr[p] * clampf(frac, 0.0, 1.0)
	if target == 0:
		return mini(_cells[0], int(send / NEUTRAL_COST))
	return int(send / (1.25 * (COST_BASE + COST_DENS * density(target))))


func gold(_p: int) -> float:
	return START_GOLD


func gold_rate(_p: int) -> float:
	return 0.0


func build_cost(_p: int, kind: String) -> float:
	return 100.0 if kind == "camp" else 120.0


func can_build(_p: int, _kind: String, _cell: int) -> bool:
	return false


func build(_p: int, _kind: String, _cell: int) -> bool:
	return false


func building(_cell: int) -> int:
	return 0


func buildings_of(_p: int) -> Dictionary:
	return {"camp": 0, "fort": 0}


func can_boat(_p: int, _cell: int) -> bool:
	return false


func boat(_p: int, _cell: int, _frac: float) -> bool:
	return false


func boats() -> Array:
	return []


func offer() -> int:
	return 0


func offer_left() -> float:
	return 0.0


func accept_offer() -> bool:
	return false


func decline_offer() -> void:
	pass


func oath_left(_p: int) -> float:
	return 0.0


func history() -> Array:
	var out := [PackedFloat32Array()]
	for p in range(1, _np):
		out.append(PackedFloat32Array([share(p)]))
	return out


func stats(p: int) -> Dictionary:
	return {"taken": 0, "lost": 0, "peak": share(p), "beaten": 0, "built": 0, "boats": 0}
