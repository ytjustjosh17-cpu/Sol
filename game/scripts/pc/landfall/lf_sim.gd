class_name LfSim
extends RefCounted
## Landfall's rules (1.11, PLAN_1.11.md and PLAN_LANDFALL.md; names fixed by
## the shared contract).
##
## Pure and deterministic: no nodes, no Game, no Kit, no drawing, no clock.
## One RandomNumberGenerator from the seed makes the map, the starts and
## every rival choice, so the same seed and the same player moves give the
## same match. The view calls advance(dt) with real time; tests call step().
##
## Troops grow every second from land: best at a middle troop fill (logistic
## in troops / cap, with a per-difficulty floor for the human) and with
## diminishing returns in cells, so a huge thin empire is not automatically
## best. Towns and camps raise the cap. An attack sends a share of a player's
## troops across a shared border; its front takes the most surrounded cells
## first (with a little seeded jitter, so it rolls in as an even wave) until
## its troops run out, paying more for hills, towns, forts and a dense
## defender. Neutral land costs a flat price. Cells cut off by the attacker
## flip to it free. Gold comes in from land and towns and buys camps and
## forts. Boats carry troops over the sea and land as an attack.
##
## Maps: "island" (6 minutes), "archipelago" (10, islets only boats can reach),
## "continent" (10, one big landmass, up to 12 rivals) and "river" (8, a river
## with a few fords splits the land). The old size "small" is the island and
## "large" the archipelago (and `size` is "large" on every map but the island).
## 1.12 adds a spawn pick phase, teams and alliances, ports, cities, factories
## and bombards, trade boats, a feed and a replay (see docs/PLAN_1.12.md).
##
## Rival brains live in LfAi; the map makers in LfMap.

const TICK_S := 0.1            # one step
const MATCH_S := 360.0         # 6 minutes (the small map)
const MATCH_TICKS := 3600
const MATCH_LARGE_S := 600.0   # 10 minutes on the Archipelago
const WIN_SHARE := 0.7
const SEA := 0
const PLAIN := 1
const HILL := 2
const TOWN := 3
const SENDS := [0.25, 0.5, 0.75]   # the old send buttons (tools and old callers)
const SEND_MIN := 0.05
const SEND_DEFAULT := 0.3
const TRUCE_S := 90.0
const TRUCE_CD_S := 15.0       # after a refused or ended truce, before asking again
const ATTACK_CAP := 3          # attacks at once per player (a second send at the same target joins it)
const MAX_STEPS := 10          # advance() runs at most this many ticks a call
const MIN_SEND := 2.0          # troops
const RETREAT_LOSS := 0.25     # share of a pulled-back attack that is lost

const START_CELLS := 5
const START_TROOPS := 30.0
const CAP_BASE := 20.0
const CAP_CELL := 4.0
const CAP_TOWN := 50.0
const CAP_CITY := 45.0         # troop room a city adds (the old camp, 1.12)
const CAP_CAMP := CAP_CITY     # old name
const CITY_GROW := 0.05        # growth each city adds, as a share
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
const JITTER := 1.2            # the front's random spread, in owned neighbours

const START_GOLD := 30.0
const GOLD_K := 0.2            # gold a second for one cell (scaled by cells^GOLD_EXP)
const GOLD_EXP := 0.7
const GOLD_TOWN := 0.6         # gold a second for each town
const BUILD_KINDS := ["city", "fort", "port", "factory", "bombard"]
const BUILD_BASE := {"city": 150.0, "fort": 200.0, "port": 180.0, "factory": 220.0, "bombard": 300.0}
const BUILD_ID := {"city": 1, "fort": 2, "port": 3, "factory": 4, "bombard": 5}
const FACTORY_GOLD := 1.0      # gold a second each factory adds
const MAPS := ["island", "archipelago", "continent", "river", "daily"]
const MATCH_S_BY := {"island": 360.0, "archipelago": 600.0, "continent": 600.0, "river": 480.0}
const PICK_S := 12.0           # the spawn pick phase, seconds of advance()
const MAX_RIVALS := 12
const SPAWN_GAP := 4           # steps a start must keep from every rival start
const BUILD_RISE := 1.0        # each one of a kind a player owns makes the next (1 + this) times dearer
const FORT_R := 2              # steps a fort covers
const FORT_COST := 2.5         # cost of a covered cell (and the attack moves at half speed)

const BOATS := 2               # boats out at once per player
const BOAT_SPEED := 5.0        # sea cells a second
const PORT_BOATS := 2          # a port adds a boat out at once, up to this many extra
const PORT_FAST := 1.5         # boats are this much faster once a player has a port
const TRADE_S := 20.0          # a port may send a trade boat this often
const TRADE_CHANCE := 0.5
const TRADE_BASE := 4.0        # gold each end gets: this plus...
const TRADE_PER := 0.5         # ...this a step of the way, at most TRADE_MAX
const TRADE_MAX := 60.0
const TRADE_BOATS := 2         # trade boats out at once per player
const SINK_R := 6              # steps a port covers to sink a boat
const SINK_GOLD := 20.0        # the sinker's reward (and half the troops of a troop boat)
const STRIKE_R := 10           # steps a bombard reaches
const STRIKE_GOLD := 80.0
const STRIKE_RELOAD_S := 25.0  # seconds (more bombards reload faster)
const STRIKE_FLY_S := 4.0
const STRIKE_LOSS := 1.2       # troops lost per cell hit, times the owner's density
const TRAITOR_S := 60.0        # an ally breaker is marked this long

const OFFER_S := 15.0          # a rival's truce offer to you stands this long
const OFFER_CD_S := 60.0       # before the same rival offers again
const OATH_S := 30.0           # a truce breaker is marked this long...
const OATH_COST := 0.6         # ...and its land costs this much less to take
const DISTRUST_S := 120.0      # nobody makes a truce with a breaker this long
const HIST_S := 5.0            # history() sample spacing

const NAMES := ["Ash", "Brine", "Cinder", "Dune", "Ember", "Fern", "Gale", "Heath",
	"Ivy", "Jade", "Kelp", "Lark", "Moss", "Nettle", "Olive", "Pike"]
const NAMES_OLD := 8           # up to this many rivals draw from the first eight names (old matches stay the same)
const FEED_N := 30
const FEED_SKIP := ["landed", "retreat", "offer_end", "spawn"]
const KINDS := ["builder", "raider", "schemer", "seafarer"]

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
## everything is not finished off for it); min_hit: the least share of a
## rival's troops a send at it may be (Hard never sends a token force).
const DIFF := {
	"easy": {"think": 4.5, "slip": 0.35, "gang": false, "safe": 120.0, "space": 1.8, "grow": 0.92, "yes": 0.15, "brk": 0.0, "human_w": 0.6, "hold": 0.0, "floor": 0.15, "mercy": 0.15, "min_hit": 0.0, "build": 0.4, "counter": 1.6, "pile_h": false},
	"normal": {"think": 2.2, "slip": 0.25, "gang": false, "safe": 45.0, "space": 1.0, "grow": 0.92, "yes": 0.0, "brk": 0.0, "human_w": 0.6, "hold": 0.55, "floor": 0.35, "mercy": 0.0, "min_hit": 0.0, "build": 0.8, "counter": 1.3, "pile_h": false},
	"hard": {"think": 1.8, "slip": 0.2, "gang": true, "safe": 30.0, "space": 1.0, "grow": 0.93, "yes": -0.1, "brk": 0.12, "human_w": 0.85, "hold": 0.6, "floor": 0.35, "mercy": 0.0, "min_hit": 0.2, "build": 1.0, "counter": 1.6, "pile_h": true},
}

## The Archipelago's changes to DIFF (more rivals fight each other there, so
## Hard rivals grow at full speed to keep the same bite).
const DIFF_LARGE := {
	"easy": {},
	"normal": {},
	"hard": {"grow": 1.0},
}


## Balance tools only: values merged over DIFF for every new match.
static var tune := {}


class Atk:
	var from: int
	var to: int
	var pool: float
	var acc := 0.0
	var hc := PackedInt32Array()      # the front: a max-heap of cells...
	var hs := PackedFloat32Array()    # ...by score (owned neighbours + jitter)
	var recent := PackedInt32Array()  # the last few cells taken (for the front's position)
	var ri := 0

	func push(c: int, s: float) -> void:
		var i := hc.size()
		hc.append(c)
		hs.append(s)
		while i > 0:
			var up := (i - 1) >> 1
			if hs[up] >= s:
				break
			hc[i] = hc[up]
			hs[i] = hs[up]
			i = up
		hc[i] = c
		hs[i] = s

	func pop() -> void:
		var last := hc.size() - 1
		if last <= 0:
			hc.resize(0)
			hs.resize(0)
			return
		var c := hc[last]
		var s := hs[last]
		hc.resize(last)
		hs.resize(last)
		var i := 0
		while true:
			var l := 2 * i + 1
			if l >= last:
				break
			var r := l + 1
			var m := l
			if r < last and hs[r] > hs[l]:
				m = r
			if hs[m] <= s:
				break
			hc[i] = hc[m]
			hs[i] = hs[m]
			i = m
		hc[i] = c
		hs[i] = s

	func note(c: int) -> void:
		if recent.size() < 6:
			recent.append(c)
		else:
			recent[ri] = c
		ri = (ri + 1) % 6


