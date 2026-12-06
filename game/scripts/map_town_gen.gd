class_name MapTownGen
## The made-up town (1.8): drawn by Sol itself, so it needs no internet and
## holds nothing from the real world. Built in a few seeded passes, all in
## cell space (0..1, y down):
##   1. a river: a smoothed random walk across the cell, 0.03 to 0.05 wide;
##   2. an old centre: a square, crooked radial streets and short lanes;
##   3. a ring road (radius 0.25 to 0.32) and 5 to 7 main roads out to the
##      edges; the ring is the only road over the river (its two bridges),
##      other roads stop at one bank and go on from the other;
##   4. side streets: jittered blocks between the main roads, each sector's
##      grid turned to follow its main road; blocks over the river dropped;
##   5. parks: 3 to 6 blocks, one beside the river;
##   6. buildings: a few per block, more near the centre;
##   7. spots: corners from street crossings, building centres, and a few
##      seeded poi classes so pins land on "the right kind" here too.
## The same (seed, town) always gives the same bytes. It uses its own
## RandomNumberGenerator and hashes, never the shared random state.
## build() gives the raw shapes (map_fixture.gd writes them as vector tiles);
## made_up() bakes them into a MapArea.


static func made_up(seed: int, town: int) -> MapArea:
	var raw := build(seed, town)
	var a := MapArea.new()
	a.kind = "made"
	for k in MapArea.KINDS:
		var acc := PackedVector2Array()
		for rings in raw["polys"].get(k, []):
			acc.append_array(MapArea.fill_rings(rings))
		a.tris[k] = acc
	for r in ["major", "minor"]:
		var segs := PackedVector2Array()
		for line in raw["lines"][r]:
			for i in range(line.size() - 1):
				segs.append(line[i])
				segs.append(line[i + 1])
		a.roads[r] = segs
	a.spots = {"corner": raw["corners"], "building": PackedVector2Array()}
	for b in raw["polys"]["building"]:
		a.spots["building"].append(MapArea._centre(b[0]))
	for c in raw["points"]:
		a.spots[c] = raw["points"][c]
	a._finish()
	return a


static func _h01(parts: Array) -> float:
	## A steady 0..1 from a few values (no random state).
	return float(posmod(hash(parts), 1000003)) / 1000003.0


