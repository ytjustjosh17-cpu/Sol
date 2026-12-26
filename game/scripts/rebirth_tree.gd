class_name RebirthTree
extends RefCounted
## The RBP tree: a centre ("Sol"), an inner ring of eight gates, eight
## branches that fork into two arms each, and bridges between neighbouring
## branches. Every node has a fixed string id (saves store ids, so the tree
## can be retuned later without breaking them). Built once, then cached.
##
## Each branch: gate, a trunk of five, then three paths out: arm a and arm b
## (six each, ending in keystones) and the deep path c (nine, 1.2).
## 1.4 adds the outer tree (OUTER): a spur past each arm keystone, a far
## path past the deep keystone, an outer ring (the Rim) joining every branch,
## two forks and a border path out past the Rim, and side roads between
## neighbouring arms. Old nodes keep their ids, places, costs and effects.
##
## Node: {id, name, kind ("core", "small", "notable", "key"), branch, x, y,
##        fx: {stat: amount}, cost: int, links: [ids], icon}
## Stats (all added together per stat, see Game.rb()):
##   income   company income (+0.05 = +5%)      rent   property rent
##   div      dividends                          all    companies, rent, dividends
##   mine     mining value                       stake  locked-coin rate
##   tap      tap value                          crit   big-tap chance (+0.01 = +1 point)
##   critx    big taps pay ×10 instead of ×5     away   hours more while away
##   speed    expansions quicker (0.03 = 3%)     sun    golden suns a day
##   start    cash at the start of a new run     level  starting level
##   mgr0     managers take nothing              rbp    more RBP per rebirth
##   deals    deals come sooner                  casino higher casino limits

const STEP := 92.0          # distance between rings, in tree pixels
const COST_BASE := 3.0
const COST_GROWTH := 1.32

# id prefix, name, icon, small effect, notable effect, two keystones
const BRANCHES := [
	["emp", "Empire", "business", {"income": 0.06}, {"income": 0.3},
		[["Iron empire", {"income": 1.0}], ["Loyal staff", {"mgr0": 1.0}]]],
	["hand", "Hands", "earn", {"tap": 0.12}, {"crit": 0.01},
		[["Thunder taps", {"critx": 1.0}], ["Golden hands", {"tap": 1.5}]]],
	["est", "Estates", "home", {"rent": 0.08}, {"rent": 0.35},
		[["Landlord", {"rent": 1.2}], ["Skyline", {"all": 0.15}]]],
	["mkt", "Markets", "invest", {"div": 0.08}, {"stake": 0.25},
		[["Blue chips", {"div": 1.2}], ["Vault keys", {"stake": 0.6}]]],
	["dig", "Mining", "cpu", {"mine": 0.08}, {"mine": 0.35},
		[["Deep shafts", {"mine": 1.2}], ["Second sun", {"sun": 1.0}]]],
	["time", "Time", "clock", {"away": 0.25}, {"speed": 0.06},
		[["Long nights", {"away": 4.0}], ["Fast crews", {"speed": 0.14}]]],
	["start", "Head start", "bolt", {"start": 1.0}, {"level": 3.0},
		[["Old money", {"start": 4.0}], ["Born ready", {"level": 8.0}]]],
	["soul", "Rebirth", "sparkle", {"rbp": 0.03}, {"deals": 0.1},
		[["Reborn", {"rbp": 0.11}], ["High roller", {"casino": 1.0}]]],
]