class Boat:
	var from: int
	var to: int
	var cell: int
	var pool: float
	var path := PackedInt32Array()     # sea cells from the launch to the landing, then the landing cell
	var pos := 0.0
	var trade := false                 # a trade boat (port to port, carries no troops)


class Shell:
	var from: int
	var to: int
	var p: int
	var t0: int                        # the tick it flew


var w: int
var h: int
var terrain: PackedByteArray
var owner: PackedByteArray
var players: Array
var tick := 0
var paused := false
var difficulty := "normal"
var size := "small"
var diff: Dictionary
var rng := RandomNumberGenerator.new()
var nb: PackedInt32Array           # neighbour table, n*6
var seed_n := 0

var _n := 0
var _np := 0                        # players including neutral slot 0
var _land := 0
var _match_ticks := MATCH_TICKS
var _cells := PackedInt32Array()    # by owner, 0 = neutral land
var _towns := PackedInt32Array()
var _bc := PackedInt32Array()       # buildings by owner and kind: p * 6 + id (id 1 city .. 5 bombard)
var _coast_n := PackedInt32Array()  # coastal cells by owner
var _tr := PackedFloat64Array()     # troops
var _gold := PackedFloat64Array()
var _bord := PackedInt32Array()     # _np*_np shared edges between owners (0 = neutral land)
var _atk: Array = []                # Atk
var _boats: Array = []              # Boat
var _shells: Array = []             # Shell
var _strike_cd := PackedInt32Array()  # tick before which p's bombards are reloading
var _truce := PackedInt32Array()    # partner by player
var _truce_end := PackedInt32Array()
var _truce_cd := PackedInt32Array() # tick before which the player may not ask
var _oath_end := PackedInt32Array()
var _traitor_end := PackedInt32Array()
var _ally := PackedInt32Array()     # alliance partner by player (outside teams)
var _ally_cd := PackedInt32Array()
var _team := PackedInt32Array()     # team by player (0 free for all)
var _teams := 0
var _kind := "island"
var _opts := {}
var _builds: Array = []             # kinds the human may build
var _perk_gold := 0.0
var _starts := PackedInt32Array()   # start cell by player
var _picking := false
var _pick_acc := 0.0
var _win := PackedByteArray()       # the winning side, once over
var _rng2 := RandomNumberGenerator.new()   # trade, ally answers and strikes (never the match's own generator)
var _feed: Array = []
var _frames: Array = []             # replay: owner of every land cell, a frame every HIST_S
var _land_idx := PackedInt32Array()
var _frame_tick := -1
var _distrust_end := PackedInt32Array()
var _offer := 0
var _offer_end := 0
var _offer_cd := PackedInt32Array()
var _next_think := PackedInt32Array()
var _hit_by := PackedInt32Array()   # last attacker by player (AI memory: who hit me)
var _hit_at := PackedInt32Array()
var _dirty := PackedInt32Array()
var _dirty_mark := PackedByteArray()
var _events: Array = []
var _acc := 0.0
var _over := false
var _reason := ""
var _winner := 0
var _leader := 0
# Cells by owner as linked lists (cheap scans of one player's land).
var _head := PackedInt32Array()
var _nx := PackedInt32Array()
var _pv := PackedInt32Array()
var _bld := PackedByteArray()       # 0 none, 1 city, 2 fort, 3 port, 4 factory, 5 bombard
var _fort_list := PackedInt32Array()
var _port_list := PackedInt32Array()
var _bomb_list := PackedInt32Array()
var _coastal := PackedByteArray()   # land with sea next to it
var _coast_list := PackedInt32Array()
var _piece := PackedInt32Array()    # land piece by cell (LfMap.components)
var _main := 1                      # the largest piece
var _sea_comps := 1
var _seen := PackedInt32Array()     # search marks (stamped)
var _par := PackedInt32Array()
var _stamp := 0
# Story.
var _hist := PackedFloat32Array()   # every HIST_S: share of players 1.., flat
var _taken := PackedInt32Array()
var _lost := PackedInt32Array()
var _peak := PackedInt32Array()
var _beaten := PackedInt32Array()
var _built := PackedInt32Array()
var _landed := PackedInt32Array()


func _init(seed: int, difficulty_: String = "normal", rivals := -1, size_ := "small", opts := {}) -> void:
	seed_n = seed
	var op: Dictionary = opts
	if String(op.get("map", "")) == "daily":
		var dd := daily_opts(int(op.get("day", 0)))
		for k in op:
			if k != "map" and k != "day":
				dd[k] = op[k]
		op = dd
	_opts = op
	var mk := String(op.get("map", ""))
	if not (mk in ["island", "archipelago", "continent", "river"]):
		mk = "archipelago" if size_ == "large" else "island"
	_kind = mk
	size = "small" if mk == "island" else "large"
	difficulty = difficulty_ if DIFF.has(difficulty_) else "normal"
	diff = (DIFF[difficulty] as Dictionary).duplicate()
	if size == "large":
		diff.merge(DIFF_LARGE[difficulty], true)
	diff.merge(tune, true)
	rng.seed = seed
	_rng2.seed = seed ^ 0x2f6e3a91
	var large := size == "large"
	match mk:
		"continent":
			w = LfMap.CW
			h = LfMap.CH
		"river":
			w = LfMap.RW
			h = LfMap.RH
		"archipelago":
			w = LfMap.LW
			h = LfMap.LH
		_:
			w = LfMap.W
			h = LfMap.H
	_n = w * h
	_match_ticks = int(round(match_s() / TICK_S))
	nb = LfMap.neighbour_table(w, h)
	match mk:
		"continent":
			terrain = LfMap.make_continent(rng, w, h, nb)
		"river":
			terrain = LfMap.make_river(rng, w, h, nb)
		"archipelago":
			terrain = LfMap.make_archipelago(rng, w, h, nb)
		_:
			terrain = LfMap.make(rng, w, h, nb)
	owner = PackedByteArray()
	owner.resize(_n)
	_dirty_mark.resize(_n)
	_bld.resize(_n)
	_coastal.resize(_n)
	_seen.resize(_n)
	_par.resize(_n)
	for i in _n:
		if terrain[i] != SEA:
			_land += 1
			_land_idx.append(i)
			if _coast(i):
				_coastal[i] = 1
				_coast_list.append(i)
	_pieces()
	var nr := int(op.get("rivals", rivals))
	if nr <= 0:
		if mk == "continent":
			nr = rng.randi_range(8, 12)
		elif mk == "river":
			nr = rng.randi_range(5, 7)
		else:
			nr = rng.randi_range(5, 7) if large else rng.randi_range(3, 5)
	_teams = int(op.get("teams", 0))
	if _teams != 2 and _teams != 3:
		_teams = 0
	var allies := clampi(int(op.get("allies", 0)), 0, 2) if _teams > 0 else 0
	if _teams > 0:
		nr = maxi(nr, allies + _teams - 1)
	nr = clampi(nr, 1, MAX_RIVALS)
	_np = nr + 2
	_bc.resize(_np * 6)
	_coast_n.resize(_np)
	_cells.resize(_np)
	_towns.resize(_np)
	_tr.resize(_np)
	_gold.resize(_np)
	_bord.resize(_np * _np)
	_truce.resize(_np)
	_truce_end.resize(_np)
	_truce_cd.resize(_np)
	_oath_end.resize(_np)
	_traitor_end.resize(_np)
	_ally.resize(_np)
	_ally_cd.resize(_np)
	_team.resize(_np)
	_strike_cd.resize(_np)
	_win.resize(_np)
	_starts.resize(_np)
	_distrust_end.resize(_np)
	_offer_cd.resize(_np)
	_next_think.resize(_np)
	_hit_by.resize(_np)
	_hit_at.resize(_np)
	_head.resize(_np)
	_head.fill(-1)
	_taken.resize(_np)
	_lost.resize(_np)
	_peak.resize(_np)
	_beaten.resize(_np)
	_built.resize(_np)
	_landed.resize(_np)
	_nx.resize(_n)
	_pv.resize(_n)
	players = [{"name": "", "kind": "neutral", "troops": 0.0, "cells": 0, "alive": false, "out_at": -1.0, "team": 0}]
	players.append({"name": "You", "kind": "you", "troops": START_TROOPS, "cells": 0, "alive": true, "out_at": -1.0, "team": 0})
	var names: Array = NAMES.slice(0, NAMES_OLD) if nr <= NAMES_OLD else NAMES.duplicate()
	var nk := 4 if large else 3      # seafarers sail the big maps only
	for k in nr:
		var ni := rng.randi_range(0, names.size() - 1)
		var nm: String = names[ni]
		names.remove_at(ni)
		var kind: String = KINDS[(k + rng.randi_range(0, nk - 1)) % nk] if k >= nk else KINDS[k]
		players.append({"name": nm, "kind": kind, "troops": START_TROOPS, "cells": 0, "alive": true, "out_at": -1.0, "team": 0})
	_assign_teams(allies)
	var pk: Dictionary = op.get("perk", {})
	var perk_t := clampf(float(pk.get("troops", 0.0)), 0.0, 0.1)
	_perk_gold = clampf(float(pk.get("gold", 0.0)), 0.0, 0.1)
	_builds = []
	for b in op.get("builds", BUILD_KINDS):
		var k2 := _kind_of(String(b))
		if k2 != "" and not _builds.has(k2):
			_builds.append(k2)
	_picking = bool(op.get("pick", false))
	_place_starts()
	for p in range(1, _np):
		_tr[p] = START_TROOPS * (1.0 + perk_t if p == 1 else 1.0)
		_gold[p] = START_GOLD
		_next_think[p] = int(diff.think / TICK_S * (0.5 + 0.5 * rng.randf()))
	# Count land per owner and shared edges; build the owner lists.
	for i in _n:
		if terrain[i] == SEA:
			continue
		var o := owner[i]
		_cells[o] += 1
		if terrain[i] == TOWN:
			_towns[o] += 1
		if _coastal[i] == 1:
			_coast_n[o] += 1
		var hd := _head[o]
		_nx[i] = hd
		_pv[i] = -1
		if hd >= 0:
			_pv[hd] = i
		_head[o] = i
		for k in 6:
			var j := nb[i * 6 + k]
			if j >= 0 and terrain[j] != SEA and owner[j] != o:
				_bord[o * _np + owner[j]] += 1
	for p in range(1, _np):
		_peak[p] = _cells[p]
	_sync()
	_dirty.clear()
	_dirty_mark.fill(0)
	_leader = leader()
	_sample()


