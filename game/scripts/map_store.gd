class_name MapStore
## The town map's own files (1.8), never the save. Static only.
##   place.json        {"v": 1, "z": 12, "x": int, "y": int}: the player's rough square
##   area_<x>_<y>.bin  a baked MapArea (zstd), at most MAP_CACHE_AREAS of them
##   index.json        {"areas": [[x, y], ...]}, oldest first
##   tilejson_<id>.json the tile URL template and when it goes stale
## Files are named by cell, never by tile, so the folder can never hold
## anything finer than the cell. On Android the folder is under
## OS.get_cache_dir(), which Android's Auto Backup always leaves out (the
## save folder user:// is backed up), so the area never reaches the phone's
## cloud backup. Elsewhere it is user://map. Nothing here is ever logged.

static var android_like := false   # tests: take the Android branch of dir()
static var dir_override := ""      # tests: a folder of their own


static func dir() -> String:
	if dir_override != "":
		return dir_override
	if android_like or OS.get_name() == "Android":
		return OS.get_cache_dir().path_join("sol_map")
	return "user://map"


static func _path(f: String) -> String:
	return dir().path_join(f)


static func _ensure() -> bool:
	return DirAccess.make_dir_recursive_absolute(dir()) == OK


static func _read_json(f: String) -> Variant:
	var fa := FileAccess.open(_path(f), FileAccess.READ)
	if fa == null:
		return null
	var j := JSON.new()
	if j.parse(fa.get_as_text()) != OK:
		return null
	return j.data


static func _write_json(f: String, d: Variant) -> bool:
	if not _ensure():
		return false
	var fa := FileAccess.open(_path(f), FileAccess.WRITE)
	if fa == null:
		return false
	fa.store_string(JSON.stringify(d))
	return true


# ---- the place ------------------------------------------------------------

static func place() -> Variant:
	## The chosen cell (Vector2i), or null.
	var d = _read_json("place.json")
	if not d is Dictionary or int(d.get("v", 0)) != 1 or int(d.get("z", -1)) != MapNet.MAP_CELL_Z:
		return null
	if not (d.get("x") is float or d.get("x") is int) or not (d.get("y") is float or d.get("y") is int):
		return null
	var c := Vector2i(int(d["x"]), int(d["y"]))
	return c if MapGeo.valid_cell(c) else null


static func set_place(cell: Vector2i) -> void:
	if not MapGeo.valid_cell(cell):
		return
	_write_json("place.json", {"v": 1, "z": MapNet.MAP_CELL_Z, "x": cell.x, "y": cell.y})


# ---- baked areas ------------------------------------------------------------

static func _area_file(cell: Vector2i) -> String:
	return "area_%d_%d.bin" % [cell.x, cell.y]


static func _index() -> Array:
	var d = _read_json("index.json")
	var out: Array = []
	if d is Dictionary and d.get("areas") is Array:
		for e in d["areas"]:
			if e is Array and e.size() == 2:
				out.append(Vector2i(int(e[0]), int(e[1])))
	return out


static func _put_index(cells: Array) -> void:
	var raw := []
	for c in cells:
		raw.append([c.x, c.y])
	_write_json("index.json", {"areas": raw})


static func area(cell: Vector2i) -> MapArea:
	## The cached baked area, or null. A hit becomes the newest.
	var p := _path(_area_file(cell))
	if not FileAccess.file_exists(p):
		return null
	var fa := FileAccess.open_compressed(p, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if fa == null:
		return null
	var a := MapArea.from_bytes(fa.get_buffer(fa.get_length()))
	fa.close()
	if a == null:
		DirAccess.remove_absolute(p)
		return null
	var idx := _index()
	idx.erase(cell)
	idx.append(cell)
	_put_index(idx)
	return a


static func put_area(cell: Vector2i, a: MapArea) -> void:
	## Keeps at most MAP_CACHE_AREAS areas and MAP_CACHE_MAX bytes in all,
	## dropping the oldest first. An area too big on its own isn't kept.
	if a == null or not MapGeo.valid_cell(cell) or not _ensure():
		return
	var p := _path(_area_file(cell))
	var fa := FileAccess.open_compressed(p, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if fa == null:
		return
	fa.store_buffer(a.to_bytes())
	fa.close()
	var idx := _index()
	idx.erase(cell)
	idx.append(cell)
	# Files left over without an index entry are oldest of all.
	for f in DirAccess.get_files_at(dir()):
		if f.begins_with("area_") and f.ends_with(".bin"):
			var parts := f.trim_prefix("area_").trim_suffix(".bin").split("_")
			if parts.size() == 2:
				var c := Vector2i(parts[0].to_int(), parts[1].to_int())
				if not idx.has(c):
					idx.insert(0, c)
	while idx.size() > MapNet.MAP_CACHE_AREAS or (idx.size() > 0 and bytes_used() > MapNet.MAP_CACHE_MAX):
		var old: Vector2i = idx.pop_front()
		DirAccess.remove_absolute(_path(_area_file(old)))
	_put_index(idx)


# ---- TileJSON -------------------------------------------------------------

static func tilejson(id: String, now: float) -> String:
	## The cached tile URL template of a source, or "" when missing or stale.
	var d = _read_json("tilejson_%s.json" % id.validate_filename())
	if not d is Dictionary or float(d.get("until", 0.0)) <= now:
		return ""
	return String(d.get("t", ""))


static func put_tilejson(id: String, template: String, until: float) -> void:
	_write_json("tilejson_%s.json" % id.validate_filename(), {"t": template, "until": until})


static func drop_tilejson(id: String) -> void:
	## A source whose tiles failed: ask for its TileJSON afresh next time.
	var p := _path("tilejson_%s.json" % id.validate_filename())
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(p)


# ---- all of it ------------------------------------------------------------

static func forget() -> void:
	## The place, every area and the TileJSON: all gone.
	if not DirAccess.dir_exists_absolute(dir()):
		return
	for f in DirAccess.get_files_at(dir()):
		DirAccess.remove_absolute(_path(f))


static func bytes_used() -> int:
	if not DirAccess.dir_exists_absolute(dir()):
		return 0
	var n := 0
	for f in DirAccess.get_files_at(dir()):
		var fa := FileAccess.open(_path(f), FileAccess.READ)
		if fa != null:
			n += fa.get_length()
	return n