# The deep path (added in 1.2): a third arm of nine nodes down the middle of
# each branch, past the two keystone arms. Dearer than the arms (it starts two
# steps deeper), for the long game. Same branch order as BRANCHES.
# small effect, notable effect, keystone name, keystone effect
const DEEP_START := 8        # depth of the first deep node (arms start at 7)
const DEEP := [
	[{"income": 0.08}, {"income": 0.4}, "Eternal empire", {"income": 1.5}],
	[{"tap": 0.15}, {"tap": 0.3, "crit": 0.01}, "Midas touch", {"tap": 2.0, "crit": 0.02}],
	[{"rent": 0.1}, {"rent": 0.45}, "Land baron", {"rent": 1.5, "all": 0.05}],
	[{"div": 0.1}, {"div": 0.4, "stake": 0.15}, "Market maker", {"div": 1.5, "stake": 0.4}],
	[{"mine": 0.1}, {"mine": 0.45}, "Core drill", {"mine": 1.5}],
	[{"away": 0.25}, {"speed": 0.05, "away": 0.5}, "Timeless", {"away": 4.0, "speed": 0.08}],
	[{"start": 0.25}, {"level": 2.0}, "Dynasty", {"start": 1.5, "level": 3.0}],
	[{"all": 0.02}, {"all": 0.05}, "Eternal flame", {"sun": 1.0, "all": 0.1}],
]
const DEEP_LEN := 9          # nodes on the deep path; 3 and 6 notable, 9 keystone

# Unlock nodes open new parts of the game. They sit between two branches,
# linked to both gates, so an early rebirth can reach one (Sol Casino: 21
# points from the centre; a first rebirth gives about 42).
# id, name, slot (between branch i and i+1), cost, stat, icon
const UNLOCKS := [
	["u_casino", "Sol Casino", 0, 6, "u_casino", "coins"],
	["u_tables", "High tables", 4, 20, "u_tables", "diamond"],
	["u_frontier", "Frontier", 7, 60, "u_frontier", "gauge"],
	["u_isles", "Island estates", 2, 45, "u_isles", "home"],
	["u_relics", "Relic hunters", 5, 50, "u_relics", "crown"],
]

