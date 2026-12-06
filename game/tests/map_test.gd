extends SceneTree
## Town map engine test (1.8), offline: nothing is ever fetched.
##   godot --headless --path game -s res://tests/map_test.gd
## MapGeo maths; MvtReader against the golden tile (tools/make_map_golden.py)
## and against the made-up town written as tiles in both schemas
## (tests/map_fixture.gd); planted names never kept (decode, area bytes,
## cache files); holes cut out (an island, a pond, three holes in one park);
## bad data never breaks anything; the pin count never depends on the area;
## pins are steady; changing area changes nothing in the game; the area is
## never in the save, a backup code or the log; MapNet's seams (TileJSON,
## relative templates, two tiles at once, 404, 429 with Retry-After, a 3 MB
## body, the fallback source, search); the cache cap; forget(); the speed
## budget. Example cells are invented numbers.

const Fx = preload("res://tests/map_fixture.gd")
const CELL := Vector2i(1234, 2345)   # the privacy sentinel cell (tiles 2468/2469, 4690/4691)
const OTHER := Vector2i(1500, 1700)
const TOKENS := ["1234", "2345", "2468", "2469", "4690", "4691"]
const EPS := 1e-9

var fails := 0
var nets: Array = []


func _initialize() -> void:
	create_timer(300.0).timeout.connect(func():
		print("FAIL  timed out")
		print("Failures: ", fails + 1)
		quit(1))
	_run.call_deferred()


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _net() -> MapNet:
	var n := MapNet.new()
	root.add_child(n)
	nets.append(n)
	return n


func _run() -> void:
	await process_frame
	MapStore.forget()
	MapNet.busy_until = 0.0
	_geo()
	_golden()
	var areas := _fixture()
	_holes(areas)
	_bad_data()
	_pins(areas)
	_store()
	await _privacy()
	await _seams()
	await _offline()
	_speed()
	var real := 0
	for n in nets:
		real += n.requests
	_ok(real == 0, "no real request in the whole suite (%d)" % real)
	MapStore.dir_override = ""
	MapStore.forget()
	DirAccess.remove_absolute(MapStore.dir())
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


# ---- MapGeo ---------------------------------------------------------------

func _geo() -> void:
	var worst := 0.0
	var worst32 := 0.0
	for lon in [-179.5, -120.25, -3.0, 0.0, 47.125, 179.5]:
		for lat in [-85.0, -60.5, -1.0, 0.0, 33.3, 85.0]:
			var w := MapGeo.lonlat_to_xy(lon, lat)
			var back := MapGeo.xy_to_lonlat(w[0], w[1])
			worst = maxf(worst, maxf(absf(back[0] - lon), absf(back[1] - lat)))
			var v := MapGeo.world_to_lonlat(MapGeo.lonlat_to_world(lon, lat))
			worst32 = maxf(worst32, maxf(absf(v.x - lon), absf(v.y - lat)))
	_ok(worst < EPS, "lonlat -> world -> lonlat round trips within 1e-9 (worst %s)" % str(worst))
	_ok(worst32 < 1e-4, "...and within 1e-4 degrees through a Vector2 (32-bit; worst %s)" % str(worst32))
	_ok(MapGeo.lonlat_to_world(0, 0).is_equal_approx(Vector2(0.5, 0.5)), "0, 0 is the middle of the world")
	_ok(MapGeo.lonlat_to_world(10, 89.9).y == MapGeo.lonlat_to_world(10, 85.05113).y, "latitude is clamped at the Mercator edge")
	_ok(absf(MapGeo.lonlat_to_world(-180, 85.05113).y) < 1e-6 and absf(MapGeo.lonlat_to_world(-180, -85.05113).y - 1.0) < 1e-6, "+-85.05113 are the top and bottom")
	var n := 1 << MapNet.MAP_CELL_Z
	_ok(MapGeo.tile_of(Vector2.ZERO, 12) == Vector2i(0, 0) and MapGeo.tile_of(Vector2(1, 1), 12) == Vector2i(n - 1, n - 1), "tile_of at the edges (x = 0, x = 2^z - 1)")
	_ok(MapGeo.tile_of(Vector2(-0.2, 1.7), 13) == Vector2i(0, (1 << 13) - 1), "tile_of clamps outside the world")
	_ok(MapGeo.cell_of(MapGeo.cell_rect(CELL).get_center()) == CELL, "cell_of(cell_rect centre) is the cell")
	var kids := MapGeo.children(CELL)
	var inside := kids.size() == 4
	for k in kids:
		inside = inside and MapGeo.tile_of(MapGeo.cell_rect(CELL).get_center(), 12) == CELL and Vector2i(k.x >> 1, k.y >> 1) == CELL
	_ok(inside and kids[0] != kids[3], "4 distinct zoom-13 children per cell")
	_ok(not MapGeo.valid_cell(Vector2i(-1, 0)) and not MapGeo.valid_cell(Vector2i(n, 0)) and MapGeo.valid_cell(Vector2i(n - 1, n - 1)), "valid_cell at the edges")
	var eq := MapGeo.cell_km(MapGeo.cell_of(MapGeo.lonlat_to_world(0.01, 0.01)))
	var north := MapGeo.cell_km(MapGeo.cell_of(MapGeo.lonlat_to_world(0.01, 60.0)))
	_ok(absf(eq - 9.78) < 0.05 and absf(north - eq * 0.5) < 0.1, "cell_km: about 9.8 km at the equator, half that at 60 degrees (%.2f, %.2f)" % [eq, north])


# ---- the golden tile -----------------------------------------------------

func _has(bytes: PackedByteArray, s: String) -> bool:
	return bytes.get_string_from_ascii().contains(s) or _find(bytes, s.to_utf8_buffer())


func _find(hay: PackedByteArray, needle: PackedByteArray) -> bool:
	var n := needle.size()
	for i in hay.size() - n + 1:
		if hay[i] == needle[0] and hay.slice(i, i + n) == needle:
			return true
	return false


func _clean_text(text: String) -> bool:
	return not text.contains("Sentinel") and not text.contains("Zq") and not text.contains("brand")


