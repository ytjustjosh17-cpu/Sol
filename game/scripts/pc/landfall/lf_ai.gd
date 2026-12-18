class_name LfAi
extends RefCounted
## Landfall's rival brains (1.11). LfSim calls think() for each rival every
## few seconds (LfSim.DIFF think); every random choice uses the match's own
## generator, so matches stay deterministic.
##
## Builder: grows into empty land, keeps a deep store, fights only when far
## stronger. Raider: hits the weakest neighbour, sends big. Opportunist: hits
## whoever is busy fighting someone else. Easy rivals think slowly, slip up,
## leave the human alone early and never gang up; Normal and Hard rivals wait
## for a store over half full (DIFF hold) so they grow at their best; Hard
## rivals think fast, strike when a target is busy and pile on the leader.
## Easy rivals never hit a human whose store is almost empty (DIFF mercy).

const SEND := {"builder": 0.4, "raider": 0.6, "schemer": 0.5, "seafarer": 0.5}
const MIN_FILL := {"builder": 0.5, "raider": 0.35, "schemer": 0.42, "seafarer": 0.42}
const FIGHT := {"builder": 0.6, "raider": 1.5, "schemer": 1.0, "seafarer": 1.0}


static func think(s: LfSim, p: int) -> void:
	var d := s.diff
	var rng := s.rng
	var kind: String = s.players[p].kind
	var t := s.troops(p)
	var cp := s.cap(p)
	var fill := t / maxf(1.0, cp)
	var now := s.elapsed()
	var lead := s.leader()
	# Hard: break a truce when the partner is busy elsewhere and weaker.
	var tw := s.truce_with(p)
	if tw != 0 and float(d.brk) > 0.0 and s.attack_count(tw) > 0 and s.troops(tw) < t * 0.8:
		if rng.randf() < float(d.brk):
			s.break_truce(p)
	if s.attack_count(p) >= LfSim.ATTACK_CAP:
		return
	if rng.randf() < float(d.slip):
		# A slip: dither, or a hasty send at something random.
		if rng.randf() < 0.65:
			return
		var opts := _targets(s, p, now)
		if opts.is_empty():
			return
		s.attack(p, opts[rng.randi_range(0, opts.size() - 1)], LfSim.SENDS[rng.randi_range(0, 2)])
		return
	# Normal and Hard rivals keep their store over half full and send from there.
	if fill < maxf(float(MIN_FILL[kind]), float(d.hold)):
		return
	var best := -1
	var best_v := 0.0
	var send: float = SEND[kind]
	var opts := _targets(s, p, now)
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
			var gain := t * send / per
			if gain < 4.0:
				continue
			v = 1.0 / per * float(FIGHT[kind])
			if kind == "builder" and t < s.troops(q) * 1.5:
				continue
			if kind == "raider":
				v *= 1.0 + 0.6 * _weakness(s, p, q)
			if kind == "schemer" and s.attack_count(q) > 0:
				v *= 1.8
			if s.last_hit_by(p) == q:
				v *= 1.25          # hit back
			if bool(d.gang) and q == lead and s.share(q) > 0.25:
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
		if q == 1 and now < float(s.diff.safe):
			continue
		# Easy: a human with an almost empty store is left to recover.
		if q == 1 and s.troops(1) < s.cap(1) * float(s.diff.mercy):
			continue
		out.append(q)
	return out


## 1 for p's weakest bordering rival (by troops), less for stronger ones.
static func _weakness(s: LfSim, p: int, q: int) -> float:
	var lo := INF
	for r in range(1, s.player_count() + 1):
		if r != p and s.alive(r) and s.borders(p, r):
			lo = minf(lo, s.troops(r))
	return clampf(lo / maxf(1.0, s.troops(q)), 0.0, 1.0)
