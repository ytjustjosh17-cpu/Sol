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
const CW := 64                 # the Continent (1.12)
const CH := 54
const CONT_MIN := 1950         # before the bays; about 1,800 to 2,300 cells stay
const CONT_MAX := 2150
const RW := 48                 # the River valley (1.12)
const RH := 40
const RIVER_MIN := 1000
const RIVER_MAX := 1150
const RING := [1, 5, 4, 0, 2, 3]   # neighbour indices in turn order (for ridges)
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
		start: int, target: int, mass: PackedByteArray, id: int, gap := 0, squash := Vector2.ONE, lobe := 1.0) -> int:
	var mid := center(start, w)
	var rad := sqrt(target * 2.6 / PI)          # the radius a round island of that size would have
	# A gentle wobble in the outline: three random lobes.
	var lobes := []
	for k in 3:
		lobes.append(Vector3(rng.randf_range(0.0, TAU), rng.randf_range(0.15, 0.35) * lobe, float(k + 2)))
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
			if squash != Vector2.ONE:
				d = Vector2(d.x / squash.x, d.y / squash.y)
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


# ---- 1.12: the Continent and the River valley ---------------------------------

## What the last make_river() laid down (for tests and the screen's art):
## "river" the sea cells of the channel inside the land, "fords" the land
## cells that cross it, "path" the channel's centre line from edge to edge.
static var last_river := {}


## The Continent: one big landmass of about 1,800 to 2,300 cells with a ragged
## coast, a few bays cut into it, hill ranges and up to 14 towns spread well
## apart. One piece always (bays never cut it in two). Seeded like make().
static func make_continent(rng: RandomNumberGenerator, w: int, h: int, nb: PackedInt32Array) -> PackedByteArray:
	var n := w * h
	var t := PackedByteArray()
	var mass := PackedByteArray()
	for attempt in 8:
		t = PackedByteArray()
		t.resize(n)
		mass = PackedByteArray()
		mass.resize(n)
		var target := rng.randi_range(CONT_MIN, CONT_MAX)
		var start := (h / 2 + rng.randi_range(-2, 2)) * w + w / 2 + rng.randi_range(-3, 3)
		_grow(rng, t, nb, w, h, start, target, mass, 0, 0, Vector2(1.22, 1.0 / 1.22), 0.5)
		# Bays: sea channels from the coast towards the middle.
		var mid := center(start, w)
		var coast := PackedInt32Array()
		for i in n:
			if t[i] != SEA and _coastal(i, t, nb):
				coast.append(i)
		for k in rng.randi_range(3, 5):
			var c := coast[rng.randi_range(0, coast.size() - 1)]
			for s in rng.randi_range(6, 12):
				if t[c] == SEA and s > 0:
					break
				t[c] = SEA
				var best := -1
				var best_d := INF
				for m in 6:
					var j := nb[c * 6 + m]
					if j < 0 or t[j] == SEA:
						continue
					var dd := center(j, w).distance_to(mid) + rng.randf() * 1.4
					if dd < best_d:
						best_d = dd
						best = j
				if best < 0:
					break
				c = best
		_fill_lakes(t, nb, w, h)
		_keep_largest(t, nb, mass)
		var land := _land_list(t).size()
		if land >= 1800 and land <= 2300:
			break
	_ranges(rng, t, nb, rng.randi_range(9, 12), 22, 40)
	_towns(rng, t, nb, w, 14)
	return t


## Ridges of hills: a few random walks that turn gently, one or two cells wide.
static func _ranges(rng: RandomNumberGenerator, t: PackedByteArray, nb: PackedInt32Array, count: int, len_min: int, len_max: int) -> void:
	var lands := _land_list(t)
	for k in count:
		var c := lands[rng.randi_range(0, lands.size() - 1)]
		var d := rng.randi_range(0, 5)
		for s in rng.randi_range(len_min, len_max):
			if t[c] == PLAIN:
				t[c] = HILL
			if rng.randf() < 0.7:
				var side := nb[c * 6 + RING[(d + 1) % 6]]
				if side >= 0 and t[side] == PLAIN:
					t[side] = HILL
				var side2 := nb[c * 6 + RING[(d + 5) % 6]]
				if rng.randf() < 0.3 and side2 >= 0 and t[side2] == PLAIN:
					t[side2] = HILL
			var roll := rng.randf()
			if roll < 0.18:
				d = (d + 1) % 6
			elif roll < 0.36:
				d = (d + 5) % 6
			var j := nb[c * 6 + RING[d]]
			if j < 0 or t[j] == SEA:
				break
			c = j