func _golden() -> void:
	var pbf := FileAccess.get_file_as_bytes("res://tests/fixtures/map/golden.pbf")
	var doc = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/map/golden.json"))
	_ok(pbf.size() > 500 and doc is Dictionary, "the golden tile and its expected decode load")
	if not doc is Dictionary:
		return
	_ok(_find(pbf, Fx.SENTINEL.to_utf8_buffer()), "control: the golden tile does hold the planted name")
	var got := MvtReader.read(pbf, doc["layers"])
	var exp: Dictionary = doc["expect"]
	var same := got.size() == exp.size()
	var why := ""
	for l in exp:
		var ge: Array = got.get(l, [])
		var ee: Array = exp[l]
		if ge.size() != ee.size():
			same = false
			why = "%s: %d features, want %d" % [l, ge.size(), ee.size()]
			continue
		for i in ee.size():
			var g: Dictionary = ge[i]
			var e: Dictionary = ee[i]
			if g["t"] != int(e["t"]) or g["c"] != e["c"] or g["s"] != e["s"] or g["g"].size() != e["g"].size():
				same = false
				why = "%s #%d: %s" % [l, i, var_to_str([g["t"], g["c"], g["s"], g["g"].size()])]
				continue
			for pi in e["g"].size():
				var gp: PackedVector2Array = g["g"][pi]
				var ep: Array = e["g"][pi]
				if gp.size() != ep.size():
					same = false
					why = "%s #%d part %d size" % [l, i, pi]
					continue
				for k in ep.size():
					if absf(gp[k].x - ep[k][0]) > EPS or absf(gp[k].y - ep[k][1]) > EPS:
						same = false
						why = "%s #%d part %d point %d" % [l, i, pi, k]
	_ok(same, "the golden tile decodes exactly as written by hand (spec examples, buffer, extent 512, multi-part, value types, unknown fields) %s" % why)
	_ok(_clean_text(var_to_str(got)), "golden decode holds no planted name or brand")
	_ok(not got.has("place"), "a layer not asked for is not returned")
	var poi: Array = got.get("poi", [])
	_ok(poi.size() == 3 and poi[2]["c"] == "", "exact key match: \"classification\" is not \"class\"")
	# Asking for the place layer gives its class, still never its name.
	var pl := MvtReader.read(pbf, {"place": ["class"]})
	_ok(pl["place"].size() == 1 and pl["place"][0]["c"] == "town" and _clean_text(var_to_str(pl)), "an asked layer reads only its whitelisted key")
	var asked := MvtReader.read(pbf, {"place": ["name", "name:en"], "poi": [["name:en", "brand", "name_en"], "name"]})
	var none_read: bool = asked["place"].size() == 1 and asked["place"][0]["c"] == "" and asked["place"][0]["s"] == ""
	for f in asked["poi"]:
		none_read = none_read and f["c"] == "" and f["s"] == ""
	_ok(none_read and _clean_text(var_to_str(asked)), "name, name:en and brand are never read, even when asked for")
	# No schema ever whitelists a name-like key.
	var bad_keys := []
	for s in MapNet.MAP_SCHEMA:
		for l in MapNet.MAP_SCHEMA[s]["layers"]:
			for slot in MapNet.MAP_SCHEMA[s]["layers"][l]:
				for k in (slot if slot is Array else [slot]):
					if String(k).begins_with("name") or k in ["brand", "operator", "ref", "housenumber", "addr"]:
						bad_keys.append(k)
	_ok(bad_keys.is_empty(), "no schema reads a name, brand or address key %s" % str(bad_keys))
	# The pond feature has 3 holes: none filled.
	var pond: Array = got["water"][1]["g"]
	var tris := MapArea.fill_rings(pond)
	var holes_open := true
	for h in range(1, pond.size()):
		if _in_tris(MapArea._centre(pond[h]), tris):
			holes_open = false
	_ok(tris.size() > 0 and holes_open and _in_tris(Vector2(0.86, 0.86), tris), "golden: three holes in one ring stay open, the rest is filled")
	var lake: Array = got["water"][0]["g"]
	var lt := MapArea.fill_rings(lake)
	_ok(not _in_tris(MapArea._centre(lake[1]), lt) and _in_tris(Vector2(0.12, 0.15), lt), "golden: the island is not water, the lake is")


func _in_tris(p: Vector2, t: PackedVector2Array) -> bool:
	for i in range(0, t.size() - 2, 3):
		if Geometry2D.point_is_inside_triangle(p, t[i], t[i + 1], t[i + 2]):
			return true
	return false


# ---- the made-up town as tiles, both schemas --------------------------------

func _fixture() -> Dictionary:
	var raw := Fx.town_raw(77, 0)
	_ok(not raw["planted"].is_empty(), "the fixture found dry land for its planted lake and parks")
	var omt := Fx.town_tiles(CELL, "openmaptiles", 77, 0, raw)
	var sb := Fx.town_tiles(CELL, "shortbread", 77, 0, raw)
	var all := PackedByteArray()
	for t in omt:
		all.append_array(omt[t])
	_ok(omt.size() == 4 and sb.size() == 4 and _find(all, Fx.SENTINEL.to_utf8_buffer()), "control: 4 fixture tiles per schema, holding the planted names")
	var a1 := MapArea.from_tiles(omt, "openmaptiles")
	var a2 := MapArea.from_tiles(sb, "shortbread")
	var kinds_same := true
	var detail := ""
	for k in MapArea.KINDS:
		detail += "%s %d/%d " % [k, a1.tris[k].size(), a2.tris[k].size()]
		if a1.tris[k].is_empty() or a1.tris[k].size() != a2.tris[k].size():
			kinds_same = false
	for r in ["major", "minor"]:
		detail += "%s %d/%d " % [r, a1.roads[r].size(), a2.roads[r].size()]
		if a1.roads[r].is_empty() or a1.roads[r].size() != a2.roads[r].size():
			kinds_same = false
	_ok(kinds_same, "both schemas decode into the same kinds (%s)" % detail)
	var k1 := a1.spots.keys()
	var k2 := a2.spots.keys()
	k1.sort()
	k2.sort()
	_ok(k1 == k2 and k1.size() > 4 and a1.spots["building"].size() > 50, "both schemas give the same spot classes (%s)" % ", ".join(k1))
	var known := MapArea.spot_classes()
	var only_known := true
	for k in k1:
		if not (k in ["building", "corner"] or known.has(k)):
			only_known = false
	var odd_read := false
	for t in omt:
		odd_read = odd_read or var_to_str(MvtReader.read(omt[t], MapNet.MAP_SCHEMA["openmaptiles"]["layers"])).contains(Fx.ODD_CLASS)
	_ok(odd_read, "control: the reader does read a planted poi class of nobody's")
	_ok(only_known and not a1.spots.has(Fx.ODD_CLASS) and not a2.spots.has(Fx.ODD_CLASS) and not var_to_str(bytes_to_var(a1.to_bytes())).contains("Qv") and not var_to_str(bytes_to_var(a2.to_bytes())).contains("Qv"), "only our own poi classes are kept (the planted one is dropped)")
	# Planted names: never in the decode, the area or its bytes.
	var dec_clean := true
	for t in omt:
		dec_clean = dec_clean and _clean_text(var_to_str(MvtReader.read(omt[t], MapNet.MAP_SCHEMA["openmaptiles"]["layers"])))
	for t in sb:
		dec_clean = dec_clean and _clean_text(var_to_str(MvtReader.read(sb[t], MapNet.MAP_SCHEMA["shortbread"]["layers"])))
	_ok(dec_clean, "sentinel: no decoded tile holds the planted name or brand")
	var b1 := a1.to_bytes()
	_ok(_clean_text(var_to_str(bytes_to_var(b1))) and not _find(b1, "Sentinel".to_utf8_buffer()), "sentinel: MapArea.to_bytes holds no planted name")
	var back := MapArea.from_bytes(b1)
	_ok(back != null and back.to_bytes() == b1 and back.home == a1.home, "MapArea round trips through bytes")
	a1.source = "vt"
	var b2 := MapArea.from_bytes(a1.to_bytes())
	_ok(b2 != null and b2.source == "vt", "an area keeps the map service it came from (for its credit)")
	a1.source = ""
	_ok(MapArea.from_bytes(var_to_bytes({"v": 1, "kind": "real", "tris": {}, "roads": {}, "spots": {}, "home": Vector2(0.5, 0.5)})) == null, "a version-1 cache (no source) is dropped and fetched again")
	_ok(MapArea.from_bytes(PackedByteArray()) == null and MapArea.from_bytes(var_to_bytes({"v": 99})) == null and MapArea.from_bytes(var_to_bytes([1, 2, 3])) == null, "bad or other-version bytes give null")
	return {"omt": a1, "sb": a2, "raw": raw}


