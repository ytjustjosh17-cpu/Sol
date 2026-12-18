class_name LfMap
extends RefCounted
## Landfall's seeded maps (1.11, PLAN_1.11.md, PLAN_LANDFALL.md). Pure: a grid
## of pointy-top hex cells, odd rows shifted right by half a cell, sea all round
## the edge. make() is the small island; make_archipelago() the large map.
##
## make() grows one landmass outward from the middle (so it is always one
## piece), fills any inland lakes, then lays hill ranges and spreads a few
## towns well apart. Everything comes from the RandomNumberGenerator it is
## given, so the same seed always makes the same island.

const W := 32
const H := 30
const LAND_MIN := 330
const LAND_MAX := 470
const LW := 52                 # the Archipelago (large map)
const LH := 44
const ARCH_MAIN_MIN := 760
const ARCH_MAIN_MAX := 880
const ISLET_MIN := 22
const ISLET_MAX := 46
const SEA := 0
const PLAIN := 1
const HILL := 2
const TOWN := 3


## Six neighbours of every cell (-1 off the grid), n*6 entries, in a fixed order.
static func neighbour_table(w: int, h: int) -> PackedInt32Array:
	var t := PackedInt32Array()
	t.resize(w * h * 6)
	for r in h:
		var odd := r & 1
		for c in w:
			var i := r * w + c
			# left, right, up-left, up-right, down-left, down-right
			var cs := [c - 1, c + 1, c - 1 + odd, c + odd, c - 1 + odd, c + odd]
			var rs := [r, r, r - 1, r - 1, r + 1, r + 1]
			for k in 6:
				var cc: int = cs[k]
				var rr: int = rs[k]
				t[i * 6 + k] = rr * w + cc if (cc >= 0 and cc < w and rr >= 0 and rr < h) else -1
	return t


static func center(i: int, w: int) -> Vector2:
	var r := i / w
	var c := i % w
	return Vector2(sqrt(3.0) * (c + 0.5 * (r & 1)), 1.5 * r)


## Terrain for a new island (w*h bytes).
static func make(rng: RandomNumberGenerator, w: int, h: int, nb: PackedInt32Array) -> PackedByteArray:
	var n := w * h
	var t := PackedByteArray()
	t.resize(n)
	var target := rng.randi_range(LAND_MIN, LAND_MAX)
	var start := (h / 2) * w + w / 2
	_grow(rng, t, nb, w, h, start, target, PackedByteArray(), 0)
	_fill_lakes(t, nb, w, h)
	_hills(rng, t, nb)
	_towns(rng, t, nb, w)
	return t


## Grows one landmass of about `target` cells outward from `start`, with a
## gently lobed outline. With a `mass` map and `gap` > 0 it never comes within
## `gap` steps of land from another mass (islets stay apart).
static func _grow(rng: RandomNumberGenerator, t: PackedByteArray, nb: PackedInt32Array, w: int, h: int,
		start: int, target: int, mass: PackedByteArray, id: int, gap := 0) -> int:
	var mid := center(start, w)
	var rad := sqrt(target * 2.6 / PI)          # the radius a round island of that size would have
	# A gentle wobble in the outline: three random lobes.
	var lobes := []
	for k in 3:
		lobes.append(Vector3(rng.randf_range(0.0, TAU), rng.randf_range(0.15, 0.35), float(k + 2)))
	t[start] = PLAIN
	if gap > 0:
		mass[start] = id
	var land := 1
	var cand := PackedInt32Array()
	_push_sea(start, t, nb, w, h, cand)
	while land < target and cand.size() > 0:
		var best := -1
		var best_s := INF
		var best_k := -1
		for tries in 4:
			var k := rng.randi_range(0, cand.size() - 1)
			var c := cand[k]
			if t[c] != SEA:
				continue
			if gap > 0 and not _apart(c, t, nb, mass, id):
				continue
			var d := center(c, w) - mid
			var ang := atan2(d.y, d.x)
			var shape := 1.0
			for lb in lobes:
				shape += lb.y * sin(lb.z * ang + lb.x)
			var s := d.length() / (rad * shape) + rng.randf() * 0.55
			if s < best_s:
				best_s = s
				best = c
				best_k = k
		if best < 0:
			# drop a stale entry and go on
			var k2 := rng.randi_range(0, cand.size() - 1)
			cand[k2] = cand[cand.size() - 1]
			cand.resize(cand.size() - 1)
			continue
		cand[best_k] = cand[cand.size() - 1]
		cand.resize(cand.size() - 1)
		t[best] = PLAIN
		if gap > 0:
			mass[best] = id
		land += 1
		_push_sea(best, t, nb, w, h, cand)
	return land


