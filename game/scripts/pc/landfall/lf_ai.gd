class_name LfAi
extends RefCounted
## Landfall's rival brains (1.11, PLAN_LANDFALL.md; grown up in 1.12). LfSim
## calls think() for each rival every few seconds (LfSim.DIFF think); every
## random choice uses the match's own generator, so matches stay deterministic.
##
## Builder: grows into empty land, keeps a deep store, builds cities, factories
## and forts, fights only when far stronger. Raider: hits the weakest
## neighbour, sends big, builds bombards and shells a dense border. Schemer:
## hits whoever is busy fighting someone else, makes and breaks truces, asks
## truce partners for alliances, builds ports and factories. Seafarer: sails
## to islets and raids coasts by boat, builds ports and sinks trade boats.
## All of them wait for a store about half full (DIFF hold) and keep a
## reserve, strike back at whoever hit them, pile on a rival already under
## heavy attack or nearly empty, go for truce breakers and ally breakers, ask a
## rival for a truce when squeezed on two sides and put forts on a front under
## attack.
## 1.12: allies and team mates are never attacked; in a team game the bots
## focus the enemy their mates are hitting and help a mate under attack; the
## leading side is ganged up on (Normal mildly, Hard strongly, Easy never the
## human); a rival under heavy attack keeps a reserve and pulls back a send at
## someone else; every building has a use by personality; bombards shell the
## densest enemy border (never an ally or a truce partner); ports sink enemy
## boats in range.
## Easy rivals think slowly, slip up, leave the human alone early, never gang
## up and never hit a human whose store is almost empty (DIFF mercy); Hard
## rivals think fast, pile on the leader and never send under DIFF min_hit of
## the target's troops.

const SEND := {"builder": 0.4, "raider": 0.6, "schemer": 0.5, "seafarer": 0.5}
const MIN_FILL := {"builder": 0.5, "raider": 0.35, "schemer": 0.42, "seafarer": 0.42}
const FIGHT := {"builder": 0.6, "raider": 1.5, "schemer": 1.0, "seafarer": 1.0}
const SLIP_SENDS := [0.25, 0.5, 0.75]
## How much each personality wants each building (the next of a kind counts half as much).
const WANT := {
	"builder": {"city": 1.0, "factory": 0.85, "fort": 0.3, "port": 0.35, "bombard": 0.15},
	"raider": {"city": 1.0, "factory": 0.5, "fort": 0.25, "port": 0.15, "bombard": 0.95},
	"schemer": {"city": 0.8, "factory": 0.9, "fort": 0.3, "port": 1.0, "bombard": 0.45},
	"seafarer": {"city": 0.9, "factory": 0.5, "fort": 0.2, "port": 1.2, "bombard": 0.25},
}
const STRIKE_CHANCE := {"raider": 0.95, "schemer": 0.55, "seafarer": 0.45, "builder": 0.4}
const STRIKE_MIN := 5.0        # the least a shell must be worth (about four cells)
const BUILD_FORT_MAX := 3
## Balance knobs by map (".t" after it in a team game) and difficulty, found with
## tests/landfall_bots.gd (docs/BALANCE.md): hold scales the store fill a rival
## waits for, send its send shares, human how keen it is on the human, fight how
## much it prefers a rival over open land, ally the extra hold of the human's
## own allies in a team game (above 1 they wait for a fuller store, so they
## help less; the other teams play the same on every difficulty). Missing means 1.
const KNOBS := {
	"island": {"hard": {"human": 1.2}},
	"archipelago": {"easy": {"human": 1.2}, "normal": {"human": 0.87}, "hard": {"human": 0.8}},
	"continent": {"easy": {"human": 1.1}, "normal": {"human": 1.2}, "hard": {"human": 0.73}},
	"river": {"easy": {"human": 1.7}, "normal": {"human": 1.65}, "hard": {"human": 1.55}},
	"island.t": {"easy": {"ally": 0.7}, "normal": {"human": 1.5, "ally": 1.5}, "hard": {"human": 1.5, "ally": 1.6}},
	"archipelago.t": {"easy": {"human": 0.6, "ally": 0.6}, "normal": {"human": 1.5, "ally": 1.55}, "hard": {"human": 1.5, "ally": 1.4}},
	"continent.t": {"easy": {"ally": 0.8}, "normal": {"human": 1.5, "ally": 1.78}, "hard": {"human": 1.5, "ally": 1.55}},
	"river.t": {"easy": {"ally": 1.0}, "normal": {"human": 1.5, "ally": 1.75}, "hard": {"human": 1.5, "ally": 1.5}},
}