func _holes(areas: Dictionary) -> void:
	var a: MapArea = areas["omt"]
	var pl: Dictionary = areas["raw"]["planted"]
	if pl.is_empty():
		_ok(false, "planted features missing")
		return
	var lake: Vector2 = pl["lake"]
	_ok(not _in_tris(lake, a.tris["water"]) and not a.on_water(lake), "the island in the lake is not water")
	_ok(_in_tris(lake + Vector2(0.028, 0.0), a.tris["water"]) and a.on_water(lake + Vector2(0.028, 0.0)), "the lake around it is")
	var pond: Vector2 = pl["pond"]
	_ok(not _in_tris(pond, a.tris["park"]) and _in_tris(pond + Vector2(0.025, 0.0), a.tris["park"]), "the pond in the park is not park; the park around it is")
	var h: Vector2 = pl["holes"]
	var open := true
	for c in [h + Vector2(-0.025, -0.025), h + Vector2(0.025, -0.02), h + Vector2(0.0, 0.025)]:
		if _in_tris(c, a.tris["park"]):
			open = false
	_ok(open and _in_tris(h + Vector2(0.03, 0.03), a.tris["park"]), "three holes in one park: all open, through the fixture")
	# The fallback cut: the same shape without the bridge.
	var outer := PackedVector2Array([Vector2(0, 0), Vector2(1000, 0), Vector2(1000, 1000), Vector2(0, 1000)])
	var holes := [PackedVector2Array([Vector2(200, 200), Vector2(200, 300), Vector2(300, 300), Vector2(300, 200)]),
		PackedVector2Array([Vector2(600, 600), Vector2(600, 700), Vector2(700, 700), Vector2(700, 600)])]
	var t := MapArea._fill_one(outer, holes)
	_ok(absf(MapArea._tri_area(t) - 980000.0) < 50.0 and not _in_tris(Vector2(250, 250), t) and not _in_tris(Vector2(650, 650), t) and _in_tris(Vector2(500, 100), t), "two holes cut by strips stay open (area %.0f)" % MapArea._tri_area(t))
	# A first ring wound the other way still counts as the outer one.
	var rev := PackedVector2Array([Vector2(0.1, 0.1), Vector2(0.1, 0.3), Vector2(0.3, 0.3), Vector2(0.3, 0.1)])
	var hole_rev := PackedVector2Array([Vector2(0.15, 0.15), Vector2(0.25, 0.15), Vector2(0.25, 0.25), Vector2(0.15, 0.25)])
	var rt := MapArea.fill_rings([rev, hole_rev])
	_ok(rt.size() > 0 and not _in_tris(Vector2(0.2, 0.2), rt) and _in_tris(Vector2(0.12, 0.2), rt), "reversed winding: still an outer ring with a hole")


func _bad_data() -> void:
	var pbf := FileAccess.get_file_as_bytes("res://tests/fixtures/map/golden.pbf")
	var layers: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/map/golden.json"))["layers"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var cases := {"empty": PackedByteArray(), "truncated": pbf.slice(0, pbf.size() / 2), "cut by one": pbf.slice(0, pbf.size() - 1)}
	for i in 6:
		var b := PackedByteArray()
		b.resize(rng.randi_range(1, 400))
		for k in b.size():
			b[k] = rng.randi_range(0, 255)
		cases["random %d" % i] = b
	var huge := PackedByteArray([0x1a, 0xff, 0xff, 0xff, 0xff, 0x0f])   # a layer "4 GB" long
	cases["huge length"] = huge
	var all_empty := true
	for c in cases:
		var r := MvtReader.read(cases[c], layers)
		for l in layers:
			if not r.has(l) or not r[l].is_empty():
				all_empty = false
				print("  %s gave %s" % [c, l])
	_ok(all_empty, "bad tiles (0 bytes, truncated, random, a huge length) give empty layers, no error")
	var tiles := {}
	var i := 0
	for t in MapGeo.children(OTHER):
		tiles[t] = cases.values()[i]
		i += 1
	var a := MapArea.from_tiles(tiles, "openmaptiles")
	var ids: Array = MapNet.MAP_PIN_SPOTS.keys()
	_ok(a.place_pins(ids, {}, 5).size() == ids.size(), "an area of bad tiles still places every pin")


# ---- pins ----------------------------------------------------------------

func _pin_check(a: MapArea, ids: Array, seed: int, dry: bool) -> String:
	## "" when good, else why.
	var pins := a.place_pins(ids, {}, seed)
	if pins.size() != ids.size():
		return "%d pins for %d ids" % [pins.size(), ids.size()]
	var pts: Array = pins.values()
	pts.append(a.home)
	var gap: float = MapNet.MAP_PIN_GAP - 1e-6
	for i in pts.size():
		var p: Vector2 = pts[i]
		if p.x < 0.0 or p.y < 0.0 or p.x > 1.0 or p.y > 1.0:
			return "a pin outside the cell"
		if i < pts.size() - 1 and not MapArea.MIDDLE.has_point(p):
			return "a pin outside the middle 80%"
		if dry and i < pts.size() - 1 and (a.on_water(p) or _in_tris(p, a.tris["water"])):
			return "a pin on water at %s" % p
		for j in range(i + 1, pts.size()):
			if p.distance_to(pts[j]) < gap:
				return "two pins %.3f apart" % p.distance_to(pts[j])
	return ""