# The outer tree (1.4). Per branch, same order as BRANCHES:
#   s, n: small and notable effects (whole percents only: describe() rounds)
#   m: the two side roads from this branch's arm b to the next branch's arm a
#   x, y: spurs past the arm keystones a6 and b6 (path name, notable, keystone, keystone effect)
#   d: the far path past the deep keystone c9 (path name, notable)
#   r: this branch's stretch of the Rim (path name, notable)
#   e, f: forks out past the Rim; h: the border path out past the Rim
# Small nodes are named after their path ("Franchise 2"). No new node adds
# start, level, speed, rbp, sun or casino (each capped or already past its
# cap), deals stops at its 50% cap and away gains one hour (Lie-in).
const OUTER := [
	{"s": {"income": 0.02}, "n": {"income": 0.08}, "m": ["Toll road", "Slip road"],
		"x": ["Franchise", "Big contract", "Conglomerate", {"income": 0.3}],
		"y": ["Payroll", "Night shift", "Company town", {"income": 0.2, "all": 0.04}],
		"d": ["Boardroom", "Annual report"], "r": ["Tower row", "Corner office"],
		"e": ["Supply chain", "Warehouse", "Global reach", {"income": 0.35}],
		"f": ["Expansion", "Flagship store", "Market leader", {"income": 0.25, "all": 0.04}],
		"h": ["Head hunters", "Talent pool", "Old firm", {"income": 0.3}]},
	{"s": {"tap": 0.03}, "n": {"tap": 0.1}, "m": ["Footbridge", "Underpass"],
		"x": ["Grip", "Quick wrists", "Drum roll", {"tap": 0.5}],
		"y": ["Fingertips", "Steady aim", "Lucky streak", {"crit": 0.02, "tap": 0.2}],
		"d": ["Muscle memory", "Second wind"], "r": ["Handshake", "High five"],
		"e": ["Rhythm", "Double time", "Hammer blow", {"tap": 0.6}],
		"f": ["Reflex", "Sharp eye", "Iron grip", {"tap": 0.3, "crit": 0.01}],
		"h": ["Knuckle", "Firm hand", "Sleight of hand", {"tap": 0.4, "income": 0.05}]},
	{"s": {"rent": 0.02}, "n": {"rent": 0.08}, "m": ["Ring road", "Bypass"],
		"x": ["Terrace", "Lettings desk", "Freehold", {"rent": 0.4}],
		"y": ["Suburb", "Gated close", "New town", {"rent": 0.25, "all": 0.04}],
		"d": ["Mortgage", "Title deeds"], "r": ["Green belt", "Long lease"],
		"e": ["Harbour front", "Penthouse", "Riviera", {"rent": 0.4}],
		"f": ["Garden square", "Country house", "Whole street", {"rent": 0.35}],
		"h": ["Allotment", "Rent review", "Landmark", {"rent": 0.35}]},
	{"s": {"div": 0.01, "stake": 0.01}, "n": {"div": 0.03, "stake": 0.04}, "m": ["Causeway", "Viaduct"],
		"x": ["Ledger", "Dividend day", "Compounder", {"div": 0.2}],
		"y": ["Bond desk", "Cold wallet", "Treasury", {"stake": 0.3, "div": 0.05}],
		"d": ["Index fund", "Bull run"], "r": ["Ticker tape", "Closing bell"],
		"e": ["Trading floor", "Rights issue", "Blue ribbon", {"div": 0.2}],
		"f": ["Safe deposit", "Fixed income", "Long hold", {"stake": 0.35}],
		"h": ["Broker", "Buyback", "Price setter", {"div": 0.15, "stake": 0.1}]},
	{"s": {"mine": 0.02}, "n": {"mine": 0.08}, "m": ["Rail link", "Tunnel"],
		"x": ["Seam", "Ore cart", "Mother lode", {"mine": 0.4}],
		"y": ["Cooling fan", "Heat sink", "Server farm", {"mine": 0.3, "stake": 0.05}],
		"d": ["Bore hole", "Bedrock"], "r": ["Pit head", "Rich vein"],
		"e": ["Hash rate", "Overclock", "Full rack", {"mine": 0.4}],
		"f": ["Pickaxe", "Lamp room", "Quarry", {"mine": 0.3, "all": 0.04}],
		"h": ["Smelter", "Crucible", "Bottomless pit", {"mine": 0.35}]},
	{"s": {"income": 0.01, "rent": 0.01}, "n": {"all": 0.03}, "m": ["Ferry", "Canal"],
		"x": ["Early bird", "Rush hour", "Overtime", {"all": 0.08, "deals": 0.05}],
		"y": ["Night owl", "Long lunch", "Lie-in", {"away": 1.0, "all": 0.04}],
		"d": ["Calendar", "Deadline"], "r": ["Sundial", "Golden hour"],
		"e": ["Stopwatch", "Fast track", "Clockwork", {"all": 0.06}],
		"f": ["Hourglass", "Slow burn", "Time served", {"all": 0.06, "deals": 0.05}],
		"h": ["Timetable", "Leap year", "Long game", {"all": 0.06}]},
	{"s": {"income": 0.01, "rent": 0.01}, "n": {"income": 0.04, "rent": 0.04}, "m": ["Flyover", "Branch line"],
		"x": ["Seed money", "Nest egg", "Trust fund", {"all": 0.05}],
		"y": ["Running start", "Warm-up", "Fast lane", {"tap": 0.3, "income": 0.1}],
		"d": ["Family firm", "Inheritance"], "r": ["Starting line", "Pole position"],
		"e": ["Launch pad", "First steps", "Kick-off", {"all": 0.06}],
		"f": ["Old school", "Know-how", "Veteran", {"income": 0.12, "rent": 0.12}],
		"h": ["Groundwork", "Blueprint", "Born rich", {"all": 0.06}]},
	{"s": {"mine": 0.02}, "n": {"income": 0.03, "mine": 0.05}, "m": ["Junction", "Crossing"],
		"x": ["Recall", "Fresh start", "Clean slate", {"all": 0.05, "deals": 0.05}],
		"y": ["Lucky charm", "Card sharp", "Big spender", {"all": 0.06, "tap": 0.2}],
		"d": ["Second run", "Hindsight"], "r": ["Long road", "Turning point"],
		"e": ["Afterglow", "Full circle", "Many lives", {"all": 0.06}],
		"f": ["Keepsake", "Lessons learnt", "Old hand", {"all": 0.06, "deals": 0.05}],
		"h": ["Milestone", "Memory lane", "Evergreen", {"all": 0.06}]},
]
# Outer layout, in steps (STEP) from the centre.
const RIM_R := 20.0          # the Rim
const RIM_N := 13            # Rim nodes per branch (index 6 sits on the branch's line)
const RIM_ARC := 0.0604      # radians between Rim nodes (13 a branch close the ring)
const LEG := 0.92            # one step along a path, as on the old arms
# Prices of the outer tree: each path starts at about its parent's small
# price and grows outwards; notables x2, keystones x4 (as before). Old nodes
# keep their own prices (_cost), so no save loses points.
const OUT_KIND := {"small": 1.0, "notable": 2.0, "key": 4.0}
# 1.5.x (owner: the whole tree in about 2 to 3 months, not about 400 days):
# every node now costs PRICE_BASE x PRICE_GROWTH^(depth - 1), notables x2,
# keystones x4, one gentle curve from the centre out, so the outer tree is
# far cheaper (it was 237,000 of the 256,000 RBP). A price never goes above
# the old one (mini with the old formulas above), so an old save gets the
# difference back as free RBP (rbp_spent() reads today's prices) and
# nothing goes below zero.
const PRICE_BASE := 2.0
const PRICE_GROWTH := 1.10