## Balance tool only: values that replace the knobs above for every match.
static var tune := {}


## A balance knob for this match's map, mode and difficulty (1 if none).
static func _k(s: LfSim, key: String) -> float:
	if tune.has(key):
		return float(tune[key])
	var mk := s.map_kind() + (".t" if s.teams() > 0 else "")
	var by_map: Dictionary = KNOBS.get(mk, {})
	var by_diff: Dictionary = by_map.get(s.difficulty, {})
	return float(by_diff.get(key, 1.0))


static func think(s: LfSim, p: int) -> void:
	var d := s.diff
	var rng := s.rng
	var kind: String = s.players[p].kind
	var t := s.troops(p)
	var cp := s.cap(p)
	var fill := t / maxf(1.0, cp)
	var now := s.elapsed()
	var tw := s.truce_with(p)
	# Hard (and a Hard schemer more so): break a truce when the partner is busy elsewhere and weaker.
	var brk := float(d.brk) * (2.0 if kind == "schemer" else 1.0)
	if tw != 0 and brk > 0.0 and s.attack_count(tw) > 0 and s.troops(tw) < t * 0.8:
		if rng.randf() < brk:
			s.break_truce(p)
			tw = 0
	if rng.randf() < float(d.slip):
		# A slip: dither, or a hasty send at something random.
		if rng.randf() < 0.65:
			return
		var opts := _targets(s, p, now)
		if opts.is_empty() or s.attack_count(p) >= LfSim.ATTACK_CAP:
			return
		s.attack(p, opts[rng.randi_range(0, opts.size() - 1)], SLIP_SENDS[rng.randi_range(0, 2)])
		return
	_sink(s, p, now)
	_diplomacy(s, p, kind, t)
	_strike(s, p, kind, now)
	_build(s, p, kind, fill, now)
	_pull_back(s, p)
	if s.attack_count(p) >= LfSim.ATTACK_CAP:
		return
	# Wait for a store over half full and send from there (a reserve stays home).
	var hold_k := _k(s, "hold")
	var send_k := _k(s, "send")
	if s.teams() > 0 and p != 1 and s.allied(p, 1):
		hold_k *= _k(s, "ally")           # a friend of the human: slower or sharper by difficulty
	if fill < maxf(float(MIN_FILL[kind]), float(d.hold)) * hold_k:
		return
	var opts := _targets(s, p, now)
	var send: float = minf(1.0, float(SEND[kind]) * send_k)
	var human_k := _k(s, "human")
	var human_team := s.teams() > 0
	var fight_k := _k(s, "fight")
	var inc := s.incoming(p)
	var pressed := inc > t * 0.5
	if pressed:
		send = minf(send, 0.3)        # keep a reserve at home
	# Seafarers (and anyone boxed in on a big map) sail.
	var land_open := opts.has(0)
	if s.boat_count(p) < s.boat_limit(p) and s.size == "large" and not pressed:
		var sail := 0.0
		if kind == "seafarer":
			sail = 0.45 if not land_open else 0.2
		elif opts.is_empty() or (not land_open and s.neutral_left() > 0):
			sail = 0.12
		if sail > 0.0 and rng.randf() < sail and _sail(s, p, kind, t, now):
			return
	var team := s.teams() > 0 or s.ally_with(p) != 0
	var focus := _focus(s, p) if team else 0
	var gang_k := _gang_k(s)
	var runaway := _runaway(s, p) if gang_k > 0.0 else 0
	var best := -1
	var best_v := 0.0
	for q in opts:
		var v := 0.0
		if q == 0:
			# Empty land: cells per troop, more welcome early and for builders.
			v = 1.0 / LfSim.NEUTRAL_COST
			if kind == "builder":
				v *= 1.3
			v *= 1.0 + minf(1.0, s.border_len(p, 0) / 12.0) * 0.3
		else:
			var dens := s.density(q)
			var per := (LfSim.COST_BASE + LfSim.COST_DENS * dens) * 1.25
			var marked := s.oath_left(q) > 0.0 or s.traitor_left(q) > 0.0
			if marked:
				per *= LfSim.OATH_COST
			var gain := t * send / per
			if gain < 4.0:
				continue
			if t * send < s.troops(q) * float(d.min_hit):
				continue           # Hard: no token sends
			var attacker := s.attacking(q, p)
			if inc > t * 0.9 and not attacker and not _helps_mate(s, p, q):
				continue           # hit hard: answer the one hitting me, not a bystander
			v = 1.0 / per * float(FIGHT[kind]) * fight_k
			if kind == "builder" and t < s.troops(q) * 1.5:
				continue
			if kind == "raider":
				v *= 1.0 + 0.6 * _weakness(s, p, q)
			if kind == "schemer" and s.attack_count(q) > 0:
				v *= 1.8
			if s.last_hit_by(p) == q:
				v *= 1.25 if s.since_hit(p) > 20.0 else float(d.counter)     # strike back
			if marked:
				v *= 1.6           # everyone hits a truce or ally breaker
			if q != 1 or bool(d.pile_h):
				if s.incoming(q) > s.troops(q) * 0.6 or s.troops(q) < s.cap(q) * 0.15:
					v *= 1.4       # pile on a rival already in trouble
			if gang_k > 0.0 and (q != 1 or s.difficulty != "easy" or bool(d.pile_h)):
				if runaway != 0 and _same_side(s, q, runaway):
					v *= 1.0 + gang_k * (0.8 + 2.0 * _side_share(s, q))
				if s.attack_count(q) > 0 and gang_k >= 0.9:
					v *= 1.25      # smart timing: hit while busy
			if team:
				if q == focus:
					v *= 1.4       # the same enemy as my mates
				if _helps_mate(s, p, q):
					v *= 1.7       # relief for a mate under attack
			if q == 1 and float(d.human_w) != 1.0:
				v *= float(d.human_w)
			if q == 1 or (human_team and s.team_of(q) == 1):
				v *= human_k
		v *= 0.9 + 0.2 * rng.randf()
		if v > best_v:
			best_v = v
			best = q
	if best < 0:
		return
	if best == 0 and now < 30.0:
		send = maxf(send, 0.5)
	s.attack(p, best, send)