## Land pieces and sea pieces, once.
func _pieces() -> void:
	_piece = LfMap.components(terrain, nb)
	var sizes := {}
	for i in _n:
		if _piece[i] > 0:
			sizes[_piece[i]] = int(sizes.get(_piece[i], 0)) + 1
	var big := -1
	for c in sizes:
		if int(sizes[c]) > big:
			big = int(sizes[c])
			_main = int(c)
	# Sea pieces (all one on both maps; boats check paths when not).
	_stamp += 1
	_sea_comps = 0
	var q := PackedInt32Array()
	for s in _n:
		if terrain[s] != SEA or _seen[s] == _stamp:
			continue
		_sea_comps += 1
		_seen[s] = _stamp
		q.resize(0)
		q.append(s)
		var qi := 0
		while qi < q.size():
			var i := q[qi]
			qi += 1
			for k in 6:
				var j := nb[i * 6 + k]
				if j >= 0 and terrain[j] == SEA and _seen[j] != _stamp:
					_seen[j] = _stamp
					q.append(j)


## Teams: team 1 is you and `allies` bot allies, the other rivals are dealt
## round the other teams (no random numbers, so old matches are untouched).
func _assign_teams(allies: int) -> void:
	if _teams <= 0:
		return
	_team[1] = 1
	players[1].team = 1
	var rest := 0
	for p in range(2, _np):
		var t := 1
		if p - 1 > allies:
			t = 2 + (rest % (_teams - 1))
			rest += 1
		_team[p] = t
		players[p].team = t


## The daily match: a deterministic mix from the day number (the same for
## everyone who plays that day). The screen passes the result as opts.
static func daily_opts(day: int) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = day * 7919 + 104729
	var maps := ["island", "archipelago", "continent", "river"]
	var mk: String = maps[r.randi_range(0, 3)]
	var riv := 0
	match mk:
		"island":
			riv = r.randi_range(3, 5)
		"continent":
			riv = r.randi_range(8, 12)
		_:
			riv = r.randi_range(5, 7)
	var teams := 0
	var allies := 0
	if r.randf() < 0.35:
		# Even teams (the bots are balanced for them): your side's size on every side.
		teams = 3 if mk != "island" else 2
		allies = 2 if mk == "continent" else 1
		riv = (allies + 1) * teams - 1
	return {"map": mk, "rivals": riv, "teams": teams, "allies": allies, "seed": (day * 1000003 + 17) & 0x7fffffff}


# ---- starts ----------------------------------------------------------------

func _place_starts() -> void:
	var large := size == "large"
	var lands := PackedInt32Array()
	for i in _n:
		if terrain[i] == PLAIN or terrain[i] == HILL:
			if not _coast(i) and (not large or _piece[i] == _main):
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
	if _teams > 0:
		starts = _team_starts(lands, hs, dists[0], space)
	else:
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
		_starts[k + 1] = starts[k]
		_grab_blob(k + 1, starts[k])


## Team starts: the teams' first players spread out as far apart as they can
## get, the rest of each team settles near its first player (6 to 8 steps off,
## never closer than 5 to any other start where the land allows).
func _team_starts(lands: PackedInt32Array, hs: int, hd: PackedInt32Array, space: float) -> PackedInt32Array:
	var mem := []
	for t in _teams:
		mem.append([])
	for p in range(1, _np):
		mem[_team[p] - 1].append(p)
	var cell_of := {1: hs}
	var dist_of := {1: hd}
	var firsts := [1]
	for t in range(1, _teams):
		var first: int = mem[t][0]
		var best := -1
		var best_s := -1.0
		for i in lands:
			var m := INF
			for q in firsts:
				var dk: int = (dist_of[q] as PackedInt32Array)[i]
				if dk < 0:
					continue
				m = minf(m, float(dk) / (space if q == 1 else 1.0))
			if m == INF:
				continue
			var sc := m + rng.randf() * 1.5
			if sc > best_s:
				best_s = sc
				best = i
		if best < 0:
			best = lands[rng.randi_range(0, lands.size() - 1)]
		cell_of[first] = best
		dist_of[first] = LfMap.land_dist(best, terrain, nb)
		firsts.append(first)
	for t in _teams:
		var team: Array = mem[t]
		var anchor: PackedInt32Array = dist_of[team[0]]
		for k in range(1, team.size()):
			var p: int = team[k]
			var best := -1
			var gap := 5
			while best < 0 and gap >= 0:
				var best_s := -INF
				for i in lands:
					var da := anchor[i]
					if da < 0:
						continue
					var mind := 1 << 20
					for q in cell_of:
						var dq: int = (dist_of[q] as PackedInt32Array)[i]
						if dq >= 0:
							mind = mini(mind, dq)
					if mind < gap:
						continue
					var other := 1 << 20
					for f in firsts:
						if f != team[0]:
							var df: int = (dist_of[f] as PackedInt32Array)[i]
							if df >= 0:
								other = mini(other, df)
					var sc := -absf(float(da) - 7.0) + 0.1 * float(mini(other, 30)) + rng.randf()
					if sc > best_s:
						best_s = sc
						best = i
				gap -= 1
			if best < 0:
				best = lands[rng.randi_range(0, lands.size() - 1)]
			cell_of[p] = best
			dist_of[p] = LfMap.land_dist(best, terrain, nb)
	var out := PackedInt32Array()
	for p in range(1, _np):
		out.append(int(cell_of[p]))
	return out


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


## 0 in a free for all; 1.. in a team game (you are team 1).
func team_of(p: int) -> int:
	return _team[p] if p > 0 and p < _np else 0


func teams() -> int:
	return _teams


## Same team, or an alliance between them (a player is its own friend).
func allied(a: int, b: int) -> bool:
	if a <= 0 or b <= 0 or a >= _np or b >= _np:
		return false
	if a == b:
		return true
	return (_team[a] != 0 and _team[a] == _team[b]) or _ally[a] == b


## Alliance partner outside teams (0 none).
func ally_with(p: int) -> int:
	return _ally[p] if p > 0 and p < _np else 0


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
	return float(MATCH_S_BY.get(_kind, MATCH_S))


func map_kind() -> String:
	return _kind


func match_ticks() -> int:
	return _match_ticks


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
	return CAP_BASE + CAP_CELL * _cells[p] + CAP_TOWN * _towns[p] + CAP_CITY * _bc[p * 6 + 1]


## Troops a second now (0 at or over the cap).
func growth(p: int) -> float:
	if not alive(p) or _cells[p] <= 0:
		return 0.0
	var city := 1.0 + CITY_GROW * _bc[p * 6 + 1]
	if p == 1:
		return grow_rate(_cells[p], _tr[p], cap(p), float(diff.floor)) * city
	return grow_rate(_cells[p], _tr[p], cap(p)) * float(diff.grow) * city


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
	return _cost(target, i, _fortified(i))