static func _new_cost(depth: int, kind: String) -> int:
	var m := 2.0 if kind == "notable" else (4.0 if kind == "key" else 1.0)
	return maxi(1, int(round(PRICE_BASE * pow(PRICE_GROWTH, float(depth - 1)) * m)))
const SIDE_COST := 40.0      # side roads (the arm smalls beside them cost 28 to 36)
const SPUR_COST := 66.0      # first spur node (the arm keystone's small price is 64)
const SPUR_GROW := 1.2
const FAR_COST := 195.0      # first far node (the deep keystone's small price is 191)
const FAR_GROW := 1.1
const RIM_COST := 260.0     # Rim nodes next to a spur; dearer each step away
const RIM_GROW := 1.06
const FORK_COST := 300.0     # first fork or border node past the Rim
const FORK_GROW := 1.18
# Faint rings behind the map (in steps): gates, bridges, trunk ends, arm
# keystones, deep keystones, the Rim and the outer keystones.
const RINGS := [1.6, 4.9, 6.6, 12.1, 14.9, RIM_R, 27.4]

# "start" amounts: each step of `start` is worth more than the last, so the
# head start keeps mattering in later runs. start total -> cash.
# 1.12 (owner: "pretty easy after the second rebirth"): past START_SOFT the
# head start grows only by the START_SOFT_POW power, so the full branch opens a
# run with about £30M, not £184B and more: every run starts far under the £1B
# a rebirth needs and still has its companies to build.
const START_SOFT := 1.0e6
const START_SOFT_POW := 0.25
static func depth_price(base: float, depth: int) -> int:
	## A node's price: its base x RBP_TREE_X x RBP_DEPTH_G per step past the
	## first ring (1.12), whole points, 1 to RBP_NODE_MAX.
	return clampi(roundi(base * Data.RBP_TREE_X * pow(Data.RBP_DEPTH_G, maxf(0.0, float(depth) - 1.0))), 1, Data.RBP_NODE_MAX)


static func start_cash(total: float) -> float:
	if total <= 0.0:
		return 0.0
	var raw := 2.0e4 * pow(2.5, total - 1.0)
	return raw if raw <= START_SOFT else START_SOFT * pow(raw / START_SOFT, START_SOFT_POW)

static var _nodes: Array = []
static var _by_id: Dictionary = {}


static func nodes() -> Array:
	if _nodes.is_empty():
		_build()
	return _nodes


static func total_cost() -> int:
	## Every node's price added up (the whole tree).
	var t := 0
	for n in nodes():
		t += int(n.get("cost", 0))
	return t


static func node(id: String) -> Dictionary:
	if _nodes.is_empty():
		_build()
	return _by_id.get(id, {})