## Who p may attack now: neutral land (0) and bordering live rivals that are
## neither allies nor truce partners; on Easy the human is off limits for the
## first `safe` seconds.
static func _targets(s: LfSim, p: int, now: float) -> Array:
	var out := []
	if s.neutral_left() > 0 and s.borders(p, 0):
		out.append(0)
	for q in range(1, s.player_count() + 1):
		if q == p or not s.alive(q) or s.allied(p, q) or not s.borders(p, q) or s.truce_between(p, q):
			continue
		if q == 1 and not _human_ok(s, now):
			continue
		out.append(q)
	return out


static func _human_ok(s: LfSim, now: float) -> bool:
	if now < float(s.diff.safe):
		return false
	# Easy: a human with an almost empty store is left to recover.
	return s.troops(1) >= s.cap(1) * float(s.diff.mercy)


## 1 for p's weakest bordering rival (by troops), less for stronger ones.
static func _weakness(s: LfSim, p: int, q: int) -> float:
	var lo := INF
	for r in range(1, s.player_count() + 1):
		if r != p and s.alive(r) and not s.allied(p, r) and s.borders(p, r):
			lo = minf(lo, s.troops(r))
	return clampf(lo / maxf(1.0, s.troops(q)), 0.0, 1.0)


# ---- sides, focus and gangs -------------------------------------------------

static func _same_side(s: LfSim, a: int, b: int) -> bool:
	return a == b or s.allied(a, b)