func _pins(areas: Dictionary) -> void:
	var ids: Array = MapNet.MAP_PIN_SPOTS.keys()
	var base: Array = []
	for b in Data.BUSINESSES:
		base.append(b["id"])
	_ok(base.size() == 17 and ids.size() == 20, "17 companies, 20 with the Casino and the Frontier")
	var list := {"fixture (OpenMapTiles)": areas["omt"], "fixture (Shortbread)": areas["sb"]}
	var empty := {}
	for t in MapGeo.children(OTHER):
		empty[t] = PackedByteArray()
	list["empty area"] = MapArea.from_tiles(empty, "openmaptiles")
	list["20,000 pois"] = MapArea.from_tiles(Fx.synthetic_pois(OTHER, 20000), "openmaptiles")
	for town in 10:
		list["made-up town %d" % town] = MapTownGen.made_up(31337, town)
	for name in list:
		var a: MapArea = list[name]
		var why := _pin_check(a, ids, 99, true)
		var why17 := _pin_check(a, base, 99, true)
		_ok(why == "" and why17 == "", "%s: one pin per company (17 and 20), none on water, none too close, all in the middle %s%s" % [name, why, why17])
	var sea := MapArea.from_tiles(Fx.all_water(OTHER, "openmaptiles"), "openmaptiles")
	_ok(sea.tris["water"].size() > 0 and _pin_check(sea, ids, 99, false) == "", "all-water area: still one pin per company, spaced and in the middle (they can only sit on water)")
	# Pins never move when the Casino and Frontier join.
	var a: MapArea = areas["omt"]
	var p17 := a.place_pins(base, {}, 7)
	var p20 := a.place_pins(ids, {}, 7)
	var steady := true
	for id in base:
		steady = steady and p17[id] == p20[id]
	_ok(steady, "the 17 pins stay put when the Casino and Frontier join")
	# Determinism, and other areas give other places.
	_ok(a.place_pins(ids, {}, 7) == p20, "the same seed gives the same positions")
	_ok(a.place_pins(ids, {}, 8) != p20, "another seed gives other positions")
	_ok(MapTownGen.made_up(31337, 3).place_pins(ids, {}, 7) != p20, "another area gives other positions")
	# A pin of the right kind: the shop pin sits on a shop spot when there is one.
	var shops: PackedVector2Array = a.spots.get("shop", PackedVector2Array())
	var on_shop := false
	for s in shops:
		if s == p20["shop"]:
			on_shop = true
	_ok(shops.is_empty() or on_shop or not _any_free(a, shops), "the shop pin sits on a shop spot")
	# The made-up town: same bytes for the same seed and town.
	var m1 := MapTownGen.made_up(77, 0).to_bytes()
	_ok(m1 == MapTownGen.made_up(77, 0).to_bytes(), "the same seed and town give the same made-up town, byte for byte")
	_ok(m1 != MapTownGen.made_up(77, 1).to_bytes() and m1 != MapTownGen.made_up(78, 0).to_bytes(), "a new town number or seed draws another town")
	var mt := MapTownGen.made_up(77, 0)
	_ok(mt.kind == "made" and mt.tris["water"].size() > 0 and mt.tris["park"].size() > 0 and mt.tris["building"].size() > 300 and mt.roads["major"].size() > 0 and mt.roads["minor"].size() > 100, "the made-up town has a river, parks, buildings and roads")
	# The global random state is never touched.
	seed(777)
	var r1 := randi()
	seed(777)
	MapTownGen.made_up(5, 5).place_pins(ids, {}, 5)
	_ok(randi() == r1, "the made-up town and pins use no shared random numbers")


func _any_free(a: MapArea, list: PackedVector2Array) -> bool:
	for s in list:
		if MapArea.MIDDLE.has_point(s) and not a.on_water(s):
			return true
	return false


# ---- the store -----------------------------------------------------------

func _store() -> void:
	MapStore.dir_override = "user://map_test_store"
	MapStore.forget()
	_ok(MapStore.place() == null, "no place before one is set")
	MapStore.set_place(OTHER)
	_ok(MapStore.place() == OTHER, "set_place / place round trip")
	MapStore.set_place(Vector2i(-5, 3))
	_ok(MapStore.place() == OTHER, "an invalid cell is never stored")
	var f := FileAccess.open(MapStore.dir().path_join("place.json"), FileAccess.WRITE)
	f.store_string("{\"v\": 1, \"z\": 9, \"x\": 1, \"y\": 1}")
	f.close()
	_ok(MapStore.place() == null, "a place of another zoom is refused")
	var t1 := MapTownGen.made_up(1, 0)
	MapStore.put_area(Vector2i(10, 10), t1)
	MapStore.put_area(Vector2i(11, 10), MapTownGen.made_up(1, 1))
	_ok(MapStore.area(Vector2i(10, 10)) != null and MapStore.area(Vector2i(10, 10)).to_bytes() == t1.to_bytes(), "a cached area comes back the same")
	MapStore.put_area(Vector2i(12, 10), MapTownGen.made_up(1, 2))
	_ok(MapStore.area(Vector2i(11, 10)) == null and MapStore.area(Vector2i(10, 10)) != null and MapStore.area(Vector2i(12, 10)) != null, "at most %d areas: the oldest goes (a read keeps one fresh)" % MapNet.MAP_CACHE_AREAS)
	# Past the byte cap: two areas that don't compress.
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var big := []
	for k in 2:
		var a := MapArea.new()
		var pts := PackedVector2Array()
		pts.resize(300000)
		for i in pts.size():
			pts[i] = Vector2(rng.randf(), rng.randf())
		a.tris["water"] = pts
		a._finish()
		big.append(a)
	MapStore.put_area(Vector2i(20, 20), big[0])
	MapStore.put_area(Vector2i(21, 20), big[1])
	_ok(MapStore.bytes_used() <= MapNet.MAP_CACHE_MAX and MapStore.area(Vector2i(21, 20)) != null and MapStore.area(Vector2i(20, 20)) == null, "past MAP_CACHE_MAX the oldest goes (%d bytes)" % MapStore.bytes_used())
	var bad := FileAccess.open(MapStore.dir().path_join("area_30_30.bin"), FileAccess.WRITE)
	bad.store_string("not an area")
	bad.close()
	_ok(MapStore.area(Vector2i(30, 30)) == null, "a broken cache file gives null")
	MapStore.put_tilejson("ofm", "https://tiles.example.invalid/{z}/{x}/{y}.pbf", 2000.0)
	_ok(MapStore.tilejson("ofm", 1000.0) != "" and MapStore.tilejson("ofm", 3000.0) == "", "a TileJSON template is kept for its max-age")
	MapStore.forget()
	_ok(DirAccess.get_files_at(MapStore.dir()).is_empty() and MapStore.place() == null and MapStore.bytes_used() == 0, "forget() leaves the folder empty")
	DirAccess.remove_absolute(MapStore.dir())
	MapStore.dir_override = ""
	# On Android the folder is the cache dir, outside user:// (no cloud backup).
	MapStore.android_like = true
	var d := MapStore.dir()
	MapStore.android_like = false
	var ud := OS.get_user_data_dir()
	_ok(not d.begins_with("user://") and not d.begins_with(ud) and d.ends_with("sol_map"), "Android-like: the map folder is under the cache dir, not user://")
	_ok(MapStore.dir() == "user://map", "elsewhere: user://map")


