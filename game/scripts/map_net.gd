class_name MapNet
extends Node
## The town map's network (1.8). Not an autoload: MapPage (and the picker)
## own one while open. Nothing goes out until the player taps "Choose my
## area" or opens a real area that isn't cached.
##
## load_area(cell): the cache first; then the source's TileJSON (cached for
## its max-age), then the cell's 4 zoom-13 tiles, MAP_PARALLEL at once, then
## a bake on a worker thread. A source that fails hands over to the next
## (OpenFreeMap, then VersaTiles); when both fail, area_failed and the page
## shows the made-up town. 429 and 503 back off (Retry-After, else 60 s).
## search(text): one request per press, at most one in flight, 1 s apart.
##
## Privacy: no URL, cell, tile or search text is ever logged or stored here
## (the one stored thing is the baked area, by MapStore, named by cell).
## Every GameLog line is literal text and %d counts (R21).
##
## Test seams, like Updater's: `offline` makes every request fail at once
## with "offline"; `capture` records the requests that would go out in
## `sent` instead of sending them; `requests` counts real HTTPRequest calls
## (the test suite checks 0); _on_tilejson, _on_tile and _on_search take
## fake answers.

# ---- TEMPORARY copy of the Data.MAP_* constants (TECH.md section 4) ------
# Helper A adds these to data.gd. When they land, delete this block and
# change every MapNet.MAP_* (map_*.gd, map_test.gd, map_fixture.gd) to
# Data.MAP_*. Keep the values and shapes the same.
const MAP_CELL_Z := 12
const MAP_TILE_Z := 13
const MAP_UA := "Sol-game/%s (+%s)"   # version from config, the repo URL Updater already uses
const MAP_SOURCES := [   # tried in order; base URLs only here, so switching is one line
	{"id": "ofm", "name": "OpenFreeMap", "tilejson": "https://tiles.openfreemap.org/planet", "schema": "openmaptiles", "credit": "© OpenMapTiles  © OpenStreetMap"},
	{"id": "vt", "name": "VersaTiles", "tilejson": "https://tiles.versatiles.org/tiles/osm/tiles.json", "schema": "shortbread", "credit": "© OpenStreetMap"},
]
const MAP_SEARCH_NAME := "VersaTiles"
const MAP_SEARCH := "https://geocode.versatiles.org/api"   # ?q=&limit=8&layer=city (towns and cities only)
# Per schema: "layers" = the layers read and, per layer, the only keys whose
# values are read ([c, s]; an Array slot means the first key present);
# "kinds" = our kind -> [[layer, [classes]], ...] ([] classes = all).
# Checked against the published schema docs (openmaptiles.org/schema,
# shortbread-tiles.org/schema/1.0). Shortbread has buildings and pois only
# from zoom 14, so on the fallback source (zoom 13 tiles) pins sit on road
# midpoints and the grid.
const MAP_SCHEMA := {
	"openmaptiles": {
		"layers": {"water": ["class"], "park": ["class"], "landcover": ["class"], "landuse": ["class"],
			"building": [], "transportation": ["class", "brunnel"], "poi": ["class", "subclass"]},
		"kinds": {
			"water": [["water", []]],
			"park": [["park", []], ["landcover", ["grass", "wood"]]],
			"land": [["landuse", ["residential", "commercial", "retail", "industrial"]]],
			"building": [["building", []]],
			"road_major": [["transportation", ["motorway", "trunk", "primary", "secondary"]]],
			"road_minor": [["transportation", ["tertiary", "minor", "service"]]],
			"poi": [["poi", []]],
		},
	},
	"shortbread": {
		"layers": {"ocean": [], "water_polygons": ["kind"], "land": ["kind"], "buildings": [], "streets": ["kind", "tunnel"],
			"pois": [["amenity", "shop", "tourism", "leisure", "office"]]},
		"kinds": {
			"water": [["ocean", []], ["water_polygons", []]],
			"park": [["land", ["park", "grass", "garden", "recreation_ground", "village_green", "meadow", "forest"]]],
			"land": [["land", ["residential", "commercial", "retail", "industrial"]]],
			"building": [["buildings", []]],
			"road_major": [["streets", ["motorway", "trunk", "primary", "secondary"]]],
			"road_minor": [["streets", ["tertiary", "residential", "unclassified", "living_street", "service", "pedestrian"]]],
			"poi": [["pois", []]],
		},
	},
}
# One per company id, in placing order (the 17, then the Casino and the
# Frontier, so they never move the others). [] means a building.
const MAP_PIN_SPOTS := {
	"shop": ["shop", "grocery", "supermarket", "convenience", "clothing_store", "clothes"],
	"food": ["fast_food", "restaurant", "cafe"],
	"taxi": ["taxi", "fuel"],
	"shipping": ["harbor", "marina", "ferry_terminal"],
	"factory": [],
	"construction": [],
	"dealer": ["car"],
	"gym": ["fitness", "fitness_centre", "sports_centre"],
	"it": ["office", "computer", "electronics"],
	"hotel": ["lodging", "hotel", "hostel", "guest_house", "motel"],
	"tv": [],
	"bank": ["bank"],
	"sports": ["stadium", "pitch"],
	"mining": [],
	"oil": ["fuel"],
	"airline": ["aerodrome", "airport"],
	"space": [],
	"gaming": ["casino"],
	"fusion": [],
	"orbital": [],
}
const MAP_PIN_GAP := 0.04
const MAP_CACHE_AREAS := 2
const MAP_CACHE_MAX := 4 * 1024 * 1024   # bytes in MapStore.dir(), all files
const MAP_PICKER_MEM := 64
const MAP_PARALLEL := 2                  # OpenFreeMap allows 4
const MAP_TIMEOUT_S := 15.0
const MAP_TILE_MAX := 2 * 1024 * 1024   # a bigger body is refused
const MAP_ZOOM := [0.8, 4.0]             # view scale range: the cell fits the view at 1.0
# ---- end of the temporary copy -------------------------------------------