## No land of another mass within two steps of c.
static func _apart(c: int, t: PackedByteArray, nb: PackedInt32Array, mass: PackedByteArray, id: int) -> bool:
	for k in 6:
		var j := nb[c * 6 + k]
		if j < 0:
			return false
		if t[j] != SEA and mass[j] != id:
			return false
		for m in 6:
			var q := nb[j * 6 + m]
			if q >= 0 and t[q] != SEA and mass[q] != id:
				return false
	return true


## The Archipelago (the large map): a main island with sea inlets cut into
## its coast, then 3 to 5 islets at least two sea cells off any other land
## (reachable only by boat), hills and more towns. Seeded like make().
static func make_archipelago(rng: RandomNumberGenerator, w: int, h: int, nb: PackedInt32Array) -> PackedByteArray:
	var n := w * h
	var t := PackedByteArray()
	t.resize(n)
	var mass := PackedByteArray()
	mass.resize(n)
	var target := rng.randi_range(ARCH_MAIN_MIN, ARCH_MAIN_MAX)
	var sc := int(w * rng.randf_range(0.4, 0.6))
	var sr := int(h * rng.randf_range(0.42, 0.58))
	var start := sr * w + sc
	_grow(rng, t, nb, w, h, start, target, mass, 1)
	# Inlets: short sea channels from the coast towards the middle.
	var mid := center(start, w)
	var inlets := rng.randi_range(3, 5)
	var coast := PackedInt32Array()
	for i in n:
		if t[i] != SEA and _coastal(i, t, nb):
			coast.append(i)
	for k in inlets:
		var c := coast[rng.randi_range(0, coast.size() - 1)]
		var steps := rng.randi_range(4, 8)
		for s in steps:
			if t[c] == SEA and s > 0:
				break
			t[c] = SEA
			var best := -1
			var best_d := INF
			for m in 6:
				var j := nb[c * 6 + m]
				if j < 0 or t[j] == SEA:
					continue
				var dd := center(j, w).distance_to(mid) + rng.randf() * 1.2
				if dd < best_d:
					best_d = dd
					best = j
			if best < 0:
				break
			c = best
	_fill_lakes(t, nb, w, h)
	_keep_largest(t, nb, mass)
	for i in n:
		if t[i] != SEA:
			mass[i] = 1
	# Islets: seeded in open sea, grown apart from everything else.
	var want := rng.randi_range(3, 5)
	var made := 0
	var tries := 0
	while made < want and tries < 400:
		tries += 1
		var r := rng.randi_range(3, h - 4)
		var cc := rng.randi_range(3, w - 4)
		var i := r * w + cc
		if t[i] != SEA or not _open_sea(i, t, nb, 4):
			continue
		made += 1
		_grow(rng, t, nb, w, h, i, rng.randi_range(ISLET_MIN, ISLET_MAX), mass, 1 + made, 2)
	_fill_lakes(t, nb, w, h)
	_hills(rng, t, nb)
	_towns(rng, t, nb, w, 14)
	return t


## No land within `r` steps of i.
static func _open_sea(i: int, t: PackedByteArray, nb: PackedInt32Array, r: int) -> bool:
	var seen := {i: true}
	var front := [i]
	for step in r:
		var nxt := []
		for c in front:
			for k in 6:
				var j := nb[int(c) * 6 + k]
				if j < 0 or seen.has(j):
					continue
				if t[j] != SEA:
					return false
				seen[j] = true
				nxt.append(j)
		front = nxt
	return true


## Only the largest connected piece of land stays (an inlet may cut a sliver off).
static func _keep_largest(t: PackedByteArray, nb: PackedInt32Array, mass: PackedByteArray) -> void:
	var comp := components(t, nb)
	var sizes := {}
	for i in t.size():
		if comp[i] > 0:
			sizes[comp[i]] = int(sizes.get(comp[i], 0)) + 1
	var big := 0
	var big_n := -1
	for c in sizes:
		if int(sizes[c]) > big_n:
			big_n = int(sizes[c])
			big = int(c)
	for i in t.size():
		if comp[i] > 0 and comp[i] != big:
			t[i] = SEA
			mass[i] = 0


## Land pieces: 1.. for each connected piece of land (0 for sea), numbered in
## cell order so the same map always gets the same numbers.
static func components(t: PackedByteArray, nb: PackedInt32Array) -> PackedInt32Array:
	var comp := PackedInt32Array()
	comp.resize(t.size())
	var id := 0
	var q := PackedInt32Array()
	for s in t.size():
		if t[s] == SEA or comp[s] != 0:
			continue
		id += 1
		comp[s] = id
		q.resize(0)
		q.append(s)
		var qi := 0
		while qi < q.size():
			var i := q[qi]
			qi += 1
			for k in 6:
				var j := nb[i * 6 + k]
				if j >= 0 and comp[j] == 0 and t[j] != SEA:
					comp[j] = id
					q.append(j)
	return comp


