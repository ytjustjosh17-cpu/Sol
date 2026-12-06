extends RefCounted
## Test-only Mapbox Vector Tile writer (1.8 town map). It turns the made-up
## town (MapTownGen.build) into the four zoom-13 tiles of a cell, in
## OpenMapTiles or Shortbread form, in memory at test time, so no real map
## data ever enters the repo. Every feature carries planted names
## (SENTINEL under name, name:en and brand) that the reader must never keep.
## It also plants a lake with an island, a park with a pond and a park with
## three holes, on dry land of the town, for the hole checks.

const SENTINEL := "Zq Sentinel Store"
const ODD_CLASS := "Qv Planted Class"   # a poi class of nobody's: must never be kept
const EXTENT := 4096
const BUFFER := 0.03   # cell units of overlap kept around each tile, like real tiles


static func varint(out: PackedByteArray, n: int) -> void:
	while true:
		var b := n & 0x7f
		n = (n >> 7) & 0x01ffffffffffffff   # logical shift, so negatives end
		if n != 0:
			out.append(b | 0x80)
		else:
			out.append(b)
			return


static func zig(n: int) -> int:
	return (n << 1) ^ (n >> 63)


static func ld(out: PackedByteArray, field: int, data: PackedByteArray) -> void:
	varint(out, field << 3 | 2)
	varint(out, data.size())
	out.append_array(data)


static func packed(ints: Array) -> PackedByteArray:
	var b := PackedByteArray()
	for i in ints:
		varint(b, i)
	return b


static func geom(t: int, parts: Array) -> Array:
	## Command integers for points (one part), lines or polygon rings, from
	## parts of Vector2i in tile units.
	var out := []
	var x := 0
	var y := 0
	if t == 1:
		var pts: Array = parts[0]
		out.append(1 | pts.size() << 3)
		for p in pts:
			out.append_array([zig(p.x - x), zig(p.y - y)])
			x = p.x
			y = p.y
		return out
	for part in parts:
		out.append(1 | 1 << 3)
		out.append_array([zig(part[0].x - x), zig(part[0].y - y)])
		x = part[0].x
		y = part[0].y
		out.append(2 | (part.size() - 1) << 3)
		for i in range(1, part.size()):
			out.append_array([zig(part[i].x - x), zig(part[i].y - y)])
			x = part[i].x
			y = part[i].y
		if t == 3:
			out.append(7 | 1 << 3)
	return out


class Layer:
	## One layer's data; the script's statics encode it (an inner class
	## can't call them).
	var name := ""
	var extent := 4096
	var keys: Array = []
	var kix := {}
	var vals: Array = []
	var vix := {}
	var feats: Array = []   # [type, tag ints, parts]

	func _init(n: String, e := 4096) -> void:
		name = n
		extent = e

	func add(t: int, tags: Array, parts: Array) -> void:
		## tags: [[key, value], ...]; parts: Arrays of Vector2i.
		var ti := []
		for kv in tags:
			if not kix.has(kv[0]):
				kix[kv[0]] = keys.size()
				keys.append(kv[0])
			var vk := var_to_str(kv[1])
			if not vix.has(vk):
				vix[vk] = vals.size()
				vals.append(kv[1])
			ti.append_array([kix[kv[0]], vix[vk]])
		feats.append([t, ti, parts])


static func encode(l: Layer) -> PackedByteArray:
	var out := PackedByteArray()
	varint(out, 15 << 3 | 0)
	varint(out, 2)
	ld(out, 1, l.name.to_utf8_buffer())
	for i in l.feats.size():
		var fd: Array = l.feats[i]
		var f := PackedByteArray()
		varint(f, 1 << 3 | 0)
		varint(f, i + 1)
		ld(f, 2, packed(fd[1]))
		varint(f, 3 << 3 | 0)
		varint(f, fd[0])
		ld(f, 4, packed(geom(fd[0], fd[2])))
		ld(out, 2, f)
	for k in l.keys:
		ld(out, 3, String(k).to_utf8_buffer())
	for v in l.vals:
		var vb := PackedByteArray()
		if v is bool:
			varint(vb, 7 << 3 | 0)
			varint(vb, 1 if v else 0)
		elif v is int:
			varint(vb, 4 << 3 | 0)
			varint(vb, v)
		else:
			ld(vb, 1, String(v).to_utf8_buffer())
		ld(out, 4, vb)
	varint(out, 5 << 3 | 0)
	varint(out, l.extent)
	return out