const BACKOFF_S := 60.0
const SEARCH_GAP_MS := 1000
const TJ_AGE_DEFAULT := 3600.0

signal area_ready(area: MapArea)
signal area_failed(why: String)        # "offline" | "busy" | "bad" (no URL, no cell, ever)
signal search_done(results: Array)     # [{label: String, p: Vector2 world}] memory only
signal search_failed(why: String)      # "offline" | "busy" | "bad"

var offline := false     # tests: every request fails at once with "offline"
var capture := false     # tests: record would-be requests in `sent`, send nothing
var sent: Array = []     # [{kind, url, headers}] in capture mode (memory only)
var requests := 0        # real HTTPRequest.request() calls
var source := 0          # MAP_SOURCES index in use
static var busy_until := 0.0   # unix time: no request before this (shared, so reopening the page keeps it)

var _cell := Vector2i(-1, -1)
var _loading := false
var _template := ""
var _queue: Array = []
var _inflight := {}      # tile -> true
var _tiles := {}         # tile -> bytes
var _task := -1
var _searching := false
var _search_ms := -100000


# ---- pure helpers (tests call these) --------------------------------------

static func user_agent() -> String:
	var v := str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	var page: String = load("res://scripts/updater.gd").RELEASE_PAGE
	return MAP_UA % [v, page.get_slice("/releases", 0)]


static func headers() -> PackedStringArray:
	## Gzip is asked for by HTTPRequest itself (accept_gzip). Never no-cache.
	return PackedStringArray(["User-Agent: " + user_agent()])


static func backoff_until(code: int, hdrs: PackedStringArray, now: float) -> float:
	## 429 or 503: when to ask again (unix time), from Retry-After or 60 s,
	## at most an hour. 0 for any other answer.
	if code != 429 and code != 503:
		return 0.0
	var wait := BACKOFF_S
	for h in hdrs:
		var i := h.find(":")
		if i > 0 and h.substr(0, i).strip_edges().to_lower() == "retry-after":
			var v := h.substr(i + 1).strip_edges()
			if v.is_valid_int():
				wait = clampf(float(v.to_int()), 1.0, 3600.0)
	return now + wait


static func search_ok(now_ms: int, last_ms: int) -> bool:
	return now_ms - last_ms >= SEARCH_GAP_MS


static func max_age(hdrs: PackedStringArray) -> float:
	## Cache-Control max-age in seconds (default an hour, at most a day).
	for h in hdrs:
		var i := h.find(":")
		if i > 0 and h.substr(0, i).strip_edges().to_lower() == "cache-control":
			for part in h.substr(i + 1).split(","):
				var p := part.strip_edges().to_lower()
				if p.begins_with("max-age="):
					var v := p.trim_prefix("max-age=")
					if v.is_valid_int():
						return clampf(float(v.to_int()), 60.0, 86400.0)
	return TJ_AGE_DEFAULT


static func resolve_template(t: String, base: String) -> String:
	## The tile URL template from a TileJSON, made absolute against the
	## TileJSON's own URL. "" unless it is https with {z}, {x} and {y}.
	var out := t.strip_edges()
	if out.begins_with("/"):
		var host_end := base.find("/", base.find("://") + 3)
		out = (base if host_end < 0 else base.substr(0, host_end)) + out
	elif not out.contains("://"):
		out = base.substr(0, base.rfind("/") + 1) + out
	if not out.begins_with("https://") or not (out.contains("{z}") and out.contains("{x}") and out.contains("{y}")):
		return ""
	return out


