class_name PcApi
extends RefCounted
## The one door from the PC shell (Helios OS) to the game: every screen under
## scripts/pc/ reads and buys through here, never through Game or Data
## directly, so the names in the 1.7 API contract live in one place.
##
## Live: once game_state.gd and data.gd have the PC (Game.pc is a Dictionary),
## every call goes to Game and Data.
## STUB: until then (helper A's work is merged), the calls below fall back to
## small local data kept in memory only. Stubs never touch cash or the save.
## Everything between the "STUB" markers is deleted after the merge, and the
## live calls can then become plain Game.x() calls.

const FALLBACK_OS := "Helios OS"   # STUB: Data.OS_NAME once it exists

## Signals for the shell. Live, Game's pc_changed and app_installed_sig are
## passed on; in stub mode they fire from here.
class Hub:
	extends RefCounted
	signal pc_changed
	signal app_installed(id: String)

static var _hub: Hub = null


static func hub() -> Hub:
	if _hub == null:
		_hub = Hub.new()
		if live():
			if Game.has_signal("pc_changed"):
				Game.connect("pc_changed", func(): _hub.pc_changed.emit())
			if Game.has_signal("app_installed_sig"):
				Game.connect("app_installed_sig", func(id: String): _hub.app_installed.emit(id))
	return _hub


static func live() -> bool:
	## True once the game has the PC (helper A's save field).
	return Game.get("pc") is Dictionary


static func _g(fn: String, args: Array = []) -> Variant:
	return Game.callv(fn, args)


static func _data(key: String, fallback: Variant) -> Variant:
	var m: Dictionary = (load("res://scripts/data.gd") as Script).get_script_constant_map()
	return m.get(key, fallback)


# ---- reading ------------------------------------------------------------------

static func os_name() -> String:
	return String(_data("OS_NAME", FALLBACK_OS))


static func owned() -> bool:
	return bool(_g("pc_owned")) if live() else true


static func apps() -> Array:
	## Data.PC_APPS, in order.
	return _data("PC_APPS", STUB_APPS) if live() else STUB_APPS


static func app(id: String) -> Dictionary:
	for a in apps():
		if String(a["id"]) == id:
			return a
	return {}


static func app_name(id: String) -> String:
	return String(app(id).get("name", id.capitalize()))


static func installed(id: String) -> bool:
	if live():
		return bool(_g("app_installed", [id]))
	_stub_tick()
	return bool(app(id).get("builtin", false)) or _stub["apps"].has(id)


static func installing(id: String) -> float:
	## 0..1 while it downloads and installs, -1 if not.
	if live():
		return float(_g("app_installing", [id]))
	_stub_tick()
	for it in _stub["installs"]:
		if String(it["id"]) == id:
			return clampf((Game.now() - float(it["start"])) / maxf(0.01, float(it["secs"])), 0.0, 1.0)
	return -1.0


static func install_left(id: String) -> float:
	## Seconds until it is installed (0 if not installing).
	var p := installing(id)
	if p < 0.0:
		return 0.0
	if live():
		return float(_g("app_install_left_s", [id]))
	if not live():
		for it in _stub["installs"]:   # STUB: the speed it started at
			if String(it["id"]) == id:
				return maxf(0.0, float(it["start"]) + float(it["secs"]) - Game.now())
	return maxf(0.0, (1.0 - p) * install_secs(id))


static func app_price(id: String) -> float:
	if live():
		return float(_g("app_price", [id]))
	var a := app(id)
	return 0.0 if float(a.get("price_h", 0.0)) <= 0.0 else maxf(float(a.get("min_price", 0.0)), float(a["price_h"]) * Game.income_per_hour)


static func install_secs(id: String) -> float:
	if live():
		return float(_g("app_install_secs", [id]))
	return float(app(id).get("size_mb", 1.0)) * 8.0 / maxf(0.01, net_mbps())


static func block_reason(id: String) -> String:
	## Why it can't be bought ("" = allowed if you can pay; cash is left out,
	## compare Game.cash with app_price yourself).
	if live():
		return String(_g("app_block_reason", [id]))
	if installed(id):
		return "Installed"
	if installing(id) >= 0.0:
		return "Installing"
	if int(app(id).get("step", 1)) > 1:
		return "Coming soon"
	return ""


static func part_block_reason(id: String) -> String:
	## As block_reason, for a part ("Top level", "Coming soon", ...).
	if live():
		return String(_g("part_block_reason", [id]))
	return "Top level" if part_level(id) >= part_max(id) else ""


static func net_block_reason() -> String:
	if live():
		return String(_g("net_block_reason"))
	return "Fastest already" if net_level() + 1 >= STUB_NET.size() else ""


static func coming_soon(id: String) -> bool:
	return int(app(id).get("step", 1)) > 1