func _cost(target: int, i: int, fort: bool) -> float:
	if target == 0:
		return NEUTRAL_COST
	var c: float = TERRAIN_COST[terrain[i]] * (COST_BASE + COST_DENS * density(target))
	if fort:
		c *= FORT_COST
	if tick < _oath_end[target] or tick < _traitor_end[target]:
		c *= OATH_COST
	return c


## Inside a fort's cover: a fort of the cell's own owner within FORT_R steps.
func _fortified(i: int) -> bool:
	var o := owner[i]
	if o == 0 or _bc[o * 6 + 2] <= 0:
		return false
	for f in _fort_list:
		if owner[f] == o and _steps(f, i) <= FORT_R:
			return true
	return false


func fortified(i: int) -> bool:
	return i >= 0 and i < _n and terrain[i] != SEA and _fortified(i)


## Grid steps between two cells (ignores sea).
func _steps(a: int, b: int) -> int:
	var ar := a / w
	var br := b / w
	var ax := (a % w) - (ar - (ar & 1)) / 2
	var bx := (b % w) - (br - (br & 1)) / 2
	var dz := ar - br
	var dx := ax - bx
	return maxi(absi(dx), maxi(absi(dx + dz), absi(dz)))


func attacks_of(p: int) -> Array:
	var out := []
	for a in _atk:
		if a.from == p:
			out.append({"to": a.to, "troops": a.pool})
	return out


## Every running land attack with its front's position (hex units).
func attacks() -> Array:
	var out := []
	for a in _atk:
		if a.from > 0 and a.from < _np and a.to >= 0 and a.to < _np:
			out.append({"from": a.from, "to": a.to, "troops": a.pool, "at": _front_at(a)})
	return out


func _front_at(a: Atk) -> Vector2:
	var s := Vector2.ZERO
	var n := 0
	if a.recent.size() > 0:
		for c in a.recent:
			s += LfMap.center(c, w)
		return s / a.recent.size()
	for k in mini(a.hc.size(), 6):
		s += LfMap.center(a.hc[k], w)
		n += 1
	return s / n if n > 0 else Vector2.ZERO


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


## Seconds p stays marked as a truce breaker (its land is cheap to take).
func oath_left(p: int) -> float:
	if p <= 0 or p >= _np:
		return 0.0
	return maxf(0.0, (_oath_end[p] - tick) * TICK_S)


## Nobody makes a truce with p for a while after it broke one.
func distrusted(p: int) -> bool:
	return p > 0 and p < _np and tick < _distrust_end[p]


func offer() -> int:
	return _offer


func offer_left() -> float:
	return maxf(0.0, (_offer_end - tick) * TICK_S) if _offer != 0 else 0.0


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


## Every event goes to events() (drained by the screen) and, if it is worth a
## line, to the feed: the last FEED_N lines with their time.
func _emit(e: Dictionary) -> void:
	_events.append(e)
	if not (String(e.t) in FEED_SKIP):
		var f := e.duplicate()
		f["at"] = elapsed()
		_feed.append(f)
		if _feed.size() > FEED_N:
			_feed.remove_at(0)


## The last 30 notable events, oldest first: {"t", "p", "q"?, "cell"?, "at": seconds, ...}.
func feed() -> Array:
	return _feed.duplicate()


func over() -> bool:
	return _over


func result() -> Dictionary:
	var shared := _winning(1) and _side_size(1) > 1
	return {"over": _over, "reason": _reason, "winner": _winner if _over else leader(),
		"place": place_of(1), "share": share(1), "out": not alive(1), "players": _np - 1,
		"team": team_of(1), "team_won": _teams > 0 and _winning(1), "shared": shared}


## Alive players by cells (then troops), then the knocked-out by how late they
## went. When a side has won (a team, or two allies), all its players are
## first and the rest follow.
func place_of(p: int) -> int:
	if _winning(p):
		return 1
	var place := 1
	for q in range(1, _np):
		if q != p and (_winning(q) or _ahead(q, p)):
			place += 1
	return place


## p is alive on the side that won (only once the match is over).
func _winning(p: int) -> bool:
	return _over and p > 0 and p < _np and _win[p] == 1 and alive(p)


## Players on p's side (itself, its team, or its ally).
func _side_size(p: int) -> int:
	var n := 1
	for q in range(1, _np):
		if q != p and _same_side(p, q):
			n += 1
	return n


func _same_side(a: int, b: int) -> bool:
	return a == b or (_team[a] != 0 and _team[a] == _team[b]) or _ally[a] == b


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


## About how many cells a send of `frac` of p's troops at `target` would take now.
func estimate(p: int, target: int, frac: float) -> int:
	if p <= 0 or p >= _np or target < 0 or target >= _np or target == p:
		return 0
	var send := _tr[p] * clampf(frac, 0.0, 1.0)
	if target == 0:
		return mini(_cells[0], int(send / NEUTRAL_COST))
	if _cells[target] <= 0:
		return 0
	var per := 1.25 * (COST_BASE + COST_DENS * density(target))
	if _bc[target * 6 + 2] > 0:
		per *= 1.0 + (FORT_COST - 1.0) * minf(1.0, _bc[target * 6 + 2] * 19.0 / _cells[target])
	if tick < _oath_end[target] or tick < _traitor_end[target]:
		per *= OATH_COST
	return mini(_cells[target], int(send / per))


# ---- gold and buildings -------------------------------------------------------

func gold(p: int) -> float:
	return _gold[p] if p > 0 and p < _np else 0.0


## Gold a second now: from land (diminishing, like growth) and towns.
func gold_rate(p: int) -> float:
	if not alive(p) or _cells[p] <= 0:
		return 0.0
	var g := GOLD_K * pow(float(_cells[p]), GOLD_EXP) + GOLD_TOWN * _towns[p] + FACTORY_GOLD * _bc[p * 6 + 4]
	return g * (1.0 + _perk_gold) if p == 1 else g


## "camp" is the old name of "city"; "" for a kind that does not exist.
static func _kind_of(kind: String) -> String:
	if kind == "camp":
		return "city"
	return kind if BUILD_ID.has(kind) else ""


func build_cost(p: int, kind: String) -> float:
	var k := _kind_of(kind)
	if k == "":
		return 0.0
	var have := 0
	if p > 0 and p < _np:
		have = _bc[p * 6 + int(BUILD_ID[k])]
	return float(BUILD_BASE[k]) * pow(1.0 + BUILD_RISE, have)


func can_build(p: int, kind: String, cell: int) -> bool:
	var k := _kind_of(kind)
	if _over or _picking or k == "" or not alive(p) or cell < 0 or cell >= _n:
		return false
	if p == 1 and not _builds.has(k):
		return false
	if owner[cell] != p or not (terrain[cell] == PLAIN or terrain[cell] == HILL) or _bld[cell] != 0:
		return false
	if k == "port" and _coastal[cell] == 0:
		return false
	return _gold[p] >= build_cost(p, k)


func build(p: int, kind: String, cell: int) -> bool:
	if not can_build(p, kind, cell):
		return false
	var k := _kind_of(kind)
	_gold[p] -= build_cost(p, k)
	var id: int = BUILD_ID[k]
	_bld[cell] = id
	_bc[p * 6 + id] += 1
	if id == 2:
		_fort_list.append(cell)
	elif id == 3:
		_port_list.append(cell)
	elif id == 5:
		_bomb_list.append(cell)
	_built[p] += 1
	_mark_dirty(cell)
	_emit({"t": "built", "p": p, "kind": k, "cell": cell})
	return true


## 0 none, 1 city, 2 fort, 3 port, 4 factory, 5 bombard.
func building(cell: int) -> int:
	return _bld[cell] if cell >= 0 and cell < _n else 0


## Buildings by kind ("camp" is the city count too, for old screens).
func buildings_of(p: int) -> Dictionary:
	if p <= 0 or p >= _np:
		return {"city": 0, "camp": 0, "fort": 0, "port": 0, "factory": 0, "bombard": 0}
	var c := _bc[p * 6 + 1]
	return {"city": c, "camp": c, "fort": _bc[p * 6 + 2], "port": _bc[p * 6 + 3],
		"factory": _bc[p * 6 + 4], "bombard": _bc[p * 6 + 5]}


## A building on the cell is gone (a strike): counts and lists follow.
func _destroy_building(c: int) -> void:
	var id := _bld[c]
	if id == 0:
		return
	var o := owner[c]
	_bld[c] = 0
	_bc[o * 6 + id] -= 1
	if id == 2:
		_fort_list.remove_at(_fort_list.find(c))
	elif id == 3:
		_port_list.remove_at(_port_list.find(c))
	elif id == 5:
		_bomb_list.remove_at(_bomb_list.find(c))
	_mark_dirty(c)


# ---- bombards --------------------------------------------------------------

## Seconds until p's bombards can fire again (0 ready). More bombards reload faster.
func strike_reload(p: int) -> float:
	if p <= 0 or p >= _np:
		return 0.0
	return maxf(0.0, (_strike_cd[p] - tick) * TICK_S)