static func tile_url(template: String, tile: Vector2i) -> String:
	return template.replace("{z}", str(MAP_TILE_Z)).replace("{x}", str(tile.x)).replace("{y}", str(tile.y))


static func search_url(text: String) -> String:
	return MAP_SEARCH + "?q=" + text.uri_encode() + "&limit=8&layer=city"


static func parse_search(body: PackedByteArray) -> Array:
	## [{label, p (world 0..1)}], at most 8. GeoJSON features or a plain list.
	var j := JSON.new()
	if j.parse(body.get_string_from_utf8()) != OK:
		return []
	var items: Array = []
	if j.data is Dictionary and j.data.get("features") is Array:
		items = j.data["features"]
	elif j.data is Array:
		items = j.data
	var out := []
	for it in items:
		if not it is Dictionary or out.size() >= 8:
			continue
		var lon = null
		var lat = null
		var props: Dictionary = it.get("properties", it) if it.get("properties", it) is Dictionary else {}
		var geo = it.get("geometry")
		if geo is Dictionary and geo.get("coordinates") is Array and geo["coordinates"].size() >= 2:
			lon = geo["coordinates"][0]
			lat = geo["coordinates"][1]
		elif it.has("lon") and it.has("lat"):
			lon = str(it["lon"]).to_float()
			lat = str(it["lat"]).to_float()
		if not (lon is float or lon is int) or not (lat is float or lat is int):
			continue
		var label := ""
		for k in ["label", "display_name", "name"]:
			if props.get(k) is String and props[k] != "":
				label = props[k]
				break
		for k in ["state", "county", "country"]:
			if props.get(k) is String and props[k] != "" and label != "" and not label.contains(props[k]):
				label += ", " + props[k]
				break
		if label == "":
			continue
		out.append({"label": label.left(80), "p": MapGeo.lonlat_to_world(float(lon), float(lat))})
	return out


func source_info() -> Dictionary:
	return MAP_SOURCES[clampi(source, 0, MAP_SOURCES.size() - 1)]


func credit() -> String:
	return source_info()["credit"]


func privacy_line() -> String:
	## Built from the source in use, never typed out.
	return "Map pictures come from %s and search from %s. They see your internet address and the area you look at. Sol keeps only a rough square on this device, never in backups or problem reports." % [source_info()["name"], MAP_SEARCH_NAME]


# ---- sending ---------------------------------------------------------------

func _send(kind: String, url: String, cb: Callable) -> bool:
	## The one place a request goes out.
	if offline:
		return false
	if capture:
		sent.append({"kind": kind, "url": url, "headers": headers()})
		return true
	var req := HTTPRequest.new()
	req.timeout = MAP_TIMEOUT_S
	req.body_size_limit = MAP_TILE_MAX
	req.accept_gzip = true
	add_child(req)
	req.request_completed.connect(func(r: int, c: int, h: PackedStringArray, b: PackedByteArray):
		req.queue_free()
		cb.call(r, c, h, b))
	if req.request(url, headers()) != OK:
		req.queue_free()
		return false
	requests += 1
	return true


func _log(msg: String) -> void:
	## GameLog by path: this script is also compiled before the autoloads
	## exist (test scripts). Only literal text and %d counts reach it (R21).
	var gl := get_node_or_null("/root/GameLog")
	if gl != null:
		gl.info("map", msg)


func _now() -> float:
	return Time.get_unix_time_from_system()


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


# ---- areas -----------------------------------------------------------------

func loading() -> bool:
	return _loading


func load_area(cell: Vector2i) -> void:
	if not MapGeo.valid_cell(cell):
		_fail("bad")
		return
	var cached := MapStore.area(cell)
	if cached != null:
		_reset()
		area_ready.emit.call_deferred(cached)
		return
	if _loading and cell == _cell:
		return
	_reset()
	if _now() < busy_until:
		_fail("busy")
		return
	if offline:
		_fail("offline")
		return
	_cell = cell
	_loading = true
	_start_source()


func _start_source() -> void:
	var src := source_info()
	var t := MapStore.tilejson(src["id"], _now())
	if t != "":
		_template = t
		_fetch_tiles()
	elif not _send("tilejson", src["tilejson"], _on_tilejson):
		_fail("offline")


func _on_tilejson(result: int, code: int, hdrs: PackedStringArray, body: PackedByteArray) -> void:
	if not _loading:
		return
	if result == HTTPRequest.RESULT_SUCCESS and (code == 429 or code == 503):
		_busy(code, hdrs)
		return
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_next_source(result)
		return
	var j := JSON.new()
	var t := ""
	if body.size() <= MAP_TILE_MAX and j.parse(body.get_string_from_utf8()) == OK and j.data is Dictionary:
		var tiles = j.data.get("tiles")
		if tiles is Array and not tiles.is_empty() and tiles[0] is String:
			t = resolve_template(tiles[0], source_info()["tilejson"])
	if t == "":
		_next_source(result)
		return
	MapStore.put_tilejson(source_info()["id"], t, _now() + max_age(hdrs))
	_template = t
	_fetch_tiles()