## The land share of q's side (its team, its ally, or itself).
static func _side_share(s: LfSim, q: int) -> float:
	var sh := s.share(q)
	for r in range(1, s.player_count() + 1):
		if r != q and s.alive(r) and s.allied(q, r):
			sh += s.share(r)
	return sh


## How hard this difficulty piles on a runaway leader (Hard strongly, Normal
## mildly, Easy a little, and never on the human).
static func _gang_k(s: LfSim) -> float:
	var k := 0.0
	match s.difficulty:
		"hard":
			k = 1.0
		"normal":
			k = 0.3
		_:
			k = 0.2
	if bool(s.diff.gang):
		k = maxf(k, 1.0)
	return k


## A player of the leading side when that side runs away with it (0 if none
## or p's own side leads).
static func _runaway(s: LfSim, p: int) -> int:
	var best := _leading_side(s)
	if best == 0 or _same_side(s, p, best):
		return 0
	return best


## The player of the leading side when that side runs away with the land (0 if
## none). Worked out once a second of play and kept for the next rivals.
static var _lead_cache := {"id": 0, "at": -1, "best": 0}


static func _leading_side(s: LfSim) -> int:
	var at := s.tick / 10
	var id := s.get_instance_id()
	if int(_lead_cache.id) == id and int(_lead_cache.at) == at:
		return int(_lead_cache.best)
	var best := 0
	var bs := 0.0
	var alive_n := 0
	for q in range(1, s.player_count() + 1):
		if not s.alive(q):
			continue
		alive_n += 1
		var sh := _side_share(s, q)
		if sh > bs:
			bs = sh
			best = q
	if bs <= minf(0.28, 1.4 / float(maxi(2, alive_n))):
		best = 0
	_lead_cache.id = id
	_lead_cache.at = at
	_lead_cache.best = best
	return best


## The enemy p's mates are hitting hardest; else the weakest enemy any of them
## borders (so every mate picks the same one).
static func _focus(s: LfSim, p: int) -> int:
	var mates := [p]
	for m in range(1, s.player_count() + 1):
		if m != p and s.alive(m) and s.allied(p, m):
			mates.append(m)
	var w := {}
	for m in mates:
		for a in s.attacks_of(m):
			var q: int = a.to
			if q > 0 and not s.allied(p, q) and s.alive(q):
				w[q] = float(w.get(q, 0.0)) + float(a.troops)
	var best := 0
	var bw := 0.0
	for q in w:
		if float(w[q]) > bw:
			bw = float(w[q])
			best = int(q)
	if best != 0:
		return best
	var lo := 1 << 30
	for q in range(1, s.player_count() + 1):
		if not s.alive(q) or s.allied(p, q):
			continue
		for m in mates:
			if s.borders(m, q):
				if s.cells(q) < lo:
					lo = s.cells(q)
					best = q
				break
	return best


## q is attacking one of p's mates (a team mate or an ally) and borders p.
static func _helps_mate(s: LfSim, p: int, q: int) -> bool:
	for m in range(1, s.player_count() + 1):
		if m != p and s.alive(m) and s.allied(p, m) and s.attacking(q, m):
			return true
	return false


# ---- defence -------------------------------------------------------------------

## Hit hard: pull a send at someone who is not the attacker back home (a
## quarter of it is lost), and any send at all when it is far worse.
static func _pull_back(s: LfSim, p: int) -> void:
	var t := s.troops(p)
	var inc := s.incoming(p)
	if inc < t * 0.6 or s.since_hit(p) > 15.0:
		return
	if s.rng.randf() < 0.5:
		return
	var worst := 0
	var wt := 0.0
	for a in s.attacks_of(p):
		var q: int = a.to
		if q == 0 and inc < t * 1.2:
			continue
		if q > 0 and (s.attacking(q, p) or _helps_mate(s, p, q)):
			continue
		if float(a.troops) > wt:
			wt = float(a.troops)
			worst = q
	if wt >= 8.0 and (worst > 0 or inc >= t * 1.2):
		s.retreat(p, worst)


# ---- diplomacy ---------------------------------------------------------------