func _bombard_near(p: int, cell: int) -> int:
	var best := -1
	var bd := STRIKE_R + 1
	for b in _bomb_list:
		if owner[b] == p:
			var d := _steps(b, cell)
			if d < bd:
				bd = d
				best = b
	return best


## p owns a bombard within STRIKE_R steps of the cell, it has reloaded, p has
## the gold and the cell is land that is not p's, an ally's or a truce partner's.
func can_strike(p: int, cell: int) -> bool:
	if _over or _picking or not alive(p) or cell < 0 or cell >= _n or terrain[cell] == SEA:
		return false
	if tick < _strike_cd[p] or _gold[p] < STRIKE_GOLD or _bc[p * 6 + 5] <= 0:
		return false
	var o := owner[cell]
	if o == p or (o > 0 and (allied(p, o) or truce_between(p, o))):
		return false
	return _bombard_near(p, cell) >= 0


func strike(p: int, cell: int) -> bool:
	if not can_strike(p, cell):
		return false
	var sh := Shell.new()
	sh.from = _bombard_near(p, cell)
	sh.to = cell
	sh.p = p
	sh.t0 = tick
	_shells.append(sh)
	_gold[p] -= STRIKE_GOLD
	var n := _bc[p * 6 + 5]
	_strike_cd[p] = tick + int(round(STRIKE_RELOAD_S / (1.0 + 0.5 * (n - 1)) / TICK_S))
	return true


## Shells in the air: {"from": cell, "to": cell, "t": 0..1, "p": p}.
func shells() -> Array:
	var out := []
	var fly := STRIKE_FLY_S / TICK_S
	for sh: Shell in _shells:
		out.append({"from": sh.from, "to": sh.to, "t": clampf((tick - sh.t0) / fly, 0.0, 1.0), "p": sh.p})
	return out


func _run_shells() -> void:
	var fly := int(round(STRIKE_FLY_S / TICK_S))
	var k := 0
	while k < _shells.size():
		var sh: Shell = _shells[k]
		if tick - sh.t0 >= fly:
			_shells.remove_at(k)
			_land_shell(sh)
		else:
			k += 1


## The target cell and its neighbours: enemy cells turn neutral (a fort's
## cover halves it: half the cells hold, half the troop loss), the owner loses
## troops by its density per cell, buildings on them are lost.
func _land_shell(sh: Shell) -> void:
	var p := sh.p
	var area := [sh.to]
	for k in 6:
		var j := nb[sh.to * 6 + k]
		if j >= 0 and terrain[j] != SEA:
			area.append(j)
	var dens := {}
	var hit := owner[sh.to]
	var n := 0
	var losers := []
	var covered := {}
	for c in area:
		covered[c] = _fortified(c)       # before anything falls: a lost fort cell takes the cover with it
	for c in area:
		var o := owner[c]
		if o == 0 or o == p or allied(p, o) or truce_between(p, o):
			continue
		if not dens.has(o):
			dens[o] = density(o)
		var fort: bool = covered[c]
		if fort and _rng2.randf() < 0.5:
			continue
		_tr[o] = maxf(0.0, _tr[o] - float(dens[o]) * STRIKE_LOSS * (0.5 if fort else 1.0))
		_destroy_building(c)
		_set_owner(c, 0)
		_hit_by[o] = p
		_hit_at[o] = tick
		n += 1
		if not losers.has(o):
			losers.append(o)
	_emit({"t": "struck", "p": p, "cell": sh.to, "hit": hit, "n": n})
	for o in losers:
		if _cells[o] <= 0:
			_knock_out(o, p)


# ---- acting ----------------------------------------------------------------

## Sends `frac` (SEND_MIN to 1) of p's troops at `target` (0 = neutral land)
## along the shared border. A second send at the same target joins the
## running attack.
func attack(p: int, target: int, frac: float) -> bool:
	if _over or not alive(p) or target < 0 or target >= _np or target == p:
		return false
	if target != 0 and not alive(target):
		return false
	if target == 0 and _cells[0] <= 0:
		return false
	if not borders(p, target) or truce_between(p, target) or (target > 0 and allied(p, target)):
		return false
	var send := _tr[p] * clampf(frac, SEND_MIN, 1.0)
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
	_fill(a)
	if a.hc.is_empty():
		return false
	_tr[p] -= send
	_atk.append(a)
	_sync()
	if target > 0:
		_hit_by[target] = p
		_hit_at[target] = tick
	return true


## Ends p's attack on target: RETREAT_LOSS of it is lost, the rest goes home.
func retreat(p: int, target: int) -> bool:
	for k in _atk.size():
		var a: Atk = _atk[k]
		if a.from == p and a.to == target:
			a.pool *= 1.0 - RETREAT_LOSS
			_end_attack(k, true)
			_sync()
			_emit({"t": "retreat", "p": p, "to": target})
			return true
	return false


## p asks `rival` for a truce. One at a time; the rival may refuse. Nobody
## agrees with a recent truce breaker. A rival asking you makes an offer.
func truce_ask(p: int, rival: int) -> bool:
	if _over or not alive(p) or not alive(rival) or p == rival or allied(p, rival):
		return false
	if rival == 1:
		return offer_truce(p)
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
	if distrusted(p):
		yes = 0.0
	if rng.randf() >= yes:
		_truce_cd[p] = tick + int(TRUCE_CD_S / TICK_S)
		if p == 1:
			_emit({"t": "truce_no", "p": rival})
		return false
	_start_truce(p, rival)
	_sync()
	if p == 1:
		_emit({"t": "truce_yes", "p": rival})
	else:
		_emit({"t": "truce_made", "p": p, "with": rival})
	return true


## A rival offers you a truce (it stands OFFER_S seconds).
func offer_truce(p: int) -> bool:
	if _over or p <= 1 or not alive(p) or not alive(1) or _offer != 0 or allied(p, 1):
		return false
	if _truce[1] != 0 or _truce[p] != 0 or tick < _offer_cd[p] or distrusted(1):
		return false
	_offer = p
	_offer_end = tick + int(OFFER_S / TICK_S)
	_emit({"t": "offer", "p": p})
	return true


func accept_offer() -> bool:
	var r := _offer
	if r == 0 or _over:
		return false
	_offer = 0
	if not alive(r) or not alive(1) or _truce[1] != 0 or _truce[r] != 0:
		return false
	_start_truce(1, r)
	_sync()
	_emit({"t": "truce_yes", "p": r})
	return true


func decline_offer() -> void:
	if _offer != 0:
		_offer_cd[_offer] = tick + int(OFFER_CD_S / TICK_S)
		_offer = 0


func _start_truce(a: int, b: int) -> void:
	_truce[a] = b
	_truce[b] = a
	var end := tick + int(TRUCE_S / TICK_S)
	_truce_end[a] = end
	_truce_end[b] = end
	if _offer != 0 and (a == 1 or b == 1 or a == _offer or b == _offer):
		_offer = 0
	# Attacks between them stop; the rest goes home. Boats between them turn back on landing.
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
		_emit({"t": "truce_broken", "p": p, "with": q})     # p broke it
	elif p == 1 or q == 1:
		_emit({"t": "truce_end", "p": maxi(p, q), "with": mini(p, q)})   # p: the rival when it is you
	else:
		_emit({"t": "truce_over", "p": p, "with": q})


## p breaks its truce: marked for OATH_S (its land is cheap to take) and
## nobody trusts it for DISTRUST_S.
func break_truce(p: int) -> bool:
	if p <= 0 or p >= _np or _truce[p] == 0 or _over:
		return false
	_end_truce(p, true)
	_oath_end[p] = tick + int(OATH_S / TICK_S)
	_distrust_end[p] = tick + int(DISTRUST_S / TICK_S)
	return true


# ---- alliances (outside teams) ----------------------------------------------

## p asks q for an alliance. They need a truce already; q answers by a simple
## rule (the difficulty, its kind, who is stronger, whether p is distrusted).
## An alliance lasts until one breaks it; allies never attack each other and
## win together. Not in team games; q is a rival (you are asked by nobody).
func ally_ask(p: int, q: int) -> bool:
	if _over or _picking or _teams > 0 or q == 1 or p == q or not alive(p) or not alive(q):
		return false
	if not truce_between(p, q) or _ally[p] != 0 or _ally[q] != 0 or tick < _ally_cd[p]:
		return false
	var yes := 0.35 + float(diff.yes)
	var kind: String = players[q].kind
	if kind == "builder":
		yes += 0.15
	elif kind == "raider":
		yes -= 0.2
	elif kind == "schemer":
		yes -= 0.1
	if share(q) > share(p) * 1.5:
		yes -= 0.15          # the stronger one needs nobody
	elif share(p) > share(q) * 1.5:
		yes += 0.15          # glad of a strong friend
	if incoming(q) > _tr[q] * 0.5:
		yes += 0.1
	yes = clampf(yes, 0.05, 0.95)
	if distrusted(p) or tick < _traitor_end[p]:
		yes = 0.0
	if _rng2.randf() >= yes:
		_ally_cd[p] = tick + int(TRUCE_CD_S / TICK_S)
		if p == 1:
			_emit({"t": "ally_no", "p": q})
		return false
	_start_ally(p, q)
	return true