static func _cost(depth: int, kind: String) -> int:
	var c := COST_BASE * pow(COST_GROWTH, float(depth - 1))
	if kind == "notable":
		c *= 2.0
	elif kind == "key":
		c *= 4.0
	return mini(maxi(1, int(round(c))), _new_cost(depth, kind))


static func _add(id: String, name: String, kind: String, branch: String, pos: Vector2, fx: Dictionary, depth: int, icon: String) -> void:
	var n := {"id": id, "name": name, "kind": kind, "branch": branch, "x": pos.x, "y": pos.y,
		"fx": fx, "cost": 0 if kind == "core" else _cost(depth, kind), "links": [], "icon": icon, "depth": depth}
	_nodes.append(n)
	_by_id[id] = n


static func _add_out(id: String, name: String, kind: String, branch: String, pos: Vector2, fx: Dictionary, depth: int, icon: String, small_cost: float) -> void:
	## An outer-tree node (1.4): its price comes from its path, not _cost().
	_add(id, name, kind, branch, pos, fx, depth, icon)
	var c := small_cost * float(OUT_KIND[kind])
	_by_id[id]["cost"] = mini(maxi(1, int(round(c))), _new_cost(depth, kind))


static func reach() -> float:
	## How far the tree reaches from the centre, in tree pixels (its outermost node).
	var r := 0.0
	for n in nodes():
		r = maxf(r, Vector2(float(n["x"]), float(n["y"])).length())
	return r


static func _link(a: String, b: String) -> void:
	(_by_id[a]["links"] as Array).append(b)
	(_by_id[b]["links"] as Array).append(a)


static func _polar(r: float, ang: float) -> Vector2:
	return Vector2(cos(ang), sin(ang)) * r