static func build(seed: int, town: int) -> Dictionary:
	## {polys: {kind: [feature: [rings]]}, lines: {major, minor: [polylines]},
	##  points: {poi class: positions}, corners: positions}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed, town, "made-up town"])
	var salt := rng.randi()
	var polys := {"water": [], "park": [], "land": [], "building": []}
	var major := []
	var minor := []

	# 1. The river, along u (x when across, y when down).
	var across := rng.randf() < 0.5
	var w := rng.randf_range(0.03, 0.05)
	var ru := PackedFloat32Array()
	var rv := PackedFloat32Array()
	var v := rng.randf_range(0.3, 0.7)
	var slope := 0.0
	var u := -0.1
	while u <= 1.1001:
		ru.append(u)
		rv.append(v)
		slope = clampf(slope * 0.85 + rng.randf_range(-0.012, 0.012), -0.025, 0.025)
		v = clampf(v + slope, 0.15, 0.85)
		u += 0.025
	var sm := rv.duplicate()
	for i in range(1, rv.size() - 1):
		sm[i] = (rv[i - 1] + rv[i] + rv[i + 1]) / 3.0
	rv = sm
	var ring := PackedVector2Array()
	for i in ru.size():
		ring.append(_uv(across, ru[i], rv[i] - w * 0.5))
	for i in range(ru.size() - 1, -1, -1):
		ring.append(_uv(across, ru[i], rv[i] + w * 0.5))
	polys["water"].append([ring])
	var river := {"across": across, "u": ru, "v": rv, "w": w}

	# 2. The old centre, off the river.
	var c := Vector2(0.5 + rng.randf_range(-0.06, 0.06), 0.5 + rng.randf_range(-0.06, 0.06))
	var off := _river_off(river, c)
	if absf(off) < 0.1:
		var push := (0.1 if off >= 0.0 else -0.1) - off
		c += (Vector2(0, push) if across else Vector2(push, 0))
	var sq := 0.025
	polys["land"].append([PackedVector2Array([c + Vector2(-sq, -sq), c + Vector2(sq, -sq), c + Vector2(sq, sq), c + Vector2(-sq, sq)])])
	minor.append(PackedVector2Array([c + Vector2(-sq, -sq), c + Vector2(sq, -sq), c + Vector2(sq, sq), c + Vector2(-sq, sq), c + Vector2(-sq, -sq)]))

	# 3. The ring road and the main roads.
	var rr := rng.randf_range(0.25, 0.32)
	var ring_road := PackedVector2Array()
	var wob := 0.0
	for i in 65:
		var a := TAU * float(i % 64) / 64.0
		if i < 64:
			wob = clampf(wob * 0.8 + rng.randf_range(-0.01, 0.01), -0.03, 0.03)
		ring_road.append(c + Vector2(cos(a), sin(a)) * rr * (1.0 + wob))
	ring_road[64] = ring_road[0]
	major.append(ring_road)
	var mains := rng.randi_range(5, 7)
	var angles := PackedFloat32Array()
	var a0 := rng.randf() * TAU
	for i in mains:
		angles.append(fposmod(a0 + TAU * float(i) / float(mains) + rng.randf_range(-0.2, 0.2), TAU))
	angles.sort()
	for a in angles:
		var road := PackedVector2Array()
		for r in [0.03, 0.14, rr, 0.5, 0.75, 1.0]:
			var aj: float = a + (rng.randf_range(-0.06, 0.06) if r > 0.1 else 0.0)
			road.append(c + Vector2(cos(aj), sin(aj)) * r)
		major.append_array(_split_at_river(river, road))
	# Crooked radial streets in the centre, and short lanes.
	for i in rng.randi_range(6, 8):
		var a := rng.randf() * TAU
		var st := PackedVector2Array()
		for k in 5:
			var r := sq + (rr - sq) * float(k) / 4.0
			var aj := a + rng.randf_range(-0.08, 0.08)
			st.append(c + Vector2(cos(aj), sin(aj)) * r)
		minor.append_array(_split_at_river(river, st))
	for i in rng.randi_range(6, 10):
		var a := rng.randf() * TAU
		var p := c + Vector2(cos(a), sin(a)) * rng.randf_range(0.04, 0.15)
		var lane := PackedVector2Array([p])
		var dir := rng.randf() * TAU
		for k in 4:
			dir += rng.randf_range(-0.6, 0.6)
			p += Vector2(cos(dir), sin(dir)) * rng.randf_range(0.015, 0.03)
			lane.append(p)
		minor.append_array(_split_at_river(river, lane))

	# 4. Side streets: a jittered grid per sector between the main roads.
	var s := rng.randf_range(0.05, 0.065)
	var blocks := []   # each: [4 corners], centre distance
	var corners := PackedVector2Array()
	var seen := {}
	var edges := {}
	var n := int(ceil(1.6 / s))
	for si in angles.size():
		var lo: float = angles[si]
		var hi: float = angles[(si + 1) % angles.size()]
		if hi <= lo:
			hi += TAU
		var th := lo
		var ax := Vector2(cos(th), sin(th))
		var ay := Vector2(-ax.y, ax.x)
		var node := func(i: int, j: int) -> Vector2:
			var jx := (_h01([salt, si, i, j, 0]) - 0.5) * 0.3 * s
			var jy := (_h01([salt, si, i, j, 1]) - 0.5) * 0.3 * s
			return c + ax * (i * s + jx) + ay * (j * s + jy)
		for i in range(-n, n):
			for j in range(-n, n):
				var q := [node.call(i, j), node.call(i + 1, j), node.call(i + 1, j + 1), node.call(i, j + 1)]
				var mid: Vector2 = (q[0] + q[1] + q[2] + q[3]) * 0.25
				if mid.x < -0.02 or mid.y < -0.02 or mid.x > 1.02 or mid.y > 1.02:
					continue
				var d := mid.distance_to(c)
				if d < sq + s * 0.6:
					continue
				var am := fposmod((mid - c).angle() - lo, TAU)
				if am > hi - lo:
					continue
				if not _clear_of_river(river, q):
					continue
				blocks.append([q, d])
				# Edge e runs from corner e to corner e + 1; keyed by its grid line.
				var ekeys := [[si, i, j, 0], [si, i + 1, j, 1], [si, i, j + 1, 0], [si, i, j, 1]]
				for e in 4:
					var key: Array = ekeys[e]
					if not edges.has(key):
						edges[key] = true
						minor.append(PackedVector2Array([q[e], q[(e + 1) % 4]]))
				for k in 4:
					var nk := [si, i + (1 if k in [1, 2] else 0), j + (1 if k >= 2 else 0)]
					if not seen.has(nk):
						seen[nk] = true
						corners.append(q[k])

	# 5. Parks: one beside the river, then a few more.
	var park_ix := {}
	var want := rng.randi_range(3, 6)
	var best := -1
	var best_d := INF
	for bi in blocks.size():
		var mid: Vector2 = (blocks[bi][0][0] + blocks[bi][0][2]) * 0.5
		var rd := absf(_river_off(river, mid))
		if rd < best_d and MapArea.MIDDLE.has_point(mid):
			best_d = rd
			best = bi
	if best >= 0:
		park_ix[best] = true
	var tries := 0
	while park_ix.size() < want and tries < 100 and not blocks.is_empty():
		park_ix[rng.randi_range(0, blocks.size() - 1)] = true
		tries += 1
	for bi in park_ix:
		polys["park"].append([_shrink(blocks[bi][0], 0.12)])

	# 6. Buildings: denser near the centre.
	for bi in blocks.size():
		if park_ix.has(bi):
			continue
		var q: Array = blocks[bi][0]
		var d: float = blocks[bi][1]
		var count := 4 if d < 0.2 else (3 if d < 0.35 else rng.randi_range(1, 2))
		for k in count:
			var fu := rng.randf_range(0.28, 0.72)
			var fv := rng.randf_range(0.28, 0.72)
			var du := rng.randf_range(0.08, 0.15)
			var dv := rng.randf_range(0.08, 0.15)
			polys["building"].append([PackedVector2Array([
				_bil(q, fu - du, fv - dv), _bil(q, fu + du, fv - dv), _bil(q, fu + du, fv + dv), _bil(q, fu - du, fv + dv)])])

	# 7. A few seeded spots of the right kind.
	var points := {}
	var nb: int = polys["building"].size()
	if nb > 0:
		for id in MapNet.MAP_PIN_SPOTS:
			var cls: Array = MapNet.MAP_PIN_SPOTS[id]
			if cls.is_empty():
				continue
			var key: String = cls[0]
			if not points.has(key):
				points[key] = PackedVector2Array()
			for k in rng.randi_range(1, 2):
				var b: Array = polys["building"][rng.randi_range(0, nb - 1)]
				points[key].append(MapArea._centre(b[0]))
	return {"polys": polys, "lines": {"major": major, "minor": minor}, "points": points, "corners": corners}


