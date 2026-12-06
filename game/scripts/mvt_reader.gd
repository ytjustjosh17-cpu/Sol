class_name MvtReader
## Mapbox Vector Tile decoder (1.8 town map), whitelist only.
##
## read(bytes, layers) decodes only the layers named in `layers`, and in them
## only the values of the listed keys become strings. Layer and key names are
## compared as raw bytes, and every other value (every `name`, `name:*`,
## `brand` and the rest) is skipped by its length without being read, so no
## shop or street name can ever reach the game. Name-like keys (refused())
## are never read even when a caller lists them. Geometry comes back in 0..1
## of the tile (the tile's extent is 1.0, y down; buffer geometry can sit a
## little outside it).
##
## layers: {"layer": [key0, key1]} where key0 fills `c` and key1 fills `s`.
## A slot may also be an Array of keys: the first one the feature has wins
## (Shortbread's pois keep their kind under amenity, shop, tourism, ...).
## Returns {"layer": [{t: 1 point | 2 line | 3 polygon, c: String, s: String,
## g: Array of PackedVector2Array}]}. Points are one array of positions; lines
## one array per part; polygons one array per ring, in order (MapArea groups
## the rings by winding). Any broken data (truncated, random, empty) gives
## every asked layer as [], never an error.

const MAX_DEPTH_POINTS := 1 << 20   # a sane cap on points in one feature


class _R:
	var b: PackedByteArray
	var pos := 0
	var end := 0
	var bad := false

	func _init(bytes: PackedByteArray, from: int, to: int) -> void:
		b = bytes
		pos = from
		end = to

	func varint() -> int:
		var r := 0
		var shift := 0
		for _i in 10:
			if pos >= end:
				bad = true
				return 0
			var c: int = b[pos]
			pos += 1
			if shift < 64:
				r |= (c & 0x7f) << shift
			if c < 0x80:
				return r
			shift += 7
		bad = true
		return 0

	func len_field() -> Vector2i:
		## A length-delimited field: its [start, end) in the buffer.
		var n := varint()
		if bad or n < 0 or n > end - pos:
			bad = true
			return Vector2i(pos, pos)
		var s := pos
		pos += n
		return Vector2i(s, pos)

	func skip(wire: int) -> void:
		match wire:
			0:
				varint()
			1:
				_ahead(8)
			2:
				len_field()
			5:
				_ahead(4)
			_:
				bad = true

	func _ahead(n: int) -> void:
		if n > end - pos:
			bad = true
		else:
			pos += n


static func refused(key: String) -> bool:
	## Keys whose values are never read, whatever a caller asks: names in
	## every language, brands, operators and addresses.
	var k := key.to_lower()
	return k.begins_with("name") or k.begins_with("brand") or k.begins_with("operator") or k.begins_with("addr") or k in ["housename", "housenumber", "ref", "official_name", "alt_name", "old_name", "short_name"]


static func read(bytes: PackedByteArray, layers: Dictionary) -> Dictionary:
	var empty := {}
	for l in layers:
		empty[l] = []
	if bytes.size() >= 2 and bytes[0] == 0x1f and bytes[1] == 0x8b:
		# A gzipped body that the HTTP layer didn't unpack.
		bytes = bytes.decompress_dynamic(MapNet.MAP_TILE_MAX * 8, FileAccess.COMPRESSION_GZIP)
	if bytes.is_empty():
		return empty
	var want := {}   # layer name bytes -> layer name (ours)
	for l in layers:
		want[String(l).to_utf8_buffer()] = String(l)
	var out := empty.duplicate(true)
	var r := _R.new(bytes, 0, bytes.size())
	while r.pos < r.end:
		var tag := r.varint()
		if r.bad:
			return empty
		if tag == (3 << 3 | 2):   # Tile.layers
			var span := r.len_field()
			if r.bad:
				return empty
			var res := _layer(bytes, span, want, layers)
			if res.is_empty():
				return empty
			if res["name"] != "":
				out[res["name"]].append_array(res["features"])
		else:
			r.skip(tag & 7)
			if r.bad:
				return empty
	return out


static func _layer(bytes: PackedByteArray, span: Vector2i, want: Dictionary, layers: Dictionary) -> Dictionary:
	## {} when broken; {"name": "" } for a layer we don't want.
	var r := _R.new(bytes, span.x, span.y)
	var name_span := Vector2i(-1, -1)
	var feats: Array[Vector2i] = []
	var keys: Array[Vector2i] = []
	var vals: Array[Vector2i] = []
	var extent := 4096
	while r.pos < r.end:
		var tag := r.varint()
		if r.bad:
			return {}
		var field := tag >> 3
		var wire := tag & 7
		if wire == 2 and field in [1, 2, 3, 4]:
			var s := r.len_field()
			if r.bad:
				return {}
			match field:
				1:
					name_span = s
				2:
					feats.append(s)
				3:
					keys.append(s)
				4:
					vals.append(s)
		elif wire == 0 and field == 5:
			extent = r.varint()
		else:
			r.skip(wire)
		if r.bad:
			return {}
	if name_span.x < 0 or extent <= 0:
		return {}
	var lname := ""
	var nb := bytes.slice(name_span.x, name_span.y)
	for k in want:
		if k == nb:
			lname = want[k]
	if lname == "":
		return {"name": "", "features": []}
	# Which key indexes we read, and into which slot (0 = c, 1 = s), with a
	# rank so the first listed key of a slot wins.
	var slots := {}   # key index -> Vector2i(slot, rank)
	var spec: Array = layers[lname]
	for slot in mini(spec.size(), 2):
		var names: Array = spec[slot] if spec[slot] is Array else [spec[slot]]
		for rank in names.size():
			if refused(String(names[rank])):
				continue   # never read, even when asked
			var kb := String(names[rank]).to_utf8_buffer()
			for ki in keys.size():
				if keys[ki].y - keys[ki].x == kb.size() and bytes.slice(keys[ki].x, keys[ki].y) == kb:
					slots[ki] = Vector2i(slot, rank)
	var cache := {}   # value index -> String
	var features := []
	var inv := 1.0 / float(extent)
	for fs in feats:
		var f := _feature(bytes, fs, slots, vals, cache, inv)
		if f.is_empty():
			return {}
		if f["t"] != 0:
			features.append(f)
	return {"name": lname, "features": features}