static func _build() -> void:
	_nodes = []
	_by_id = {}
	_add("core", "Sol", "core", "", Vector2.ZERO, {}, 0, "sun")
	var n_b := BRANCHES.size()
	for bi in range(n_b):
		var br: Array = BRANCHES[bi]
		var p: String = br[0]
		var bname: String = br[1]
		var icon: String = br[2]
		var ang := -PI / 2.0 + TAU * float(bi) / float(n_b)
		# Gate on the inner ring.
		_add(p + "_g", bname + " gate", "small", p, _polar(STEP * 1.6, ang), br[3], 1, icon)
		_link("core", p + "_g")
		# Trunk: five steps out, the middle one is notable.
		var prev := p + "_g"
		for k in range(1, 6):
			var id := "%s_t%d" % [p, k]
			var notable := k == 3
			_add(id, bname + (" focus" if notable else " " + str(k)), "notable" if notable else "small", p,
				_polar(STEP * (1.6 + float(k)), ang), br[4] if notable else br[3], 1 + k, icon)
			_link(prev, id)
			prev = id
		# Two arms of six, bending away from each other; ending in keystones.
		for arm in range(2):
			var side := -1.0 if arm == 0 else 1.0
			var aprev := p + "_t5"
			for k in range(1, 7):
				var id := "%s_%s%d" % [p, "a" if arm == 0 else "b", k]
				var r := STEP * (6.6 + float(k) * 0.92)
				var spread := side * (0.07 + 0.045 * float(k))
				var kind := "key" if k == 6 else ("notable" if k == 3 else "small")
				var nm := bname + " " + str(5 + k)
				var fx: Dictionary = br[3]
				if kind == "notable":
					nm = bname + (" mastery" if arm == 0 else " insight")
					fx = br[4]
				elif kind == "key":
					nm = String(br[5][arm][0])
					fx = br[5][arm][1]
				_add(id, nm, kind, p, _polar(r, ang + spread), fx, 6 + k, icon)
				_link(aprev, id)
				aprev = id
		# The deep path: straight on from the trunk, between the two arms.
		var dp: Array = DEEP[bi]
		var dprev := p + "_t5"
		for k in range(1, DEEP_LEN + 1):
			var id := "%s_c%d" % [p, k]
			var kind := "key" if k == DEEP_LEN else ("notable" if k % 3 == 0 else "small")
			var nm := bname + " deep " + str(k)
			var fx: Dictionary = dp[0]
			if kind == "notable":
				nm = bname + (" legacy" if k == 3 else " legend")
				fx = dp[1]
			elif kind == "key":
				nm = String(dp[2])
				fx = dp[3]
			_add(id, nm, kind, p, _polar(STEP * (6.6 + float(k) * 0.92), ang), fx, DEEP_START + k - 1, icon)
			_link(dprev, id)
			dprev = id
	# Inner ring: neighbouring gates link, so you can walk around the centre.
	for bi in range(n_b):
		var a: String = BRANCHES[bi][0] + "_g"
		var b: String = BRANCHES[(bi + 1) % n_b][0] + "_g"
		_link(a, b)
	# Unlocks: between two gates, a little further out.
	for u in UNLOCKS:
		var slot: int = u[2]
		var ang := -PI / 2.0 + TAU * (float(slot) + 0.5) / float(n_b)
		_add(String(u[0]), String(u[1]), "unlock", "unlock", _polar(STEP * 2.3, ang), {String(u[4]): 1.0}, 2, String(u[5]))
		_by_id[u[0]]["cost"] = int(u[3])
		_link(String(BRANCHES[slot][0]) + "_g", String(u[0]))
		_link(String(u[0]), String(BRANCHES[(slot + 1) % n_b][0]) + "_g")
	# Bridges between neighbouring trunks (+3% to companies, rent, dividends).
	for bi in range(n_b):
		var pa: String = BRANCHES[bi][0]
		var pb: String = BRANCHES[(bi + 1) % n_b][0]
		var ang := -PI / 2.0 + TAU * (float(bi) + 0.5) / float(n_b)
		var id := "bridge_%d" % bi
		_add(id, "Crossroads", "small", "bridge", _polar(STEP * 4.9, ang), {"all": 0.03}, 5, "plus")
		_link(pa + "_t3", id)
		_link(id, pb + "_t3")
	_build_outer()
	var tx := Data.RBP_TREE_X
	for n in _nodes:   # 1.8.2: prices x10; 1.11.x: x RBP_TREE_X (whole points, at least 1)
		n["base_cost"] = int(n["cost"])   # the price before scaling (v50 migrate reads 1.8.2's: x RBP_SCALE)
		if int(n["cost"]) > 0:
			n["cost_v53"] = maxi(1, roundi(float(n["cost"]) * tx))   # the price before 1.12's depth curve (v50 and v54 migrations)
			n["cost"] = depth_price(float(n["cost"]), int(n.get("depth", 1)))


static func _path(p: String, letter: String, spec: Array, o: Dictionary, icon: String, from: String, n: int,
		r0: float, a0: float, da: float, depth0: int, cost0: float, grow: float, notable_at: int, key_at: int) -> String:
	## One outer path of n nodes on from `from`: k steps out sit at ring
	## r0 + LEG * k and angle a0 + da * k. Returns the last node's id.
	var prev := from
	var num := 0
	for k in range(1, n + 1):
		var id := "%s_%s%d" % [p, letter, k]
		var kind := "key" if k == key_at else ("notable" if k == notable_at else "small")
		var nm := ""
		var fx: Dictionary = o["s"]
		if kind == "key":
			nm = String(spec[2])
			fx = spec[3]
		elif kind == "notable":
			nm = String(spec[1])
			fx = o["n"]
		else:
			num += 1
			nm = "%s %d" % [spec[0], num]
		_add_out(id, nm, kind, p, _polar(STEP * (r0 + LEG * float(k)), a0 + da * float(k)), fx, depth0 + k, icon,
			cost0 * pow(grow, float(k - 1)))
		_link(prev, id)
		prev = id
	return prev