## Truces: squeezed on two sides, ask one side for peace (the human gets an
## offer); schemers offer the human peace to free their hands. A truce partner
## that is not the human may be asked for an alliance (not in team games).
static func _diplomacy(s: LfSim, p: int, kind: String, t: float) -> void:
	var rng := s.rng
	var tw := s.truce_with(p)
	if tw != 0:
		if tw != 1 and s.teams() == 0 and s.ally_with(p) == 0 and s.ally_with(tw) == 0 and s.alive(tw):
			var want := 0.3 if kind == "schemer" else 0.1
			var squeezed := false
			for q in range(1, s.player_count() + 1):
				if q != p and q != tw and s.attacking(q, p):
					squeezed = true
			if squeezed:
				want += 0.2
			if s.share(tw) < s.share(p) * 0.6 and not squeezed:
				want *= 0.3        # a weak friend is no use
			if s.share(tw) > 0.4:
				want = 0.0         # nobody allies with the runaway leader's partner at its own cost
			if rng.randf() < want:
				s.ally_ask(p, tw)
		return
	var foes := []
	for q in range(1, s.player_count() + 1):
		if q != p and s.attacking(q, p) and not s.allied(p, q):
			foes.append(q)
	var fighting := s.attack_count(p) > 0
	if foes.size() >= 2 or (foes.size() == 1 and fighting and not s.attacking(p, foes[0])):
		var q: int = foes[0]
		for f in foes:
			if s.troops(f) > s.troops(q):
				q = f
		var want := 0.25 if kind != "raider" else 0.1
		if kind == "schemer":
			want = 0.4
		if rng.randf() < want:
			s.truce_ask(p, q)       # q == 1 makes an offer to you
			return
	if s.allied(p, 1):
		return
	if kind == "schemer" and fighting and s.borders(p, 1) and not s.attacking(p, 1) and rng.randf() < 0.08:
		s.offer_truce(p)
	elif s.attacking(1, p) and s.troops(1) > t and rng.randf() < 0.15:
		s.offer_truce(p)


# ---- ports and bombards ----------------------------------------------------------

## A port in reach of an enemy boat sinks it (the one coming for p first).
static func _sink(s: LfSim, p: int, now: float) -> void:
	if s.buildings_of(p).port <= 0:
		return
	var chance := 0.9
	match s.difficulty:
		"easy":
			chance = 0.35
		"normal":
			chance = 0.7
	if s.rng.randf() >= chance:
		return
	var n: int = s._boats.size()
	if n == 0:
		return
	var pick := -1
	var pv := 0.0
	for i in n:
		if not s.can_sink(p, i):
			continue
		var b = s._boats[i]
		if b.from == 1 and not _human_ok(s, now):
			continue
		var v := 1.0 + float(b.pool) / 20.0
		if not b.trade:
			v += 1.0
			if b.to == p:
				v += 3.0       # a landing aimed at me
		if v > pv:
			pv = v
			pick = i
	if pick >= 0:
		s.sink(p, pick)


static var _scan_wait := {}


## Bombards shell the densest enemy border in reach: worth the most troops,
## buildings and cells, best where I can take the hole. Never an ally or a
## truce partner (the sim refuses those too).
static func _strike(s: LfSim, p: int, kind: String, now: float) -> void:
	if s.buildings_of(p).bombard <= 0 or s.strike_reload(p) > 0.0 or s.gold(p) < LfSim.STRIKE_GOLD:
		return
	var sk := 0.7
	match s.difficulty:
		"easy":
			sk = 0.4
		"hard":
			sk = 1.0
	if s.rng.randf() >= float(STRIKE_CHANCE[kind]) * sk:
		return
	# A scan that found nothing worth a shell is not repeated for a few seconds.
	var key := s.get_instance_id() * 16 + p
	if int(_scan_wait.get(key, -1)) > s.tick:
		return
	var c := best_shell(s, p, now)
	if c >= 0:
		s.strike(p, c)
	else:
		_scan_wait[key] = s.tick + 60