# ---- privacy ---------------------------------------------------------------

func _counts(text: String) -> Array:
	var out := []
	for t in TOKENS:
		var re := RegEx.create_from_string("(?<![\\d.])%s(?![\\d.])" % t)
		out.append(re.search_all(text).size())
	return out


func _code_text(game) -> String:
	## The backup code decoded (BACKUP_PREFIX + size + ":" + base64 of gzip).
	var code: String = game.backup_code()
	var rest := code.substr(String(game.BACKUP_PREFIX).length())
	var raw := Marshalls.base64_to_raw(rest.get_slice(":", 1)).decompress(int(rest.get_slice(":", 0)), FileAccess.COMPRESSION_GZIP)
	return raw.get_string_from_utf8()


func _snapshot(game, log_from: int) -> Dictionary:
	game.save_game()
	var log_lines: Array = game.get_node("/root/GameLog")._lines
	return {
		"log": "\n".join(log_lines.slice(log_from)),
		"report": game.get_node("/root/GameLog").report(),
		"code": _code_text(game),
		"dict": JSON.stringify(game.to_dict()),
		"save": FileAccess.get_file_as_string("user://save.json"),
	}


func _privacy() -> void:
	var game = root.get_node("Game")
	var glog = root.get_node("GameLog")
	# The game's own clock ticks (dividend hours, say) are not the map's doing.
	game.process_mode = Node.PROCESS_MODE_DISABLED
	_ok(_code_text(game).contains("\"cash\""), "control: the backup code decodes to the save")
	var d0: Dictionary = game.to_dict()
	var log_from: int = glog._lines.size()
	var before := _snapshot(game, log_from)
	# Choose the cell and load a real area through MapNet's seams.
	MapStore.set_place(CELL)
	var net := _net()
	net.capture = true
	var got := []
	net.area_ready.connect(func(a): got.append(a))
	net.load_area(CELL)
	net._on_tilejson(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(["Cache-Control: max-age=3600"]), JSON.stringify({"tiles": ["https://tiles.example.invalid/planet/v1/{z}/{x}/{y}.pbf"]}).to_utf8_buffer())
	var tiles := Fx.town_tiles(CELL, "openmaptiles")
	for t in MapGeo.children(CELL):
		net._on_tile(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), tiles[t], t)
	for i in 300:
		if not got.is_empty():
			break
		await process_frame
	_ok(got.size() == 1 and got[0].kind == "real", "a real area loads through the seams and is baked on a worker")
	var urls := ""
	for s in net.sent:
		urls += s["url"] + "\n"
	_ok(urls.contains("/13/2468/4690.pbf") and urls.contains("/13/2469/4691.pbf"), "control: the would-be requests do name the tiles")
	_ok(MapStore.area(CELL) != null and MapStore.place() == CELL, "the area and the place are in the map folder")
	var d1: Dictionary = game.to_dict()
	d0.erase("saved_at")
	d1.erase("saved_at")
	_ok(JSON.stringify(d0) == JSON.stringify(d1), "choosing an area and loading it changes nothing in the game%s" % _diff(d0, d1))
	var after := _snapshot(game, log_from)
	for k in before:
		var c0 := _counts(before[k])
		var c1 := _counts(after[k])
		_ok(c0 == c1, "privacy: the cell and its tiles never reach the %s (%s -> %s)" % [k, str(c0), str(c1)])
	_ok(not after["log"].is_empty() and after["log"].contains("Baked in"), "control: the map did write to the log")
	var files_clean := true
	for f in DirAccess.get_files_at(MapStore.dir()):
		var raw := FileAccess.get_file_as_bytes(MapStore.dir().path_join(f))
		if _find(raw, "Sentinel".to_utf8_buffer()):
			files_clean = false
		if f.ends_with(".bin"):
			var fa := FileAccess.open_compressed(MapStore.dir().path_join(f), FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
			var text := var_to_str(bytes_to_var(fa.get_buffer(fa.get_length())))
			if not _clean_text(text):
				files_clean = false
	_ok(files_clean, "sentinel: no file in the map folder holds a planted name")
	# Another area changes nothing either, and moves the pins.
	var ids: Array = MapNet.MAP_PIN_SPOTS.keys()
	var p1: Dictionary = got[0].place_pins(ids, {}, 3) if not got.is_empty() else {}
	MapStore.set_place(OTHER)
	MapStore.put_area(OTHER, MapTownGen.made_up(3, 3))
	var d2: Dictionary = game.to_dict()
	d2.erase("saved_at")
	_ok(JSON.stringify(d0) == JSON.stringify(d2), "moving to another area changes nothing in the game%s" % _diff(d0, d2))
	_ok(MapStore.area(OTHER).place_pins(ids, {}, 3) != p1 and MapStore.area(OTHER).place_pins(ids, {}, 3).size() == p1.size(), "another area: the same pins in other places")
	MapStore.forget()
	_scrub_planted(glog)


func _scrub_planted(glog) -> void:
	## Risk 5 (TECH.md): whatever writes a line (an engine error about a
	## failed request or a cache file), the log and the problem report keep
	## no tile path, area file, search or coordinate. Planted lines, since a
	## test never sends a real request.
	var planted := [
		"ERROR: Request failed: https://tiles.example.invalid/planet/20260101_001001_pt/13/2468/4690.pbf",
		"ERROR: Cannot open file 'user://map/area_1234_2345.bin'.",
		"ERROR: Request failed: https://geocode.example.invalid/api?q=Sammerton&lat=47.3917&lon=8.5413&limit=8",
		"ERROR: Parse error near {\"lat\": 47.3917, \"lon\": 8.5413, \"q\": \"Sammerton\"}",
		"WARNING: tile 13/2469/4691 lat 47.3917 lon 8.5413 failed",
	]
	var from: int = glog._lines.size()
	var rep0: String = glog.report()
	for l in planted:
		glog.warn("map", l)
	var logged := "\n".join(glog._lines.slice(from))
	var rep: String = glog.report()
	var direct: String = glog.scrub("\n".join(planted))
	var leaks: Array = []
	for t in TOKENS + ["Sammerton", "47.39", "8.541"]:
		for pair in [["log", logged], ["scrub", direct]]:
			if String(pair[1]).contains(String(t)):
				leaks.append("%s in the %s" % [t, pair[0]])
		if rep.count(String(t)) > rep0.count(String(t)):
			leaks.append("%s in the report" % t)
	_ok(logged.contains("/z/x/y.pbf") and logged.contains("area_x_y") and logged.contains("q=..."), "control: the planted lines reach the log, scrubbed")
	_ok(leaks.is_empty(), "privacy: a planted tile path, area file, search and coordinates never reach the log or a report %s" % str(leaks))


func _diff(a: Dictionary, b: Dictionary) -> String:
	var keys := []
	for k in a:
		if JSON.stringify(a[k]) != JSON.stringify(b.get(k)):
			keys.append(k)
	return "" if keys.is_empty() else " (differs: %s)" % ", ".join(keys)


# ---- MapNet seams -----------------------------------------------------------

func _collect(net: MapNet) -> Dictionary:
	var ev := {"ready": [], "failed": [], "found": [], "search_failed": []}
	net.area_ready.connect(func(a): ev["ready"].append(a))
	net.area_failed.connect(func(w): ev["failed"].append(w))
	net.search_done.connect(func(r): ev["found"].append(r))
	net.search_failed.connect(func(w): ev["search_failed"].append(w))
	return ev


func _frames(n := 3) -> void:
	for i in n:
		await process_frame


func _seams() -> void:
	MapStore.forget()
	var ua := MapNet.user_agent()
	_ok(ua == "Sol-game/" + str(ProjectSettings.get_setting("application/config/version")) and not ua.contains("http") and not ua.contains("github") and not ua.contains("+") and not ua.contains("@"), "User-Agent is the game and its version only: no link, handle or email (%s)" % ua)
	_ok(MapNet.tests_running(), "a test suite is seen as one: no request can leave")
	_ok(MapNet.resolve_template("/tiles/osm-vector/{z}/{x}/{y}", "https://tiles.example.invalid/tiles/osm/tiles.json") == "https://tiles.example.invalid/tiles/osm-vector/{z}/{x}/{y}", "a relative TileJSON template joins the TileJSON host")
	_ok(MapNet.resolve_template("v2/{z}/{x}/{y}.pbf", "https://tiles.example.invalid/planet/tiles.json") == "https://tiles.example.invalid/planet/v2/{z}/{x}/{y}.pbf", "a path-relative template joins the TileJSON folder")
	_ok(MapNet.resolve_template("http://tiles.example.invalid/{z}/{x}/{y}", "https://x.example.invalid/") == "" and MapNet.resolve_template("https://tiles.example.invalid/{x}/{y}", "") == "", "plain http or a template without {z} is refused")
	_ok(MapNet.max_age(PackedStringArray(["cache-control: public, max-age=3600"])) == 3600.0 and MapNet.max_age(PackedStringArray()) == 3600.0 and MapNet.max_age(PackedStringArray(["Cache-Control: max-age=315360000"])) == 86400.0, "TileJSON max-age read and capped at a day")
	_ok(MapNet.backoff_until(429, PackedStringArray(["Retry-After: 120"]), 1000.0) == 1120.0 and MapNet.backoff_until(503, PackedStringArray(), 1000.0) == 1060.0 and MapNet.backoff_until(500, PackedStringArray(), 1000.0) == 0.0, "429 and 503 back off (Retry-After, else 60 s); others don't")
	_ok(not MapNet.search_ok(1500, 1000) and MapNet.search_ok(2000, 1000), "searches are 1 s apart")
	_ok(MapNet.search_url("Port Ellis").contains("q=Port%20Ellis") and MapNet.search_url("x").contains("layer=city"), "search asks for towns and cities only")

	# The happy path: TileJSON, then 2 tiles at once, then the rest.
	var net := _net()
	net.capture = true
	var ev := _collect(net)
	net.load_area(OTHER)
	_ok(net.sent.size() == 1 and net.sent[0]["kind"] == "tilejson" and net.sent[0]["url"] == MapNet.MAP_SOURCES[0]["tilejson"], "an uncached area asks for the first source's TileJSON")
	_ok(" ".join(net.sent[0]["headers"]).contains("User-Agent: Sol-game/"), "every request carries the User-Agent")
	net._on_tilejson(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), JSON.stringify({"tiles": ["/planet/v7/{z}/{x}/{y}.pbf"]}).to_utf8_buffer())
	var kids := MapGeo.children(OTHER)
	_ok(net.sent.size() == 3 and net.sent[1]["url"] == "https://tiles.openfreemap.org/planet/v7/13/%d/%d.pbf" % [kids[0].x, kids[0].y], "the tile URL comes from the TileJSON (relative, joined to its host)")
	_ok(net._inflight.size() == MapNet.MAP_PARALLEL, "at most %d tiles at once" % MapNet.MAP_PARALLEL)
	var tiles := Fx.town_tiles(OTHER, "openmaptiles")
	net._on_tile(HTTPRequest.RESULT_SUCCESS, 404, PackedStringArray(), PackedByteArray(), kids[0])
	_ok(net.sent.size() == 4 and net._inflight.size() == 2, "a 404 tile is an empty tile, and the next one starts")
	for i in range(1, 4):
		net._on_tile(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), tiles[kids[i]], kids[i])
	for i in 300:
		if not ev["ready"].is_empty():
			break
		await process_frame
	_ok(ev["ready"].size() == 1 and ev["failed"].is_empty() and net.sent.size() == 5, "all 4 tiles in: the area is baked and ready")
	_ok(MapStore.area(OTHER) != null, "the baked area is cached")
	# A cached TileJSON: the next uncached area goes straight to its tiles.
	net.sent.clear()
	net.load_area(Vector2i(1501, 1700))
	_ok(net.sent.size() == 2 and net.sent[0]["kind"] == "tile", "a fresh TileJSON is reused (no second TileJSON request)")
	# 429 with Retry-After: busy, and no request until it passes.
	net._on_tile(HTTPRequest.RESULT_SUCCESS, 429, PackedStringArray(["Retry-After: 120"]), PackedByteArray(), MapGeo.children(Vector2i(1501, 1700))[0])
	await _frames()
	_ok(ev["failed"] == ["busy"] and MapNet.busy_until > Time.get_unix_time_from_system() + 100.0, "429 with Retry-After: busy for its 120 s")
	net.sent.clear()
	net.load_area(Vector2i(1502, 1700))
	await _frames()
	_ok(net.sent.is_empty() and ev["failed"] == ["busy", "busy"], "while busy nothing is sent")
	MapNet.busy_until = 0.0
	# A body over MAP_TILE_MAX is refused.
	ev["failed"].clear()
	net.load_area(Vector2i(1503, 1700))
	var huge := PackedByteArray()
	huge.resize(3 * 1024 * 1024)
	net._on_tile(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), huge, MapGeo.children(Vector2i(1503, 1700))[0])
	await _frames()
	_ok(ev["failed"] == ["bad"], "a 3 MB tile is refused")
	ev["failed"].clear()
	net.load_area(Vector2i(1503, 1700))
	net._on_tile(HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED, 0, PackedStringArray(), PackedByteArray(), MapGeo.children(Vector2i(1503, 1700))[0])
	await _frames()
	_ok(ev["failed"] == ["bad"], "the engine's own size limit is refused too")

	# The fallback: the first source fails, the second takes over.
	MapStore.forget()
	var fb := _net()
	fb.capture = true
	var ev2 := _collect(fb)
	_ok(fb.privacy_line().contains("from OpenFreeMap and search from VersaTiles") and fb.credit() == MapNet.MAP_SOURCES[0]["credit"], "the privacy line and credit name the source in use")
	fb.load_area(OTHER)
	fb._on_tilejson(HTTPRequest.RESULT_SUCCESS, 500, PackedStringArray(), PackedByteArray())
	_ok(fb.source == 1 and fb.sent.size() == 2 and fb.sent[1]["url"] == MapNet.MAP_SOURCES[1]["tilejson"], "a failing first source hands over to the second")
	_ok(fb.privacy_line().contains("from VersaTiles and search") and fb.credit() == MapNet.MAP_SOURCES[1]["credit"], "...and the privacy line and credit follow it")
	fb._on_tilejson(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), JSON.stringify({"tiles": ["/tiles/osm-vector/{z}/{x}/{y}"]}).to_utf8_buffer())
	_ok(fb.sent.size() == 4 and String(fb.sent[2]["url"]).begins_with("https://tiles.versatiles.org/tiles/osm-vector/13/"), "the second source's relative template is used")
	var sbt := Fx.town_tiles(OTHER, "shortbread")
	for t in MapGeo.children(OTHER):
		fb._on_tile(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), sbt[t], t)
	for i in 300:
		if not ev2["ready"].is_empty():
			break
		await process_frame
	_ok(ev2["ready"].size() == 1 and ev2["ready"][0].tris["building"].size() > 0, "the second source's Shortbread tiles bake into an area")
	# Both fail: area_failed, and the next try starts from the first again.
	MapStore.forget()
	fb.load_area(Vector2i(1600, 1600))
	fb._on_tilejson(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray())
	await _frames()
	_ok(ev2["failed"] == ["offline"] and fb.source == 0, "both sources down: area_failed(\"offline\"), back to the first source")
	# Every tile empty (404) from both sources: nothing is cached as the area.
	MapStore.forget()
	var em := _net()
	em.capture = true
	var ev5 := _collect(em)
	var ecell := Vector2i(1610, 1610)
	em.load_area(ecell)
	em._on_tilejson(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), JSON.stringify({"tiles": ["https://tiles.example.invalid/{z}/{x}/{y}.pbf"]}).to_utf8_buffer())
	for t in MapGeo.children(ecell):
		em._on_tile(HTTPRequest.RESULT_SUCCESS, 404, PackedStringArray(), PackedByteArray(), t)
	for i in 300:
		if em.source == 1 or not ev5["failed"].is_empty():
			break
		await process_frame
	_ok(em.source == 1 and MapStore.area(ecell) == null and MapStore.tilejson("ofm", Time.get_unix_time_from_system()) == "", "four empty tiles: not kept, the first source's TileJSON dropped, the second source tried")
	em._on_tilejson(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), JSON.stringify({"tiles": ["https://tiles.example.invalid/{z}/{x}/{y}"]}).to_utf8_buffer())
	for t in MapGeo.children(ecell):
		em._on_tile(HTTPRequest.RESULT_SUCCESS, 404, PackedStringArray(), PackedByteArray(), t)
	for i in 300:
		if not ev5["failed"].is_empty():
			break
		await process_frame
	_ok(ev5["failed"] == ["bad"] and ev5["ready"].is_empty() and MapStore.area(ecell) == null, "empty from both sources: area_failed(\"bad\"), nothing cached")

	# Search.
	var s := _net()
	s.capture = true
	var ev3 := _collect(s)
	s.search("  ")
	s.search("Port Ellis")
	s.search("Port Ellis")
	_ok(s.sent.size() == 1 and s.sent[0]["kind"] == "search", "one search per press, never while one is in flight")
	var geo := {"type": "FeatureCollection", "features": [
		{"geometry": {"type": "Point", "coordinates": [1.5, 2.5]}, "properties": {"name": "Port Ellis", "country": "Nowhere"}},
		{"geometry": {"type": "Point", "coordinates": [-3.25, 4.75]}, "properties": {"name": "Saltmarsh"}},
		{"properties": {"name": "No place"}}]}
	s._on_search(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), JSON.stringify(geo).to_utf8_buffer())
	var found: Array = ev3["found"][0] if not ev3["found"].is_empty() else []
	_ok(found.size() == 2 and found[0]["label"] == "Port Ellis, Nowhere" and (found[0]["p"] as Vector2).is_equal_approx(MapGeo.lonlat_to_world(1.5, 2.5)), "search results: labels and world positions (a result without a place is skipped)")
	_ok(MapNet.search_name() == "VersaTiles", "the first search answered: VersaTiles is named")
	# The backup: VersaTiles busy (429), the same press asks Photon once.
	s.sent.clear()
	s._search_ms = -100000
	s.search("Saltmarsh")
	s._on_search(HTTPRequest.RESULT_SUCCESS, 429, PackedStringArray(["Retry-After: 30"]), PackedByteArray())
	_ok(s.sent.size() == 2 and String(s.sent[1]["url"]).begins_with("https://photon.komoot.io/api/?q=Saltmarsh") and String(s.sent[1]["url"]).contains("layer=city") and ev3["search_failed"].is_empty(), "VersaTiles busy: the same press asks Photon once, for towns and cities")
	_ok(float(MapNet.search_busy.get("vt", 0.0)) > Time.get_unix_time_from_system() + 20.0 and MapNet.busy_until == 0.0, "the 429 backs off VersaTiles' search only, not the map tiles")
	_ok(not String(s.sent[1]["url"]).contains("lat=") and not String(s.sent[1]["url"]).contains("lon="), "no location bias is sent")
	s._on_search(HTTPRequest.RESULT_SUCCESS, 500, PackedStringArray(), PackedByteArray())
	_ok(ev3["search_failed"] == ["bad"] and s.sent.size() == 2, "Photon fails too: the press ends there (one try each)")
	# While VersaTiles backs off, the next press goes straight to Photon.
	s._search_ms = -100000
	s.sent.clear()
	s.search("Saltmarsh")
	_ok(s.sent.size() == 1 and String(s.sent[0]["url"]).begins_with("https://photon.komoot.io/"), "VersaTiles backing off: the next press asks Photon")
	s._on_search(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), _photon_body())
	_ok(ev3["found"].size() == 2 and (ev3["found"][1] as Array).size() == 2 and MapNet.search_name() == "Photon" and s.privacy_line().contains("search from Photon"), "Photon's answer is used, and the privacy line names Photon")
	# Both back off: nothing is sent, the press says busy.
	MapNet.search_busy["photon"] = Time.get_unix_time_from_system() + 60.0
	s._search_ms = -100000
	s.sent.clear()
	s.search("Saltmarsh")
	await _frames()
	_ok(s.sent.is_empty() and ev3["search_failed"] == ["bad", "busy"], "both searches backing off: nothing sent, busy")
	# A timeout or a broken body on the first: Photon once.
	MapNet.search_busy = {}
	s._search_ms = -100000
	s.sent.clear()
	s.search("Saltmarsh")
	s._on_search(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), "<html>".to_utf8_buffer())
	_ok(s.sent.size() == 2 and String(s.sent[1]["url"]).contains("photon"), "a broken answer from the first: Photon is asked")
	s._on_search(HTTPRequest.RESULT_TIMEOUT, 0, PackedStringArray(), PackedByteArray())
	_ok(ev3["search_failed"].back() == "offline" and s.sent.size() == 2, "...and its timeout ends the press as offline")
	MapNet.search_used = 0
	# Photon's own shape: towns and cities kept, streets and addresses dropped.
	var ph := MapNet.parse_search(_photon_body())
	_ok(ph.size() == 2 and ph[0]["label"] == "Northbridge, Nowhereland" and ph[1]["label"] == "Eastmere, Farshire" and (ph[0]["p"] as Vector2).is_equal_approx(MapGeo.lonlat_to_world(-32.5, 20.25)), "Photon results parse to the same shape (labels and world positions)")
	MapNet.busy_until = MapNet.backoff_until(429, PackedStringArray(), Time.get_unix_time_from_system())   # the tiles were refused
	var again := _net()
	var ev4 := _collect(again)
	again.capture = true
	again.load_area(Vector2i(1801, 1801))
	await _frames()
	_ok(ev4["failed"] == ["busy"] and again.sent.is_empty(), "the back-off holds for a new MapNet too (the page reopened)")
	MapNet.busy_until = 0.0
	MapNet.search_busy = {}
	_ok(MapNet.parse_search("not json".to_utf8_buffer()).is_empty() and MapNet.parse_search(JSON.stringify([{"lat": 1, "lon": 2, "display_name": "Brakewater"}]).to_utf8_buffer()).size() == 1, "search: bad bodies give nothing, a plain list works too")
	MapStore.forget()