static func _build_outer() -> void:
	## The outer tree (1.4): 55 nodes a branch past the old tree.
	var n_b := BRANCHES.size()
	var wedge := TAU / float(n_b)
	for bi in range(n_b):
		var br: Array = BRANCHES[bi]
		var o: Dictionary = OUTER[bi]
		var p: String = br[0]
		var icon: String = br[2]
		var ang := -PI / 2.0 + wedge * float(bi)
		# Spurs past the arm keystones, bending back in to meet the Rim.
		var arm_r := 6.6 + 6.0 * LEG
		_path(p, "x", o["x"], o, icon, p + "_a6", 7, arm_r, ang - 0.34, 0.014, 12, SPUR_COST, SPUR_GROW, 4, 7)
		_path(p, "y", o["y"], o, icon, p + "_b6", 7, arm_r, ang + 0.34, -0.014, 12, SPUR_COST, SPUR_GROW, 4, 7)
		# The far path, straight on past the deep keystone.
		var deep_r := 6.6 + float(DEEP_LEN) * LEG
		_path(p, "d", [o["d"][0], o["d"][1], "", {}], o, icon, p + "_c9", 4, deep_r, ang, 0.0, 16, FAR_COST, FAR_GROW, 4, 0)
		# This branch's stretch of the Rim: 13 nodes, the middle one notable.
		for j in range(RIM_N):
			var id := "%s_r%d" % [p, j]
			var off := j - 6
			var kind := "notable" if off == 0 else "small"
			var to_spur := mini(absi(off - 4), absi(off + 4))
			var nm := String(o["r"][1]) if kind == "notable" else "%s %d" % [o["r"][0], j + 1 if j < 6 else j]
			_add_out(id, nm, kind, p, _polar(STEP * RIM_R, ang + RIM_ARC * float(off)), o["n"] if kind == "notable" else o["s"],
				22, icon, RIM_COST * pow(RIM_GROW, float(to_spur)))   # 1.5.x: one depth all round (the price curve reads it), so no Rim node is cheaper than the one it hangs from
			if j > 0:
				_link("%s_r%d" % [p, j - 1], id)
		_link(p + "_x7", p + "_r2")
		_link(p + "_y7", p + "_r10")
		_link(p + "_d4", p + "_r6")
		# Two forks and the border path, out past the Rim.
		_path(p, "e", o["e"], o, icon, p + "_r4", 8, RIM_R, ang - RIM_ARC * 2.0, -0.012, 22, FORK_COST, FORK_GROW, 4, 8)
		_path(p, "f", o["f"], o, icon, p + "_r8", 8, RIM_R, ang + RIM_ARC * 2.0, 0.012, 22, FORK_COST, FORK_GROW, 4, 8)
		_path(p, "h", o["h"], o, icon, p + "_r12", 6, RIM_R, ang + RIM_ARC * 6.0, 0.005, 22, FORK_COST, FORK_GROW, 3, 6)
	for bi in range(n_b):
		var o: Dictionary = OUTER[bi]
		var p: String = BRANCHES[bi][0]
		var q: String = BRANCHES[(bi + 1) % n_b][0]
		var ang := -PI / 2.0 + wedge * float(bi)
		# The Rim runs on into the next branch.
		_link(p + "_r12", q + "_r0")
		# Side roads: arm b's notable to the next branch's arm a notable.
		var id1 := "side_%d_1" % bi
		var id2 := "side_%d_2" % bi
		_add_out(id1, String(o["m"][0]), "small", "bridge", _polar(STEP * 9.6, ang + wedge * 0.42), {"all": 0.01}, 10, "plus", SIDE_COST)
		_add_out(id2, String(o["m"][1]), "small", "bridge", _polar(STEP * 9.6, ang + wedge * 0.58), {"all": 0.01}, 10, "plus", SIDE_COST)
		_link(p + "_b3", id1)
		_link(id1, id2)
		_link(id2, q + "_a3")


static func pct(v: float) -> String:
	## "92%", "6.4%", "0.3%": small steps keep a decimal, so none reads as 0%.
	var p := v * 100.0
	return "%d%%" % roundi(p) if p >= 9.95 or absf(p - roundf(p)) < 0.05 else "%.1f%%" % p