## The best cell for p to shell now (-1 if nothing is worth it). Also used by
## the player bots.
static func best_shell(s: LfSim, p: int, now: float) -> int:
	var best := -1
	var bv := STRIKE_MIN
	var lead := s.leader()
	var hitter := s.last_hit_by(p)
	var dens := {}
	var cls := (s.tick / 10 + p) % 7
	for b in s._bomb_list:
		if s.owner[b] != p:
			continue
		var bz: int = b / s.w
		var bx: int = (b % s.w) - (bz - (bz & 1)) / 2
		var R := LfSim.STRIKE_R
		for dx in range(-R, R + 1):
			for dz in range(maxi(-R, -dx - R), mini(R, -dx + R) + 1):
				var r := bz + dz
				if r < 0 or r >= s.h:
					continue
				var col := bx + dx + (r - (r & 1)) / 2
				if col < 0 or col >= s.w:
					continue
				# Centres on a lattice that tiles the map with seven-cell shells (a
				# different shift each look): a seventh of the work, the same reach.
				if posmod(bx + dx + 3 * r - cls, 7) != 0:
					continue
				var c := r * s.w + col
				var o := s.owner[c]
				if o == 0 or o == p or s.terrain[c] == LfSim.SEA or s.allied(p, o) or s.truce_between(p, o):
					continue
				if o == 1 and not _human_ok(s, now):
					continue
				# Cheap cut first: a shell needs about three enemy cells under it.
				var enemy := 1
				for k in 6:
					var j := s.nb[c * 6 + k]
					if j >= 0:
						var oj := s.owner[j]
						if oj != 0 and oj != p and not s.allied(p, oj):
							enemy += 1
				if enemy < 3:
					continue
				var v := _shell_value(s, p, c, dens, lead, hitter, now)
				if v > bv:
					bv = v
					best = c
	return best


static func _shell_value(s: LfSim, p: int, c: int, dens: Dictionary, lead: int, hitter: int, now: float) -> float:
	var v := 0.0
	var area := [c]
	for k in 6:
		var j := s.nb[c * 6 + k]
		if j >= 0 and s.terrain[j] != LfSim.SEA:
			area.append(j)
	for x in area:
		var o := s.owner[x]
		if o == 0 or o == p or s.allied(p, o) or s.truce_between(p, o):
			continue
		if o == 1 and not _human_ok(s, now):
			continue
		if not dens.has(o):
			dens[o] = s.density(o)
		var cv := 1.0 + float(dens[o]) * LfSim.STRIKE_LOSS / 4.0
		match s.building(x):
			2, 4, 5:
				cv += 3.0
			1, 3:
				cv += 2.0
		if s.fortified(x):
			cv *= 0.55
		if s.touches(x, p):
			cv += 0.6          # a hole I can walk into
		if o == hitter:
			cv *= 1.25
		if o == lead:
			cv *= 1.15
		if s.oath_left(o) > 0.0 or s.traitor_left(o) > 0.0:
			cv *= 1.25
		v += cv
	return v


# ---- building ------------------------------------------------------------------