static func part_ids() -> Array:
	## Data.PC_PARTS' ids, in the order My Computer lists them.
	var order: Array = _data("PC_PART_ORDER", ["gpu", "cpu", "ram", "storage", "cool", "psu", "cam"])
	var have: Dictionary = parts()
	var out: Array = []
	for k in order:
		if have.has(k):
			out.append(k)
	for k in have:
		if not out.has(k):
			out.append(k)
	return out


static func parts() -> Dictionary:
	return _data("PC_PARTS", STUB_PARTS) if live() else STUB_PARTS


static func part_name(id: String) -> String:
	return String((parts().get(id, {}) as Dictionary).get("name", id.capitalize()))


static func part_what(id: String) -> String:
	return String((parts().get(id, {}) as Dictionary).get("what", ""))


static func part_level(id: String) -> int:
	return int(_g("part_level", [id])) if live() else int(_stub["parts"].get(id, 0))


static func part_max(id: String) -> int:
	return int(_g("part_max", [id])) if live() else int((STUB_PARTS.get(id, {}) as Dictionary).get("max", 10))


static func part_price(id: String) -> float:
	if live():
		return float(_g("part_price", [id]))
	var p: Dictionary = STUB_PARTS.get(id, {})
	return maxf(float(p.get("min", 100.0)), float(p.get("hours", 1.0)) * Game.income_per_hour) * pow(float(p.get("growth", 1.6)), part_level(id))


static func part_gain_text(id: String) -> String:
	if live():
		return String(_g("part_gain_text", [id]))
	if part_level(id) >= part_max(id):
		return "Fully upgraded"
	return "+10%% %s" % part_what(id).to_lower()


static func net_levels() -> Array:
	return _data("NET_LEVELS", STUB_NET) if live() else STUB_NET


static func net_level() -> int:
	return int(_g("net_level")) if live() else int(_stub["net"])


static func net_mbps() -> float:
	if live():
		return float(_g("net_mbps"))
	return float(STUB_NET[clampi(net_level(), 0, STUB_NET.size() - 1)]["mbps"])


static func net_price() -> float:
	## The next level's price (0 at the top).
	if live():
		return float(_g("net_price"))
	var n := net_level() + 1
	if n >= STUB_NET.size():
		return 0.0
	return maxf(float(STUB_NET[n]["min"]), float(STUB_NET[n]["price_h"]) * Game.income_per_hour)


static func heat() -> float:
	return clampf(float(_g("pc_heat")), 0.0, 1.0) if live() else float(_stub["heat"])


static func hot() -> bool:
	return bool(_g("pc_hot")) if live() else heat() > 0.85


static func mining() -> bool:
	## The PC works (fans spin faster): any miner digging a coin.
	if live():
		return bool(_g("mining_on"))
	return Game.rigs_total() > 0 and Game.mine_target != ""


# ---- doing (each returns true when it worked) ---------------------------------

static func buy_app(id: String) -> bool:
	if live():
		return bool(_g("buy_app", [id]))
	if block_reason(id) != "" or Game.cash < app_price(id):
		return false
	var secs := install_secs(id)
	if secs < 1.0:
		_stub["apps"][id] = true
		_stub_done.call_deferred(id)
	else:
		_stub["installs"].append({"id": id, "start": Game.now(), "secs": secs})
	hub().pc_changed.emit()
	return true


static func buy_part(id: String) -> bool:
	if live():
		return bool(_g("buy_part", [id]))
	if part_level(id) >= part_max(id):
		return false
	_stub["parts"][id] = part_level(id) + 1
	hub().pc_changed.emit()
	return true


static func buy_net() -> bool:
	if live():
		return bool(_g("buy_net"))
	if net_level() + 1 >= STUB_NET.size():
		return false
	_stub["net"] = net_level() + 1
	hub().pc_changed.emit()
	return true