static func describe(fx: Dictionary, real := {}, owned := false) -> String:
	## Plain words for what a node gives. real (Game.rb_real) is what it really
	## adds to what you own; without it these are the tree's own numbers.
	var parts: Array = []
	if not real.is_empty():
		return _describe_real(fx, real, owned)
	for k in fx.keys():
		var v := float(fx[k])
		match k:
			"income": parts.append("Company income +%d%%" % int(round(v * 100.0)))
			"rent": parts.append("Rent +%d%%" % int(round(v * 100.0)))
			"div": parts.append("Dividends +%d%%" % int(round(v * 100.0)))
			"all": parts.append("Companies, rent, dividends +%d%%" % int(round(v * 100.0)))
			"mine": parts.append("Mining +%d%%" % int(round(v * 100.0)))
			"stake": parts.append("Locked coins earn +%d%%" % int(round(v * 100.0)))
			"tap": parts.append("Taps +%d%%" % int(round(v * 100.0)))
			"crit": parts.append("Big tap chance +%d point%s" % [int(round(v * 100.0)), "" if int(round(v * 100.0)) == 1 else "s"])
			"critx": parts.append("Big taps ×10, not ×5")
			"away": parts.append("Earn while away +%s h" % str(snappedf(v, 0.25)))
			"speed": parts.append("Expansions %d%% quicker" % int(round(v * 100.0)))
			"sun": parts.append("+%d golden sun%s a day" % [int(v), "" if int(v) == 1 else "s"])
			"start": parts.append("More start cash")
			"level": parts.append("Start runs at level %d" % (1 + int(v)))
			"mgr0": parts.append("Managers take no cut")
			"rbp": parts.append("Rebirth points +%d%%" % int(round(v * 100.0)))
			"deals": parts.append("Deals come %d%% sooner" % int(round(v * 100.0)))
			"casino": parts.append("Casino limits doubled")
			"u_casino": parts.append("Opens Sol Casino: slots, and a Casino company")
			"u_tables": parts.append("Opens 6 more casino games, roulette and blackjack among them (needs Sol Casino)")
			"u_frontier": parts.append("New companies: Fusion plant, Orbital yards")
			"u_isles": parts.append("New properties: lighthouse, observatory, skyport")
			"u_relics": parts.append("New set: relics, +%d%% income when full" % int(round(float(Data.RELICS["bonus"]) * 100.0)))
	return ", ".join(parts)


const REAL_WORDS := {"income": "Company income +%s", "rent": "Rent +%s", "div": "Dividends +%s", "tap": "Taps +%s",
	"mine": "Mining +%s", "stake": "Locked coins earn +%s", "rbp": "Rebirth points +%s",
	"speed": "Expansions %s quicker", "deals": "Deals come %s sooner"}


# Mining, dividends and locked coins can sit at the game's limit, where more adds nothing
# until companies earn more: [a whole branch's row, after a node's own gain].
const HELD := {"mine": ["mining at its limit now", " once it's off its limit"],
	"div": ["dividends at their limit now", " once they're off their limit"],
	"stake": ["locked coins at their limit now", " once they're off their limit"]}


static func held(real: Dictionary, k: String) -> bool:
	return real.has(k + "_full") and HELD.has(k)


static func _full(real: Dictionary, k: String) -> String:
	return String(HELD[k][1]) if held(real, k) else ""


static func _describe_real(fx: Dictionary, real: Dictionary, owned: bool) -> String:
	var parts: Array = []
	for k in fx.keys():
		match k:
			"all":
				for m in ["income", "rent", "div"]:
					if not fx.has(m):
						parts.append(REAL_WORDS[m] % pct(float(real[m])) + _full(real, m))
			"level", "start": pass   # one part, below
			_: parts.append(REAL_WORDS[k] % pct(float(real[k])) + _full(real, k) if real.has(k) else describe({k: fx[k]}))
	var head: Array = []   # start cash and level only change at a rebirth
	if fx.has("start"):
		head.append("with %s" % Game.money_short(float(real["start"])))
	if fx.has("level"):
		head.append("at level %d" % int(real["level"]))
	if not head.is_empty():
		parts.append("Start runs %s%s" % [" ".join(head), "" if owned else " from your next rebirth"])
	return ", ".join(parts)