static func _inner(i: int, w: int, h: int) -> bool:
	var r := i / w
	var c := i % w
	return r >= 1 and r < h - 1 and c >= 1 and c < w - 1


static func _push_sea(i: int, t: PackedByteArray, nb: PackedInt32Array, w: int, h: int, cand: PackedInt32Array) -> void:
	for k in 6:
		var j := nb[i * 6 + k]
		if j >= 0 and t[j] == SEA and _inner(j, w, h):
			cand.append(j)


## Sea not reachable from the grid's edge becomes plain land.
static func _fill_lakes(t: PackedByteArray, nb: PackedInt32Array, w: int, h: int) -> void:
	var n := w * h
	var seen := PackedByteArray()
	seen.resize(n)
	var q := PackedInt32Array()
	for i in n:
		if not _inner(i, w, h) and t[i] == SEA:
			seen[i] = 1
			q.append(i)
	var qi := 0
	while qi < q.size():
		var i := q[qi]
		qi += 1
		for k in 6:
			var j := nb[i * 6 + k]
			if j >= 0 and seen[j] == 0 and t[j] == SEA:
				seen[j] = 1
				q.append(j)
	for i in n:
		if t[i] == SEA and seen[i] == 0:
			t[i] = PLAIN


static func _land_list(t: PackedByteArray) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in t.size():
		if t[i] != SEA:
			out.append(i)
	return out


static func _hills(rng: RandomNumberGenerator, t: PackedByteArray, nb: PackedInt32Array) -> void:
	var lands := _land_list(t)
	var want := int(lands.size() * rng.randf_range(0.16, 0.22))
	var got := 0
	var guard := 0
	while got < want and guard < 40:
		guard += 1
		var c := lands[rng.randi_range(0, lands.size() - 1)]
		var size := rng.randi_range(5, 14)
		var front := PackedInt32Array([c])
		while size > 0 and front.size() > 0 and got < want:
			var k := rng.randi_range(0, front.size() - 1)
			var i := front[k]
			front[k] = front[front.size() - 1]
			front.resize(front.size() - 1)
			if t[i] != PLAIN:
				continue
			t[i] = HILL
			got += 1
			size -= 1
			for m in 6:
				var j := nb[i * 6 + m]
				if j >= 0 and t[j] == PLAIN:
					front.append(j)


## Breadth-first steps over land from one cell (-1 for sea and unreachable).
static func land_dist(from: int, t: PackedByteArray, nb: PackedInt32Array) -> PackedInt32Array:
	var d := PackedInt32Array()
	d.resize(t.size())
	d.fill(-1)
	d[from] = 0
	var q := PackedInt32Array([from])
	var qi := 0
	while qi < q.size():
		var i := q[qi]
		qi += 1
		for k in 6:
			var j := nb[i * 6 + k]
			if j >= 0 and d[j] < 0 and t[j] != SEA:
				d[j] = d[i] + 1
				q.append(j)
	return d


static func _coastal(i: int, t: PackedByteArray, nb: PackedInt32Array) -> bool:
	for k in 6:
		var j := nb[i * 6 + k]
		if j < 0 or t[j] == SEA:
			return true
	return false


static func _towns(rng: RandomNumberGenerator, t: PackedByteArray, nb: PackedInt32Array, w: int, most := 8) -> void:
	var lands := _land_list(t)
	var want := clampi(lands.size() / 65, 5, most)
	var placed := PackedInt32Array()
	var gap := 6
	var tries := 0
	while placed.size() < want and tries < 600 + 100 * (most - 8):
		tries += 1
		if tries % 150 == 0:
			gap -= 1
		var c := lands[rng.randi_range(0, lands.size() - 1)]
		if t[c] == TOWN or _coastal(c, t, nb):
			continue
		var ok := true
		for p in placed:
			if _hex_steps(c, p, w) < gap:
				ok = false
				break
		if ok:
			placed.append(c)
			t[c] = TOWN


## Grid distance between two cells (ignores sea), for spacing.
static func _hex_steps(a: int, b: int, w: int) -> int:
	var ar := a / w
	var br := b / w
	# odd-r offset to cube
	var ax := (a % w) - (ar - (ar & 1)) / 2
	var bx := (b % w) - (br - (br & 1)) / 2
	var az := ar
	var bz := br
	var ay := -ax - az
	var by := -bx - bz
	return maxi(absi(ax - bx), maxi(absi(ay - by), absi(az - bz)))