# ==== STUB: delete from here to the end once helper A's PC API is merged ======
const STUB_APPS := [
	{"id": "installer", "name": "App Installer", "blurb": "Get new apps.", "icon": "download-simple", "price_h": 0.0, "min_price": 0.0, "size_mb": 0.0, "builtin": true, "step": 1},
	{"id": "computer", "name": "My Computer", "blurb": "Your parts.", "icon": "cpu", "price_h": 0.0, "min_price": 0.0, "size_mb": 0.0, "builtin": true, "step": 1},
	{"id": "bin", "name": "Bin", "blurb": "Old files.", "icon": "trash", "price_h": 0.0, "min_price": 0.0, "size_mb": 0.0, "builtin": true, "step": 1},
	{"id": "stocks", "name": "Stocks", "blurb": "Buy and sell shares.", "icon": "chart-line-up", "price_h": 0.5, "min_price": 500.0, "size_mb": 0.4, "builtin": false, "step": 1},
	{"id": "wallet", "name": "Coin Wallet", "blurb": "Buy, sell and lock coins.", "icon": "coins", "price_h": 0.5, "min_price": 500.0, "size_mb": 0.5, "builtin": false, "step": 1},
	{"id": "miner", "name": "Crypto Miner", "blurb": "Mine coins with your parts.", "icon": "hash", "price_h": 2.0, "min_price": 2000.0, "size_mb": 1.2, "builtin": false, "step": 1},
	{"id": "speed", "name": "Speed Test", "blurb": "Test and upgrade your internet.", "icon": "gauge", "price_h": 0.2, "min_price": 200.0, "size_mb": 0.2, "builtin": false, "step": 1},
	{"id": "notes", "name": "Notepad", "blurb": "Short tips.", "icon": "list-checks", "price_h": 0.0, "min_price": 0.0, "size_mb": 0.05, "builtin": false, "step": 1},
	{"id": "camera", "name": "Camera", "blurb": "Record videos.", "icon": "sparkle", "price_h": 3.0, "min_price": 5000.0, "size_mb": 2.0, "builtin": false, "step": 2},
	{"id": "editor", "name": "Video Editor", "blurb": "Edit recordings into videos.", "icon": "sparkle", "price_h": 3.0, "min_price": 5000.0, "size_mb": 3.0, "builtin": false, "step": 2},
	{"id": "tube", "name": "VidTube", "blurb": "Upload videos and earn.", "icon": "star", "price_h": 3.0, "min_price": 5000.0, "size_mb": 1.0, "builtin": false, "step": 2},
	{"id": "mail", "name": "Mail", "blurb": "Sponsor deals and fan mail.", "icon": "newspaper", "price_h": 1.0, "min_price": 1000.0, "size_mb": 0.3, "builtin": false, "step": 2},
	{"id": "watch", "name": "Market Watch", "blurb": "Live prices and alerts.", "icon": "chart-bar", "price_h": 2.0, "min_price": 3000.0, "size_mb": 0.6, "builtin": false, "step": 3},
]
const STUB_PARTS := {
	"gpu": {"name": "Graphics card", "icon": "cpu", "max": 10, "hours": 2.0, "growth": 1.7, "min": 500.0, "what": "Mining speed"},
	"cpu": {"name": "Processor", "icon": "cpu", "max": 10, "hours": 1.5, "growth": 1.6, "min": 300.0, "what": "Editing speed"},
	"ram": {"name": "Memory", "icon": "hard-drives", "max": 3, "hours": 3.0, "growth": 2.5, "min": 800.0, "what": "Edits at once"},
	"storage": {"name": "Storage", "icon": "hard-drives", "max": 8, "hours": 1.0, "growth": 1.6, "min": 200.0, "what": "Recordings kept"},
	"cool": {"name": "Cooling", "icon": "gauge", "max": 8, "hours": 1.0, "growth": 1.6, "min": 200.0, "what": "Less heat"},
	"psu": {"name": "Power supply", "icon": "lightning", "max": 8, "hours": 1.2, "growth": 1.6, "min": 250.0, "what": "Lower power cost"},
	"cam": {"name": "Webcam and mic", "icon": "sparkle", "max": 8, "hours": 1.0, "growth": 1.6, "min": 200.0, "what": "Recording quality"},
}
const STUB_NET := [
	{"name": "Dial-up", "mbps": 0.056, "price_h": 0.0, "min": 0.0},
	{"name": "Broadband", "mbps": 8.0, "price_h": 1.0, "min": 500.0},
	{"name": "Fibre", "mbps": 80.0, "price_h": 4.0, "min": 5000.0},
	{"name": "Full fibre", "mbps": 500.0, "price_h": 12.0, "min": 50000.0},
	{"name": "Gigabit", "mbps": 1000.0, "price_h": 40.0, "min": 500000.0},
]
static var _stub := {"apps": {}, "parts": {"gpu": 1, "cpu": 1, "ram": 1, "storage": 1, "cool": 1, "psu": 1, "cam": 0}, "net": 0, "installs": [], "heat": 0.35}


static func stub_reset() -> void:
	## Tests: a fresh stub PC.
	_stub = {"apps": {}, "parts": {"gpu": 1, "cpu": 1, "ram": 1, "storage": 1, "cool": 1, "psu": 1, "cam": 0}, "net": 0, "installs": [], "heat": 0.35}


static func stub_set(key: String, v: Variant) -> void:
	## Tests and shots: set one stub value ("heat", "net", "apps").
	_stub[key] = v


static func _stub_tick() -> void:
	## Installs finish on the game clock.
	var keep: Array = []
	for it in _stub["installs"]:
		if Game.now() - float(it["start"]) >= float(it["secs"]):
			_stub["apps"][String(it["id"])] = true
			_stub_done.call_deferred(String(it["id"]))
		else:
			keep.append(it)
	_stub["installs"] = keep


static func _stub_done(id: String) -> void:
	hub().app_installed.emit(id)
	hub().pc_changed.emit()
# ==== end STUB ==================================================================
