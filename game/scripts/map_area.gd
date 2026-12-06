class_name MapArea
extends RefCounted
## One baked area of the town map (1.8): the player's cell (a zoom-12 tile)
## or the made-up town, ready to draw. Everything is in cell space, 0..1 on
## both axes, y down. It holds shapes and positions only: no names, no
## coordinates of the world, nothing finer than the cell itself.
##
## tris:  "water" | "park" | "land" | "building" -> PackedVector2Array of triangles
## roads: "major" | "minor" -> PackedVector2Array of segment pairs
## spots: poi class (only classes in MAP_PIN_SPOTS) | "building" | "corner"
##        -> PackedVector2Array of positions (pin candidates)
## home:  the player's home (the red sun), near the middle
## source: the map service it came from ("ofm", "vt"; "" for the made-up
##        town), so the credit names the right one after a restart

const VERSION := 2      # 2: the map source is kept (1.8)
const KINDS := ["land", "park", "water", "building"]
const SCALE := 8192.0   # polygon work in tile units, so Clipper keeps its precision
const MIDDLE := Rect2(0.1, 0.1, 0.8, 0.8)   # pins stay in the middle 80%
const GRID := 32        # water look-up buckets per side
const SCAN := 1500      # candidates tried per list before the next list
const TUNNEL := ["tunnel", "true"]   # OpenMapTiles brunnel, Shortbread tunnel

var kind := "made"      # "real" | "made"
var source := ""        # MAP_SOURCES id of a real area
var tris := {}
var roads := {}
var spots := {}
var home := Vector2(0.5, 0.5)
var _water_grid := []   # lazily built: GRID * GRID arrays of triangle starts


static func spot_classes() -> Dictionary:
	## Every poi class some company wants: the only classes kept.
	var out := {}
	for id in MapNet.MAP_PIN_SPOTS:
		for c in MapNet.MAP_PIN_SPOTS[id]:
			out[c] = true
	return out


# ---- building from tiles -------------------------------------------------

static func from_tiles(tiles: Dictionary, schema: String) -> MapArea:
	## tiles: {Vector2i zoom-13 tile: bytes}, the 4 children of one cell (a
	## missing or broken tile is simply empty). Safe on a worker thread: it
	## touches no node.
	var a := MapArea.new()
	a.kind = "real"
	var sc: Dictionary = MapNet.MAP_SCHEMA.get(schema, {})
	if sc.is_empty() or tiles.is_empty():
		a._finish()
		return a
	var first: Vector2i = tiles.keys()[0]
	var base := Vector2i(first.x >> 1, first.y >> 1) * 2
	var polys := {}   # kind -> Array of ring lists
	for k in KINDS:
		polys[k] = []
	var lines := {"major": [], "minor": []}
	var keep := spot_classes()
	var pts := {"building": PackedVector2Array(), "corner": PackedVector2Array()}
	for t in tiles:
		var tile: Vector2i = t
		var off := Vector2(tile - base) * 0.5
		if off.x < 0.0 or off.y < 0.0 or off.x > 0.5 or off.y > 0.5:
			continue   # not a child of this cell
		var dec := MvtReader.read(tiles[t], sc["layers"])
		for kd in sc["kinds"]:
			for pair in sc["kinds"][kd]:
				var lname: String = pair[0]
				var classes: Array = pair[1]
				for f in dec.get(lname, []):
					if not classes.is_empty() and not classes.has(f["c"]):
						continue
					var g: Array = []
					for part in f["g"]:
						g.append(_to_cell(part, off))
					match kd:
						"road_major", "road_minor":
							if f["t"] == 2 and not TUNNEL.has(f["s"]):
								lines["major" if kd == "road_major" else "minor"].append_array(g)
								for part in g:
									var mid := _midpoint(part)
									if _in_tile(mid, off):
										pts["corner"].append(mid)
						"poi":
							if f["t"] != 1 or g.is_empty():
								continue
							for cls in [f["c"], f["s"]]:
								if cls != "" and keep.has(cls):
									if not pts.has(cls):
										pts[cls] = PackedVector2Array()
									for p in g[0]:
										if _in_tile(p, off):
											pts[cls].append(p)
						_:
							if f["t"] == 3:
								polys[kd].append(g)
								if kd == "building" and not g.is_empty() and g[0].size() > 0:
									var c := _centre(g[0])
									if _in_tile(c, off):
										pts["building"].append(c)
	for k in KINDS:
		var acc := PackedVector2Array()
		for rings in polys[k]:
			acc.append_array(fill_rings(rings))
		a.tris[k] = acc
	for r in lines:
		var segs := PackedVector2Array()
		for part in lines[r]:
			for i in range(part.size() - 1):
				segs.append(part[i])
				segs.append(part[i + 1])
		a.roads[r] = segs
	a.spots = pts
	a._finish()
	return a


