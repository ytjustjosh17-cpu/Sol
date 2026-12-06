class_name PcApi
extends RefCounted
## The one door from the PC shell (Helios OS) to the game: every screen under
## scripts/pc/ reads and buys through here, so the names in the 1.7 API
## contract live in one place. Each call is a plain Game or Data call.

## Signals for the shell: Game's pc_changed and app_installed_sig, passed on.
class Hub:
	extends RefCounted
	signal pc_changed
	signal app_installed(id: String)

static var _hub: Hub = null


static func hub() -> Hub:
	if _hub == null:
		_hub = Hub.new()
		Game.pc_changed.connect(func(): _hub.pc_changed.emit())
		Game.app_installed_sig.connect(func(id: String): _hub.app_installed.emit(id))
	return _hub


# ---- reading ------------------------------------------------------------------

static func os_name() -> String:
	return Data.OS_NAME


static func owned() -> bool:
	return Game.pc_owned()


static func apps() -> Array:
	## Data.PC_APPS, in order.
	return Data.PC_APPS


static func app(id: String) -> Dictionary:
	return Data.pc_app(id)


static func app_name(id: String) -> String:
	return String(app(id).get("name", id.capitalize()))


static func installed(id: String) -> bool:
	return Game.app_installed(id)


static func installing(id: String) -> float:
	## 0..1 while it downloads and installs, -1 if not.
	return Game.app_installing(id)


static func install_left(id: String) -> float:
	## Seconds until it is installed (0 if not installing).
	return Game.app_install_left_s(id) if installing(id) >= 0.0 else 0.0


static func app_price(id: String) -> float:
	return Game.app_price(id)


static func install_secs(id: String) -> float:
	return Game.app_install_secs(id)


static func block_reason(id: String) -> String:
	## Why it can't be bought ("" = allowed if you can pay; cash is left out,
	## compare Game.cash with app_price yourself).
	return Game.app_block_reason(id)


static func part_block_reason(id: String) -> String:
	## As block_reason, for a part ("Top level", "Coming soon", ...).
	return Game.part_block_reason(id)


static func net_block_reason() -> String:
	return Game.net_block_reason()


static func coming_soon(id: String) -> bool:
	return int(app(id).get("step", 1)) > Data.PC_STEP


static func part_ids() -> Array:
	## Data.PC_PARTS' ids, in the order My Computer lists them.
	var out: Array = []
	for k in Data.PC_PART_ORDER:
		if Data.PC_PARTS.has(k):
			out.append(k)
	for k in Data.PC_PARTS:
		if not out.has(k):
			out.append(k)
	return out


static func parts() -> Dictionary:
	return Data.PC_PARTS


static func part_name(id: String) -> String:
	return String((parts().get(id, {}) as Dictionary).get("name", id.capitalize()))


static func part_what(id: String) -> String:
	return String((parts().get(id, {}) as Dictionary).get("what", ""))


static func part_level(id: String) -> int:
	return Game.part_level(id)


static func part_max(id: String) -> int:
	return Game.part_max(id)


static func part_price(id: String) -> float:
	return Game.part_price(id)


static func part_gain_text(id: String) -> String:
	return Game.part_gain_text(id)


static func net_levels() -> Array:
	return Data.NET_LEVELS


static func net_level() -> int:
	return Game.net_level()


static func net_mbps() -> float:
	return Game.net_mbps()


static func net_price() -> float:
	## The next level's price (0 at the top).
	return Game.net_price()


static func heat() -> float:
	return clampf(Game.pc_heat(), 0.0, 1.0)


static func hot() -> bool:
	return Game.pc_hot()


static func mining() -> bool:
	## The PC works (fans spin faster): graphics cards digging a coin.
	return Game.mining_on()


# ---- doing (each returns true when it worked) ---------------------------------

static func buy_app(id: String) -> bool:
	return Game.buy_app(id)


static func buy_part(id: String) -> bool:
	return Game.buy_part(id)


static func buy_net() -> bool:
	return Game.buy_net()