static func _feature(bytes: PackedByteArray, span: Vector2i, slots: Dictionary, vals: Array[Vector2i], cache: Dictionary, inv: float) -> Dictionary:
	var r := _R.new(bytes, span.x, span.y)
	var t := 0
	var tags := Vector2i(-1, -1)
	var geom := Vector2i(-1, -1)
	while r.pos < r.end:
		var tag := r.varint()
		if r.bad:
			return {}
		var field := tag >> 3
		var wire := tag & 7
		if field == 3 and wire == 0:
			t = r.varint()
		elif field == 2 and wire == 2:
			tags = r.len_field()
		elif field == 4 and wire == 2:
			geom = r.len_field()
		else:
			r.skip(wire)
		if r.bad:
			return {}
	var c := ""
	var s := ""
	var rank := [99, 99]
	if tags.x >= 0 and not slots.is_empty():
		var tr := _R.new(bytes, tags.x, tags.y)
		while tr.pos < tr.end:
			var k := tr.varint()
			var v := tr.varint()
			if tr.bad:
				return {}
			if not slots.has(k):
				continue   # never look at this key's value
			var sl: Vector2i = slots[k]
			if sl.y >= rank[sl.x]:
				continue
			if v < 0 or v >= vals.size():
				return {}
			if not cache.has(v):
				cache[v] = _value(bytes, vals[v])
			if cache[v] == null:
				return {}
			rank[sl.x] = sl.y
			if sl.x == 0:
				c = cache[v]
			else:
				s = cache[v]
	if t < 1 or t > 3:
		return {"t": 0}   # unknown type: skipped, not broken
	var g := []
	if geom.x >= 0:
		g = _geometry(bytes, geom, t, inv)
		if g.size() == 1 and g[0] == null:
			return {}
	return {"t": t, "c": c, "s": s, "g": g}


static func _value(bytes: PackedByteArray, span: Vector2i) -> Variant:
	## A whitelisted key's value as text. null when broken.
	var r := _R.new(bytes, span.x, span.y)
	var out := ""
	while r.pos < r.end:
		var tag := r.varint()
		if r.bad:
			return null
		var field := tag >> 3
		var wire := tag & 7
		if field == 1 and wire == 2:
			var s := r.len_field()
			if r.bad:
				return null
			out = bytes.slice(s.x, s.y).get_string_from_utf8()
		elif field == 2 and wire == 5 and r.end - r.pos >= 4:
			out = str(bytes.decode_float(r.pos))
			r.pos += 4
		elif field == 3 and wire == 1 and r.end - r.pos >= 8:
			out = str(bytes.decode_double(r.pos))
			r.pos += 8
		elif (field == 4 or field == 5) and wire == 0:
			out = str(r.varint())
		elif field == 6 and wire == 0:
			out = str(_zig(r.varint()))
		elif field == 7 and wire == 0:
			out = "true" if r.varint() != 0 else "false"
		else:
			r.skip(wire)
		if r.bad:
			return null
	return out


static func _zig(n: int) -> int:
	return (n >> 1) ^ -(n & 1)


static func _geometry(bytes: PackedByteArray, span: Vector2i, t: int, inv: float) -> Array:
	## [null] when broken.
	var r := _R.new(bytes, span.x, span.y)
	var x := 0
	var y := 0
	var parts := []
	var cur := PackedVector2Array()
	var total := 0
	while r.pos < r.end:
		var cmd := r.varint()
		if r.bad:
			return [null]
		var id := cmd & 7
		var count := cmd >> 3
		if id == 7:   # ClosePath
			if t != 3 or count != 1:
				return [null]
			if cur.size() > 0:
				parts.append(cur)
			cur = PackedVector2Array()
			continue
		if id != 1 and id != 2:
			return [null]
		if count <= 0 or count > MAX_DEPTH_POINTS - total:
			return [null]
		total += count
		if id == 1 and t != 1:
			if cur.size() > 0 and t == 2:
				parts.append(cur)
			cur = PackedVector2Array()
		for _i in count:
			x += _zig(r.varint())
			y += _zig(r.varint())
			if r.bad:
				return [null]
			cur.append(Vector2(x * inv, y * inv))
	if t == 1:
		return [cur] if cur.size() > 0 else []
	if t == 2 and cur.size() > 0:
		parts.append(cur)
	# A polygon ring left open (no ClosePath) is broken data: dropped.
	return parts