static func tile(layers: Array) -> PackedByteArray:
	var out := PackedByteArray()
	for l in layers:
		if not l.feats.is_empty():
			ld(out, 3, encode(l))
	return out


static func names() -> Array:
	return [["name", SENTINEL], ["name:en", SENTINEL], ["brand", SENTINEL]]


# ---- the made-up town as tiles ----------------------------------------------

static func planted(area: MapArea) -> Dictionary:
	## Where the planted lake and parks go: three dry spots of the town.
	var found := []
	for c in [Vector2(0.2, 0.2), Vector2(0.8, 0.2), Vector2(0.2, 0.8), Vector2(0.8, 0.8), Vector2(0.5, 0.15), Vector2(0.15, 0.5), Vector2(0.85, 0.5), Vector2(0.5, 0.85)]:
		var dry := true
		for gy in 9:
			for gx in 9:
				if area.on_water(c + Vector2(gx - 4, gy - 4) * 0.0125):
					dry = false
		if dry:
			found.append(c)
	var out := {}
	if found.size() >= 3:
		out = {"lake": found[0], "pond": found[1], "holes": found[2]}
	return out


static func _sq(c: Vector2, r: float) -> PackedVector2Array:
	## A square ring, outer winding (clockwise on screen).
	return PackedVector2Array([c + Vector2(-r, -r), c + Vector2(r, -r), c + Vector2(r, r), c + Vector2(-r, r)])


static func _hole(c: Vector2, r: float) -> PackedVector2Array:
	var s := _sq(c, r)
	s.reverse()
	return s


static func town_raw(seed: int, town: int) -> Dictionary:
	## The made-up town's shapes plus the planted features.
	var raw := MapTownGen.build(seed, town)
	var spots := planted(MapTownGen.made_up(seed, town))
	raw["planted"] = spots
	if spots.is_empty():
		return raw
	var l: Vector2 = spots["lake"]
	raw["polys"]["water"].append([_sq(l, 0.04), _hole(l, 0.012)])
	var p: Vector2 = spots["pond"]
	raw["polys"]["park"].append([_sq(p, 0.04), _hole(p, 0.01)])
	var h: Vector2 = spots["holes"]
	raw["polys"]["park"].append([_sq(h, 0.045), _hole(h + Vector2(-0.025, -0.025), 0.008), _hole(h + Vector2(0.025, -0.02), 0.008), _hole(h + Vector2(0.0, 0.025), 0.008)])
	return raw


static func _winding(rings: Array) -> Array:
	## MVT winding: the first ring outer (positive area), the rest holes.
	var out := []
	for i in rings.size():
		var r: PackedVector2Array = rings[i].duplicate()
		var a := MapArea.signed_area(r)
		if (i == 0 and a < 0.0) or (i > 0 and a > 0.0):
			r.reverse()
		out.append(r)
	return out


static func _to_tile(part: PackedVector2Array, off: Vector2) -> Array:
	var out := []
	for p in part:
		var q := (p - off) * 2.0 * EXTENT
		out.append(Vector2i(roundi(q.x), roundi(q.y)))
	# Drop points that rounding made the same.
	var clean := []
	for v in out:
		if clean.is_empty() or clean[clean.size() - 1] != v:
			clean.append(v)
	return clean


static func _touches(parts: Array, off: Vector2) -> bool:
	var r := Rect2(off - Vector2(BUFFER, BUFFER), Vector2(0.5 + 2 * BUFFER, 0.5 + 2 * BUFFER))
	for part in parts:
		for p in part:
			if r.has_point(p):
				return true
	return false