static func _uv(across: bool, u: float, v: float) -> Vector2:
	return Vector2(u, v) if across else Vector2(v, u)


static func _river_off(river: Dictionary, p: Vector2) -> float:
	## Signed distance across the river (along v) from its middle line.
	var u := p.x if river["across"] else p.y
	var v := p.y if river["across"] else p.x
	var ru: PackedFloat32Array = river["u"]
	var rv: PackedFloat32Array = river["v"]
	var f := clampf((u - ru[0]) / 0.025, 0.0, float(ru.size() - 1) - 0.001)
	var i := int(f)
	var mid := lerpf(rv[i], rv[mini(i + 1, rv.size() - 1)], f - i)
	return v - mid


static func _clear_of_river(river: Dictionary, q: Array) -> bool:
	var half: float = river["w"] * 0.5 + 0.006
	var side := 0.0
	for p in q:
		var o := _river_off(river, p)
		if absf(o) < half:
			return false
		if side == 0.0:
			side = signf(o)
		elif signf(o) != side:
			return false
	return true


static func _split_at_river(river: Dictionary, line: PackedVector2Array) -> Array:
	## The parts of a line off the river: a road stops at the bank and goes
	## on from the far bank (no bridge; the ring road has the bridges).
	var half: float = river["w"] * 0.5 + 0.008
	var parts := []
	var cur := PackedVector2Array()
	for i in line.size():
		var steps := 1 if i == 0 else 8
		for k in steps:
			var p := line[i] if i == 0 else line[i - 1].lerp(line[i], float(k + 1) / float(steps))
			if absf(_river_off(river, p)) < half:
				if cur.size() >= 2:
					parts.append(cur)
				cur = PackedVector2Array()
			elif k == steps - 1 or cur.is_empty():
				cur.append(p)
	if cur.size() >= 2:
		parts.append(cur)
	return parts


static func _shrink(q: Array, f: float) -> PackedVector2Array:
	var m: Vector2 = (q[0] + q[1] + q[2] + q[3]) * 0.25
	var out := PackedVector2Array()
	for p in q:
		out.append(m + (p - m) * (1.0 - f))
	return out


static func _bil(q: Array, fu: float, fv: float) -> Vector2:
	var top: Vector2 = q[0].lerp(q[1], fu)
	var bot: Vector2 = q[3].lerp(q[2], fu)
	return top.lerp(bot, fv)