func _start_ally(a: int, b: int) -> void:
	_ally[a] = b
	_ally[b] = a
	# The truce is folded into the alliance; running attacks between them stop.
	if _truce[a] == b:
		_truce[a] = 0
		_truce[b] = 0
	for k in range(_atk.size() - 1, -1, -1):
		var at: Atk = _atk[k]
		if (at.from == a and at.to == b) or (at.from == b and at.to == a):
			_end_attack(k, true)
	_sync()
	_emit({"t": "ally_made", "p": a, "q": b})


## Ends p's alliance: p is marked a traitor (its land is cheap to take and
## nobody trusts it for a while).
func break_ally(p: int) -> bool:
	if p <= 0 or p >= _np or _ally[p] == 0 or _over:
		return false
	var q := _ally[p]
	_ally[p] = 0
	_ally[q] = 0
	_traitor_end[p] = tick + int(TRAITOR_S / TICK_S)
	_distrust_end[p] = tick + int(DISTRUST_S / TICK_S)
	_emit({"t": "traitor", "p": p, "q": q})
	return true


## Seconds p stays marked as a traitor.
func traitor_left(p: int) -> float:
	if p <= 0 or p >= _np:
		return 0.0
	return maxf(0.0, (_traitor_end[p] - tick) * TICK_S)


# ---- boats -------------------------------------------------------------------

## Attack boats out (trade boats do not count).
func boat_count(p: int) -> int:
	var n := 0
	for b in _boats:
		if b.from == p and not b.trade:
			n += 1
	return n


## Boats out at once: BOATS, and a boat more for each port up to PORT_BOATS.
func boat_limit(p: int) -> int:
	if p <= 0 or p >= _np:
		return BOATS
	return BOATS + mini(PORT_BOATS, _bc[p * 6 + 3])


## Coastal land not p's that a boat of p's can reach over the sea.
func is_shore(cell: int) -> bool:
	return cell >= 0 and cell < _n and terrain[cell] != SEA and _coastal[cell] != 0


func can_boat(p: int, cell: int) -> bool:
	if _over or not alive(p) or cell < 0 or cell >= _n:
		return false
	if terrain[cell] == SEA or owner[cell] == p or _coastal[cell] == 0:
		return false
	var o := owner[cell]
	if o > 0 and (not alive(o) or truce_between(p, o) or allied(p, o)):
		return false
	if boat_count(p) >= boat_limit(p) or _tr[p] < MIN_SEND or _coast_n[p] <= 0:
		return false
	if _sea_comps > 1:
		return not _sea_path(p, cell).is_empty()
	return true


## Sends `frac` of p's troops by sea from its nearest coast to `cell`.
func boat(p: int, cell: int, frac: float) -> bool:
	if not can_boat(p, cell):
		return false
	var send := _tr[p] * clampf(frac, SEND_MIN, 1.0)
	if send < MIN_SEND:
		return false
	var path := _sea_path(p, cell)
	if path.is_empty():
		return false
	_tr[p] -= send
	var b := Boat.new()
	b.from = p
	b.to = owner[cell]
	b.cell = cell
	b.pool = send
	b.path = path
	_boats.append(b)
	_sync()
	_emit({"t": "boat", "p": p, "to": b.to, "cell": cell})
	return true


func boats() -> Array:
	var out := []
	for b: Boat in _boats:
		var last := b.path.size() - 1
		var k := mini(int(b.pos), last)
		var f := b.pos - k
		var a := LfMap.center(b.path[k], w)
		var at := a if k >= last else a.lerp(LfMap.center(b.path[k + 1], w), f)
		out.append({"from": b.from, "to": b.to, "cell": b.cell, "troops": b.pool, "at": at, "trade": b.trade})
	return out


## Breadth-first over the sea from the landing cell to the nearest sea cell
## by p's coast: sea cells in travel order, then the landing cell.
func _sea_path(p: int, cell: int) -> PackedInt32Array:
	_stamp += 1
	var q := PackedInt32Array()
	for k in 6:
		var j := nb[cell * 6 + k]
		if j >= 0 and terrain[j] == SEA and _seen[j] != _stamp:
			_seen[j] = _stamp
			_par[j] = -1
			q.append(j)
	var qi := 0
	var found := -1
	while qi < q.size():
		var i := q[qi]
		qi += 1
		if _touches(i, p):
			found = i
			break
		for k in 6:
			var j := nb[i * 6 + k]
			if j >= 0 and terrain[j] == SEA and _seen[j] != _stamp:
				_seen[j] = _stamp
				_par[j] = i
				q.append(j)
	var path := PackedInt32Array()
	if found < 0:
		return path
	var c := found
	while c >= 0:
		path.append(c)
		c = _par[c]
	path.append(cell)
	return path


func _run_boats() -> void:
	var k := 0
	while k < _boats.size():
		var b: Boat = _boats[k]
		if not alive(b.from):
			_boats.remove_at(k)
			continue
		b.pos += BOAT_SPEED * TICK_S * (PORT_FAST if _bc[b.from * 6 + 3] > 0 else 1.0)
		if b.pos >= b.path.size() - 1:
			_boats.remove_at(k)
			if b.trade:
				_land_trade(b)
			else:
				_land_boat(b)
			continue
		k += 1


func _land_boat(b: Boat) -> void:
	var p := b.from
	var c := b.cell
	var o := owner[c]
	if o == p or (o > 0 and (truce_between(p, o) or allied(p, o) or not alive(o))):
		_tr[p] += b.pool          # already ours, or a friend's: home again
		return
	var cost := cell_cost(o, c)
	if b.pool < cost:
		return                    # too few to land: lost at the shore
	b.pool -= cost
	if o > 0:
		_tr[o] = maxf(0.0, _tr[o] - density(o) * DEF_LOSS)
		_hit_by[o] = p
		_hit_at[o] = tick
	_set_owner(c, p)
	_landed[p] += 1
	_emit({"t": "landed", "p": p, "cell": c})
	if o > 0 and _cells[o] <= 0:
		_knock_out(o, p)
		_tr[p] += b.pool
		return
	# Carry on as a land attack from the beach.
	for a in _atk:
		if a.from == p and a.to == o:
			a.pool += b.pool
			_push_around(a, c)
			return
	if attack_count(p) >= ATTACK_CAP or b.pool < MIN_SEND:
		_tr[p] += b.pool
		return
	var na := Atk.new()
	na.from = p
	na.to = o
	na.pool = b.pool
	na.note(c)
	_push_around(na, c)
	if na.hc.is_empty():
		_tr[p] += b.pool
		return
	_atk.append(na)


func _push_around(a: Atk, c: int) -> void:
	for m in 6:
		var j := nb[c * 6 + m]
		if j >= 0 and terrain[j] != SEA and owner[j] == a.to:
			a.push(j, _owned_around(j, a.from) + rng.randf() * JITTER)


# ---- trade and sinking ----------------------------------------------------------

## Gold each end of a trade route gets (the longer the route, the more).
static func trade_gold(path_len: int) -> float:
	return minf(TRADE_MAX, TRADE_BASE + TRADE_PER * path_len)


func _trade_boats(p: int) -> int:
	var n := 0
	for b in _boats:
		if b.from == p and b.trade:
			n += 1
	return n


## Every TRADE_S each port may send a trade boat to another player's port it
## can reach by sea (an ally's or a truce partner's first).
func _run_trade() -> void:
	for p in range(1, _np):
		if not alive(p) or _bc[p * 6 + 3] <= 0 or _trade_boats(p) >= TRADE_BOATS:
			continue
		if _rng2.randf() >= TRADE_CHANCE:
			continue
		var mine := PackedInt32Array()
		var friend := PackedInt32Array()
		var other := PackedInt32Array()
		for c in _port_list:
			var o := owner[c]
			if o == p:
				mine.append(c)
			elif o > 0 and alive(o):
				if allied(p, o) or truce_between(p, o):
					friend.append(c)
				else:
					other.append(c)
		var pool := friend if not friend.is_empty() else other
		if mine.is_empty() or pool.is_empty():
			continue
		for tries in 3:
			var src := mine[_rng2.randi_range(0, mine.size() - 1)]
			var dst := pool[_rng2.randi_range(0, pool.size() - 1)]
			var path := _trade_path(src, dst)
			if path.is_empty():
				continue
			var b := Boat.new()
			b.from = p
			b.to = owner[dst]
			b.cell = dst
			b.pool = 0.0
			b.path = path
			b.trade = true
			_boats.append(b)
			break