static func town_tiles(cell: Vector2i, schema: String, seed := 77, town := 0, raw := {}) -> Dictionary:
	## {Vector2i zoom-13 tile: bytes} for the four children of `cell`.
	if raw.is_empty():
		raw = town_raw(seed, town)
	var omt := schema == "openmaptiles"
	var out := {}
	var kids := MapGeo.children(cell)
	for t in kids:
		var off := Vector2(t - cell * 2) * 0.5
		var L := {}
		var lay := func(n: String) -> Layer:
			if not L.has(n):
				L[n] = Layer.new(n, EXTENT)
			return L[n]
		var poly_spec := {
			"water": ["water", "class", "river"] if omt else ["water_polygons", "kind", "river"],
			"park": ["park", "class", "park"] if omt else ["land", "kind", "park"],
			"land": ["landuse", "class", "residential"] if omt else ["land", "kind", "residential"],
			"building": ["building", "", ""] if omt else ["buildings", "", ""],
		}
		for k in poly_spec:
			var sp: Array = poly_spec[k]
			for rings in raw["polys"][k]:
				if not _touches(rings, off):
					continue
				var parts := []
				for r in _winding(rings):
					var tp := _to_tile(r, off)
					if tp.size() >= 3:
						parts.append(tp)
				if parts.is_empty():
					continue
				var tags := names()
				if sp[1] != "":
					tags = [[sp[1], sp[2]]] + tags
				else:
					tags.append(["render_height", 10])
				lay.call(sp[0]).add(3, tags, parts)
		for r in ["major", "minor"]:
			for line in raw["lines"][r]:
				if line.size() < 2 or not _touches([line], off):
					continue
				var tp := _to_tile(line, off)
				if tp.size() < 2:
					continue
				var tags := names()
				if omt:
					tags = [["class", "primary" if r == "major" else "minor"]] + tags + [["brunnel", "bridge"]]
				else:
					tags = tags + [["kind", "primary" if r == "major" else "residential"], ["tunnel", false]]
				lay.call("transportation" if omt else "streets").add(2, tags, [tp])
		for cls in raw["points"]:
			for p in raw["points"][cls]:
				if not Rect2(off, Vector2(0.5, 0.5)).has_point(p):
					continue
				var tags := names()
				if omt:
					tags = tags + [["class", cls], ["subclass", cls]]
				else:
					var k := "tourism" if cls in ["lodging", "hotel"] else ("shop" if cls in ["shop", "car", "grocery"] else "amenity")
					tags = tags + [[k, cls]]
				lay.call("poi" if omt else "pois").add(1, tags, [_to_tile(PackedVector2Array([p]), off)])
		# A poi whose class is nobody's (the reader reads it; the area drops it).
		var oc := Vector2i(EXTENT / 2, EXTENT / 3)
		if omt:
			lay.call("poi").add(1, names() + [["class", ODD_CLASS], ["subclass", ODD_CLASS]], [[oc]])
		else:
			lay.call("pois").add(1, names() + [["amenity", ODD_CLASS]], [[oc]])
		# A name-only layer the reader never asks for.
		lay.call("place" if omt else "place_labels").add(1, [["class", "town"]] + names(), [[Vector2i(100, 100)]])
		out[t] = tile(L.values())
	return out


static func synthetic_pois(cell: Vector2i, n: int) -> Dictionary:
	## One tile of the cell crowded with n pois (spread by a fixed formula),
	## the rest empty: the speed and pin-count check.
	var kids := MapGeo.children(cell)
	var L := Layer.new("poi", EXTENT)
	var classes := ["cafe", "shop", "lodging", "bank", "fuel", "restaurant"]
	for i in n:
		var x := (i * 7919) % EXTENT
		var y := (i * 104729) % EXTENT
		L.add(1, names() + [["class", classes[i % classes.size()]]], [[Vector2i(x, y)]])
	var out := {}
	for t in kids:
		out[t] = PackedByteArray()
	out[kids[0]] = tile([L])
	return out


static func all_water(cell: Vector2i, schema: String) -> Dictionary:
	## Four tiles of open sea (one water square each, over the buffer):
	## OpenMapTiles' water layer, Shortbread's ocean layer.
	var omt := schema == "openmaptiles"
	var out := {}
	for t in MapGeo.children(cell):
		var L := Layer.new("water" if omt else "ocean", EXTENT)
		var sea := [Vector2i(-128, -128), Vector2i(EXTENT + 128, -128), Vector2i(EXTENT + 128, EXTENT + 128), Vector2i(-128, EXTENT + 128)]
		# Shortbread's ocean layer has no attributes at all.
		L.add(3, ([["class", "ocean"]] if omt else []) + names(), [sea])
		out[t] = tile([L])
	return out