func _photon_body() -> PackedByteArray:
	## Photon's answer shape, with made-up places: a town, a city, a street
	## and an address (the last two must be dropped).
	var b := {"type": "FeatureCollection", "features": [
		{"type": "Feature", "geometry": {"type": "Point", "coordinates": [-32.5, 20.25]},
			"properties": {"osm_type": "N", "osm_key": "place", "osm_value": "town", "type": "city", "name": "Northbridge", "country": "Nowhereland", "countrycode": "XX"}},
		{"type": "Feature", "geometry": {"type": "Point", "coordinates": [-31.75, 21.5]},
			"properties": {"osm_key": "highway", "osm_value": "residential", "type": "street", "name": "Northbridge Road", "country": "Nowhereland"}},
		{"type": "Feature", "geometry": {"type": "Point", "coordinates": [-33.25, 19.75]},
			"properties": {"osm_key": "place", "osm_value": "house", "type": "house", "name": "Northbridge Farm", "street": "Mill Lane", "housenumber": "9"}},
		{"type": "Feature", "geometry": {"type": "Point", "coordinates": [-35.5, 15.25]},
			"properties": {"osm_key": "place", "osm_value": "city", "type": "city", "name": "Eastmere", "state": "Farshire", "country": "Nowhereland"}}]}
	return JSON.stringify(b).to_utf8_buffer()