## A fort on a front under attack, else the building the personality wants
## most (the next of a kind is dearer, so wants fall off); saves up for it.
static func _build(s: LfSim, p: int, kind: String, fill: float, now: float) -> void:
	var rng := s.rng
	var bw := float(s.diff.build)
	if bw <= 0.0:
		return
	var g := s.gold(p)
	var own := s.buildings_of(p)
	var inc := s.incoming(p)
	if inc > s.troops(p) * 0.3 and int(own.fort) < BUILD_FORT_MAX:
		var fc := s.build_cost(p, "fort")
		var a := _top_attacker(s, p)
		if a > 0 and g >= fc and rng.randf() < bw * (0.8 if kind == "builder" else 0.5):
			var c := s.build_spot(p, a, rng)
			if c >= 0 and s.build(p, "fort", c):
				return
	var left := s.time_left()
	var best := ""
	var bv := 0.0
	var foe := _border_foe(s, p)
	for k in LfSim.BUILD_KINDS:
		var w: float = WANT[kind][k]
		if w <= 0.0:
			continue
		var n: int = own[k]
		var v := w * pow(0.5, n)
		if v <= bv:
			continue
		match k:
			"city":
				if fill < 0.45 and n > 0:
					v *= 0.5
				if left < 60.0:
					continue
			"factory":
				if left < 120.0:
					continue
				v *= 1.2 if now < s.match_s() * 0.4 else 0.8
			"port":
				if left < 90.0 or _port_spot(s, p, rng) < 0:
					continue
			"fort":
				if n >= BUILD_FORT_MAX or foe == 0:
					continue
				if s.troops(foe) < s.troops(p) * 0.8 and inc <= 0.0:
					continue        # no strong neighbour, no wall
			"bombard":
				if foe == 0 or left < 45.0:
					continue
		if v > bv:
			bv = v
			best = k
	if best == "" or g < s.build_cost(p, best) or rng.randf() >= bw:
		return
	var cell := -1
	match best:
		"city", "factory":
			cell = s.build_spot(p, 0, rng)
			if cell < 0:
				cell = s.build_spot(p, -1, rng)
		"port":
			cell = _port_spot(s, p, rng)
		"fort":
			cell = s.build_spot(p, foe, rng)
		"bombard":
			cell = s.build_spot(p, foe, rng)
	if cell >= 0:
		s.build(p, best, cell)


## The enemy attacking p with the most troops (0 if none).
static func _top_attacker(s: LfSim, p: int) -> int:
	var best := 0
	for q in range(1, s.player_count() + 1):
		if q != p and s.alive(q) and not s.allied(p, q) and s.attacking(q, p):
			if best == 0 or s.troops(q) > s.troops(best):
				best = q
	if best == 0:
		var by := s.last_hit_by(p)
		if by > 0 and s.alive(by) and not s.allied(p, by) and s.since_hit(p) < 10.0:
			best = by
	return best


## The bordering enemy with the longest shared front (0 if none): where a fort
## or a bombard goes.
static func _border_foe(s: LfSim, p: int) -> int:
	var best := 0
	var bl := 0
	for q in range(1, s.player_count() + 1):
		if q == p or not s.alive(q) or s.allied(p, q):
			continue
		var l := s.border_len(p, q)
		if l > bl:
			bl = l
			best = q
	return best


## One of p's free coastal cells for a port (-1 if none).
static func _port_spot(s: LfSim, p: int, rng: RandomNumberGenerator) -> int:
	var pick := -1
	var seen := 0
	for c in s.coast_cells():
		if s.owner[c] == p and s.building(c) == 0 and (s.terrain[c] == LfSim.PLAIN or s.terrain[c] == LfSim.HILL):
			seen += 1
			if rng.randi_range(1, seen) == 1:
				pick = c
	return pick


## A boat at an islet's open land, else at a weak rival's coast.
static func _sail(s: LfSim, p: int, kind: String, t: float, now: float) -> bool:
	var rng := s.rng
	var best := -1
	var seen := 0
	for c in s.coast_cells():
		if s.owner[c] == 0 and s.on_islet(c):
			seen += 1
			if rng.randi_range(1, seen) == 1:
				best = c
	if best < 0 and s.neutral_left() > 0:
		seen = 0
		for c in s.coast_cells():
			if s.owner[c] == 0 and not s.touches(c, p):
				seen += 1
				if rng.randi_range(1, seen) == 1:
					best = c
	if best < 0 and kind == "seafarer":
		var weak := -1
		for q in range(1, s.player_count() + 1):
			if q == p or not s.alive(q) or s.allied(p, q) or s.truce_between(p, q):
				continue
			if q == 1 and not _human_ok(s, now):
				continue
			if t * 0.5 > s.troops(q) * 1.2 and (weak < 0 or s.troops(q) < s.troops(weak)):
				weak = q
		if weak > 0:
			seen = 0
			for c in s.coast_cells():
				if s.owner[c] == weak:
					seen += 1
					if rng.randi_range(1, seen) == 1:
						best = c
	if best < 0 or not s.can_boat(p, best):
		return false
	return s.boat(p, best, 0.4 if s.owner[best] == 0 else 0.5)