## Sea cells in travel order from beside port a to beside port b (empty if none).
func _trade_path(a: int, b: int) -> PackedInt32Array:
	_stamp += 1
	var q := PackedInt32Array()
	for k in 6:
		var j := nb[a * 6 + k]
		if j >= 0 and terrain[j] == SEA and _seen[j] != _stamp:
			_seen[j] = _stamp
			_par[j] = -1
			q.append(j)
	var qi := 0
	var found := -1
	while qi < q.size():
		var i := q[qi]
		qi += 1
		var near := false
		for k in 6:
			if nb[i * 6 + k] == b:
				near = true
		if near:
			found = i
			break
		for k in 6:
			var j := nb[i * 6 + k]
			if j >= 0 and terrain[j] == SEA and _seen[j] != _stamp:
				_seen[j] = _stamp
				_par[j] = i
				q.append(j)
	var rev := PackedInt32Array()
	var c := found
	while c >= 0:
		rev.append(c)
		c = _par[c]
	rev.reverse()
	return rev


func _land_trade(b: Boat) -> void:
	var p := b.from
	var q := owner[b.cell]
	if not alive(p) or q <= 0 or q == p or not alive(q) or _bld[b.cell] != 3:
		return                    # the port is gone or changed hands to us: nothing to trade
	var g := trade_gold(b.path.size())
	_gold[p] += g
	_gold[q] += g
	_emit({"t": "trade", "p": p, "q": q, "gold": g})


func _boat_cell(b: Boat) -> int:
	return b.path[mini(int(b.pos), b.path.size() - 1)]


## p owns a port within SINK_R steps of the boat, and the boat is not p's, an
## ally's or a truce partner's.
func can_sink(p: int, boat_index: int) -> bool:
	if _over or _picking or not alive(p) or boat_index < 0 or boat_index >= _boats.size():
		return false
	var b: Boat = _boats[boat_index]
	if b.from == p or allied(p, b.from) or truce_between(p, b.from):
		return false
	var at := _boat_cell(b)
	for c in _port_list:
		if owner[c] == p and _steps(c, at) <= SINK_R:
			return true
	return false


func sink(p: int, boat_index: int) -> bool:
	if not can_sink(p, boat_index):
		return false
	var b: Boat = _boats[boat_index]
	_boats.remove_at(boat_index)
	_gold[p] += SINK_GOLD + b.pool * 0.5
	_hit_by[b.from] = p
	_hit_at[b.from] = tick
	_emit({"t": "sunk", "p": p, "q": b.from, "trade": b.trade})   # a troop boat is not a "trade boat"
	return true


# ---- the spawn pick phase ----------------------------------------------------------

func picking() -> bool:
	return _picking


func pick_left() -> float:
	return maxf(0.0, PICK_S - _pick_acc) if _picking else 0.0