func _offline() -> void:
	MapStore.forget()
	var net := _net()
	net.offline = true
	var ev := _collect(net)
	net.load_area(Vector2i(1700, 1700))
	net.search("Port Ellis")
	await _frames()
	_ok(ev["failed"] == ["offline"] and ev["search_failed"] == ["offline"] and net.sent.is_empty(), "offline: area_failed(\"offline\") and search fails at once, nothing sent")
	MapStore.put_area(Vector2i(1700, 1700), MapTownGen.made_up(2, 2))
	net.load_area(Vector2i(1700, 1700))
	await _frames()
	_ok(ev["ready"].size() == 1, "offline: a cached area still opens")
	MapStore.forget()


func _speed() -> void:
	var tiles := Fx.synthetic_pois(OTHER, 20000)
	var t0 := Time.get_ticks_msec()
	var a := MapArea.from_tiles(tiles, "openmaptiles")
	var pins := a.place_pins(MapNet.MAP_PIN_SPOTS.keys(), {}, 1)
	var ms := Time.get_ticks_msec() - t0
	_ok(ms < 1500 and pins.size() == MapNet.MAP_PIN_SPOTS.size(), "baking 20,000 pois and placing pins takes %d ms (under 1,500)" % ms)
	t0 = Time.get_ticks_msec()
	MapTownGen.made_up(77, 0)
	print("NOTE  the made-up town builds in %d ms" % (Time.get_ticks_msec() - t0))
