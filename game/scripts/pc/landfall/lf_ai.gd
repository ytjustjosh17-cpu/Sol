class_name LfAi
extends RefCounted
## Landfall's rival brains (1.11, PLAN_LANDFALL.md). LfSim calls think() for
## each rival every few seconds (LfSim.DIFF think); every random choice uses
## the match's own generator, so matches stay deterministic.
##
## Builder: grows into empty land, keeps a deep store, builds camps, fights
## only when far stronger. Raider: hits the weakest neighbour, sends big.
## Schemer: hits whoever is busy fighting someone else, makes and breaks
## truces. Seafarer: sails to islets and raids coasts by boat.
## All of them wait for a store about half full (DIFF hold) and keep a
## reserve, strike back at whoever hit them, pile on a rival already under
## heavy attack or nearly empty, go for truce breakers, ask a rival for a truce
## when squeezed on two sides and put forts on a front under attack.
## Easy rivals think slowly, slip up, leave the human alone early, never gang
## up and never hit a human whose store is almost empty (DIFF mercy); Hard
## rivals think fast, pile on the leader and never send under DIFF min_hit of
## the target's troops.

const SEND := {"builder": 0.4, "raider": 0.6, "schemer": 0.5, "seafarer": 0.5}
const MIN_FILL := {"builder": 0.5, "raider": 0.35, "schemer": 0.42, "seafarer": 0.42}
const FIGHT := {"builder": 0.6, "raider": 1.5, "schemer": 1.0, "seafarer": 1.0}
const SLIP_SENDS := [0.25, 0.5, 0.75]


static func think(s: LfSim, p: int) -> void:
	var d := s.diff
	var rng := s.rng
	var kind: String = s.players[p].kind
	var t := s.troops(p)
	var cp := s.cap(p)
	var fill := t / maxf(1.0, cp)
	var now := s.elapsed()
	var lead := s.leader()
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
	_diplomacy(s, p, kind, t)
	_build(s, p, kind, fill)
	if s.attack_count(p) >= LfSim.ATTACK_CAP:
		return
	# Wait for a store over half full and send from there (a reserve stays home).
	if fill < maxf(float(MIN_FILL[kind]), float(d.hold)):
		return
	var opts := _targets(s, p, now)
	var send: float = SEND[kind]
	# Seafarers (and anyone boxed in on the Archipelago) sail.
	var land_open := opts.has(0)
	if s.boat_count(p) < LfSim.BOATS and s.size == "large":
		var sail := 0.0
		if kind == "seafarer":
			sail = 0.45 if not land_open else 0.2
		elif opts.is_empty() or (not land_open and s.neutral_left() > 0):
			sail = 0.12
		if sail > 0.0 and rng.randf() < sail and _sail(s, p, kind, t):
			return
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
			if s.oath_left(q) > 0.0:
				per *= LfSim.OATH_COST
			var gain := t * send / per
			if gain < 4.0:
				continue
			if t * send < s.troops(q) * float(d.min_hit):
				continue           # Hard: no token sends
			v = 1.0 / per * float(FIGHT[kind])
			if kind == "builder" and t < s.troops(q) * 1.5:
				continue
			if kind == "raider":
				v *= 1.0 + 0.6 * _weakness(s, p, q)
			if kind == "schemer" and s.attack_count(q) > 0:
				v *= 1.8
			if s.last_hit_by(p) == q:
				v *= 1.25 if s.since_hit(p) > 20.0 else float(d.counter)     # strike back
			if s.oath_left(q) > 0.0:
				v *= 1.6           # everyone hits a truce breaker
			if q != 1 or bool(d.pile_h):
				if s.incoming(q) > s.troops(q) * 0.6 or s.troops(q) < s.cap(q) * 0.15:
					v *= 1.4       # pile on a rival already in trouble
			if bool(d.gang) and q == lead and s.share(q) > minf(0.25, 1.4 / s.player_count()):
				v *= 1.8 + s.share(q) * 2.0
			if bool(d.gang) and s.attack_count(q) > 0:
				v *= 1.25          # smart timing: hit while busy
			if q == 1 and float(d.human_w) != 1.0:
				v *= float(d.human_w)
		v *= 0.9 + 0.2 * rng.randf()
		if v > best_v:
			best_v = v
			best = q
	if best < 0:
		return
	if best == 0 and now < 30.0:
		send = maxf(send, 0.5)
	s.attack(p, best, send)


## Who p may attack now: neutral land (0) and bordering live rivals with no
## truce; on Easy the human is off limits for the first `safe` seconds.
static func _targets(s: LfSim, p: int, now: float) -> Array:
	var out := []
	if s.neutral_left() > 0 and s.borders(p, 0):
		out.append(0)
	for q in range(1, s.player_count() + 1):
		if q == p or not s.alive(q) or not s.borders(p, q) or s.truce_between(p, q):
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
		if r != p and s.alive(r) and s.borders(p, r):
			lo = minf(lo, s.troops(r))
	return clampf(lo / maxf(1.0, s.troops(q)), 0.0, 1.0)


## Truces: squeezed on two sides, ask one side for peace (the human gets an
## offer); schemers offer the human peace to free their hands.
static func _diplomacy(s: LfSim, p: int, kind: String, t: float) -> void:
	if s.truce_with(p) != 0:
		return
	var rng := s.rng
	var foes := []
	for q in range(1, s.player_count() + 1):
		if q != p and s.attacking(q, p):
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
	if kind == "schemer" and fighting and s.borders(p, 1) and not s.attacking(p, 1) and rng.randf() < 0.08:
		s.offer_truce(p)
	elif s.attacking(1, p) and s.troops(1) > t and rng.randf() < 0.15:
		s.offer_truce(p)


## Camps when rich (builders sooner), a fort on a front under attack.
static func _build(s: LfSim, p: int, kind: String, fill: float) -> void:
	var rng := s.rng
	var bw := float(s.diff.build)
	if bw <= 0.0:
		return
	var g := s.gold(p)
	var hit := s.last_hit_by(p)
	if hit > 0 and s.since_hit(p) < 10.0 and s.incoming(p) > s.troops(p) * 0.3:
		var fc := s.build_cost(p, "fort")
		if g >= fc and rng.randf() < bw * (0.8 if kind == "builder" else 0.5):
			var c := s.build_spot(p, hit if s.alive(hit) else -1)
			if c >= 0 and s.build(p, "fort", c):
				return
	var cc := s.build_cost(p, "camp")
	var need := cc * (1.0 if kind == "builder" else 1.6)
	if g >= need and fill > 0.6 and rng.randf() < bw * (0.7 if kind == "builder" else 0.35):
		var c2 := s.build_spot(p, 0)
		if c2 < 0:
			c2 = s.build_spot(p, -1)
		if c2 >= 0:
			s.build(p, "camp", c2)


## A boat at an islet's open land, else at a weak rival's coast.
static func _sail(s: LfSim, p: int, kind: String, t: float) -> bool:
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
			if q == p or not s.alive(q) or s.truce_between(p, q):
				continue
			if q == 1 and not _human_ok(s, s.elapsed()):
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