static func made_up(seed: int, town: int) -> MapArea:
	return MapTownGen.made_up(seed, town)


static func _to_cell(part: PackedVector2Array, off: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(part.size())
	for i in part.size():
		out[i] = off + part[i] * 0.5
	return out


static func _in_tile(p: Vector2, off: Vector2) -> bool:
	return p.x >= off.x and p.y >= off.y and p.x < off.x + 0.5 and p.y < off.y + 0.5


static func _midpoint(part: PackedVector2Array) -> Vector2:
	if part.size() == 1:
		return part[0]
	var i := (part.size() - 1) / 2
	return (part[i] + part[i + 1]) * 0.5


static func _centre(ring: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for p in ring:
		c += p
	return c / float(ring.size())


func _finish() -> void:
	## Fill in missing keys and choose home.
	for k in KINDS:
		if not tris.has(k):
			tris[k] = PackedVector2Array()
	for r in ["major", "minor"]:
		if not roads.has(r):
			roads[r] = PackedVector2Array()
	for s in ["building", "corner"]:
		if not spots.has(s):
			spots[s] = PackedVector2Array()
	_water_grid = []
	home = Vector2(0.5, 0.5)
	var best := 0.2 * 0.2   # within 0.2 of the middle, or the middle itself
	for s in ["building", "corner"]:
		for p: Vector2 in spots[s]:
			var d := p.distance_squared_to(Vector2(0.5, 0.5))
			if d < best and not on_water(p):
				best = d
				home = p


# ---- polygons with holes -------------------------------------------------

static func signed_area(ring: PackedVector2Array) -> float:
	## MVT's sum: positive for an outer ring (clockwise on screen, y down).
	var s := 0.0
	var n := ring.size()
	for i in n:
		var a := ring[i]
		var b := ring[(i + 1) % n]
		s += a.x * b.y - b.x * a.y
	return s * 0.5


static func _clean(ring: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in ring:
		if out.is_empty() or not out[out.size() - 1].is_equal_approx(p):
			out.append(p)
	while out.size() > 1 and out[0].is_equal_approx(out[out.size() - 1]):
		out.remove_at(out.size() - 1)
	return out


static func fill_rings(rings: Array) -> PackedVector2Array:
	## One feature's rings (cell space) -> triangles. Outer rings and their
	## holes are grouped by winding; holes are cut out, never filled.
	var groups := []   # [outer, [holes]]
	var flip := 0.0
	for r in rings:
		var ring := _clean(r)
		if ring.size() < 3:
			continue
		var scaled := PackedVector2Array()
		scaled.resize(ring.size())
		for i in ring.size():
			scaled[i] = ring[i] * SCALE
		var ar := signed_area(scaled)
		if absf(ar) < 1e-6:
			continue
		if flip == 0.0:
			flip = signf(ar)   # the first ring is an outer one, whatever its winding
		if ar * flip > 0.0:
			groups.append([scaled, []])
		elif not groups.is_empty():
			groups[groups.size() - 1][1].append(scaled)
	var out := PackedVector2Array()
	for gr in groups:
		var outer: PackedVector2Array = gr[0]
		if signed_area(outer) < 0.0:
			outer.reverse()
		var holes: Array = []
		for h in gr[1]:
			var hole: PackedVector2Array = h
			if signed_area(hole) > 0.0:
				hole.reverse()
			holes.append(hole)
		for p in _fill_one(outer, holes):
			out.append(p / SCALE)
	return out


static func _tri_area(t: PackedVector2Array) -> float:
	var s := 0.0
	for i in range(0, t.size() - 2, 3):
		s += absf((t[i + 1] - t[i]).cross(t[i + 2] - t[i])) * 0.5
	return s


static func _triangulate(poly: PackedVector2Array) -> PackedVector2Array:
	var idx := Geometry2D.triangulate_polygon(poly)
	var out := PackedVector2Array()
	out.resize(idx.size())
	for i in idx.size():
		out[i] = poly[idx[i]]
	return out


static func _fill_one(outer: PackedVector2Array, holes: Array) -> PackedVector2Array:
	## One outer ring and its holes -> triangles, holes left open.
	## Godot's triangulator can fill a hole joined by a bridge edge (seen
	## with a plain square island: the area even came out right), so holes
	## are cut with Clipper instead: the outline is split into vertical
	## strips at each hole's middle, so every hole meets a strip's edge and
	## each strip minus its holes is a set of simple shapes.
	if holes.is_empty():
		return _tri_simple(outer)
	var xs: Array = []
	for h in holes:
		xs.append(_bounds(h).get_center().x)
	xs.sort()
	var ob := _bounds(outer).grow(1.0)
	var edges: Array = [ob.position.x] + xs + [ob.end.x]
	var out := PackedVector2Array()
	for i in edges.size() - 1:
		var x0: float = edges[i]
		var x1: float = edges[i + 1]
		if x1 - x0 <= 0.0:
			continue
		var strip := PackedVector2Array([Vector2(x0, ob.position.y), Vector2(x1, ob.position.y), Vector2(x1, ob.end.y), Vector2(x0, ob.end.y)])
		var parts: Array = Geometry2D.intersect_polygons(outer, strip)
		for h in holes:
			var hb := _bounds(h)
			if hb.end.x <= x0 or hb.position.x >= x1:
				continue
			var next: Array = []
			for pc in parts:
				next.append_array(Geometry2D.clip_polygons(pc, h))
			parts = next
		for pc in parts:
			out.append_array(_tri_simple(pc))
	return out


static func _tri_simple(poly: PackedVector2Array) -> PackedVector2Array:
	var t := _triangulate(poly)
	if not t.is_empty():
		return t
	var out := PackedVector2Array()
	for cv in Geometry2D.decompose_polygon_in_convex(poly):
		for i in range(1, cv.size() - 1):
			out.append_array([cv[0], cv[i], cv[i + 1]])
	return out


static func _bounds(r: PackedVector2Array) -> Rect2:
	var b := Rect2(r[0], Vector2.ZERO)
	for p in r:
		b = b.expand(p)
	return b


# ---- water -------------------------------------------------------------

func on_water(p: Vector2) -> bool:
	var w: PackedVector2Array = tris.get("water", PackedVector2Array())
	if w.is_empty():
		return false
	if _water_grid.is_empty():
		_build_grid(w)
	var gx := clampi(int(p.x * GRID), 0, GRID - 1)
	var gy := clampi(int(p.y * GRID), 0, GRID - 1)
	for i in _water_grid[gy * GRID + gx]:
		if Geometry2D.point_is_inside_triangle(p, w[i], w[i + 1], w[i + 2]):
			return true
	return false


func _build_grid(w: PackedVector2Array) -> void:
	_water_grid = []
	for _i in GRID * GRID:
		_water_grid.append(PackedInt32Array())
	for i in range(0, w.size() - 2, 3):
		var lo := Vector2(minf(w[i].x, minf(w[i + 1].x, w[i + 2].x)), minf(w[i].y, minf(w[i + 1].y, w[i + 2].y)))
		var hi := Vector2(maxf(w[i].x, maxf(w[i + 1].x, w[i + 2].x)), maxf(w[i].y, maxf(w[i + 1].y, w[i + 2].y)))
		if hi.x < 0.0 or hi.y < 0.0 or lo.x > 1.0 or lo.y > 1.0:
			continue
		for gy in range(clampi(int(lo.y * GRID), 0, GRID - 1), clampi(int(hi.y * GRID), 0, GRID - 1) + 1):
			for gx in range(clampi(int(lo.x * GRID), 0, GRID - 1), clampi(int(hi.x * GRID), 0, GRID - 1) + 1):
				_water_grid[gy * GRID + gx].append(i)


# ---- pins --------------------------------------------------------------

func place_pins(ids: Array, kinds: Dictionary = {}, seed: int = 0) -> Dictionary:
	## id -> Vector2 (cell space), one for every id, whatever the area holds.
	## Candidates in order: the company's own poi classes, building centres,
	## road midpoints, then a fixed grid (on land first, then anywhere, so an
	## all-water area still gets every pin). Each list is entered at
	## hash([seed, id, list]) and walked until a spot is in the middle 80%,
	## off the water and MAP_PIN_GAP from home and every pin placed so far.
	## Pins are placed in MAP_PIN_SPOTS order, so the Casino and Frontier
	## joining later never move the others. Uses no random state.
	var order := ids.duplicate()
	var rank := {}
	var keys: Array = MapNet.MAP_PIN_SPOTS.keys()
	for i in order.size():
		var k := keys.find(order[i])
		rank[order[i]] = (k if k >= 0 else keys.size()) * 10000 + i
	order.sort_custom(func(a, b): return rank[a] < rank[b])
	var placed := PackedVector2Array([home])
	var out := {}
	var grid := PackedVector2Array()
	var step := 0.8 / 17.0
	for gy in 18:
		for gx in 18:
			grid.append(Vector2(0.1 + gx * step, 0.1 + gy * step))
	for id in order:
		var own := PackedVector2Array()
		var want: Array = kinds.get(id, MapNet.MAP_PIN_SPOTS.get(id, []))
		for c in want:
			own.append_array(spots.get(c, PackedVector2Array()))
		var lists := [own, spots.get("building", PackedVector2Array()), spots.get("corner", PackedVector2Array()), grid]
		var got := Vector2(-1, -1)
		for li in lists.size() + 1:
			var list: PackedVector2Array = lists[mini(li, 3)]
			got = _pick(list, hash([seed, id, li]), placed, li < 4)
			if got.x >= 0.0:
				break
		if got.x < 0.0:
			got = Vector2(0.5, 0.5)   # never reached: the grid always has room
		placed.append(got)
		out[id] = got
	return out


func _pick(list: PackedVector2Array, h: int, placed: PackedVector2Array, dry: bool) -> Vector2:
	var n := list.size()
	if n == 0:
		return Vector2(-1, -1)
	var start := posmod(h, n)
	var gap2: float = MapNet.MAP_PIN_GAP * MapNet.MAP_PIN_GAP
	for k in mini(n, SCAN):
		var p := list[(start + k) % n]
		if not MIDDLE.has_point(p):
			continue
		var near := false
		for q in placed:
			if p.distance_squared_to(q) < gap2:
				near = true
				break
		if near:
			continue
		if dry and on_water(p):
			continue
		return p
	return Vector2(-1, -1)


func triangle_count() -> int:
	var n := 0
	for k in tris:
		n += tris[k].size() / 3
	return n


# ---- to and from bytes ---------------------------------------------------

func to_bytes() -> PackedByteArray:
	## Plain values only (never objects), so from_bytes can't make one.
	return var_to_bytes({"v": VERSION, "kind": kind, "src": source, "tris": tris, "roads": roads, "spots": spots, "home": home})


static func from_bytes(b: PackedByteArray) -> MapArea:
	## The area, or null when the bytes are bad or from another version.
	if b.size() < 8:
		return null
	var d = bytes_to_var(b)
	if not d is Dictionary or d.get("v", 0) != VERSION or not d.get("home") is Vector2:
		return null
	if not String(d.get("kind", "")) in ["real", "made"]:
		return null
	var a := MapArea.new()
	a.kind = d["kind"]
	var sid = d.get("src", "")
	if not sid is String or sid.length() > 16:
		return null
	a.source = sid
	for f in ["tris", "roads", "spots"]:
		var src = d.get(f)
		if not src is Dictionary:
			return null
		var dst := {}
		for k in src:
			if not k is String or not src[k] is PackedVector2Array:
				return null
			dst[k] = src[k]
		a.set(f, dst)
	a.home = d["home"]
	a._finish_loaded()
	return a


func _finish_loaded() -> void:
	var h := home
	_finish()
	home = h