## The cells your start blob would take at c (the same walk as _grab_blob,
## over land that is neutral or already yours).
func _blob_at(c: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	var q := PackedInt32Array([c])
	var qi := 0
	var seen := {c: true}
	while qi < q.size() and out.size() < START_CELLS:
		var i := q[qi]
		qi += 1
		if (owner[i] != 0 and owner[i] != 1) or (terrain[i] == TOWN and out.size() > 0):
			continue
		out.append(i)
		for k in 6:
			var j := nb[i * 6 + k]
			if j >= 0 and terrain[j] != SEA and (owner[j] == 0 or owner[j] == 1) and not seen.has(j):
				seen[j] = true
				q.append(j)
	return out


## Plain or hill land, neutral (or your own start), room for the start blob and at
## least SPAWN_GAP steps from every rival start.
func can_spawn(cell: int) -> bool:
	if cell < 0 or cell >= _n or not (terrain[cell] == PLAIN or terrain[cell] == HILL):
		return false
	if owner[cell] != 0 and owner[cell] != 1:
		return false
	for p in range(2, _np):
		if _steps(cell, _starts[p]) < SPAWN_GAP:
			return false
	return _blob_at(cell).size() >= START_CELLS


## Moves your start blob (only while picking).
func move_spawn(cell: int) -> bool:
	if not _picking or not can_spawn(cell):
		return false
	var mine := PackedInt32Array()
	var i := _head[1]
	while i >= 0:
		mine.append(i)
		i = _nx[i]
	for c in mine:
		_set_owner(c, 0)
	var blob := _blob_at(cell)
	for c in blob:
		_set_owner(c, 1)
	_taken[1] = 0
	_lost[1] = 0
	_peak[1] = _cells[1]
	_starts[1] = cell
	_sync()
	_emit({"t": "spawn", "p": 1, "cell": cell})
	return true


## Ends the pick phase: the clock starts.
func begin() -> void:
	if not _picking:
		return
	_picking = false
	_hist.clear()
	_frames.clear()
	_frame_tick = -1
	_sample()


# ---- the clock -----------------------------------------------------------------

func step() -> void:
	if paused or _over or _picking:
		return
	tick += 1
	_grow()
	_sweep_out()
	_run_attacks()
	if not _boats.is_empty():
		_run_boats()
	if not _shells.is_empty():
		_run_shells()
	if tick % int(round(TRADE_S / TICK_S)) == 0 and not _port_list.is_empty():
		_run_trade()
	for p in range(1, _np):
		if _truce[p] != 0 and p < _truce[p] and tick >= _truce_end[p]:
			_end_truce(p, false)
	if _offer != 0 and (tick >= _offer_end or not alive(_offer) or not alive(1) or _truce[1] != 0 or _truce[_offer] != 0):
		_emit({"t": "offer_end", "p": _offer})
		_offer_cd[_offer] = tick + int(OFFER_CD_S / TICK_S)
		_offer = 0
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
			_emit({"t": "lead", "p": ld})
	if tick % int(round(HIST_S / TICK_S)) == 0 and not _over:   # (the end has its own sample)
		_sample()
	_sync()


func advance(dt: float) -> void:
	if paused or _over:
		return
	if _picking:
		_pick_acc += maxf(dt, 0.0)
		if _pick_acc >= PICK_S:
			begin()
		return
	_acc += maxf(dt, 0.0)
	var n := 0
	while _acc >= TICK_S - 1e-9 and n < MAX_STEPS and not _over:
		_acc -= TICK_S
		step()
		n += 1
	if _acc > TICK_S:
		_acc = TICK_S        # never build a backlog


# ---- the story -------------------------------------------------------------------

func _sample() -> void:
	for p in range(1, _np):
		_hist.append(share(p))
	if _frame_tick != tick:
		_frame_tick = tick
		var fr := PackedByteArray()
		fr.resize(_land_idx.size())
		for k in _land_idx.size():
			fr[k] = owner[_land_idx[k]]
		_frames.append(fr)


## The match so far for the end-of-match replay: the land cells (indices) and
## one frame every HIST_S (the owner of each of those cells), the last one the
## final board once the match is over.
func replay() -> Dictionary:
	return {"land": _land_idx, "frames": _frames.duplicate(), "end": elapsed()}


## Land share of every player, sampled every HIST_S from the start: index p
## (1..), each a PackedFloat32Array (index 0 is empty).
func history() -> Array:
	var stride := _np - 1
	var out := [PackedFloat32Array()]
	var ns := _hist.size() / maxi(1, stride)
	for p in range(1, _np):
		var a := PackedFloat32Array()
		a.resize(ns)
		for k in ns:
			a[k] = _hist[k * stride + p - 1]
		out.append(a)
	return out


func stats(p: int) -> Dictionary:
	if p <= 0 or p >= _np:
		return {"taken": 0, "lost": 0, "peak": 0.0, "beaten": 0, "built": 0, "boats": 0, "kos": 0, "builds": 0}
	return {"taken": _taken[p], "lost": _lost[p], "peak": float(_peak[p]) / float(maxi(1, _land)),
		"beaten": _beaten[p], "built": _built[p], "boats": _landed[p], "kos": _beaten[p], "builds": _built[p]}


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
		_gold[p] += gold_rate(p) * TICK_S


func _run_attacks() -> void:
	var k := 0
	while k < _atk.size():
		var a: Atk = _atk[k]
		if a.to < 0 or a.to >= _np or not alive(a.from) or (a.to != 0 and not alive(a.to)):
			_end_attack(k, alive(a.from))
			continue
		a.acc += minf(SPEED_MAX, SPEED_BASE + a.pool * SPEED_PER)
		var done := false
		while a.acc >= 1.0:
			var c := _next_cell(a)
			if c < 0:
				done = true
				break
			var fort := a.to != 0 and _fortified(c)
			if fort and a.acc < 2.0:
				break                       # half speed in a fort's cover
			var cost := _cost(a.to, c, fort)
			if a.pool < cost:
				done = true
				break
			a.pool -= cost
			a.pop()
			a.acc -= 2.0 if fort else 1.0
			_take(a, c)
			if a.to != 0 and _cells[a.to] <= 0:
				_knock_out(a.to, a.from)
				done = true
				break
		if done:
			_end_attack(k, true)
			continue
		k += 1


## a takes cell c; the front grows around it and pockets flip.
func _take(a: Atk, c: int) -> void:
	var t := a.to
	var p := a.from
	if t != 0:
		_tr[t] = maxf(0.0, _tr[t] - density(t) * DEF_LOSS)
	_set_owner(c, p)
	a.note(c)
	var stack := PackedInt32Array()
	for m in 6:
		var j := nb[c * 6 + m]
		if j < 0 or terrain[j] == SEA or owner[j] != t:
			continue
		var mine := 0
		var land := 0
		for q in 6:
			var x := nb[j * 6 + q]
			if x >= 0 and terrain[x] != SEA:
				land += 1
				if owner[x] == p:
					mine += 1
		if mine == land:
			stack.append(j)
		else:
			a.push(j, mine + rng.randf() * JITTER)
	# Pockets: target cells with every land neighbour now p's fall to p.
	while not stack.is_empty():
		var j := stack[stack.size() - 1]
		stack.resize(stack.size() - 1)
		if owner[j] != t or not _surrounded(j, p):
			continue
		if t != 0:
			_tr[t] = maxf(0.0, _tr[t] - density(t) * DEF_LOSS)
		_set_owner(j, p)
		for m in 6:
			var x := nb[j * 6 + m]
			if x >= 0 and terrain[x] != SEA and owner[x] == t:
				if _surrounded(x, p):
					stack.append(x)
				else:
					a.push(x, _owned_around(x, p) + rng.randf() * JITTER)


func _surrounded(j: int, p: int) -> bool:
	for q in 6:
		var x := nb[j * 6 + q]
		if x >= 0 and terrain[x] != SEA and owner[x] != p:
			return false
	return true


func _owned_around(j: int, p: int) -> int:
	var n := 0
	for q in 6:
		var x := nb[j * 6 + q]
		if x >= 0 and owner[x] == p and terrain[x] != SEA:
			n += 1
	return n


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
		while a.hc.size() > 0:
			var c := a.hc[0]
			if owner[c] == a.to and terrain[c] != SEA and _touches(c, a.from):
				return c
			a.pop()
		if pass_n == 0:
			_fill(a)
	return -1


## Every target cell on the border goes on the front, scored by how many of
## its neighbours the attacker owns (plus jitter). Walks the smaller of the
## two owners' land.
func _fill(a: Atk) -> void:
	a.hc.resize(0)
	a.hs.resize(0)
	if a.from <= 0 or a.from >= _np or a.to < 0 or a.to >= _np or _bord[a.from * _np + a.to] <= 0:
		return
	_stamp += 1
	if _cells[a.from] <= _cells[a.to]:
		var i := _head[a.from]
		while i >= 0:
			for m in 6:
				var j := nb[i * 6 + m]
				if j >= 0 and owner[j] == a.to and terrain[j] != SEA and _seen[j] != _stamp:
					_seen[j] = _stamp
					a.push(j, _owned_around(j, a.from) + rng.randf() * JITTER)
			i = _nx[i]
	else:
		var i := _head[a.to]
		while i >= 0:
			var mine := _owned_around(i, a.from)
			if mine > 0:
				a.push(i, mine + rng.randf() * JITTER)
			i = _nx[i]


func _mark_dirty(i: int) -> void:
	if _dirty_mark[i] == 0:
		_dirty_mark[i] = 1
		_dirty.append(i)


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
	# owner lists
	var a := _pv[i]
	var b := _nx[i]
	if a >= 0:
		_nx[a] = b
	else:
		_head[od] = b
	if b >= 0:
		_pv[b] = a
	var hd := _head[nw]
	_nx[i] = hd
	_pv[i] = -1
	if hd >= 0:
		_pv[hd] = i
	_head[nw] = i
	if _coastal[i] == 1:
		_coast_n[od] -= 1
		_coast_n[nw] += 1
	if _bld[i] != 0:
		_bc[od * 6 + _bld[i]] -= 1
		_bc[nw * 6 + _bld[i]] += 1
	if nw > 0:
		_taken[nw] += 1
		if _cells[nw] > _peak[nw]:
			_peak[nw] = _cells[nw]
	if od > 0:
		_lost[od] += 1
	if terrain[i] == TOWN:
		_towns[od] -= 1
		_towns[nw] += 1
		_emit({"t": "town", "p": nw, "from": od, "cell": i})
	_mark_dirty(i)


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
	if by > 0 and by < _np:
		_beaten[by] += 1
	if _truce[p] != 0:
		var q := _truce[p]
		_truce[p] = 0
		_truce[q] = 0
	if _ally[p] != 0:
		_ally[_ally[p]] = 0
		_ally[p] = 0
	# Its own attacks and boats die with it (dropped by _run_attacks and _run_boats).
	_emit({"t": "out", "p": p, "by": by})


func _check_end() -> void:
	if _over:
		return
	if not alive(1):
		_finish("out", leader())
		return
	if _teams > 0 or _any_ally():
		_check_end_sides()
		return
	for p in range(1, _np):
		if alive(p) and share(p) >= WIN_SHARE:
			_finish("share", p)
			return
	if tick >= _match_ticks:
		_finish("time", leader())


func _any_ally() -> bool:
	for p in range(1, _np):
		if _ally[p] != 0:
			return true
	return false


## Team games and alliances: a side wins at 70% of the land together, when it
## is the only side left, or by having the most land at the timer.
func _check_end_sides() -> void:
	var cells := {}
	var best_of := {}
	for p in range(1, _np):
		if not alive(p):
			continue
		var key := _side_key(p)
		cells[key] = int(cells.get(key, 0)) + _cells[p]
		if not best_of.has(key) or _ahead(p, int(best_of[key])):
			best_of[key] = p
	var top := -1
	for key in cells:
		if top < 0 or int(cells[key]) > int(cells[top]) or (int(cells[key]) == int(cells[top]) and _ahead(int(best_of[key]), int(best_of[top]))):
			top = key
	if top < 0:
		return
	if float(cells[top]) / float(maxi(1, _land)) >= WIN_SHARE or cells.size() == 1:
		_finish("share", int(best_of[top]))
	elif tick >= _match_ticks:
		_finish("time", int(best_of[top]))


func _side_key(p: int) -> int:
	if _team[p] != 0:
		return _team[p]
	if _ally[p] != 0:
		return 100 + mini(p, _ally[p])
	return 1000 + p


func _finish(reason: String, winner: int) -> void:
	_over = true
	_reason = reason
	_winner = winner
	if winner > 0:
		for q in range(1, _np):
			_win[q] = 1 if _same_side(winner, q) else 0
	for k in range(_atk.size() - 1, -1, -1):
		_end_attack(k, true)
	_shells.clear()
	for b in _boats:
		if alive(b.from):
			_tr[b.from] += b.pool
	_boats.clear()
	_offer = 0
	_sample()
	_emit({"t": "over", "reason": reason, "p": winner})


# ---- for the AI and bots ---------------------------------------------------

func last_hit_by(p: int) -> int:
	return _hit_by[p] if p > 0 and p < _np else 0


## Seconds since p was last attacked (a large number if never).
func since_hit(p: int) -> float:
	if p <= 0 or p >= _np or _hit_by[p] == 0:
		return 1e9
	return (tick - _hit_at[p]) * TICK_S


func neutral_left() -> int:
	return _cells[0]


## Coastal land cells (fixed for the match).
func coast_cells() -> PackedInt32Array:
	return _coast_list


## On a piece of land other than the main one (an islet: boats only).
func on_islet(i: int) -> bool:
	return i >= 0 and i < _n and _piece[i] > 0 and _piece[i] != _main


## p holds a coast, so its boats have somewhere to leave from.
func has_coast(p: int) -> bool:
	return p > 0 and p < _np and _coast_n[p] > 0


## p holds land on the piece cell i is part of, so its troops can walk there.
func can_walk(p: int, i: int) -> bool:
	if p <= 0 or p >= _np or i < 0 or i >= _n or _piece[i] <= 0:
		return false
	var c := _head[p]
	while c >= 0:
		if _piece[c] == _piece[i]:
			return true
		c = _nx[c]
	return false


## One of p's cells for a building: a fort goes on the border with `facing`
## (any rival when -1, none when 0: inland), a camp inland. -1 if none.
## Bots pass their own generator so the match's is not disturbed.
func build_spot(p: int, facing: int, r: RandomNumberGenerator = null) -> int:
	if p <= 0 or p >= _np or _cells[p] <= 0:
		return -1
	if r == null:
		r = rng
	var pick := -1
	var seen := 0
	var i := _head[p]
	while i >= 0:
		if _bld[i] == 0 and (terrain[i] == PLAIN or terrain[i] == HILL):
			var ok := false
			if facing > 0:
				ok = _touches(i, facing)
			else:
				ok = _surrounded(i, p) if facing == 0 else not _surrounded(i, p)
			if ok:
				seen += 1
				if r.randi_range(1, seen) == 1:
					pick = i
		i = _nx[i]
	return pick


## Cell c touches land of p's.
func touches(c: int, p: int) -> bool:
	return c >= 0 and c < _n and _touches(c, p)