func _fetch_tiles() -> void:
	_queue = MapGeo.children(_cell)
	_inflight = {}
	_tiles = {}
	_pump()


func _pump() -> void:
	while _loading and _inflight.size() < MAP_PARALLEL and not _queue.is_empty():
		var t: Vector2i = _queue.pop_front()
		_inflight[t] = true
		if not _send("tile", tile_url(_template, t), _on_tile.bind(t)):
			_fail("offline")
			return


func _on_tile(result: int, code: int, hdrs: PackedStringArray, body: PackedByteArray, tile := Vector2i(-1, -1)) -> void:
	if not _loading:
		return
	if tile == Vector2i(-1, -1) and not _inflight.is_empty():
		tile = _inflight.keys()[0]
	if not _inflight.has(tile):
		return
	_inflight.erase(tile)
	if result == HTTPRequest.RESULT_SUCCESS and (code == 429 or code == 503):
		_busy(code, hdrs)
		return
	if result == HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED or body.size() > MAP_TILE_MAX:
		_fail("bad")
		return
	if result == HTTPRequest.RESULT_SUCCESS and (code == 404 or code == 204):
		_tiles[tile] = PackedByteArray()   # an empty tile (open sea, say)
	elif result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_next_source(result)
		return
	else:
		_tiles[tile] = body
	if _tiles.size() == 4:
		_bake()
	else:
		_pump()


func _bake() -> void:
	var tiles := _tiles.duplicate()
	var schema: String = source_info()["schema"]
	var cell := _cell
	_task = WorkerThreadPool.add_task(_bake_task.bind(tiles, schema, cell))


func _bake_task(tiles: Dictionary, schema: String, cell: Vector2i) -> void:
	## On a worker thread: no node, no scene tree.
	var t0 := Time.get_ticks_msec()
	var a := MapArea.from_tiles(tiles, schema)
	_baked.call_deferred(a, cell, Time.get_ticks_msec() - t0)


func _baked(a: MapArea, cell: Vector2i, ms: int) -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	if not _loading or cell != _cell:
		return
	if a.triangle_count() == 0 and a.roads["major"].is_empty() and a.roads["minor"].is_empty():
		# Nothing at all (every tile empty or junk): never kept as the
		# player's area. The next source, or the made-up town.
		_next_source(HTTPRequest.RESULT_SUCCESS)
		return
	_loading = false
	MapStore.put_area(cell, a)
	_log("Baked in %d ms, %d triangles" % [ms, a.triangle_count()])
	area_ready.emit(a)


func _busy(code: int, hdrs: PackedStringArray) -> void:
	busy_until = backoff_until(code, hdrs, _now())
	_fail("busy")


func _next_source(result: int) -> void:
	## This source failed: the next one, or give up.
	var cell := _cell
	_reset()
	MapStore.drop_tilejson(source_info()["id"])
	if source + 1 < MAP_SOURCES.size():
		source += 1
		_cell = cell
		_loading = true
		_start_source()
		return
	source = 0
	_fail("bad" if result == HTTPRequest.RESULT_SUCCESS else "offline")


func _reset() -> void:
	for c in get_children():
		if c is HTTPRequest:
			c.cancel_request()
			c.queue_free()
	_loading = false
	_queue = []
	_inflight = {}
	_tiles = {}
	_template = ""


func _fail(why: String) -> void:
	_reset()
	_log("Map area not loaded")
	area_failed.emit.call_deferred(why)


# ---- search ----------------------------------------------------------------

func search(text: String) -> void:
	var q := text.strip_edges()
	if q == "" or q.length() > 80 or _searching:
		return
	var now := Time.get_ticks_msec()
	if not search_ok(now, _search_ms):
		return
	if _now() < busy_until:
		search_failed.emit.call_deferred("busy")
		return
	_search_ms = now
	if not _send("search", search_url(q), _on_search):
		search_failed.emit.call_deferred("offline")
		return
	_searching = true


func _on_search(result: int, code: int, hdrs: PackedStringArray, body: PackedByteArray) -> void:
	_searching = false
	if result == HTTPRequest.RESULT_SUCCESS and (code == 429 or code == 503):
		busy_until = backoff_until(code, hdrs, _now())
		search_failed.emit("busy")
		return
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		search_failed.emit("offline" if result != HTTPRequest.RESULT_SUCCESS else "bad")
		return
	search_done.emit(parse_search(body))
