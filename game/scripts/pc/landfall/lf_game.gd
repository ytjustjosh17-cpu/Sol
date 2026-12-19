class_name LfGame
extends RefCounted
## Landfall's screens talk to Game (and read Data) only through here (1.12).
## The engine, the level system and the screens were built side by side; each
## call looks the method up once in Game's script and falls back (a default
## answer) when it isn't there yet, so the screens run against the older
## Game and against the full contract (docs/PLAN_1.12.md, api_1_12). Once
## everything is merged every `LfGame.call_g("lf_x", ...)` can become a
## plain `Game.lf_x(...)` and this file can go. (R20 forbids has_method on
## the autoloads; this reads the script's method list instead.)

const FALLBACK_UNLOCKS := {"port": 2, "factory": 4, "continent": 3, "river": 6, "team": 8, "bombard": 10, "daily": 5}

static var _info := {}
static var _dconsts := {}


static func _methods() -> Dictionary:
	if _info.is_empty():
		for m in Game.get_script().get_script_method_list():
			_info[String(m["name"])] = m
	return _info


static func has(m: String) -> bool:
	return _methods().has(m)


static func call_g(m: String, args: Array = [], fallback = null):
	## Game.<m>(args): extra args an older Game doesn't take are dropped;
	## `fallback` when Game has no such method.
	var info = _methods().get(m)
	if info == null:
		return fallback
	var n: int = (info["args"] as Array).size()
	return Game.callv(m, args.slice(0, n) if args.size() > n else args)


static func dconst(name: String, fallback = null):
	## A constant of Data by name (Data.LF_UNLOCKS), the fallback if absent.
	if _dconsts.is_empty():
		var gs: GDScript = Data
		_dconsts = gs.get_script_constant_map()
	return _dconsts.get(name, fallback)


static func level() -> int:
	return int(call_g("lf_level", [], 1))


static func unlock_level(id: String) -> int:
	## The Landfall level that unlocks `id` (0: nothing to unlock).
	if has("lf_unlock_level"):
		return int(call_g("lf_unlock_level", [id], 0))
	var t: Dictionary = dconst("LF_UNLOCKS", FALLBACK_UNLOCKS)
	return int(t.get(id, 0))


static func unlocked(id: String) -> bool:
	if has("lf_unlocked"):
		return bool(call_g("lf_unlocked", [id], true))
	return level() >= unlock_level(id)


static func look() -> Dictionary:
	return call_g("lf_look", [], {"border": "sun", "pattern": "none", "flag": "none", "title": "none"})


static func looks() -> Dictionary:
	## Data.LF_LOOKS: {slot: [{id, name, lvl}]}, or the screen's own list.
	var d: Dictionary = dconst("LF_LOOKS", {})
	if not d.is_empty():
		return d
	var out := {"border": [], "pattern": [], "flag": [], "title": []}
	var lv := {"sun": 1, "ember": 3, "gold": 6, "ice": 9, "moss": 13, "sand": 17, "rose": 22, "steel": 28}
	for id in LfLook.BORDERS:
		out["border"].append({"id": id, "name": LfLook.BORDER_NAMES[id], "lvl": lv.get(id, 1)})
	var pl := {"none": 1, "stripes": 5, "dots": 12, "checks": 20}
	for id in LfLook.PATTERNS:
		out["pattern"].append({"id": id, "name": LfLook.PATTERN_NAMES[id], "lvl": pl.get(id, 1)})
	var fl := {"none": 1, "pennant": 4, "banner": 10, "ring": 16, "star": 24, "chevron": 32}
	for id in LfLook.FLAGS:
		out["flag"].append({"id": id, "name": LfLook.FLAG_NAMES[id], "lvl": fl.get(id, 1)})
	var tl := {"none": 1, "settler": 2, "pioneer": 8, "warden": 15, "admiral": 30, "marshal": 50, "sovereign": 80}
	for id in LfLook.TITLE_NAMES:
		out["title"].append({"id": id, "name": LfLook.TITLE_NAMES[id], "lvl": tl.get(id, 1)})
	return out


static func title_name(id: String) -> String:
	## "" for no title.
	if id == "" or id == "none":
		return ""
	for e in looks().get("title", []):
		if String(e.get("id", "")) == id:
			return String(e.get("name", ""))
	return String(LfLook.TITLE_NAMES.get(id, ""))