## The River valley: one landmass cut in two by a winding river of sea cells
## (1 to 2 wide) from the top edge to the bottom edge, crossed by 2 to 4 land
## fords. The river joins the open sea at both ends, so it counts as sea (boats
## sail it). The land stays one piece. Details land in last_river.
static func make_river(rng: RandomNumberGenerator, w: int, h: int, nb: PackedInt32Array) -> PackedByteArray:
	var n := w * h
	var t := PackedByteArray()
	var mass := PackedByteArray()
	mass.resize(n)
	for attempt in 16:
		t = PackedByteArray()
		t.resize(n)
		var target := rng.randi_range(RIVER_MIN, RIVER_MAX)
		var start := (h / 2) * w + w / 2 + rng.randi_range(-2, 2)
		_grow(rng, t, nb, w, h, start, target, mass, 0, 0, Vector2(1.18, 1.0 / 1.18), 0.55)
		_fill_lakes(t, nb, w, h)
		var snap := t.duplicate()
		# The centre line, top row to bottom row, one hex step down each time.
		var c0 := w * rng.randf_range(0.36, 0.64)
		var c1 := w * rng.randf_range(0.36, 0.64)
		var amp := rng.randf_range(2.5, 5.0)
		var freq := rng.randf_range(0.28, 0.45)
		var ph := rng.randf_range(0.0, TAU)
		var cur := int(c0)
		var path := PackedInt32Array([cur])
		for r in range(1, h):
			var want := lerpf(c0, c1, float(r) / float(h - 1)) + amp * sin(r * freq + ph)
			var dl := nb[cur * 6 + 4]
			var dr := nb[cur * 6 + 5]
			var cl := absf(float(dl % w) - want)
			var cr := absf(float(dr % w) - want)
			cur = dl if (cl < cr or (cl == cr and rng.randf() < 0.5)) else dr
			path.append(cur)
		var river := PackedInt32Array()
		var wide := PackedByteArray()
		wide.resize(h)
		var run_w := rng.randf() < 0.5
		for r in h:
			if rng.randf() < 0.2:
				run_w = not run_w
			wide[r] = 1 if run_w else 0
			var c := path[r]
			river.append(c)
			if wide[r] == 1:
				var e := nb[c * 6 + 1]
				if e >= 0 and e / w == r:
					river.append(e)
		for c in river:
			t[c] = SEA
		# Fords: rows where both banks are land, kept apart.
		var rows := []
		for r in range(3, h - 3):
			var c := path[r]
			var left := nb[c * 6]
			var rc := c if wide[r] == 0 else nb[c * 6 + 1]
			var right := nb[rc * 6 + 1]
			if left >= 0 and right >= 0 and snap[left] != SEA and snap[right] != SEA and snap[c] != SEA and snap[rc] != SEA:
				rows.append(r)
		var want_f := rng.randi_range(2, 4)
		var fords := PackedInt32Array()
		var used := PackedInt32Array()
		var guard := 0
		while used.size() < want_f and not rows.is_empty() and guard < 60:
			guard += 1
			var r: int = rows[rng.randi_range(0, rows.size() - 1)]
			var far := true
			for u in used:
				if absi(u - r) < 6:
					far = false
			if not far:
				continue
			used.append(r)
		if used.size() < 2:
			continue
		for r in used:
			for rr in [r, r + 1]:
				if rr >= h - 1 or (rr == r + 1 and not rows.has(rr)):
					continue
				var c := path[rr]
				fords.append(c)
				t[c] = PLAIN
				if wide[rr] == 1:
					var e := nb[c * 6 + 1]
					fords.append(e)
					t[e] = PLAIN
		_keep_largest(t, nb, mass)
		var land := _land_list(t)
		if land.size() < 750:
			continue
		# Both banks need real land.
		var west := 0
		for i in land:
			var r := i / w
			if (i % w) < (path[r] % w):
				west += 1
		if west < land.size() * 3 / 10 or west > land.size() * 7 / 10:
			continue
		var sea_river := PackedInt32Array()
		for c in river:
			if t[c] == SEA:
				sea_river.append(c)
		last_river = {"river": sea_river, "fords": fords, "path": path}
		break
	_hills(rng, t, nb)
	_towns(rng, t, nb, w, 10)
	return t
