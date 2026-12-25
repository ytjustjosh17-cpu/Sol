class_name Data
extends RefCounted
## All game content and tuning numbers live here.
## Every name is made up.

const MAX_STAGE := 10
const UNITS_PER_STAGE := 5
const UNIT_PRICE_GROWTH := 1.13
const OFFLINE_CAP_H := 8.0
const CLOCK_TRUST_S := 604800.0   # a2 M9: the latest time seen is trusted at most 7 days ahead of the clock (the longest term)
const CLOCK_PULL_DAYS := 30.0   # p2 H1: and pulled back at most once per 30 days played
const MAX_LEVEL := 25
const SELL_TAX := 0.12
const ITEM_RESALE := 0.8

# ---- businesses --------------------------------------------------------
# cost: opening price. unit: what you buy to grow it. unit_cost/unit_income
# are for the first unit at stage 1. stage_mult multiplies all unit income
# per stage. exp_cost: first expansion price (x exp_growth per stage).
# exp_min: first expansion time in minutes (x2 per stage, capped).
const BUSINESSES := [
	{"id": "shop", "name": "Shop", "kind": "shop", "cost": 2899.0, "unit": "outlet", "units": "outlets",
		"unit_cost": 1300.0, "unit_income": 55.0, "stage_mult": 1.45, "exp_cost": 12000.0, "exp_growth": 2.6, "exp_min": 2.0,
		"names": ["Kettle & Co.", "Corner Larder", "Ellis Goods", "Northgate Store"]},
	{"id": "food", "name": "Food trucks", "kind": "van", "cost": 7199.0, "unit": "truck", "units": "trucks",
		"unit_cost": 2800.0, "unit_income": 110.0, "stage_mult": 1.45, "exp_cost": 22000.0, "exp_growth": 2.6, "exp_min": 2.5,
		"names": ["Hatch & Ladle", "Kerbside Kitchen", "Low Tide Eats"]},
	{"id": "taxi", "name": "Taxi company", "kind": "taxi", "cost": 13999.0, "unit": "car", "units": "cars",
		"unit_cost": 4600.0, "unit_income": 180.0, "stage_mult": 1.45, "exp_cost": 36000.0, "exp_growth": 2.6, "exp_min": 3.0,
		"names": ["Halden Taxis", "Ringway Cabs", "Lamplight Cars", "Quay Street Taxis"]},
	{"id": "shipping", "name": "Shipping company", "kind": "ship", "cost": 28999.0, "unit": "lorry", "units": "lorries",
		"unit_cost": 10000.0, "unit_income": 360.0, "stage_mult": 1.45, "exp_cost": 87000.0, "exp_growth": 2.6, "exp_min": 5.0,
		"names": ["Port Ellis Freight", "Saltmarsh Haulage", "Brakewater Lines"]},
	{"id": "factory", "name": "Factory", "kind": "factory", "cost": 35999.0, "unit": "line", "units": "lines",
		"unit_cost": 13000.0, "unit_income": 430.0, "stage_mult": 1.45, "exp_cost": 120000.0, "exp_growth": 2.6, "exp_min": 6.0,
		"names": ["Ironmere Works", "Coldharbour Mills", "Redstack Foundry"]},
	{"id": "construction", "name": "Construction", "kind": "crane", "cost": 51000.0, "unit": "crew", "units": "crews",
		"unit_cost": 19000.0, "unit_income": 600.0, "stage_mult": 1.45, "exp_cost": 170000.0, "exp_growth": 2.6, "exp_min": 8.0,
		"names": ["Granite & Vale", "Hollow Oak Build", "Steelyard Construction"]},
	{"id": "dealer", "name": "Car dealer", "kind": "dealer", "cost": 58000.0, "unit": "showroom", "units": "showrooms",
		"unit_cost": 22000.0, "unit_income": 680.0, "stage_mult": 1.45, "exp_cost": 200000.0, "exp_growth": 2.6, "exp_min": 10.0,
		"names": ["Marlow Motors", "Brisk Autos", "Velle Showrooms"]},
	{"id": "gym", "name": "Gym chain", "kind": "gym", "cost": 130000.0, "unit": "gym", "units": "gyms",
		"unit_cost": 46000.0, "unit_income": 1250.0, "stage_mult": 1.45, "exp_cost": 440000.0, "exp_growth": 2.6, "exp_min": 12.0,
		"names": ["Ironhall Fitness", "Pulse Yard", "Concrete Club"]},
	{"id": "it", "name": "IT company", "kind": "screen", "cost": 510000.0, "unit": "team", "units": "teams",
		"unit_cost": 170000.0, "unit_income": 4800.0, "stage_mult": 1.45, "exp_cost": 1.7e6, "exp_growth": 2.6, "exp_min": 15.0,
		"names": ["Lumen Systems", "Quillsoft", "Northlight Code"]},
	{"id": "hotel", "name": "Hotel", "kind": "hotel", "cost": 2.2e6, "unit": "floor", "units": "floors",
		"unit_cost": 750000.0, "unit_income": 12000.0, "stage_mult": 1.45, "exp_cost": 7.2e6, "exp_growth": 2.6, "exp_min": 18.0,
		"names": ["The Brutal Grand", "Slate House Hotel", "Harbour Lights Inn"]},
	{"id": "tv", "name": "TV station", "kind": "mast", "cost": 5.8e6, "unit": "channel", "units": "channels",
		"unit_cost": 2e6, "unit_income": 32000.0, "stage_mult": 1.45, "exp_cost": 2e7, "exp_growth": 2.6, "exp_min": 22.0,
		"names": ["Signal Nine", "Redmast TV", "Northwave Broadcast"]},
	{"id": "bank", "name": "Bank", "kind": "bank", "cost": 1.4e7, "unit": "branch", "units": "branches",
		"unit_cost": 5.1e6, "unit_income": 120000.0, "stage_mult": 1.45, "exp_cost": 5.1e7, "exp_growth": 2.6, "exp_min": 25.0,
		"names": ["Ostrava Bank", "Hearth & Crown Bank", "Meridian Savings"]},
	{"id": "sports", "name": "Sports club", "kind": "stadium", "cost": 5.8e7, "unit": "player", "units": "players",
		"unit_cost": 2e7, "unit_income": 440000.0, "stage_mult": 1.45, "exp_cost": 2e8, "exp_growth": 2.6, "exp_min": 35.0,
		"names": ["Port Ellis Athletic", "Redmoor Rovers", "Halcyon United"]},
	{"id": "mining", "name": "Mining", "kind": "mine", "cost": 3.6e8, "unit": "shaft", "units": "shafts",
		"unit_cost": 1.2e8, "unit_income": 1.7e6, "stage_mult": 1.45, "exp_cost": 1.2e9, "exp_growth": 2.6, "exp_min": 42.0,
		"names": ["Greyvein Mining", "Cinder Hill Ores", "Deepcut Minerals"]},
	{"id": "oil", "name": "Oil and gas", "kind": "rig", "cost": 2.2e9, "unit": "rig", "units": "rigs",
		"unit_cost": 7.2e8, "unit_income": 1.4e7, "stage_mult": 1.45, "exp_cost": 5.0e9, "exp_growth": 2.6, "exp_min": 50.0,
		"names": ["Norvale Energy", "Deepwell Petroleum", "Black Tern Oil"]},
	{"id": "airline", "name": "Airline", "kind": "plane", "cost": 1.9e10, "unit": "plane", "units": "planes",
		"unit_cost": 6.5e9, "unit_income": 1.1e8, "stage_mult": 1.45, "exp_cost": 4.5e10, "exp_growth": 2.6, "exp_min": 70.0,
		"names": ["Red Sun Air", "Kestrel Airways", "Highline Air"]},
	{"id": "space", "name": "Space launch", "kind": "rocket", "cost": 1.7e11, "unit": "rocket", "units": "rockets",
		"unit_cost": 5.8e10, "unit_income": 8.5e8, "stage_mult": 1.45, "exp_cost": 4.0e11, "exp_growth": 2.5, "exp_min": 90.0,
		"names": ["Red Sun Orbital", "Farline Launch", "Kestrel Space"]},
]

# ---- tree unlocks: extra content after a rebirth (never in completion %) ----
# Frontier companies (the Frontier node in the RBP tree).
const FRONTIER := [
	{"id": "fusion", "name": "Fusion plant", "kind": "fusion", "cost": 1.5e12, "unit": "reactor", "units": "reactors",
		"unit_cost": 5.0e11, "unit_income": 1.0e10, "stage_mult": 1.45, "exp_cost": 5.0e12, "exp_growth": 2.5, "exp_min": 100.0,
		"names": ["Red Sun Fusion", "Coldharbour Fusion", "Ironmere Power"]},
	{"id": "orbital", "name": "Orbital yards", "kind": "orbital", "cost": 2.0e13, "unit": "dock", "units": "docks",
		"unit_cost": 6.0e12, "unit_income": 1.15e11, "stage_mult": 1.45, "exp_cost": 6.0e13, "exp_growth": 2.5, "exp_min": 110.0,
		"names": ["Farline Yards", "Red Sun Orbital Works", "Halo Docks"]},
]
# The Casino company (the Sol Casino node opens it with the casino games).
# Listed by price between the hotel and the TV station; tree content, so it
# is never in completion %. Its income follows the house edge the player
# sets: visitors x stake x edge. unit_income is what a table earns at the
# save's own sweet spot once visitors have settled, and never more: 1% of
# a table's price an hour (1.5.x a1 M8: was 0.5%, the lowest of any company,
# so it was a trap), still below the hotel's and the TV station's 1.6%.
# Robot-tuned (BALANCE.md "Casino company").
const GAMING := {"id": "gaming", "name": "Casino", "kind": "gaming", "cost": 3.6e6, "unit": "table", "units": "tables",
	"unit_cost": 1.2e6, "unit_income": 12000.0, "stage_mult": 1.45, "exp_cost": 1.2e7, "exp_growth": 2.6, "exp_min": 20.0,
	"names": ["Harbour Crown", "Silver Tern Club", "Lantern Rooms"]}
const GAMING_AFTER := "hotel"     # where it sits in the company list
const EDGE_MIN := 1               # house edge, whole per cent
const EDGE_MAX := 40
const EDGE_START := 10            # a new casino's edge
const EDGE_SWEET := [8, 22]       # each save's sweet spot lies in here (from its seed; never shown)
const EDGE_LOCK_S := 7200.0       # the edge can change once every 2 h
const VIS_TAU_S := 7200.0         # visitors come back slowly (most of the way in about 6 h)...
# ...but leave at once: paid visitors never exceed what the edge draws when
# settled, so no edge pattern can beat sitting at the sweet spot.
const VIS_PER_TABLE := 60.0       # visitors an hour per table at stage 1 (shown only)
const VIS_NOISE := 0.10           # visitors swing up to 10% hour to hour (same at any edge, never above 1;
                                  # a1 M8: was 3%, so two readings gave the sweet spot away)
# Island estates (the Island estates node). Saved by index after PROPERTIES.
const ISLES := [
	["Lantern Rock Light", "Tern Islands", 5.0e10, "lighthouse"],
	["Coldharbour Observatory", "Coldharbour", 9.0e10, "observatory"],
	["Skyport Redmoor", "Redmoor", 1.6e11, "skyport"],
]
# Relics (the Relic hunters node): a seventh collection.
const RELICS := {"id": "relics", "name": "Relics", "bonus": 0.08, "items": [
	["Iron Compass", 2.0e9], ["Salt Crown", 8.0e9], ["Tern Idol", 3.0e10],
	["Sun Lens", 1.2e11], ["Drowned Bell", 5.0e11], ["First Ingot", 2.0e12]]}


static func property(i: int) -> Array:
	## Base properties first, then the island estates.
	return PROPERTIES[i] if i < PROPERTIES.size() else ISLES[i - PROPERTIES.size()]

# ---- shares -------------------------------------------------------------
# price, yearly-ish dividend shown as %; div_h is the share of price paid per hour.
const STOCKS := [
	# symbol, name, price, dividend, sector
	["NRV", "Norvale Energy", 75.32, 0.0061, "Energy"], ["OSB", "Ostrava Bank", 41.08, 0.0054, "Finance"],
	["QLM", "Quillon Motors", 92.37, 0.0048, "Transport"], ["BWM", "Brightwave Media", 367.23, 0.0039, "Tech"],
	["LMG", "Lumen Grid", 113.53, 0.0032, "Energy"], ["HCF", "Halcyon Foods", 55.46, 0.0029, "Food"],
	["KST", "Kestrel Air", 28.10, 0.0044, "Transport"], ["MRL", "Marlow Retail", 19.84, 0.0051, "Retail"],
	["DPW", "Deepwell Oil", 61.70, 0.0058, "Energy"], ["GVL", "Granite & Vale", 143.20, 0.0035, "Industry"],
	["QSF", "Quillsoft", 612.40, 0.0018, "Tech"], ["NLC", "Northlight", 288.90, 0.0022, "Tech"],
	["IRM", "Ironmere", 37.55, 0.0047, "Industry"], ["SLT", "Saltmarsh", 12.30, 0.0063, "Transport"],
	["HRC", "Hearth & Crown", 88.10, 0.0041, "Finance"], ["MRD", "Meridian", 204.60, 0.0027, "Finance"],
	["RDR", "Redmoor Group", 9.45, 0.0069, "Retail"], ["CLH", "Coldharbour", 51.20, 0.0038, "Industry"],
	["VLL", "Velle Auto", 176.30, 0.0030, "Transport"], ["BTN", "Black Tern", 33.80, 0.0055, "Energy"],
	["LDF", "Larder Foods", 24.60, 0.0046, "Food"], ["TFS", "Tern Fisheries", 14.85, 0.0052, "Food"],
]
# Dividends (1.2): each company pays a set 1% to 5% of its base price a
# day, by its yield in STOCKS (0.0018 lowest, 0.0069 highest).
static func div_yield_day(div: float) -> float:
	return 0.01 + clampf((div - 0.0018) / (0.0069 - 0.0018), 0.0, 1.0) * 0.04
# Reasons to hold (1.4, owner: "they don't feel worth it"). Days held count
# the time the game pays for (play, and time away up to the away cap), so a
# clock set forward can't age a holding.
const SHARE_HOLD_STEP := 0.15    # +15% dividends for each day you keep a holding...
const SHARE_HOLD_DAYS := 10.0    # ...up to +150% after 10 days (buying more blends the days down)
const SHARE_SECTOR_STEP := 0.08  # +8% on all dividends for each sector held after the first (all 7: +48%)
const SHARE_SECTOR_MIN := 0.05   # a sector counts once it is at least 5% of your shares' value
const DIV_BONUS_CAP := 0.4       # those bonuses together pay at most 40% of company income
# Taper (1.4 fix): all dividends together pay at most this share of company
# income. Before it, with the whole tree owned, reinvested dividends grew
# about 140% a day and net worth overflowed to NaN on day 91 of an endless
# run. Normal runs reach it only after about day 30, past 90% complete.
const DIV_CAP := 1.0
const DIV_CAP_FLOOR := 2000.0    # (never under £2K an hour, so a first holding still pays)
const SECTORS := ["Energy", "Finance", "Tech", "Transport", "Retail", "Food", "Industry"]
const SECTOR_VOL := {"Energy": 0.007, "Finance": 0.005, "Tech": 0.009, "Transport": 0.006,
	"Retail": 0.006, "Food": 0.004, "Industry": 0.005}
const STOCK_GROWTH := 0.000004  # slow long-run rise per minute

# ---- the Bot Trader (1.8; its own PC app, Pip, since 1.9) ---------------------
# A bot trades real shares at real prices and the real spread with cash you
# deposit (Game "the Bot Trader"). Its average comes from ONE term, its edge:
# a share a day of what it has invested, paid on paid time only (play, and
# time away up to the away cap), and only on money inside its size limit. The
# market adds the ups and downs. Prices (1.12.x, owner: "one set price"): a
# fixed price for each bot and for each upgrade level (docs/PRICES.md), never
# tied to income or net worth. Names are plain words.
const BOTS := [
	{"name": "Starter", "price": 1.0e6, "edge": 0.002, "picks": 5, "every_h": 6.0},
	{"name": "Pro", "price": 1.0e9, "edge": 0.005, "picks": 6, "every_h": 8.0},
	{"name": "Elite", "price": 1.0e12, "edge": 0.008, "picks": 8, "every_h": 12.0},
	{"name": "Quant", "price": 1.0e14, "edge": 0.011, "picks": 10, "every_h": 12.0},
]
# Strategy: how much of the balance is in shares (the rest waits as cash),
# how many names it holds on top of the bot's own, and which sectors. mkt:
# what the share market itself adds a day to money in those shares, on
# average (measured over many seeds and months, BALANCE.md "Bot Trader"):
# the shown average uses it, and a long-run test checks the two agree.
const BOT_STRATS := [
	{"name": "Careful", "invest": 0.4, "picks": 2, "sectors": ["Food", "Finance", "Industry", "Retail"], "mkt": 0.013},
	{"name": "Balanced", "invest": 0.6, "picks": 0, "sectors": [], "mkt": 0.017},
	{"name": "Bold", "invest": 0.85, "picks": 1, "sectors": [], "mkt": 0.017},
]
const BOT_UPS := {
	"strat": {"name": "Strategy", "max": 2, "prices": [5.0e6, 1.0e9]},
	"net": {"name": "Safety net", "max": 3, "prices": [5.0e6, 1.0e8, 5.0e9]},
	"res": {"name": "Research", "max": 3, "prices": [1.0e7, 1.0e9, 1.0e11]},
	"size": {"name": "Size", "max": 3, "prices": [1.0e7, 1.0e9, 1.0e11]},
}
const BOT_UP_ORDER := ["strat", "net", "res", "size"]
const BOT_NET := [0.10, 0.08, 0.06, 0.04]   # by Safety net level: the most a trading day may lose before it sells all and pauses
const BOT_RES_EDGE := 0.0025     # +0.25% a day of edge for each Research level
const BOT_SIZE_H := [12.0, 24.0, 48.0, 96.0]   # by Size level: the most it manages, in hours of base income
const BOT_SIZE_MIN := 50000.0    # ...never under this
const BOT_DAY_S := 86400.0       # a trading day: 24 hours of paid time
const BOT_HIST := 168            # balance points kept for the chart (one an hour)
const BOT_TRADES := 8            # last trades kept
const BOT_SWAP_BAND := 0.25      # a name more than 25% over or 20% under its even share is traded back to it
# Pip (1.9 Part B): the bot's face in its own PC app. Looks only: nothing
# here pays. Moods are a small set, each with a word beside the face.
const PIP_MOODS := {"idle": "Idle", "thinking": "Thinking", "happy": "Happy", "oops": "Oops", "sleepy": "Sleepy"}
# What Pip says, 3 to 6 words, only when something happened. A few lines a
# moment, picked by the moment itself, so it rarely repeats. Humble on a loss.
const PIP_LINES := {
	"back": ["I missed you!", "Hello, welcome back!", "Good to see you!", "You're back! Hello!"],
	"buy": ["Bought %s shares!", "Picked up %s shares.", "In with %s shares!"],
	"sell": ["Sold %s shares.", "Cashed in %s shares.", "Out with %s shares."],
	"best": ["A new best!", "Our best yet!", "New record. Nice!"],
	"oops": ["Oops, I'll be careful.", "Bumpy day. Sorry!", "Safety net caught us.", "I'll do better tomorrow."],
	"quiet": ["Quiet market today.", "Just watching for now.", "Nothing to do yet."],
}
# Each bot upgrade gives Pip a small new look (one hat at a time: the best).
# up: "tier" (the bot) or a BOT_UPS key; lv: the level that brings it.
const PIP_LOOKS := [
	{"id": "cap", "name": "Cap", "up": "tier", "lv": 2},
	{"id": "tophat", "name": "Top hat", "up": "tier", "lv": 3},
	{"id": "crown", "name": "Crown", "up": "tier", "lv": 4},
	{"id": "scarf", "name": "Scarf", "up": "net", "lv": 1},
	{"id": "monocle", "name": "Monocle", "up": "res", "lv": 1},
	{"id": "jetpack", "name": "Jetpack", "up": "size", "lv": 2},
]
const PIP_HATS := ["cap", "tophat", "crown"]
const PIP_AWAY_S := 600.0        # back after this long: Pip says what happened while you were away
const PIP_BUBBLE_S := 5.0        # a speech bubble stays this long

# ---- crypto ------------------------------------------------------------
# symbol, name, price, volatility per minute, staking reward per hour
const COINS := [ # symbol, name, base price (rough real price in £), volatility, lock rate per hour
	["SOL", "Solana", 140.0, 0.012, 0.0012], ["XRP", "XRP", 2.1, 0.018, 0.0024],
	["DOGE", "Dogecoin", 0.15, 0.025, 0.0036], ["BTC", "Bitcoin", 75000.0, 0.008, 0.0006],
	["LINK", "Chainlink", 14.0, 0.015, 0.0018], ["SHIB", "Shiba Inu", 0.000015, 0.03, 0.0045],
	["ADA", "Cardano", 0.6, 0.02, 0.003], ["TRX", "Tron", 0.2, 0.022, 0.003],
	["ETH", "Ethereum", 2800.0, 0.012, 0.0015], ["PEPE", "Pepe", 0.000008, 0.035, 0.006],
	["AVAX", "Avalanche", 25.0, 0.02, 0.0027], ["DOT", "Polkadot", 5.0, 0.024, 0.0033],
	["LTC", "Litecoin", 80.0, 0.014, 0.0018],
]
# 1.1 switched to real coins. Old saves are moved over by _migrate (v10),
# keeping each holding's value in £.
const COIN_RENAME := {"KRV": "SOL", "LMN": "XRP", "ASH": "DOGE", "MRC": "BTC", "TDE": "LINK", "EMB": "SHIB",
	"NVA": "ADA", "PBL": "TRX", "GLT": "ETH", "DRF": "PEPE", "VLT": "AVAX", "QRT": "DOT", "HLO": "LTC"}

const STAKE_LOCK_H := 24.0
# 1.4: a coin's trends and news are sized by its volatility over this middling
# one (0.02), so BTC really moves less than PEPE (before, news and trends were
# the same size for every coin and every coin moved about 35% a day).
const COIN_RISK_MID := 0.02
const COIN_SWING_X := 9.2     # typical 24 h move (root mean square) = volatility x this; 1.8 calmer moods: measured 0.67 of 1.7's 13.7 (24 seeds x 180 days)

# ---- 1.7 step 3: better crypto prices ---------------------------------------
# Market moods: one for all coins at a time (Game.coin_mood()). Each mood sets
# how much coins swing (`vol`, x the coin's own). Bull run and Crash also tilt
# prices each minute and end with a sharp move the other way (`lift`: the log
# move of a middling coin over an average-length mood, and minus it when the
# mood ends), sized so the tilt and the end cancel on average: whatever mood
# shows, the expected move from now on is nothing, so following the banner is
# never a free bet (market_test's mood bot checks it). 1.8 (owner's call):
# calmer moods, the lifts halved and each swing about 15% smaller, so a fair
# coin drifts down about half as fast (BALANCE.md, 1.8). Moods end at random
# (`hours` on average, the same chance every minute, so how long one has run
# says nothing), and the next is picked by `weight`.
# 1.8 wording fix (play test): moods are a modest nudge, so the words promise little
const MOODS := {
	"calm": {"name": "Calm", "blurb": "A little quieter than usual.", "vol": 0.55, "lift": 0.0, "hours": 36.0, "weight": 0.4},
	"bull": {"name": "Bull run", "blurb": "Coins lean up for now, then may drop.", "vol": 0.7, "lift": 0.15, "hours": 24.0, "weight": 0.3},
	"crash": {"name": "Crash", "blurb": "Coins lean down for now, then may bounce.", "vol": 0.85, "lift": -0.175, "hours": 12.0, "weight": 0.15},
	"frenzy": {"name": "Frenzy", "blurb": "A little livelier than usual, both ways.", "vol": 1.2, "lift": 0.0, "hours": 8.0, "weight": 0.15},
}
const MOOD_ORDER := ["calm", "bull", "crash", "frenzy"]
const MOOD_TREND := 0.0    # 1.7 step 3: no hidden trends (they made a 10% move likely to go on: a free trade); the moods are the booms and busts now, in the open
const MOOD_NOISE := 1.0   # each coin's minute-to-minute moves this much bigger, so its day's move (COIN_SWING_X) stays as it was
const MOOD_NEWS := {"calm": "Crypto calms down", "bull": "Bull run: coins lean up", "crash": "Crash: coins lean down", "frenzy": "Frenzy: livelier swings in crypto"}
const MOOD_END := {"bull": "The bull run is over and coins ease back", "crash": "The crash is over and coins recover a little"}
# Bitcoin leads (same minute, never later: a lag would be a free trade): a
# coin's random move is this much Bitcoin's and the rest its own, with its
# size unchanged. Meme coins follow it least and jump on their own.
const COIN_BETA := {"BTC": 1.0, "ETH": 0.9, "SOL": 0.8, "XRP": 0.75, "LINK": 0.8, "ADA": 0.8, "TRX": 0.7,
	"AVAX": 0.8, "DOT": 0.8, "LTC": 0.85, "DOGE": 0.45, "SHIB": 0.35, "PEPE": 0.3}
const MEME_COINS := ["DOGE", "SHIB", "PEPE"]
const MEME_JUMP_H := 0.012     # chance an hour of a meme coin's own jump (about one in 3.5 days)...
const MEME_JUMP := [0.12, 0.35]   # ...of this log size, up or down alike (no free edge)
# H1 (1.7): coin news moves this much of its old size in log terms. A coin's
# price is now fair in money (see Game._market_tick), so its typical path
# drifts down by half its day's variance; news was most of that variance.
const COIN_NEWS_X := 0.5
# H1: the only floor under a coin's fair price, in log below its base: x1e-87,
# years of play away, only so the numbers stay finite (a floor in reach would
# be a one-way bet).
const COIN_FLOOR_LOG := 200.0
const MEME_CALM := 0.85        # meme coins' minute-to-minute noise is this much smaller, so the jumps keep their day's move the same
# Bitcoin halving: every HALVING_DAYS of paid time (play, and time away up to
# the away cap: a clock set forward moves nothing), Bitcoin mining pays half.
# Between halvings it climbs back (fewer miners), from HALVING_LOW to twice
# that just before the next: on average about what other coins pay. It moves
# mining only, never the price, so the countdown is no tip.
const HALVING_DAYS := 14.0
const HALVING_LOW := 0.7
# Price alerts: a quiet line in the news when a coin crosses the price (never a pop-up).
const ALERT_MAX := 8
const ALERT_STEPS := [-25.0, -10.0, -5.0, 5.0, 10.0, 25.0]   # % from today's price, the choices offered
# News size tags, from the move it caused (% either way): Small under the
# first, Big under the second, Huge above. Mining news by its change in speed.
const NEWS_SIZE := [8.0, 25.0]
# Mining (1.1): buy rigs for a coin; they mine that coin all the time.
# Rig prices climb across ALL coins (spreading out doesn't dodge it).
const RIG_BASE := 25000.0
const RIG_GROWTH := 1.7         # each miner costs 70% more than the last
const RIG_MAX := 40              # miners in total
const MINE_YIELD := 0.04         # a miner earns 4% of its price an hour (pays back in about a day)
const MINE_CAP := 0.23           # all mining pays at most 23% of company income (1.2: 25%; 1.8: 23%, as power fell to 5%, so a greedy miner never beats the normal robot)
const MINE_CAP_FLOOR := 2000.0   # ...but never less than £2K an hour, so early miners still pay
const MINE_CAP_TREE := 0.01      # a1 M13: each +100% of the tree's mining lifts the cap a point (whole tree: about +10.6)
# Miner upgrades (1.2): faster chips add mining speed, cooling lifts the cap.
# prices: a fixed price for each level (1.12.x, docs/PRICES.md). min, hours
# and growth are the old 1.6 price, kept only for the 1.7 refund of old saves.
const MINER_UPS := {
	"speed": {"name": "Faster chips", "step": 0.15, "max": 5, "hours": 8.0, "growth": 1.8, "min": 50000.0, "prices": [2.5e4, 5.0e4, 1.0e5, 1.0e9, 1.0e12]},
	"cool": {"name": "Better cooling", "step": 0.05, "max": 3, "hours": 3.0, "growth": 2.0, "min": 100000.0, "prices": [2.5e8, 5.0e12, 1.0e14]},
}
# ---- the PC (1.7) ---------------------------------------------------------
# The only place these two names are typed.
const OS_NAME := "Helios OS"
const TUBE_NAME := "VidTube"
# The PC itself: a fixed price (1.12.x; it was half an hour of income, at
# least £500). After a rebirth it costs PC_REBIRTH_PRICE (the plan: Shares
# and Crypto back in minutes).
const PC_PRICE := 500.0   # 1.8.1: videos from the start
const PC_REBIRTH_PRICE := 2000.0
# Apps, in the order the App Installer lists them. price: one set price
# (1.12.x, owner: "the PC apps to install should just be one set price";
# it was hours of income with a floor; 0 = free). step > 1: listed, "Coming soon" until
# that build step lands. needs: another app that must be installed first.
const PC_APPS := [
	{"id": "stocks", "name": "Stocks", "blurb": "Buy and sell shares", "icon": "chart-line-up", "price": 1.5e4, "size_mb": 3.0, "builtin": false, "step": 1, "needs": ""},
	# 1.9 Part B: Pip, the Bot Trader's own app. Free, and it needs Stocks,
	# as the bot does. "medal": false: not counted for the apps medals, so
	# they stay exactly as hard as before (a free extra app would bring them on).
	{"id": "pip", "name": "Pip", "blurb": "Your trading bot", "icon": "cpu", "price": 0.0, "size_mb": 0.5, "builtin": false, "step": 1, "needs": "stocks", "medal": false},
	{"id": "wallet", "name": "Coin Wallet", "blurb": "Buy, sell and lock coins", "icon": "wallet", "price": 1.5e4, "size_mb": 4.0, "builtin": false, "step": 1, "needs": ""},
	{"id": "miner", "name": "Crypto Miner", "blurb": "Mine coins with your parts", "icon": "cpu", "price": 4.0e4, "size_mb": 6.0, "builtin": false, "step": 1, "needs": "wallet"},
	{"id": "speed", "name": "Speed Test", "blurb": "Test and upgrade your internet", "icon": "gauge", "price": 2000.0, "size_mb": 1.0, "builtin": false, "step": 1, "needs": ""},
	{"id": "notes", "name": "Notepad", "blurb": "Your notes on goals and tips", "icon": "note", "price": 0.0, "size_mb": 0.5, "builtin": false, "step": 1, "needs": ""},
	{"id": "camera", "name": "Camera", "blurb": "Record videos", "icon": "camera", "price": 1000.0, "size_mb": 1.0, "builtin": false, "step": 2, "needs": ""},
	{"id": "editor", "name": "Video Editor", "blurb": "Edit recordings into videos", "icon": "film-strip", "price": 2500.0, "size_mb": 1.5, "builtin": false, "step": 2, "needs": "camera"},
	{"id": "tube", "name": TUBE_NAME, "blurb": "Upload videos and earn", "icon": "play-circle", "price": 5000.0, "size_mb": 0.8, "builtin": false, "step": 2, "needs": "editor"},
	{"id": "studio", "name": TUBE_NAME + " Studio", "blurb": "Your channel's home: charts, promote, team", "icon": "chart-bar", "price": 1.0e4, "size_mb": 3.0, "builtin": false, "step": 2, "needs": "tube"},
	{"id": "mail", "name": "Mail", "blurb": "Sponsor deals and fan mail", "icon": "envelope", "price": 0.0, "size_mb": 2.0, "builtin": false, "step": 2, "needs": "tube"},
	# 1.11: Landfall, a land-grab strategy game (scripts/pc/landfall/). "medal":
	# false: not counted for the apps medals, so they stay as hard as before.
	{"id": "landfall", "name": "Landfall", "blurb": "Take the island", "icon": "flag-checkered", "price": 5000.0, "size_mb": 2.0, "builtin": false, "step": 1, "needs": "", "medal": false},
	{"id": "watch", "name": "Market Watch", "blurb": "Live prices and alerts", "icon": "eye", "price": 5.0e4, "size_mb": 3.0, "builtin": false, "step": 3, "needs": ""},
	{"id": "installer", "name": "App Installer", "blurb": "Get new apps", "icon": "download-simple", "price": 0.0, "size_mb": 0.0, "builtin": true, "step": 1, "needs": ""},
	{"id": "computer", "name": "My Computer", "blurb": "Your parts", "icon": "desktop", "price": 0.0, "size_mb": 0.0, "builtin": true, "step": 1, "needs": ""},
	{"id": "bin", "name": "Bin", "blurb": "A joke file or two", "icon": "trash", "price": 0.0, "size_mb": 0.0, "builtin": true, "step": 1, "needs": ""},
	{"id": "personalise", "name": "Personalise", "blurb": "Wallpapers, colours and icons", "icon": "sparkle", "price": 0.0, "size_mb": 0.0, "builtin": true, "step": 1, "needs": ""},   # 1.8 part 6 (helper W)
]
# After a rebirth step-1 apps download this many times faster (6 MB on
# Dial-up: under a minute).
const PC_REBIRTH_FAST := 16.0
# The build step that has landed: apps and parts with a higher "step" say
# "Coming soon" (1.7 step 2: videos).
const PC_STEP := 2
# Parts. gpu, cpu and cool ARE the mining hardware (game_state keeps them in
# `miners`, so the mining cap, the tree's mining nodes and the Head office
# bonus all still apply): gpu = a miner (priced RIG_BASE x RIG_GROWTH^level,
# max RIG_MAX), cpu = MINER_UPS speed, cool = MINER_UPS cool (their prices
# live there). prices: a fixed price for each level (1.12.x, docs/PRICES.md;
# it was hours of income or mining). step > 1: "Coming soon".
const PC_PARTS := {
	"gpu": {"name": "Graphics card", "icon": "graphics-card", "max": 40, "what": "Mining speed", "step": 1},
	"cpu": {"name": "Processor", "icon": "cpu", "max": 5, "prices": [], "what": "+15% mining a level", "step": 1},
	"cool": {"name": "Cooling", "icon": "fan", "max": 3, "prices": [], "what": "Keeps the PC cool, lifts the mining cap", "step": 1},
	"psu": {"name": "Power supply", "icon": "lightning", "max": 3, "prices": [1.0e6, 1.0e8, 1.0e10], "what": "Lowers the power cost of mining", "step": 1},
	"ram": {"name": "Memory", "icon": "memory", "max": 2, "prices": [2.5e4, 1.0e5], "what": "Edit more videos at once", "step": 2},
	"storage": {"name": "Storage", "icon": "hard-drives", "max": 5, "prices": [1.5e4, 5.0e4, 2.5e5, 5.0e5, 1.0e9], "what": "Keep more recordings", "step": 2},
	"cam": {"name": "Webcam and mic", "icon": "webcam", "max": 5, "prices": [2.5e4, 7.5e4, 5.0e5, 1.0e9, 1.0e11], "what": "Better recording quality", "step": 2},
}
const PC_PART_ORDER := ["gpu", "cpu", "ram", "storage", "cool", "psu", "cam"]
# Power: this share of gross mining is taken off before the mining cap, by
# power supply level (no separate bill). 1.8 (owner: "remove the power cost
# or make it really low"): 5% at the base power supply (was 20%, 15%, 10%,
# 5%). The cap still balances mining. A power supply level could also lift
# the mining cap PSU_CAP_STEP (now 0: see BALANCE, the greedy miner).
const POWER_SHARE := [0.05, 0.035, 0.02, 0.01]
const PSU_CAP_STEP := 0.0   # 1.8 tried 0.02: a greedy miner then beat the normal robot to 90% (BALANCE)
# Heat = 0.1 idle + 0.5 x cards / HEAT_ROOM[cooling level]; a card that would
# take it over HOT_AT is refused, so the cards allowed are 21 with no cooling,
# then 36, then all 40 (Game.cards_room). A hot PC mines HOT_SLOW less.
const HEAT_ROOM := [14, 24, 34, 44]
const HOT_AT := 0.85
const HOT_SLOW := 0.25
# Internet levels: download speed (Mbps) and the fixed price of the level (1.12.x).
const NET_LEVELS := [
	{"name": "Dial-up", "mbps": 0.056, "price": 0.0},
	{"name": "Broadband", "mbps": 8.0, "price": 5000.0},
	{"name": "Fibre", "mbps": 80.0, "price": 5.0e4},
	{"name": "Full fibre", "mbps": 300.0, "price": 5.0e5},
	{"name": "Gigabit", "mbps": 1000.0, "price": 5.0e6},
]
# Shown hash rate: MH/s for each £ an hour of raw mining (display only).
const HASH_PER_GBP_H := 0.01

# ---- Landfall (1.11) ---------------------------------------------------------
# A land-grab strategy match on the PC pays minutes of reward income
# (Game.reward_income(): plain company income plus rent, no short boosts, so
# the x2 below can never feed itself), at least LF_MIN_INCOME_H an hour.
# BALANCE.md "Landfall (1.11)" has the robot before and after.
const LF_DIFFS := ["easy", "normal", "hard"]
# Minutes of income by difficulty and place: 1st, 2nd, 3rd, then any lower
# place. Knocked out pays nothing.
# 1.12.x fun pass (side systems that matter): x8, so a player who plays
# Landfall most days gets about 5% of their money from it (was under 1%).
const LF_PAY_MIN := {
	"easy": [64.0, 32.0, 16.0, 8.0],
	"normal": [128.0, 64.0, 32.0, 16.0],
	"hard": [180.0, 90.0, 45.0, 18.0],   # x6 (Hard is won most by a skilled player)
}
# r8: a Hard win shared with an ally pays each of you this share of 1st prize
# (an ally made Hard Island a sure thing: 28% to 69% wins for a casual player).
const LF_ALLY_SHARE := 0.5
const LF_MIN_INCOME_H := 1000.0   # the floor a brand-new player is paid on (as the wheel's WHEEL_MIN_H)
const LF_FULL_PER_DAY := 3        # matches started each day that pay in full...
const LF_LATE_SHARE := 0.1        # ...then this share (a play test: a skilled player wins most Hard matches, so later ones must not farm)
const LF_PAID_PER_DAY := 8        # from this many matches a day on, a match is practice and pays nothing
# The first win of the day on each difficulty: a bonus of this many minutes.
const LF_BONUS_MIN := {"easy": 40.0, "normal": 80.0, "hard": 120.0}   # with the pay (1.12.x)
# ...and all of a day's match pay and bonuses together stop at this many hours
# of reward income (1.12.x exploit check: three Hard wins paid about 15 h a day).
const LF_DAY_CAP_H := 6.0
# The first win of the day on any difficulty earns x2 income for 10 minutes,
# kept until used or the day ends; it never stacks with itself.
const LF_SIZES := ["small", "large"]   # Landfall maps: the island (6 min) and the archipelago (10 min)
const LF_SEND_MIN := 5            # the troop slider, percent (OpenFront-style share of troops sent)
const LF_SEND_STEP := 5
const LF_SEND_DEFAULT := 30
const LF_BOOST_MULT := 2.0
const LF_BOOST_S := 600.0
# A finish this soon after the start pays nothing (a match takes minutes: no
# instant fake finish).
const LF_MIN_S := 45.0

# ---- Landfall 1.12: levels, ranks, challenges, looks --------------------------
# BALANCE.md "Landfall levels (1.12)" has the maths. Maps and modes:
const LF_MAPS := ["island", "archipelago", "continent", "river", "daily"]
const LF_MODES := ["ffa", "team"]
const LF_MAP_NAMES := {"island": "Island", "archipelago": "Archipelago", "continent": "Continent", "river": "River", "daily": "Daily"}
const LF_MAX_LEVEL := 100
# Total XP to reach level L is LF_XP_A * (L - 1) ^ LF_XP_P (level 1 is 0): about 4,900 for level 10,
# 42,000 for 50 and 102,000 for 100.
const LF_XP_A := 300.0
const LF_XP_P := 1.27
# One match's XP: place (1st, 2nd, 3rd, lower; knocked out last), then land,
# knockouts, buildings and a win, all by caps, times the multipliers below.
const LF_XP_PLACE := [60, 35, 20, 10]
const LF_XP_OUT := 5
const LF_XP_LAND_PER := 0.1       # a point for each 10 cells taken...
const LF_XP_LAND_MAX := 50        # ...up to this many
const LF_XP_KO := 15
const LF_XP_KO_MAX := 60
const LF_XP_BUILD := 3
const LF_XP_BUILD_MAX := 30
const LF_XP_WIN := 40
const LF_XP_FIRST_WIN := 100      # the first win of each day (flat, after the multipliers)
const LF_XP_DIFF := {"easy": 0.6, "normal": 1.0, "hard": 1.6}
const LF_XP_MAP := {"island": 1.0, "archipelago": 1.2, "continent": 1.4, "river": 1.3, "daily": 1.2}
const LF_XP_TEAM := 1.1
const LF_XP_RIVAL_STEP := 0.03    # each rival over 4 adds this (0.9 to 1.3 in all)
const LF_XP_CAP := 400            # most one match gives (before the practice quarter)
const LF_PRACTICE_XP_N := 6        # practice matches a day that give XP; later ones give none
const LF_XP_PRACTICE := 0.25      # a match past LF_PAID_PER_DAY pays no money: a quarter of the XP
const LF_TAKEN_MAX := 3000        # what one match may report (a cheap guard, never reached)
const LF_KOS_MAX := 12
const LF_BUILDS_MAX := 60
# What each level opens (level needed).
const LF_UNLOCKS := {"port": 2, "factory": 4, "continent": 3, "river": 6, "team": 8, "bombard": 10, "daily": 5}
const LF_UNLOCK_NAMES := {"port": "Ports", "factory": "Factories", "continent": "Continent map", "river": "River map", "team": "Team games", "bombard": "Bombards", "daily": "Daily map"}
# Perks at the start of a match: troops +1% per 5 levels (10% at most), gold +1% per 10 (5% at most), halved on Hard.
const LF_PERK_TROOPS_STEP := 5
const LF_PERK_TROOPS_MAX := 0.10
const LF_PERK_GOLD_STEP := 10
const LF_PERK_GOLD_MAX := 0.05
const LF_PERK_HARD := 0.5
# Income bonus in the main game: +1% on companies and rent per full 10 levels, 10% at most.
const LF_INCOME_STEP := 10
const LF_INCOME_PER := 0.01
const LF_INCOME_MAX := 0.10
# Ranks: floors in points. A win on a map's bigger size and a harder difficulty earns more.
const LF_RANKS := ["Bronze", "Silver", "Gold", "Platinum", "Diamond", "Champion"]
const LF_RANK_PTS := [0, 200, 500, 1000, 1800, 3000]
const LF_RP_WIN := {"easy": 8, "normal": 20, "hard": 32}
const LF_RP_SECOND := {"easy": 3, "normal": 8, "hard": 14}
const LF_RP_LOSS := {"easy": 0, "normal": 6, "hard": 10}   # last place, or knocked out (taken off)
const LF_RP_MAP := {"island": 1.0, "archipelago": 1.25, "continent": 1.5, "river": 1.25, "daily": 1.0}
# Challenges: a pool for each period; 3 daily and 3 weekly are picked by the day / week number.
# stat: played | win | taken | kos | builds | top3 (a match in the first three). diff "normal+" means Normal or Hard.
# map and mode narrow what counts ("" any).
const LF_CHALLENGES := [
	{"id": "d_play2", "kind": "daily", "text": "Play 2 matches", "stat": "played", "need": 2, "xp": 40},
	{"id": "d_play3", "kind": "daily", "text": "Play 3 matches", "stat": "played", "need": 3, "xp": 60},
	{"id": "d_win1", "kind": "daily", "text": "Win a match", "stat": "win", "need": 1, "xp": 60},
	{"id": "d_winn", "kind": "daily", "text": "Win a match on Normal", "stat": "win", "need": 1, "diff": "normal+", "xp": 80},
	{"id": "d_winh", "kind": "daily", "text": "Win a match on Hard", "stat": "win", "need": 1, "diff": "hard", "xp": 120},
	{"id": "d_land300", "kind": "daily", "text": "Take 300 land", "stat": "taken", "need": 300, "xp": 50},
	{"id": "d_land600", "kind": "daily", "text": "Take 600 land", "stat": "taken", "need": 600, "xp": 80},
	{"id": "d_ko1", "kind": "daily", "text": "Knock out a rival", "stat": "kos", "need": 1, "xp": 40},
	{"id": "d_ko3", "kind": "daily", "text": "Knock out 3 rivals", "stat": "kos", "need": 3, "xp": 80},
	{"id": "d_build5", "kind": "daily", "text": "Build 5 buildings", "stat": "builds", "need": 5, "xp": 40},
	{"id": "d_build10", "kind": "daily", "text": "Build 10 buildings", "stat": "builds", "need": 10, "xp": 70},
	{"id": "d_team", "kind": "daily", "text": "Win a team game", "stat": "win", "need": 1, "mode": "team", "xp": 90},
	{"id": "d_daily", "kind": "daily", "text": "Play the Daily map", "stat": "played", "need": 1, "map": "daily", "xp": 50},
	{"id": "d_arch", "kind": "daily", "text": "Win on the Archipelago", "stat": "win", "need": 1, "map": "archipelago", "xp": 90},
	{"id": "d_top3", "kind": "daily", "text": "Finish in the top 3 twice", "stat": "top3", "need": 2, "xp": 50},
	{"id": "d_isle", "kind": "daily", "text": "Win on the Island", "stat": "win", "need": 1, "map": "island", "xp": 50},
	{"id": "w_play10", "kind": "weekly", "text": "Play 10 matches", "stat": "played", "need": 10, "xp": 200},
	{"id": "w_win5", "kind": "weekly", "text": "Win 5 matches", "stat": "win", "need": 5, "xp": 250},
	{"id": "w_winh2", "kind": "weekly", "text": "Win 2 matches on Hard", "stat": "win", "need": 2, "diff": "hard", "xp": 300},
	{"id": "w_land3000", "kind": "weekly", "text": "Take 3,000 land", "stat": "taken", "need": 3000, "xp": 220},
	{"id": "w_ko15", "kind": "weekly", "text": "Knock out 15 rivals", "stat": "kos", "need": 15, "xp": 250},
	{"id": "w_build40", "kind": "weekly", "text": "Build 40 buildings", "stat": "builds", "need": 40, "xp": 200},
	{"id": "w_team3", "kind": "weekly", "text": "Win 3 team games", "stat": "win", "need": 3, "mode": "team", "xp": 300},
	{"id": "w_daily3", "kind": "weekly", "text": "Play the Daily map 3 times", "stat": "played", "need": 3, "map": "daily", "xp": 200},
	{"id": "w_cont", "kind": "weekly", "text": "Win on the Continent", "stat": "win", "need": 1, "map": "continent", "xp": 260},
	{"id": "w_river", "kind": "weekly", "text": "Win on the River", "stat": "win", "need": 1, "map": "river", "xp": 260},
]
const LF_CH_DAILY := 3
const LF_CH_WEEKLY := 3
# Looks: ids and names; the screen owns the colours and pictures (UI.LF_BORDER_*). Level 1 has a default of each.
const LF_LOOKS := {
	"border": [
		{"id": "sun", "name": "Sun", "lvl": 1}, {"id": "ember", "name": "Ember", "lvl": 8},
		{"id": "gold", "name": "Gold", "lvl": 16}, {"id": "ice", "name": "Ice", "lvl": 26},
		{"id": "moss", "name": "Moss", "lvl": 38}, {"id": "sand", "name": "Sand", "lvl": 52},
		{"id": "rose", "name": "Rose", "lvl": 66}, {"id": "steel", "name": "Steel", "lvl": 80},
	],
	"pattern": [
		{"id": "none", "name": "Plain", "lvl": 1}, {"id": "stripes", "name": "Stripes", "lvl": 12},
		{"id": "dots", "name": "Dots", "lvl": 30}, {"id": "checks", "name": "Checks", "lvl": 55},
	],
	"flag": [
		{"id": "none", "name": "None", "lvl": 1}, {"id": "pennant", "name": "Pennant", "lvl": 6},
		{"id": "banner", "name": "Banner", "lvl": 15}, {"id": "ring", "name": "Ring", "lvl": 28},
		{"id": "star", "name": "Star", "lvl": 45}, {"id": "chevron", "name": "Chevron", "lvl": 70},
	],
	"title": [
		{"id": "recruit", "name": "Recruit", "lvl": 1}, {"id": "scout", "name": "Scout", "lvl": 5},
		{"id": "settler", "name": "Settler", "lvl": 10}, {"id": "captain", "name": "Captain", "lvl": 15},
		{"id": "warden", "name": "Warden", "lvl": 25}, {"id": "marshal", "name": "Marshal", "lvl": 35},
		{"id": "admiral", "name": "Admiral", "lvl": 45}, {"id": "tactician", "name": "Tactician", "lvl": 55},
		{"id": "warlord", "name": "Warlord", "lvl": 65}, {"id": "sovereign", "name": "Sovereign", "lvl": 75},
		{"id": "legend", "name": "Legend", "lvl": 90}, {"id": "champion", "name": "Sol Champion", "lvl": 100},
	],
}
const LF_LOOK_SLOTS := ["border", "pattern", "flag", "title"]


static func pc_app(id: String) -> Dictionary:
	for a in PC_APPS:
		if String(a["id"]) == id:
			return a
	return {}


# ---- videos (1.7 step 2) ----------------------------------------------------
# Record (Camera) -> edit (Video Editor) -> upload (VidTube) -> views, pay,
# subscribers. All the tuning lives here; game_state.gd has the rules.
# Topics, in the order the Camera lists them.
const VID_TOPICS := ["crypto", "business", "gaming", "cooking", "cars", "tech", "vlogs", "pranks"]
const VID_TOPIC_NAMES := {"crypto": "Crypto", "business": "Business", "gaming": "Gaming", "cooking": "Cooking",
	"cars": "Cars", "tech": "Tech reviews", "vlogs": "Vlogs", "pranks": "Pranks"}
# Lengths: rounds of the mini-game (1, 2, 3), editing minutes with no parts,
# upload size (MB), and how views and pay scale (Long pays more per view).
# 1.9.3 (owner: "we don't need it to be a chore to make a video"): editing
# takes about a quarter of the old 8, 15 and 25 minutes; 1.11.4 halves it
# again (1, 2 and 3 minutes). "rpm" is pay per view against a Normal video
# (VID_RPM_H): a Long one carries more adverts.
const VID_LENGTHS := [
	{"name": "Short", "rounds": 1, "edit_min": 1.0, "mb": 40.0, "views": 0.8, "rpm": 0.7, "sponsor": 0.5},
	{"name": "Normal", "rounds": 2, "edit_min": 2.0, "mb": 100.0, "views": 1.0, "rpm": 1.0, "sponsor": 0.8},
	{"name": "Long", "rounds": 3, "edit_min": 3.0, "mb": 200.0, "views": 1.1, "rpm": 1.35, "sponsor": 1.0},
]
# Recording: the webcam and mic close this share of the gap to 100 per level.
const VID_CAM_STEP := 0.05
# Storage: recordings and videos not yet uploaded the PC can hold.
const VID_REC_BASE := 2
const VID_REC_PER_LEVEL := 2
# Quick record (owner): after this many mini-game recordings, a recording at
# this share of your average mini-game score (rounded down: never above it).
const VID_QUICK_AFTER := 20
const VID_QUICK_SHARE := 0.9
# Calm (Camera, an accessibility choice): the games run slower with wider
# windows, so a round played on Calm counts at this share of its score (a
# careful player scores about 97 on Calm against 87 without: 0.85 puts the
# two level or below; mini-game rounds measured in BALANCE.md).
const VID_CALM_SHARE := 0.85
# Editing: memory levels 0, 1, 2 allow 1, 2, 3 edits at once. Speed: each
# processor level +20%, each graphics card +2.5% (up to 20 cards). A hot PC
# edits HOT_SLOW slower.
const VID_EDIT_CPU := 0.2
const VID_EDIT_GPU := 0.025
const VID_EDIT_GPU_MAX := 20
# Editing skill: levels 1 to 50; level L needs VID_XP_K x (L - 1)^2 points in
# all. An edit gives VID_XP_ROUND points a mini-game round. Skill closes up to
# VID_SKILL_GAP of the gap to 100 (at level 50); effects add their points.
const VID_SKILL_MAX := 50
const VID_XP_K := 15.0
const VID_XP_ROUND := 10.0
const VID_SKILL_GAP := 0.5
const VID_EFFECTS := [
	{"level": 5, "name": "Subtitles", "pts": 2},
	{"level": 15, "name": "Music", "pts": 3},
	{"level": 30, "name": "Colour grade", "pts": 4},
]
# Thumbnail styles (1.8: how well each suits a video is seeded per video, VID_THUMB_FITS).
const VID_THUMBS := ["Shocked face", "Big text", "Clean"]
# Titles: each topic has six; a video offers three (picked by its id). The
# number marks the catchy ones: on a day the topic trends the catchiest of a
# video's three pulls VID_TREND_TITLE more (1.8: how well each fits is seeded
# per video, VID_TITLE_FITS).
const VID_TITLES := {
	"crypto": [["I tried mining for a week", 1.0], ["Why every coin fell today", 1.1], ["Coins explained in ten minutes", 0.95], ["My wallet after one month", 1.05], ["Is this the next big coin?", 1.15], ["The quiet crash nobody saw", 1.0]],
	"business": [["How I started with nothing", 1.1], ["Five rules for a small shop", 1.0], ["A day running ten companies", 1.05], ["Why most firms fail early", 0.95], ["I bought a failing business", 1.15], ["What a boss really earns", 1.0]],
	"gaming": [["I played for 24 hours straight", 1.1], ["The hardest level ever made", 1.15], ["Beginner tips that actually work", 0.95], ["Ranking every boss fight", 1.0], ["My worst match ever", 1.05], ["Is this game worth it?", 1.0]],
	"cooking": [["Dinner for four on a tenner", 1.1], ["The perfect toast, tested", 1.0], ["Five-minute breakfasts", 0.95], ["I cooked like a chef for a day", 1.05], ["The sauce that changed everything", 1.15], ["Baking bread for beginners", 1.0]],
	"cars": [["I drove the slowest car in town", 1.1], ["Restoring a rusty classic", 1.05], ["Cheap cars that feel expensive", 1.0], ["What a full service really costs", 0.95], ["The fastest car I have ever driven", 1.15], ["First drive in my new car", 1.0]],
	"tech": [["My desk setup for this year", 1.0], ["Is the cheap phone any good?", 1.1], ["I built a PC from spare parts", 1.15], ["Ten apps I use every day", 0.95], ["Laptop after a year of use", 1.0], ["The gadget nobody needs", 1.05]],
	"vlogs": [["A normal day in my life", 0.95], ["I moved house", 1.05], ["Saying yes to everything for a day", 1.15], ["My week in five minutes", 1.0], ["Answering your questions", 1.0], ["The worst holiday ever", 1.1]],
	"pranks": [["Fake spider in the kitchen", 1.1], ["Swapping the salt and sugar", 1.05], ["The invisible wall prank", 1.15], ["My friend fell for it again", 1.0], ["Office pranks that went too far", 1.05], ["Pranking my own mum", 1.0]],
}
# Trending: one or two topics a day. A strong crypto mood (Game.market_mood
# far from 50) makes Crypto trend. A trending topic gets VID_TREND_X views and
# pay; a video's catchiest title gets VID_TREND_TITLE more on a trending day.
const VID_TREND_X := 1.3
const VID_TREND_TITLE := 1.1
const VID_TREND_MOOD := 30.0   # |mood - 50| at least this: Crypto trends (1.8 calmer moods: 30, about 10% of hours; was 45 in 1.7, 40 in 1.7 step 3, 20 before; BALANCE.md)
# Views: a video's views are (base + subscribers x per-sub) x quality x
# length x trend x title x thumbnail; they arrive over paid time as
# 1 - e^(-age / VID_TAU) (most within three days) and stop at VID_DONE_TAU taus
# (99.75% in).
const VID_BASE_VIEWS := 2000.0
const VID_VIEWS_PER_SUB := 0.4
const VID_SUB_SAT := 5.0e7     # per-sub views shrink as the channel nears this
const VID_TAU := 86400.0
# 1.8 (owner: six uploads got about 120 views): VID_FAST_SHARE of a video's
# views come in the first hours (an hour's curve), so a new video shows views
# within a minute and most of a day's in the first few hours.
const VID_TAU_FAST := 3600.0
const VID_FAST_SHARE := 0.2
# Uploads never crawl slower than this (Mbps): Dial-up's 0.056 took 4 hours
# for a Normal video, one at a time; 1.8: 13 minutes at 1 Mbps; 1.9.3: 4 Mbps,
# a Normal video in about 3 minutes, a Long one in 7 (Broadband: under 2).
const VID_UP_MIN_MBPS := 4.0
const VID_DONE_TAU := 6.0
const VID_SUB_RATE := [0.01, 0.03]   # new subscribers a view: base + extra x (quality/100)^2
const VID_LIKE_RATE := [0.02, 0.04]  # likes a view: base + extra x quality/100
const VID_SUBS_MAX := 1.0e12
# Viral: a seeded roll per video (a backup can't re-roll it) against the
# viral chance (1.8: VID_VIRAL_*, below), views x VID_VIRAL_X[0] to [1].
# 1.8: x3 to x7 (was x5 to x15): a keen creator now goes viral about two to
# three times as often (it does things right), so a hit is a little smaller
# and the extra views a video can expect stay as in 1.7 (BALANCE.md).
const VID_VIRAL_X := [3.0, 7.0]
# ---- video views and pay (1.11.4): every tuning value in one place ----
# Views: reach first (VID_BASE_VIEWS plus VID_VIEWS_PER_SUB a subscriber,
# shrinking near VID_SUB_SAT), then quality (0.3 + 0.7 x (q/100)^2), length,
# the upload choices (title fit, thumbnail fit and style, the pair, a trend),
# the day's soft limit, then seeded luck (VID_LUCK_*: one roll a video, fixed
# by the game and the video, so a backup or another pick can't re-roll it)
# and the rare viral roll. The upload screen shows each choice's likely range
# (VID_RANGE_Z either side of the middle: about 8 in 10 videos land inside).
const VID_LUCK_SD := 0.25            # spread of luck (log): x0.73 to x1.38 for 8 in 10
const VID_LUCK_CLAMP := [0.55, 1.8]  # luck never outside these
const VID_RANGE_Z := 1.2816          # the range shown: the 10th to the 90th percentile
# Thumbnail styles trade views for subscribers (the upload screen's labels):
# each multiplies views and new subscribers a view (on top of how well the
# style suits this video, VID_THUMB_FITS).
const VID_THUMB_STYLE := [
	{"views": 1.08, "subs": 0.8, "tag": "More views, fewer subs"},
	{"views": 1.0, "subs": 1.0, "tag": "Balanced"},
	{"views": 0.94, "subs": 1.25, "tag": "More subs, fewer views"},
]
# Pay is for views only (owner, 1.11.4): equal views pay the same whatever
# the subscriber count, from the first view. Pay per 1,000 views is
# VID_RPM_H hours of reward income (x the length's "rpm"). A big video's pay
# bends towards VID_PAY_CAP_H hours x the length's rpm (raw / sqrt(1 + (raw / cap)^2)),
# with a slow tail (x (1 + VID_PAY_TAIL x ln(1 + raw / cap))), so one
# huge or viral video never outearns companies. Both soft limits (below,
# fixed at upload) still apply, so the pay shown is the pay paid.
const VID_RPM_H := 0.9     # 1.12.x fun pass: was 0.34 (video money about 3% of all earned for a keen creator)
const VID_PAY_CAP_H := 2.5 # was 1.4
const VID_PAY_TAIL := 0.15   # past the bend, pay still grows slowly (x1.35 at 10 times the cap)
# Brand deals still grow with the channel (1 + VID_PAY_SUBS x
# log10(subs / 1,000)) and open at VID_PAY_SUBS_MIN subscribers; so does a
# promotion's ad pay. The soft limits: the first VID_FULL_DAY uploads a day
# get full views and pay, upload n (VID_FULL_DAY / n)^2 of them (a day is
# 24 h of paid time, never the calendar: VID_DAY_S); and while video money
# (views pay, sponsor pay spread over each video's views, and merch) is more
# than VID_SOFT_SHARE of reward income an hour, a new upload's pay and
# sponsor pay, and merch now, are (VID_SOFT_SHARE / that share)^2 of theirs
# (stress test, all video money, at most 40%).
const VID_PAY_SUBS := 0.2
const VID_PAY_SUBS_MIN := 1000.0
const VID_FULL_DAY := 4
const VID_DAY_S := 86400.0   # E2: the day's soft limit counts days of paid time (channel.t), never the calendar
const VID_SOFT_SHARE := 0.18
# Sponsors (Mail): from VID_PAY_SUBS_MIN subscribers, an offer every
# VID_SPONSOR_EVERY_S of paid time, at most VID_SPONSOR_MAX open. Pay:
# VID_SPONSOR_H hours of reward income (at the offer) x the subscriber factor.
# An offer waits VID_SPONSOR_WAIT_S for an answer; once accepted, upload a video
# of its topic within VID_SPONSOR_DUE_S (paid time).
const VID_SPONSOR_EVERY_S := 12.0 * 3600.0
const VID_SPONSOR_MAX := 2
const VID_SPONSOR_H := 1.0
# E1: the offer is what a good Long video earns (quality VID_SPONSOR_GOOD or
# more). A video earns offer x its length's "sponsor" share (VID_LENGTHS) x
# (FLOOR + (1 - FLOOR) x min(1, (quality / GOOD)^2)) x both soft limits,
# fixed at upload (upload_preview shows it).
const VID_SPONSOR_GOOD := 80.0
const VID_SPONSOR_FLOOR := 0.2
const VID_SPONSOR_WAIT_S := 24.0 * 3600.0
const VID_SPONSOR_DUE_S := 36.0 * 3600.0
# Who the offer is from: plain words, never a brand.
const VID_SPONSOR_NAMES := ["A snack maker", "A games studio", "A phone case shop", "A coffee roaster", "A sports drink", "A bike shop", "A meal kit", "A study app"]
# Merch: from VID_MERCH_SUBS subscribers, a share of reward income an hour
# (more at each creator award).
const VID_MERCH_SUBS := 100000.0
const VID_MERCH_SHARE := [0.02, 0.03, 0.04]   # Silver, Gold, Diamond
# Creator awards (medals): Silver, Gold, Diamond.
const VID_AWARDS := [[100000.0, "Silver"], [1000000.0, "Gold"], [10000000.0, "Diamond"]]
# Videos kept in the list: past this the oldest finished ones go first (their
# views are already in the channel's totals), then the oldest still getting
# views (the little they had left is lost), so a save never grows without end.
const VID_KEEP := 100
# Rebirth (owner): the channel keeps this share of its subscribers and half
# its editing skill level.
const VID_REBIRTH_SUBS := 0.2
const VID_REBIRTH_SKILL := 0.5

# ---- the channel, 1.8 (PLAN_1.8.md Part 2 and 2b) ---------------------------
# Titles and thumbnails (owner, 1.8: no slot is always best). A video's three
# titles get these fits, and its three thumbnail styles these, each in an
# order seeded by the video (and its topic and length); the options are shown
# in a seeded order too. One seeded title and thumbnail pair also suits each
# other (VID_COMBO_X), so the best pick needs a look at both. A careful pick
# averages about x1.28 (1.7's best about x1.28), a careless one about x1.07.
const VID_TITLE_FITS := [0.95, 1.03, 1.1]
const VID_THUMB_FITS := [0.95, 1.03, 1.1]
const VID_COMBO_X := 1.17
# Viral chance (Part 2b): VID_VIRAL_BASE plus a share for each thing done
# well, at most VID_VIRAL_MAX. Quality counts from VID_VIRAL_Q[0] to full at
# [1]. A careless video sits near 1 to 2%, a well-made one 5 to 8%,
# everything right about 12%.
const VID_VIRAL_BASE := 0.01
const VID_VIRAL_MAX := 0.15
const VID_VIRAL_Q := [40.0, 90.0]
const VID_VIRAL_PTS := {"quality": 0.03, "trend": 0.015, "title": 0.01, "thumb": 0.01, "length": 0.01, "streak": 0.015, "promo": 0.01, "small": 0.0075}
const VID_GRACE_EVERY := 7             # C6: a missed posting day is forgiven once in this many paid days
const VID_VIRAL_STREAK := 3          # upload days in a row for the full streak share (fewer: a third a day)
const VID_VIRAL_SMALL := [10000.0, 100000.0]   # under the first: the full small-channel lift; under the second, half
# The length each topic suits best (1 Short, 2 Normal, 3 Long).
const VID_TOPIC_LEN := {"crypto": 2, "business": 3, "gaming": 3, "cooking": 2, "cars": 3, "tech": 3, "vlogs": 1, "pranks": 1}
# Starter boost (1.8.1, owner: "the first 20 videos need a boost"): the first
# uploads of a run lift the video's base views (VID_BASE_VIEWS, the part that
# doesn't come from subscribers) by these, so likes and new subscribers rise
# with them; 1.11.4: views pay, so the boost lifts pay too (the share limit
# still holds it, and the keen creator robot plays it). A big channel barely notices it, so a
# rebirth (which gives it again) can't farm it. Entry 0 is the largest.
const VID_START_BOOST := [5.0, 4.6, 4.3, 4.0, 3.7, 3.4, 3.2, 3.0, 2.8, 2.6, 2.45, 2.3, 2.15, 2.0, 1.9, 1.8, 1.7, 1.6, 1.55, 1.5]
# Promote (Studio): in-game cash only. Price at most h hours of reward
# income (at least VID_PROMO_MIN x h / the Small's h, so a bigger one always
# costs more).
# Extra views: views x what the video reaches on its own (its base views
# with its quality), times luck, spread evenly over VID_PROMO_S of paid time.
# Luck is seeded per promotion: a + b x r^2 with r 0..1 (mean 1, from 0.3 to
# 2.4). Ad pay from those views: VID_PROMO_PAY of the price x luck (only once
# the channel is paid), so the average promotion pays back a little more
# than its price in a day, some far less, some over three times. The ad pay
# is the price coming back, so it is not video income: it
# is outside the share limit both ways (never cut by it, never cutting a
# next upload). One at a time a video, at most VID_PROMO_DAY a day of paid
# time. Only videos still getting views, once each.
# 1.10.5 (owner: "on the higher income levels promoting is too expensive";
# "3 a day, fine if they profit"): h was 0.5, 1.5, 4 hours (a quarter now,
# so the floors stay), VID_PROMO_PAY 1.0 and VID_PROMO_SHARE 1. Three Big a
# day gain at most 3 x 1 h x 0.4 = 1.2 h of reward income a day on average,
# about 0.6 h in play (BALANCE.md).
const VID_PROMO := [
	{"name": "Small", "h": 0.125, "views": 0.4},
	{"name": "Medium", "h": 0.375, "views": 1.0},
	{"name": "Big", "h": 1.0, "views": 2.2},
]
const VID_PROMO_MIN := 500.0   # 1.8.1: was 5000 (the Small's floor; Medium and Big scale by h)
# 1.8.1 (owner: "£200M to promote a 300-subscriber channel is useless"): a
# promotion costs what its extra views are worth at the video's own pay per
# 1,000 views (its rpm), never more than h hours of income and never under
# the floor. Before pay starts that is the floor. Ad pay is the price x
# luck x VID_PROMO_PAY. 1.10.5: the price is VID_PROMO_SHARE of that worth
# (it was all of it; h hours never bit in the robot: a Medium was about half
# an hour of income, a Big about one).
const VID_PROMO_S := 86400.0
const VID_PROMO_DAY := 3
const VID_PROMO_LUCK := [0.3, 2.1]
const VID_PROMO_PAY := 1.4   # 1.10.5: was 1.0 (break-even on average)
const VID_PROMO_SHARE := 0.5   # 1.10.5: the price is half what its extra views are worth (was all)
const VID_PROMO_HIT := 1.5   # a luck this high counts as "a promoted hit" (channel goal)
# Hire an editor (Studio, Team): one at a time, they edit recordings that
# have waited VID_ED_WAIT_S for an edit while a slot is free, at their own skill level (never closer than
# VID_ED_GAP levels to yours) with effects up to VID_ED_FX_LV (Subtitles
# only), always at least a point under what you would make of it, at speed x
# the PC's. Wage: a share of reward income an hour, paid
# from cash on paid time. They give you no skill. A rebirth lets them go.
const VID_EDITORS := [
	{"name": "Junior", "who": "Sam", "level": 8, "speed": 0.6, "wage": 0.004},
	{"name": "Skilled", "who": "Alex", "level": 18, "speed": 0.85, "wage": 0.01},
	{"name": "Pro", "who": "Robin", "level": 30, "speed": 1.0, "wage": 0.02},
]
const VID_ED_GAP := 3
const VID_ED_FX_LV := 5
const VID_ED_WAIT_S := 1800.0   # a recording waits this much paid time before the editor takes it (one at a time)
# Channel goals (Studio): each pays one golden sun (caught for you), never a multiplier.
const VID_GOALS := [
	{"id": "views_day", "text": "10K views in one play day", "goal": 10000.0},
	{"id": "videos10", "text": "Upload 10 videos", "goal": 10.0},
	{"id": "editor", "text": "An editor finishes an edit", "goal": 1.0},
	{"id": "promo_hit", "text": "A promoted hit", "goal": 1.0},
	{"id": "viral", "text": "Your first viral hit", "goal": 1.0},
	{"id": "streak7", "text": "Upload 7 play days in a row", "goal": 7.0},
	{"id": "views1m", "text": "1M views on one video", "goal": 1000000.0},
]
const VID_DAYS_KEEP := 30   # the channel's daily views and pay, for Studio's chart
# Brand deals (Mail, owner 1.8): made-up senders by topic, plain words,
# never a brand. Some ask for a length or a quality too.
const VID_BRANDS := {
	"crypto": ["A coin wallet maker", "A trading course"], "business": ["An office supplier", "A banking app"],
	"gaming": ["A games studio", "A headset maker"], "cooking": ["A kitchen brand", "A spice shop"],
	"cars": ["A tyre shop", "A car care kit"], "tech": ["A phone case shop", "A laptop maker"],
	"vlogs": ["A travel bag maker", "A coffee roaster"], "pranks": ["A joke shop", "A snack maker"],
}
const VID_DEAL_Q := 60        # a deal that asks for quality asks for this
const VID_MAIL_KEEP := 20     # emails kept (claimed and ended ones go first)


const NEWS_MINE_UP := ["%s mining gets faster", "%s miners earn more"]
const NEWS_MINE_DOWN := ["%s mining pays less", "%s miners earn less"]

# ---- market news ---------------------------------------------------------
const NEWS_STOCK_UP := ["%s wins a big contract", "%s profits beat forecasts", "%s reports record sales", "%s expands overseas"]
const NEWS_STOCK_DOWN := ["%s misses its targets", "%s faces an inquiry", "%s recalls products", "%s boss resigns"]
const NEWS_SECTOR_UP := ["%s shares rally", "Strong week for %s"]
const NEWS_SECTOR_DOWN := ["%s sell-off", "%s shares slide"]
const NEWS_COIN_UP := ["%s soars as big buyers move in", "%s listed on a major exchange"]
const NEWS_COIN_DOWN := ["%s crashes after a hack", "%s whales sell off"]
const NEWS_EVERY_MIN := 45.0  # average minutes between news

# ---- property ----------------------------------------------------------
# name, place, price, kind (house/flats/tower/resort)
const PROPERTIES := [
	["Back Row Terrace", "Port Ellis", 25000.0, "terrace"], ["Millbrook Cottage", "Saltmarsh", 32000.0, "cottage"],
	["Quay View Flat", "Port Ellis", 65000.0, "flats"], ["Larch House", "Redmoor", 140000.0, "house"],
	["Station Lofts", "Ironmere", 380000.0, "loft"],
	["The Granary", "Coldharbour", 1.2e6, "granary"], ["Cliff Top Villa", "Saltmarsh", 2.6e6, "villa"],
	["Northgate Offices", "Ironmere", 5.4e6, "offices"], ["Harbour Row", "Port Ellis", 9.78e6, "flats"], ["Meridian Hotel", "Redmoor", 2.2e7, "hotel"],
	["Kestrel Point", "Port Ellis", 4.8e7, "tower"], ["Halcyon Resort", "Black Tern Isle", 1.1e8, "resort"],
	["Granite Plaza", "Ironmere", 2.6e8, "offices"], ["Red Sun Tower", "Port Ellis", 6.0e8, "tower"],
	["Lantern Bay Resort", "Tern Islands", 1.4e9, "resort"], ["Skyline One", "Redmoor", 3.2e9, "spire"],
	["Ellis Arena", "Port Ellis", 7.5e9, "arena"], ["Sunken Garden Isle", "Tern Islands", 1.2e10, "island"],
	["The Spire", "Port Ellis", 2.0e10, "spire"], ["Crown Sphere", "Redmoor", 2.8e10, "sphere"],
]
const RENT_PER_H := 0.022  # share of price paid as rent each hour
# Company leases (1.12.x fun pass): your companies lease space in what you own, so
# each property also pays PROP_LEASE of plain company income an hour (with
# every property, PROP_LEASE x their count; rent stays a few percent of
# income all game instead of falling to nothing late).
const PROP_LEASE := 0.008
# 1.4: rent differs by kind, so the choice matters (owner review: every
# property paid back in the same 1d 18h). Offices, flats and arenas let best;
# villas, resorts and islands are for show. Averages about 1.0 over the list.
const RENT_KIND := {"terrace": 1.1, "cottage": 0.9, "flats": 1.15, "house": 1.0, "loft": 1.05,
	"granary": 0.95, "villa": 0.85, "offices": 1.2, "hotel": 1.1, "tower": 1.0, "resort": 0.85,
	"spire": 0.9, "arena": 1.15, "island": 0.8, "sphere": 0.95, "lighthouse": 0.9,
	"observatory": 1.0, "skyport": 1.2}


static func rent_rate(i: int) -> float:
	## Share of a property's price paid as rent each hour, before bonuses.
	return RENT_PER_H * float(RENT_KIND.get(String(property(i)[3]), 1.0))
const IMPROVEMENTS := [
	["Fresh paint", 0.04, 0.10], ["New kitchens", 0.08, 0.15], ["Fast internet", 0.03, 0.08],
	["Parking", 0.06, 0.12], ["Rooftop garden", 0.12, 0.20],
]  # name, cost as share of price, extra rent share
# Settled tenants (1.4): each day you own a property (counted like share
# holding days) its rent and value grow, up to a limit. Selling and buying
# back starts again from nothing, so flipping never pays.
const PROP_RENT_GROW := 0.04     # rent +4% a day...
const PROP_GROW_DAYS := 25.0     # ...up to double after 25 days
const PROP_VALUE_GROW := 0.01    # value +1% a day, up to +25%

# ---- homes -------------------------------------------------------------
# Where you live. Moving up is a big one-off cost; each home adds a little
# to all income for good. Index 0 is where everyone starts.
const HOMES := [ # name, place, price, scene
	["Rented room", "Ironmere", 0.0, "flats"],
	["Studio flat", "Port Ellis", 15000.0, "flats"],
	["Terrace house", "Saltmarsh", 120000.0, "terrace"],
	["Town house", "Redmoor", 900000.0, "house"],
	["Harbour penthouse", "Port Ellis", 8.0e6, "tower"],
	["Cliff villa", "Saltmarsh", 9.0e7, "villa"],
	["Country estate", "Coldharbour", 1.2e9, "cottage"],
	["Sky mansion", "Redmoor", 1.8e10, "spire"],
	["Island palace", "Tern Islands", 3.0e11, "island"],
]
const HOME_BONUS := 0.01  # extra income per step up (kept small on purpose)

# ---- managers ------------------------------------------------------------
# ---- milestones and synergies (v1.1) ----------------------------------------
# Owning this many units of one company multiplies its income (they stack).
const MILESTONES := [[5, 1.1], [25, 1.15], [50, 1.25]]
# One-off upgrades: when one company reaches a stage, it can boost another.
# id, name, source company, source stage, target company, income multiplier, cost
const SYNERGIES := [
	["delivery", "Taxi deliveries", "taxi", 3, "food", 1.3, 6.0e4],
	["own_fleet", "Own lorry fleet", "shipping", 3, "shop", 1.3, 5.0e4],
	["parts", "Factory parts", "factory", 4, "dealer", 1.25, 6.0e5],
	["site_gym", "Gyms on site", "construction", 4, "gym", 1.25, 2.0e6],
	["hotel_tv", "Hotel TV", "tv", 3, "hotel", 1.25, 4.0e7],
	["tech_desk", "Bank tech desk", "it", 5, "bank", 1.2, 6.0e7],
	["sponsor", "Club sponsor", "bank", 4, "sports", 1.2, 6.0e8],
	["ore", "Ore to factory", "mining", 3, "factory", 1.3, 4.0e8],
	["fuel", "Jet fuel deal", "oil", 3, "airline", 1.2, 3.0e11],
	["launch_fuel", "Rocket fuel", "oil", 6, "space", 1.2, 1.5e12],
]
# One dial for all company income, set so 1.1's new bonuses keep the same pace.
const INCOME_SCALE := 2.35  # 1.12.x (weaker taps): companies earn more so the pace holds (was 1.95); 1.12.x fun pass: side systems pay more (Landfall, videos, leases), companies a little less, the same pace (was 2.2); 1.11.x faster start (owner: "a bit easier"): was 1.8 (1.4: £10B in 10-12 days; history 0.8, 0.85, 1.05, 1.35)
# Head start (1.8.1, owner: "easy at first, then harder", drawn as a quick
# rise, a flat middle, then a steady climb): company income and taps are
# x(1 + EARLY_X) at the start of a run, falling (by the log of what this run
# has earned) to x(1 - MID_DIP) at EARLY_TO, then back to x1 at MID_TO.
# Per run: a rebirth starts it again. It never rises once a run is past
# EARLY_TO, and what a run earned only goes up, so it can't be held.
# 1.11.x faster start: x4 falling to x1 at £300M, no dip (was x2 to a 15%
# dip at £3M, back to x1 at MID_TO).
const EARLY_X := 3.0
const EARLY_FROM := 1000.0
const EARLY_TO := 3.0e8
const AWAY_FADE := 0.15   # r8: time away re-reads the head start each time the run has earned 15% more
const MID_DIP := 0.0
const MID_TO := 1.0e11
const ACH_BONUS := 0.002      # each achievement adds 0.2% to all income (cap lands near the last ones)
const ACH_BONUS_CAP := 0.15   # but never more than +15% in total
# ---- head office (1.1): one-off upgrades that change the rules -----------
# What each one does (the text below reads these; game_state.gd pays the
# same values, and smoke_test checks the two agree).
const UP_TAP_X := 1.5        # Stronger taps: taps ×1.5
const UP_DEALS := 0.25       # Dealmaker: deals come 25% sooner
const UP_FAST := 0.15        # Fast builders and Express permits: each 15% quicker
const UP_SUN := 1            # Lucky skies: +1 golden sun a day
const UP_LOCK := 0.25        # Better vault: locked coins earn 25% more
const UP_MINE := 0.25        # Card coolers: mining earns 25% more
const UP_MGR_CUT := 0.0      # Better managers: they work for free (MANAGER_CUT without it); R2: was 6% for £2T, worth under £1 an hour
const UP_MGR_PRICE := 2.0e8   # cheap enough that it frees more than it costs inside a few days (smoke checks the numbers)
const MANAGER_CUT := 0.10        # share of that company's income they keep
# id, name, what it does, cost
const UPGRADES := [
	["tap", "Stronger taps", "Taps earn ×%.1f" % UP_TAP_X, 5.0e4],
	["deals", "Dealmaker", "Deals come %d%% sooner" % int(UP_DEALS * 100.0 + 0.5), 3.0e5],
	["fast1", "Fast builders", "Expansions %d%% quicker" % int(UP_FAST * 100.0 + 0.5), 3.0e6],
	["sun", "Lucky skies", "+%d golden sun a day" % UP_SUN, 2.0e7],
	["lock", "Better vault", "Locked coins earn %d%% more" % int(UP_LOCK * 100.0 + 0.5), 1.0e8],
	["mine", "Card coolers", "Graphics cards mine %d%% more" % int(UP_MINE * 100.0 + 0.5), 1.0e9],
	["fast2", "Express permits", "Expansions %d%% quicker again" % int(UP_FAST * 100.0 + 0.5), 2.0e11],
	["mgr", "Better managers", "Managers work for free, not for %d%% of their company" % int(MANAGER_CUT * 100.0 + 0.5), UP_MGR_PRICE],
]
# Away time (1.3.x, Head office): each step lets companies earn one more hour
# while you're away, from OFFLINE_CAP_H (8 h) up to 14 h. The price of each
# step in turn. The first is a day-one buy; the last ones are late-game cash
# sinks. Resets on rebirth like the other Head office upgrades. (Replaced the
# old Overnight crew, +2 h for £1M, and Weekend staff, +2 h for £20B.)
const AWAY_STEP_PRICES := [1.0e5, 5.0e5, 5.0e7, 5.0e9, 5.0e11, 5.0e13]
const MANAGER_COST_X := 1.5      # hire cost = this x the next expansion cost

# ---- golden sun (a small surprise while playing) -------------------------
const SUN_EVERY_MIN := [15.0, 30.0]  # minutes of play between suns
const CASINO_MAX_BET_H := 0.1         # the reference bet: 6 minutes of income (sizes the jackpot; a bet itself may be all your chips)
const CASINO_MAX_WIN_H := 24.0        # one payout is at most a day of income
const CASINO_MIN_BET_CAP := 500.0     # early on you can still bet a little
const CASINO_MIN_WIN_CAP := 1.0e5
# Autospin on the slots: small and normal wins play on. A count of spins
# stops on free spins or a win of AUTO_STOP_BIG_X times the bet; "Until free
# spins" stops on free spins or a win of AUTO_STOP_HUGE_X times the bet.
const AUTO_STOP_BIG_X := 20.0
const AUTO_STOP_HUGE_X := 50.0
# The end of free spins names its total by how many bets it paid (1.11.x):
# the first tier it reaches, biggest first. Under the last one: no tag.
const WIN_TIERS := [[50.0, "Mega win"], [20.0, "Big win"], [5.0, "Nice win"]]
# Jackpot (1.2): one shared, growing pot. Every bet adds JP_SHARE of itself;
# every normal win is trimmed by the same share, so the overall return stays
# about 97%. Each bet has a tiny seeded chance to win it: the pot x your bet's
# share of the max bet. It is the one payout allowed past the 24 h win cap.
## Jackpot (every game but blackjack and video poker, which already pay
## back 99%): a pot kept in hours of base income, so it keeps pace as the
## empire grows. It starts at JP_SEED_H, every bet adds JP_SHARE of itself,
## and it stops at JP_CAP_H. Normal wins in jackpot games pay JP_TRIM less,
## which funds it: return = base x (1 - JP_TRIM) + about the average pot
## (28 h) / (0.1 h x 8,000). 1.11.x (owner: "slightly better odds"): 1 in
## 8,000 (was 12,000), so the cut is 3% (was 2%): a 99% game stays under 100%.
const JP_SHARE := 0.005
const JP_TRIM := 0.03
const JP_CHANCE := 1.0 / 8000.0
const JP_SEED_H := 24.0
const JP_CAP_H := 72.0            # ...nor pays more than this (about 3 days)
const JP_MIN_FRAC := 0.01         # only bets of at least 1% of the max bet roll for it
## Bonus buys (1.11.x): how many free spins a buy gives is decided when it
## is bought (salted and saved, like the jackpot roll): the machine's usual
## count (SlotMath.BUY_SPINS, ForgeMath.BUY_SPINS) most of the time, the next
## one about 15% and the top one about 5%. More scatters land to match.
const BUY_SPIN_ODDS := [0.80, 0.15, 0.05]
# Auto clicker (Earn): [cost, taps a second]. Each auto tap is worth half a
# normal tap, it only runs while you play (pauses after AUTO_IDLE_S without a
# touch), and each auto tap adds AUTO_HEAT to its own heat (a1 M7: not the
# thumb's), so a long session tires it: after about 20 minutes at the top
# speed it slows to AUTO_TIRED_RATE taps a second (levels 1 and 2 never tire).
# 1.3.1: was a tap every 2 s up to every 0.5 s, which felt too slow to buy.
# Each level pays back in about 10 to 30 minutes of play when bought.
# 1.9.2 (owner: "not really worth its cost"): faster at every level (was 1 to
# 6 a second); its heat per tap was cut so the top level still tires after
# about 18 minutes, to the same 2 a second as before (long sittings barely move).
const AUTO_LEVELS := [[5.0e3, 2.0], [6.0e4, 3.0], [8.0e5, 4.0], [1.5e7, 5.0], [5.0e8, 6.0], [1.5e10, 8.0]]
const AUTO_TAP_SHARE := 0.5
const AUTO_HEAT := 0.25           # heat each auto tap adds to its own heat (a1 M7: never the thumb's)
const AUTO_COOL := 0.5            # its heat cools this much a second (by the clock between runs too)
const AUTO_TIRED_RATE := 2.0      # past AUTO_HEAT_MAX it slows to this many taps a second (full pay)
const TAP_INCOME_SHARE := 0.0001  # each tap also pays this many hours of income (1.12.x: was 0.0006, 7 taps a second paid 60 to 100 times the companies)
const TAP_GROW := 1.7               # each level's tap x (1.12.x: was 1.9), from £4 (was £2.50)
const COMBO_START := 10           # taps in a row before the combo pays
const COMBO_FULL := 300           # combo where the bonus tops out (1.11.x owner: slower, was 100)...
const COMBO_MAX_MULT := 3.0       # ...at x3 a tap (was x2; x2 now comes at 155)
const TAP_CAP_S := 7.0          # paid taps a second at most (faster than any thumb); extra taps light the tower and pay nothing
const AUTO_HEAT_MAX := 1200.0    # the auto clicker's heat before it slows to AUTO_TIRED_RATE (your own taps never tire: owner 1.11.x removed "Tired")
const AUTO_IDLE_S := 120.0
# Keep clicking while idle (1.10.x): with nobody tapping for AUTO_IDLE_S (on a
# PC: not active), the auto clicker keeps going at this slower pace, so a game
# left open overnight earns a little more, never the whole game in days.
const AUTO_IDLE_RATE := 0.1
# Desktop (Game.desktop, the Windows build): a PC is often left open all day,
# so open is not the same as playing. After DESK_IDLE_S with no input, or
# DESK_MOVE_ONLY_S with the mouse only moving (no click, key or wheel: a
# mouse jiggler), or DESK_BLUR_S with the window in the background or
# minimised, the game goes away exactly as a phone does when closed: income
# then counts under the away cap and the away card shows on return (unless
# Keep running when idle, on by default since 1.10.x: then an open window
# never goes away). Deals, golden suns and the boost's play wait only count
# while you are active: focused, with input in the last DESK_ACTIVE_S; the
# auto clicker too, unless Keep clicking while idle (AUTO_IDLE_RATE). A gap of
# more than DESK_GAP_S between frames (the PC slept) is time away too.
# The phone never uses any of these.
const DESK_IDLE_S := 300.0
const DESK_MOVE_ONLY_S := 1200.0
const DESK_BLUR_S := 300.0
const DESK_ACTIVE_S := 60.0
const DESK_GAP_S := 30.0
# Waiting times (Game.afford_text): while companies earn less in an hour than
# TAP_BEATS_S seconds of steady tapping, a wait is given as tapping time at
# TAP_PACE taps a second (no combo, crits or boost, so it is never optimistic).
const TAP_PACE := 2.0
const TAP_BEATS_S := 120.0
const TAP_BEATS_NOW_S := 600.0    # the same while you are tapping (a tap in the last TAP_NOW_S): the wait shown is the one you will have
const TAP_NOW_S := 30.0
const TAP_PLAN_S := 800.0         # a wait longer than this much steady tapping is shown as income time instead
# Free daily wheel in the casino: [kind, minutes of income, weight].
# Average about 26 minutes of income a day (2,610 / 100), so it's a treat, not a shortcut.
const WHEEL := [
	["cash", 5.0, 22], ["chips", 10.0, 18], ["cash", 10.0, 16], ["chips", 20.0, 12],
	["cash", 20.0, 12], ["chips", 45.0, 8], ["cash", 60.0, 7], ["cash", 180.0, 5],
]
const WHEEL_MIN_H := 1000.0   # the wheel pays on at least this much an hour (a run with no company yet)
# Bank (1.2, raised in 1.4). Savings earn interest every hour, capped so they
# never beat running companies. Loans are paid back in set instalments; if
# cash is short on a payment, it goes into the minus and income pays it off
# first. 1.4 (owner: "it seems pointless"): savings pay four times as much on
# up to 12.5 hours of income, and a loan is twice as big and runs two days, so
# one spent on a company that pays back within about 40 hours pays for itself.
# Borrow or save, never both: savings earn nothing while you owe, a loan can't
# start while a fixed term runs, and a term can't start while you owe.
const BANK_RATE_H := 0.008        # savings interest per hour (0.8%; 1.2 to 1.3: 0.2%)
const BANK_CAP := 0.10            # interest at most 10% of base income an hour (was 5%)
const BANK_CAP_FLOOR := 100.0     # (and at least £100/h of room early on)
# Auto deposit (1.4.x): a switch on the Bank page. Every pound earned goes
# straight into savings, up to the full-rate line (the rest to cash). Never
# while you owe, never during a casino round, never a withdrawal.
const LOAN_MAX_H := 12.0          # borrow up to 12 hours of base income (was 6)
const LOAN_MIN := 5000.0          # or at least this much
const LOAN_EVERY_H := 8.0         # a payment every 8 hours (was 4 h)
# Loan terms (1.11.x, owner: "pay off early for less interest, pick how soon to
# pay back for lower rates, pay off however much you want"). Interest runs by
# the hour on what you still owe, so paying early costs less. Each term's rate
# is set so a loan held to the end costs its "fee" (2 days at 20% is the old
# loan exactly). Each payment is the interest so far plus an equal part of
# what is still owed. [hours, interest if held to the end, payments]
const LOAN_TERMS := [[24, 0.10, 3], [48, 0.20, 6], [96, 0.38, 12]]   # per hour on what is owed: 0.63%, 0.71%, 0.73% (longer never cheaper)
const LOAN_TERM_DEFAULT := 1      # 2 days, as before
# R2 (borrow every day was the best move all game): each loan adds LOAN_HEAT_X
# of extra interest to the next one, falling back by 1 every LOAN_HEAT_DAYS
# days (so one well-timed loan is as cheap as ever; a daily borrower pays x2,
# x3 ... on the same terms), at most LOAN_HEAT_MAX loans' worth.
const LOAN_HEAT_X := 1.0
const LOAN_HEAT_DAYS := 3.0
const LOAN_HEAT_MAX := 6.0
const LOAN_MIN_FEE := 0.02        # at least 2% of the loan in interest, however soon it is paid (no free borrow-and-repay)
# Fixed-term savings (1.2): lock cash for a set time at a set rate. Well
# above savings, so locking money away is worth it; borrowing to lock is
# ruled out (see above). The total locked is capped at TERM_CAP_H hours of
# base income. 1.4: rates up by about half (1.25% to 1.4% an hour).
const TERMS := [[1, 0.30], [3, 0.95], [7, 2.40]]   # days, total interest (1.2 had 20%, 66%, 170%; now 30%, 95%, 240%)
const TERM_CAP_H := 24.0
const TERM_CAP_MIN := 1000.0     # 1.3.x: was £10K, which early on let a day of locking pay about half a day of income
const TERM_BREAK_FEE := 0.05      # break early: no interest, and 5% of what you locked
# C2 (1.9): a rebirth opens at REBIRTH_MIN added. Points still come from
# RBP_REF, so the same money gives the same points as before: £10B gives
# 110, £1B gives 51, £100M 23. 1.11.x faster start: the first rebirth opens
# at £100M (about day 3.5; was £1B, about day 9.5), later ones at £1B as
# before (Game.rebirth_min), so the second run still means something.
const REBIRTH_MIN := 1.0e8           # net worth the first run must add to rebirth
const REBIRTH_MIN_NEXT := 1.0e9      # and every later run, on top of its start cash
# 1.12.x (owner: "I just rebirthed in 40 minutes"): later runs open at more
# as the tree grows: REBIRTH_MIN_NEXT x (points earned in all / REBIRTH_MIN_PTS)
# to the power REBIRTH_MIN_POW, at most REBIRTH_MIN_TOP.
const REBIRTH_MIN_PTS := 100.0
# r7: 2.5 and 1.0e17 until a sitter who holds the combo was measured (runs of
# 46 minutes from 350 nodes). Kept for the run under way when that changed.
const REBIRTH_MIN_POW := 3.25
const REBIRTH_MIN_TOP := 5.0e17
const REBIRTH_MIN_POW_V57 := 2.5
const REBIRTH_MIN_TOP_V57 := 1.0e17
const RBP_REF := 1.0e10              # the points curve's anchor: RBP_A points at this much added (1.11.x)
# First rebirths bonus (C2, owner: "bigger early rebirths"): rebirth N + 1
# pays REBIRTH_BONUS[N] on top: x times its points (the extra at most cap,
# so waiting months can't turn it into most of the tree), plus add. The first
# makes the second run quicker; the second buys enough tree for a third run
# of about ten days. Good time (Game.rebirth_good_time) shows as soon as each
# of them opens; after that, once waiting stops adding to points per day.
# 1.11.x: the first is x8 (was x4), as it now opens at a tenth of the money.
# 1.11.x square-root curve: the second's flat +10,000 is folded into the curve (it hid the growth; its Good time at the opening stays), the first is x4.2 so it still buys what it did (cap 600 x RBP_TREE_X / RBP_SCALE).
const REBIRTH_BONUS := [{"x": 4.2, "cap": 138, "add": 0}, {"x": 2.2, "cap": 60, "add": 0}]   # the second is x2.2 (1.12.x): it paid 38 to 45 points where the first paid 42 to 50, for a longer run
# C4 (1.9): run twists. At each rebirth you pick one of three for the next
# run: Calm (always offered) and two others, in turn by the rebirth count
# (RUN_TWIST_OFFERS). pts: extra rebirth points at the run's end, on its own
# points (not on a first rebirths' bonus). Each changes how the run plays:
#   biz: company income x; rent: rent x; mine: mining pay x (after its cap);
#   days: the extra points only if you rebirth within this many days of the
#   run's start; race: the same, within this share of your last run's days.
#   deep: from this stage companies pay x deep_hi, below it x deep_lo.
#   demand_h, hot, slow: the demand clock and its swings for this run.
#   exp_x, exp_t: expansion price and build time x; unit_x: unit price x.
#   away_h: time away counts for up to this many hours.
# The first time a plan is finished it pays PLAN_FIRST_PTS more.
const RUN_TWISTS := [
	{"id": "calm", "name": "Calm run", "line": "No twist. Plays as always.", "pts": 0.0},
	{"id": "crypto", "name": "Crypto boom", "line": "Mining pays ×2. Companies earn 15% less.", "pts": 0.05, "mine": 2.0, "biz": 0.85},
	{"id": "landlord", "name": "Landlord", "line": "Rent ×2. Companies earn 15% less.", "pts": 0.10, "rent": 2.0, "biz": 0.85},
	{"id": "sprint", "name": "Sprint", "line": "Rebirth within 2 days for the extra points.", "pts": 0.20, "days": 2.0},
	# Run plans: real rules, not only a bigger number. Append only (saves and
	# past runs hold the index); Sprint above is no longer offered.
	{"id": "deep", "name": "Specialist", "line": "Companies at stage 5 or more pay ×1.5. Below that they pay 30% less.", "rent_line": "Homes lease to your companies, so rent follows what each one earns.", "pts": 0.10, "deep": 5, "deep_hi": 1.5, "deep_lo": 0.7},
	{"id": "market", "name": "Open market", "line": "Demand moves every 2 hours. In demand pays ×2, quiet pays half.", "pts": 0.10, "demand_h": 2.0, "hot": 2.0, "slow": 0.5},
	{"id": "builder", "name": "Builder", "line": "Expansions cost half and build 4 times as fast. Units cost 50% more.", "pts": 0.10, "exp_x": 0.5, "exp_t": 0.25, "unit_x": 1.5},
	{"id": "away", "name": "Hands off", "line": "Time away pays for up to 24 hours. Companies earn 10% less.", "pts": 0.05, "away_h": 24.0, "biz": 0.9},
	{"id": "race", "name": "Race", "line": "Finish quicker than your last run for the extra points.", "pts": 0.20, "race": 0.9},
]
# Each plan's three steps, one at a time, counted in that run: [metric
# (Game.plan_count), amount, words]. They fall in the days a new run climbs
# back over old ground. Each pays PLAN_STEP_H hours of reward income.
const PLAN_STEPS := {
	"crypto": ["rigs", "Own %s mining rigs", [2, 6, 11]],
	"landlord": ["props", "Own %s properties", [2, 4, 7]],
	"deep": ["deep", "Have %s companies at stage 5", [2, 5, 9]],
	"market": ["hot", "Start %s expansions while in demand", [2, 6, 12]],
	"builder": ["expansions", "Finish %s expansions this run", [12, 35, 60]],
	"away": ["away", "Be paid for %s hours away this run", [10, 30, 60]],
	"race": ["worth", "Reach a net worth of %s", [1000000, 10000000, 100000000]],
}
const PLAN_STEP_H := 1.0
const PLAN_MISSED := "No plan picked in time: this run is Calm."
# The pages that say a plan's rule while it runs (Game.plan_note): "biz"
# Business, "rent" Property, "mine" the Miner, "office" Head office.
const PLAN_PAGES := {
	"crypto": ["biz", "mine"], "landlord": ["biz", "rent"], "deep": ["biz", "rent"], "market": ["biz"],
	"builder": ["biz"], "away": ["biz", "office"],
}
const PLAN_FIRST_PTS := 0.10       # extra points the first time a plan is finished
const RACE_MIN_D := 3.0            # Race never asks for less than this
const RACE_MAX_D := 10.0           # nor gives more than this
const RUN_TWIST_PICK_S := 3600.0   # the choice stays open this long into a run
const RUN_TWIST_OFFERS := [[4, 2], [5, 6], [7, 8], [6, 1], [8, 5], [4, 7]]   # indexes into RUN_TWISTS, with Calm (0): something new after each of the first three rebirths
# (Small empire, 8 companies at most at x1.6, was tried and left out: the
# later companies are most of a run's money, so its runs gave about a sixth
# of the points.)
# Every rebirth starts the new run with the first REBIRTH_GIFT companies open
# (one unit each, free), so each run starts visibly quicker than the last.
const REBIRTH_GIFT := 3
# Blueprints: stages (their units and the build) you reached in an earlier run
# cost this much of the price and take this much of the build time; new ground
# is at the full price (Game.blueprint_x).
const BLUEPRINT_X := 0.35
const BLUEPRINT_T := 0.5
const BLUEPRINT_MAX := 6     # only up to this stage: late runs, with every company at stage 10, stay long
const RBP_SOFT_CAP := 1000.0         # owner 1.11.x: past this (about £1T added) points grow much more slowly (x2 net worth, about x1.07), so months can't buy the tree (was 490 base points on the old cube root)
# 1.8.2 (owner: "10 is 100 ... it looks nicer", and "slightly more"): every
# rebirth point and tree price is x RBP_SCALE; a rebirth pays RBP_PAY on top.
# Old saves' points are scaled in _migrate_v37.
const RBP_SCALE := 10
const RBP_A := 100.0                 # owner 1.11.x: points = RBP_A x the square root of what the run added / RBP_REF (£10B 100, £40B 200, £1T 1,000)
const RBP_TREE_X := 2.35              # owner 1.11.x: a node costs its base price x this (1.8.2 charged x10; points are now about a hundredth, prices tuned so the tree still takes its seven weeks)
# 1.12 (owner: "the price of items in the rebirth tree need to increase further
# away from the start"): each step out from the centre multiplies a node's
# price by RBP_DEPTH_G (depth 1 as before). Owned nodes and spare points stay
# as they were (save v54 raises "earned" by what the owned nodes now cost more).
const RBP_DEPTH_G := 1.12
# No node costs more than this: the last tenth of the tree took half of all
# the time (nodes up to 7,984). An owned node that cost more gives the
# difference back as spare points (Game.rbp_free counts today's prices).
const RBP_NODE_MAX := 1500
const RBP_PAY := 1.1
const RBP_MAX := 1.0e7               # a rebirth never gives more (p2 M2: a real run gives under 10,000; the tree costs 12,301)
const SUN_PER_DAY := 4                # never more than this a day
# What a caught sun gives: chance of a cash prize, else a short buff (1.1).
const SUN_CASH_CHANCE := 0.5
const SUN_FRENZY_CHANCE := 0.3       # the rest is a Rush
const FRENZY_MULT := 5.0             # taps ×5, added to other boosts (x3 boost + x5 = x8)
const FRENZY_S := 20.0
# Weekly season bar (1.2): points per thing done, and the milestones.
# cash = hours of income fixed when reached; rush / frenzy start when claimed.
const SEASON_PTS := {"daily": 10.0, "weekly": 25.0, "sun": 2.0, "first_tap": 5.0}
const SEASON := [[30, "cash", 1.0], [70, "rush"], [120, "cash", 2.0], [180, "frenzy"], [250, "cash", 4.0]]
const SEASON_MIN_CASH := 2000.0
# C1 (1.9): one thing at a time. Systems open in this order (Game section
# "unlocks"). kind "firms": that many companies owned; "worth": net worth
# reached. go: where the New line's tap leads. line: the problem, then the
# answer, shown once when it opens. chip: Earn's Next unlock chip shows it.
# Shares and Pip open with the Stocks app, crypto and mining with Coin Wallet
# (the PC's own rules); the Map is open from the start.
const UNLOCKS := [
	{"id": "pc", "name": "My PC", "kind": "firms", "need": 1.0, "go": "pc", "chip": false,
		"line": "Want more than taps? Buy a PC for shares, crypto and videos."},
	{"id": "bank", "name": "Bank", "kind": "worth", "need": 5.0e4, "go": "bank", "chip": true,
		"line": "Cash sitting idle? The Bank pays interest."},
	{"id": "property", "name": "Property", "kind": "worth", "need": 5.0e6, "go": "property", "chip": true,
		"line": "Want steady pay? Property earns rent."},
	{"id": "goals", "name": "Goals", "kind": "firms", "need": 3.0, "go": "goals", "chip": true,
		"line": "Want more for playing? Goals pay every day."},
]
# Cloud save (1.9, CloudSave): the address of Sol's server (server/, on
# Vercel), with no slash at the end. Empty: the Cloud rows stay hidden.
const CLOUD_URL := "https://sol-server-zeta.vercel.app"

# C3 (1.9): megaprojects, the late game's next step. They open once you own
# every company (Data.BUSINESSES), one at a time in this order, and reset on
# a rebirth like companies. Each has MEGA_STAGES stages: stage j of the whole
# list (j = 4 x project + stage) costs MEGA_BASE x MEGA_GROW^j and builds for
# MEGA_BUILD_H[stage] hours. Buying a stage you pick one of the project's two
# perks (stat: companies "biz", "rent", mining "mine", "tap"; added up, x(1 +
# sum)), paid once the stage is built. A finished project is a medal and a
# landmark on the skyline behind the tower. Made-up builds, no brands.
const MEGA_STAGES := 4
const MEGA_BASE := 3.0e11
const MEGA_GROW := 1.6
const MEGA_BUILD_H := [12.0, 18.0, 24.0, 30.0]
# City events (1.10 B4): one small event a month, the 1st to the 7th (local
# date), with three goals counted from what you do in that week. Finishing
# all three wins that event's badge (looks only, never money). A missed one
# comes back the same month next year. Names are made up. [name, goals]
# where each goal is [metric (Game.metric, a lifetime count), amount, words].
# Week one (1.12.x fun pass, "days 5 to 7 feel samey"): your 5th, 6th and 7th
# days played each bring a one-day event, three goals counted from that day
# (the same metrics as city events). All three pay WEEK_ONE_REWARD_H hours of
# reward income, once, through the Goals claims. Made-up names.
const WEEK_ONE := [
	{"day": 5, "name": "Trade fair", "goals": [["expansions", 3, "Finish %s expansions on Business"], ["deals", 1, "Take %s deal on Business"], ["boosts", 2, "Press Boost on Earn %s times"]]},
	{"day": 6, "name": "Rivals' race", "goals": [["rivals", 1, "Pass %s rival (Rivals on Profile)"], ["goals", 1, "Finish %s goal (Goals tab)"], ["taps", 200, "Tap %s times"]]},
	{"day": 7, "name": "Founders' day", "goals": [["props", 1, "Buy %s property (Invest)"], ["expansions", 4, "Finish %s expansions on Business"], ["taps", 300, "Tap %s times"]]},
]
const WEEK_ONE_REWARD_H := 2.0
# After week one: three event days in every seven days played (the 3rd, 5th
# and 7th of each week: days 10, 12, 14, 17 ...), the next one of these each
# time, so three weeks pass before one returns. Goals anyone can do in a day at
# any stage, and a rebirth never blocks one. All three pay EVENT_DAY_REWARD_H.
const EVENT_DAYS_FROM := 8
const EVENT_DAY_SLOTS := [2, 4, 6]
const EVENT_DAY_REWARD_H := 1.0
const EVENT_DAYS := [
	{"name": "Open house", "goals": [["expansions", 2, "Finish %s expansions on Business"], ["suns", 1, "Catch %s golden sun"], ["taps", 200, "Tap %s times"]]},
	{"name": "Night market", "goals": [["deals", 1, "Take %s deal on Business"], ["goals", 1, "Finish %s goal (Goals tab)"], ["boosts", 2, "Press Boost on Earn %s times"]]},
	{"name": "Sun festival", "goals": [["suns", 2, "Catch %s golden suns"], ["taps", 300, "Tap %s times"], ["goals", 1, "Finish %s goal (Goals tab)"]]},
	{"name": "Builders' day", "goals": [["expansions", 3, "Finish %s expansions on Business"], ["boosts", 1, "Press Boost on Earn %s time"], ["goals", 1, "Finish %s goal (Goals tab)"]]},
	{"name": "Street parade", "goals": [["taps", 400, "Tap %s times"], ["deals", 1, "Take %s deal on Business"], ["suns", 1, "Catch %s golden sun"]]},
	{"name": "Harbour auction", "goals": [["deals", 2, "Take %s deals on Business"], ["expansions", 1, "Finish %s expansion on Business"], ["taps", 200, "Tap %s times"]]},
	{"name": "Rush hour", "goals": [["boosts", 3, "Press Boost on Earn %s times"], ["expansions", 2, "Finish %s expansions on Business"], ["suns", 1, "Catch %s golden sun"]]},
	{"name": "Town meeting", "goals": [["goals", 2, "Finish %s goals (Goals tab)"], ["deals", 1, "Take %s deal on Business"], ["taps", 200, "Tap %s times"]]},
	{"name": "Lamp lighting", "goals": [["suns", 1, "Catch %s golden sun"], ["boosts", 2, "Press Boost on Earn %s times"], ["goals", 1, "Finish %s goal (Goals tab)"]]},
]
const CITY_EVENT_DAYS := 7
const CITY_EVENTS := [
	["New Year Lights", [["taps", 5000, "Tap %s times"], ["goals", 10, "Finish %s goals (Goals tab)"], ["suns", 8, "Catch %s golden suns"]]],
	["Lantern Week", [["boosts", 8, "Tap Boost on Earn %s times"], ["expansions", 15, "Finish %s expansions on Business"], ["deals", 5, "Take %s deals on Business"]]],
	["Spring Fair", [["taps", 6000, "Tap %s times"], ["deals", 6, "Take %s deals on Business"], ["goals", 12, "Finish %s goals (Goals tab)"]]],
	["Harbour Festival", [["expansions", 18, "Finish %s expansions on Business"], ["suns", 10, "Catch %s golden suns"], ["boosts", 8, "Tap Boost on Earn %s times"]]],
	["Garden Week", [["goals", 12, "Finish %s goals (Goals tab)"], ["taps", 5000, "Tap %s times"], ["deals", 5, "Take %s deals on Business"]]],
	["Midsummer Market", [["suns", 10, "Catch %s golden suns"], ["expansions", 15, "Finish %s expansions on Business"], ["taps", 6000, "Tap %s times"]]],
	["Sea Days", [["deals", 6, "Take %s deals on Business"], ["boosts", 10, "Tap Boost on Earn %s times"], ["goals", 10, "Finish %s goals (Goals tab)"]]],
	["Night Market", [["taps", 7000, "Tap %s times"], ["suns", 8, "Catch %s golden suns"], ["expansions", 15, "Finish %s expansions on Business"]]],
	["Harvest Fair", [["expansions", 18, "Finish %s expansions on Business"], ["goals", 12, "Finish %s goals (Goals tab)"], ["deals", 5, "Take %s deals on Business"]]],
	["Fog Week", [["boosts", 10, "Tap Boost on Earn %s times"], ["taps", 6000, "Tap %s times"], ["suns", 8, "Catch %s golden suns"]]],
	["Bonfire Week", [["suns", 10, "Catch %s golden suns"], ["deals", 6, "Take %s deals on Business"], ["expansions", 15, "Finish %s expansions on Business"]]],
	["Winter Lights", [["goals", 12, "Finish %s goals (Goals tab)"], ["boosts", 8, "Tap Boost on Earn %s times"], ["taps", 7000, "Tap %s times"]]],
]


# Mastery (1.10 B1): once the whole tree is owned, spare points buy ranks in
# five tracks, forever. Each rank adds a little to one tree stat (Game.rb, so
# it is paid where the tree's own nodes are) and costs MASTERY_GROW times the
# last, so it never ends and never runs away. [id, name, stat, per rank].
const MASTERY := [
	["biz", "Companies", "income", 0.02],
	["tap", "Taps", "tap", 0.05],
	["rent", "Rent", "rent", 0.03],
	["div", "Dividends", "div", 0.03],
	["all", "Everything", "all", 0.01],
]
const MASTERY_BASE := 118.0         # 1.11.x: 500 x RBP_TREE_X / RBP_SCALE (117.5), whole points, as the tree's prices (save v50)
const MASTERY_BASE_V49 := 500.0     # the price before (v50 migrate)
const MASTERY_GROW := 1.5


const MEGA_PERKS := {"biz": ["Companies", 0.03], "rent": ["Rent", 0.12], "mine": ["Mining", 0.10], "tap": ["Taps", 0.25]}
const MEGAPROJECTS := [
	{"id": "port", "name": "Space Port", "perks": ["biz", "mine"]},
	{"id": "sea", "name": "Sea City", "perks": ["rent", "biz"]},
	{"id": "rail", "name": "Sky Rail", "perks": ["biz", "tap"]},
	{"id": "fusion", "name": "Fusion Plant", "perks": ["mine", "biz"]},
	{"id": "moon", "name": "Moon Mine", "perks": ["rent", "mine"]},
]

# C5 (1.9): the Casino night, one free visit in a first run: offered at this net
# worth, with a pile of chips worth this many minutes of income. Leaving pays
# out at most the pile. 1.11.x faster start: £100M (was £1B), where the first
# rebirth now opens, so a player who rebirths at once still gets it.
# 1.12.x fun pass (a casino taster in the first run): three nights, at each of
# NIGHT_NEEDS in turn, and leaving keeps up to NIGHT_KEEP_X times the pile (a
# small win is possible; nothing to buy). NIGHT_NEED is the first.
const NIGHT_NEEDS := [1.0e6, 1.0e8, 1.0e10]
const NIGHT_NEED := 1.0e6
const NIGHT_KEEP_X := 2.0
const NIGHT_MIN := 10.0
const NIGHT_LINE := "Casino night: free chips, one visit."
const UNLOCK_PREVIEW := 1.0 / 3.0   # the chip shows from this far along
const UNLOCK_RESCUE_S := 1800.0     # play time with no buy: the next one opens anyway
const UNLOCK_NEW_S := 300.0         # play time the New line waits to be tapped

# Days played (1.2): a count of days you opened the game that never resets.
const DAYS_MILESTONES := [7, 14, 30, 60, 100, 200]
const DAYS_REWARD_H := 1.0        # each milestone pays about an hour of income (a streak gift's size)
const DAYS_REWARD_MIN := 500.0
# Come back (1.3.x): rewards only, never a loss for missing a day.
const DAILY_REWARD_H := 1.25      # each daily goal pays this many hours of income (was 1.5)
const DAILY_REWARD_MIN := 1000.0
# "Earn £X" goals: this many hours of income when the list is made (at least the floor).
# A rebirth sets an unfinished one again from the new, lower income.
const EARN_GOAL_DAILY_H := 6.0
const EARN_GOAL_DAILY_MIN := 5000.0
const EARN_GOAL_WEEKLY_H := 30.0
const EARN_GOAL_WEEKLY_MIN := 50000.0
# Rewards calendar: seven boxes, one filled by the first open of each new
# day. A missed day just waits (the next open fills the next box). Minutes of
# income (fixed when the box fills); "rush" starts a Rush when claimed. Box 7
# also counts a full week (counters.cal_weeks) for a Profile badge. It took
# the old streak gift's place (that paid 9 to 63 min a day and reset).
const CAL_REWARDS := [[15.0, "cash"], [20.0, "cash"], [30.0, "cash"], [0.0, "rush"], [45.0, "cash"], [60.0, "cash"], [120.0, "cash"]]
const CAL_MIN := 250.0
# Monthly goals: three a calendar month ("Play on 12 days" is always one), each
# paying MONTHLY_REWARD_H hours of income, fixed when finished. [id, text, goal,
# needs]: needs is checked so only goals you can finish are offered.
const MONTHLY_REWARD_H := 6.0
const MONTHLY_REWARD_MIN := 5000.0
const MONTHLY_POOL := [
	["days", "Play on %d days", 12, ""],
	["goals", "Finish %d daily goals", 30, ""],
	["weeklies", "Do %d weekly goals", 6, ""],
	["taps", "Tap %s times", 20000, ""],
	["invest", "Invest %d times", 40, ""],
	["sun", "Catch %d golden suns", 12, ""],
	["deal", "Take %d deals", 10, ""],
	["units", "Buy %d units", 150, "units"],
	["expand", "Finish %d expansions", 30, "expand"],
]
# What to do and where, one plain line under each goal (by goal id; the city
# event metrics map to the same lines). Numbers come from Data, never typed.
const GOAL_HOW := {
	"taps": "Tap the tower on Earn.",
	"boost": "Tap the Boost button under the tower.",
	"invest": "Buy any share, coin or property on Invest.",
	"units": "Open a company on Business, buy units.",
	"expand": "Tap Expand in a company, then wait.",
	"sun": "A golden sun drifts over Earn. Tap it.",
	"deal": "Tap the Business offer. One per %d to %d min.",
	"earn": "Income and taps both count.",
	"service": "Tap Service inside a company on Business.",
	"job": "In a company on Business, start a contract.",
	"item": "Buy anything from a collection on Items.",
	"level": "Tap Level up on Earn.",
	"wheel": "Open Casino, then spin the daily wheel.",
	"record": "Open Camera on your PC.",
	"edit": "Open Video Editor on your PC.",
	"upload": "Open " + TUBE_NAME + " on your PC.",
	"days": "Come back and play on different days.",
	"goals": "Complete the daily goals listed here.",
	"weeklies": "Complete the weekly goals listed here.",
}
# City event goal metrics that read differently from their goal id.
const GOAL_HOW_ALIAS := {"suns": "sun", "boosts": "boost", "expansions": "expand", "deals": "deal"}


static func act_words(s: String) -> String:
	## C10: the phone's "Tap ..." lines read "Click ..." on a computer. Goal and
	## event texts are written with Tap; every place that shows one passes it here.
	return s.replace("Tap ", "Click ").replace("(Goals tab)", "(Goals)") if Kit.desktop else s


static func goal_how(id: String) -> String:
	## The plain "what to do and where" line for a goal ("" if none).
	var k := String(GOAL_HOW_ALIAS.get(id, id))
	if not GOAL_HOW.has(k):
		return ""
	var s := String(GOAL_HOW[k])
	if k == "deal":
		s = s % [int(DEAL_EVERY_MIN[0]), int(DEAL_EVERY_MIN[1])]
	return act_words(s)


# Next step on Earn: when the next useful buy is further away than this (and
# nothing waits to claim), it shows a cheaper useful step instead. The time
# adapts to how long your visits usually are (STUCK_PER_VISIT visits' worth),
# kept between the two bounds.
const STUCK_S := 7200.0
const STUCK_MIN_S := 1800.0
const STUCK_PER_VISIT := 24.0
# Play notes kept on the phone only (never sent): the last few visits.
const VISITS_KEEP := 30
# Net worth rank titles (1.2), shown on Profile.
const RANKS := [[0.0, "Corner trader"], [1.0e5, "Local name"], [1.0e7, "Town grandee"], [1.0e9, "City mover"],
	[1.0e11, "Regional power"], [1.0e13, "National name"], [1.0e15, "Tycoon"], [1.0e18, "Old money"], [1.0e20, "Dynasty"]]
# Medal names (1.2): achievements grouped by what they measure.
const MEDALS := {"taps": "Tapper", "worth": "Fortune", "biz": "Owner", "expansions": "Builder", "full50": "Full house",
	"managers": "Boss", "synergies": "Partner", "upgrades": "Head office", "mergers": "Mergers", "deals": "Deal maker",
	"rivals": "Rival", "goals": "Goal getter", "suns": "Sun catcher", "props": "Landlord", "shares": "Shareholder",
	"crypto_profit": "Crypto", "dividends": "Dividends", "stake_earned": "Locked coins", "collections": "Collector",
	"home": "Homes", "level": "Level", "boosts": "Booster",
	"recorded": "Camera", "edited": "Editor", "uploaded": "Uploader", "subs": "Creator awards", "apps": "Apps", "secrets": "Secrets"}
# 1.7: video and app medals are extras: completion() counts only the others,
# so a player who never makes videos can still reach 100%.
const MEDALS_EXTRA := ["recorded", "edited", "uploaded", "subs", "apps", "secrets"]
# Secrets (easter eggs): each one found climbs the Secrets medal a tier
# ("Secret #1", ...). The list never says how; a found one shows its name.
# They are extras (never in completion) and add no income bonus. 1.11.2:
# each one (but the logo) pays a one-time gift when first found, about
# SECRET_GIFT_MIN minutes of reward income (never less than SECRET_GIFT_FLOOR).
# [id, name once found]. Saved as counters "secret_<id>": never rename an id.
const SECRETS := [["logo", "Knock knock"], ["night", "Night owl"], ["combo", "In the zone"],
	["away", "Long way home"], ["tour", "Tourist"],
	["sun", "Sunburn"], ["moon", "Moonlight"], ["bin", "Hoarder"], ["corner", "Hidden corner"],
	["coin", "Shiny"], ["casino", "Lucky sign"], ["notes", "Between the lines"], ["rival", "Fan mail"]]
# MAINTAINERS ONLY (the list never says how, and neither does any player text).
# Each is N taps in a row (SecretSpot, 1.5 s apart); the toast says the gift:
#   sun: 9 taps on the red sun in the tower card by day (tower_card.gd _do_tap)
#   moon: the same 9 taps at night (it is the moon then)
#   bin: "Empty bin" 5 times in the PC Bin (pc_bin.gd)
#   corner: 5 taps on the top right corner of the PC desktop (pc_shell.gd)
#   coin: 8 taps on a coin or share's logo at the top of its page (asset_detail.gd)
#   casino: 7 taps on the CASINO title (casino_page.gd)
#   notes: 5 taps on the "Tips" heading in Notepad (pc_notes.gd)
#   rival: 5 taps on rivals' names in the Rivals list (rivals_page.gd)
const EGG_LOGO_TAPS := 10       # taps on the Sol logo in a row...
const EGG_LOGO_SHARE := 0.05    # ...for a gift of this share of net worth (once per rebirth run; found once ever)
const EGG_COMBO := 400          # a tap combo this long (above full combo, so it stays a feat)
const SECRET_GIFT_MIN := 30.0   # minutes of reward income a secret pays when first found (not the logo)
const SECRET_GIFT_FLOOR := 500.0
const EGG_AWAY_S := 7.0 * 86400.0   # back after a week or more away
const EGG_NIGHT := [3, 4]       # playing between 3 and 4 in the morning (local)
const EGG_TOUR := 5             # this many different main sections in one sitting
const SHOWCASE_MAX := 4
# How to earn each kind of achievement, in a few plain words (by its measure).
# %d in the suns line is the number of golden suns a day (Game.ach_how fills it).
const ACH_HOW := {
	"taps": "Tap the tower", "worth": "Grow your net worth", "biz": "Open companies",
	"expansions": "Expand a full company", "full50": "Max out a company",
	"managers": "Hire managers", "synergies": "Buy synergies",
	"upgrades": "Buy Head office upgrades", "mergers": "Merge companies", "deals": "Take deals",
	"rivals": "Pass rivals", "goals": "Finish goals",
	"suns": "Catch golden suns (%d a day)", "props": "Buy property on Invest",
	"shares": "Own shares", "crypto_profit": "Sell coins at a profit",
	"dividends": "Hold shares", "stake_earned": "Lock coins",
	"collections": "Finish a collection", "home": "Move to a better home",
	"level": "Level up on Earn", "boosts": "Use the tap boost",
	"megas": "Build megaprojects (Business, More)",
	"recorded": "Record videos in Camera", "edited": "Edit videos in Video Editor",
	"uploaded": "Upload videos to " + TUBE_NAME, "subs": "Gain subscribers on " + TUBE_NAME, "apps": "Install apps on your PC",
	"secrets": "Hidden. Keep exploring",
}
const RUSH_S := 600.0                # +1× income for 10 minutes, only while playing
const CRIT_BASE := 0.04              # chance of a critical tap, +0.2% per level
const CRIT_PER_LEVEL := 0.002
const CRIT_MULT := 5.0
const SUN_STAY_S := 9.0               # how long it drifts before it's gone
const SUN_PRIZES := [[0.5, 10.0], [0.3, 20.0], [0.15, 30.0], [0.05, 60.0]]  # chance, minutes of income

# ---- deals ---------------------------------------------------------------
const DEAL_EVERY_MIN := [12.0, 25.0]  # minutes of play (app open) between deals
const SELL_SPREAD := 0.005  # shares and coins sell for 0.5% under the price
const STAKE_CAP := 0.15     # all staking together pays at most 15% of hourly income (1.4: was 5%)
const STAKE_RATE_X := 1.5   # 1.4: every coin's lock rate x1.5 (2% to 22% a day)

# ---- rivals --------------------------------------------------------------
# Made-up tycoons to overtake. Their fortunes are fixed targets.
const MEDAL_FLOOR_SHARE := 0.01   # a net worth or rival medal pays at least 1% of the worth it asks for (1.8)
const RIVALS := [ # name, what they run, net worth (uneven on purpose: real fortunes aren't round)
	["Dara Quill", "Corner shops", 26244.0],
	["Wren Ashby", "Market stalls", 77154.0],
	["Otto Brannigan", "Taxis", 148681.0],
	["Pip Calder", "Food trucks", 459759.0],
	["Maeve Holloway", "Shipping", 1002464.0],
	["Tobias Fenn", "Gyms", 3188324.0],
	["Rufus Penrose", "Factories", 6414473.0],
	["Nell Ostrander", "Hotels", 19977503.0],
	["Ines Calloway", "Property", 44325999.0],
	["Jarvis Lowe", "Breweries", 131177482.0],
	["Bram Okonkwo", "Banking", 327646747.0],
	["Clem Hartwell", "Newspapers", 789804964.0],
	["Saskia Thorne", "Football", 2039677679.0],
	["Ivo Marsh", "TV", 5259192647.0],
	["Lorcan Vey", "Oil", 10765431486.0],
	["Rosa Delacourt", "Mining", 32080404953.0],
	["Hester Marchbank", "Airlines", 69753116758.0],
	["Edwin Strand", "Railways", 225308777728.0],
	["The Ashgrove Family", "Everything", 462104216086.0],
	["Mira Kestrel", "Chips", 1501768675364.0],
	["Corvin Hale", "Space", 3397786339865.0],
	["Agatha Rooke", "Insurance", 9471914481901.0],
	["Odile Varga", "Shipping lanes", 23191245025531.0],
	["Fen Whitlow", "Satellites", 51940019976983.0],
	["The Brightwater Group", "Water", 121634642624842.0],
	["Lucan Sable", "Ports", 385771860636990.0],
	["The Lantern Trust", "Old money", 769540339234926.0],
	["Halcyon Partners", "Funds", 2241934478877925.0],
	["The Red Crown", "Unknown", 5911170892946142.0],
	["Aurelia Stone", "Solar power", 15029931224987818.0],
	# 1.3.x: more above the old top, so the late game still has someone to pass.
	["Isadora Fell", "Fusion power", 41308873566102931.0],
	["The Vantmoor Trust", "Land", 113752069310448571.0],
	["Casimir Oduya", "Orbital yards", 307445122894360217.0],
	["Persephone Lark", "Deep sea", 861290556137022894.0],
	["Ninefold House", "Old trade", 2374410982635178211.0],
	["Elowen Marr", "Nobody knows", 6918820554772311968.0],
]

# ---- collections -------------------------------------------------------
const COLLECTIONS := [
	{"id": "watches", "name": "Watches", "bonus": 0.05, "items": [
		["Fenwick Field", 8000.0], ["Glaskov Pilot", 26000.0], ["Morrow Diver", 90000.0],
		["Voss Moonphase", 300000.0], ["Atelier Tourbillon", 1.1e6], ["Red Sun No. 1", 4.0e6]]},
	{"id": "art", "name": "Paintings", "bonus": 0.05, "items": [
		["Harbour at Dusk", 60000.0], ["Two Cranes", 240000.0], ["Ironmere Smoke", 900000.0],
		["The Long Quay", 3.5e6], ["Red Sun Rising", 1.3e7], ["Portrait in Teal", 5.0e7]]},
	{"id": "cars", "name": "Classic cars", "bonus": 0.05, "items": [
		["Rook Roadster", 180000.0], ["Velle GT 66", 520000.0], ["Marlow Sport", 1.6e6],
		["Brisk Spyder", 5.0e6], ["Kestrel Coupe", 1.6e7], ["The Lamplight", 5.0e7]]},
	{"id": "jets", "name": "Private jets", "bonus": 0.08, "items": [
		["Tern 4", 4.0e6], ["Highline 7", 1.2e7], ["Kestrel Lark", 3.5e7],
		["Meridian 9", 1.1e8], ["Red Sun One", 3.5e8], ["Long Range X", 1.0e9]]},
	{"id": "yachts", "name": "Yachts", "bonus": 0.08, "items": [
		["Saltmarsh 40", 9.0e6], ["Black Tern", 3.0e7], ["Quay Queen", 9.0e7],
		["Lantern", 3.0e8], ["Harbour Light", 9.0e8], ["Red Sun", 3.0e9]]},
	{"id": "islands", "name": "Islands", "bonus": 0.12, "items": [
		["Gull Rock", 8.0e7], ["Little Tern", 2.5e8], ["Ash Key", 8.0e8],
		["Lantern Isle", 2.5e9], ["Sunken Garden", 8.0e9], ["Crown Isle", 2.5e10]]},
]

# ---- mergers -----------------------------------------------------------
# needs: list of [type, a, b]: ["biz", id, min_stage] | ["props", count] |
# ["shares", value] | ["crypto", value] | ["collection", id] | ["mergers", count]
const MERGERS := [
	{"id": "retail", "name": "Retail Group", "cost": 6.0e+06, "boost": ["shop", "dealer", "factory", "food", "gym"], "mult": 1.5,
		"needs": [["biz", "shop", 5], ["biz", "dealer", 3], ["biz", "factory", 3]]},
	{"id": "transit", "name": "Transit Group", "cost": 7.5e+07, "boost": ["taxi", "shipping"], "mult": 1.5,
		"needs": [["biz", "taxi", 5], ["biz", "shipping", 5], ["props", 5]]},
	{"id": "build", "name": "Build Corp", "cost": 7.5e+08, "boost": ["construction", "factory", "mining"], "mult": 1.5,
		"needs": [["biz", "construction", 6], ["biz", "factory", 6], ["props", 8]]},
	{"id": "tech", "name": "Coin Exchange", "cost": 4.5e+09, "boost": ["it", "bank", "tv"], "mult": 1.5,
		"needs": [["biz", "it", 5], ["crypto", 5.0e7], ["shares", 1.0e8]]},
	{"id": "skysea", "name": "Sky & Sea", "cost": 1.5e+11, "boost": ["airline", "shipping", "oil", "space", "hotel"], "mult": 1.5,
		"needs": [["biz", "airline", 3], ["biz", "shipping", 8], ["collection", "yachts"]]},
	{"id": "holding", "name": "Sol Holdings", "cost": 7.5e+11, "boost": [], "mult": 2.0,
		"needs": [["biz", "bank", 8], ["biz", "oil", 5], ["shares", 1.0e10], ["mergers", 5]]},
]

# ---- tapping -----------------------------------------------------------
static func tap_base(level: int) -> float:
	return 4.0 * pow(TAP_GROW, level - 1)


static func level_cost(level: int) -> float:
	## Price to go from `level` to `level + 1`.
	return 1000.0 * pow(3.1, level - 1)   # was 3.4: levels are better value


static func expansion_minutes(b: Dictionary, stage: int) -> float:
	## Real time for expanding from `stage` to `stage + 1`.
	return minf(float(b["exp_min"]) * 2.0 * pow(2.0, stage - 1), 48.0 * 60.0)


static func expansion_cost(b: Dictionary, stage: int) -> float:
	return float(b["exp_cost"]) * pow(float(b["exp_growth"]), stage - 1)


static func unit_price(b: Dictionary, owned_units: int) -> float:
	return float(b["unit_cost"]) * pow(UNIT_PRICE_GROWTH, owned_units)


static func synergy(id: String) -> Array:
	for sy in SYNERGIES:
		if sy[0] == id:
			return sy
	return []


static func coin(sym: String) -> Array:
	if _coin_at.is_empty():
		for c in COINS:
			_coin_at[c[0]] = c
	return _coin_at.get(sym, [])


static func stock(sym: String) -> Array:
	if _stock_at.is_empty():
		for s in STOCKS:
			_stock_at[s[0]] = s
	return _stock_at.get(sym, [])


# ---- 1.3: models and wear --------------------------------------------------
# Every unit is a Budget, Standard or Premium model. Budget pays back best
# per £ but wears fastest; Premium earns most per slot but pays back slower
# and wears slowest. [price x, income x, wear a day]
const MODELS := [[0.5, 0.6, 0.12], [1.0, 1.0, 0.08], [2.4, 1.35, 0.05]]
const MODEL_KEYS := ["Budget", "Standard", "Premium"]
const MODEL_NAMES := {
	"shop": ["Kiosk", "Corner shop", "Superstore"], "food": ["Cart", "Van", "Kitchen truck"],
	"taxi": ["Hatchback", "Saloon", "Executive EV"], "shipping": ["Van", "Rigid lorry", "Articulated"],
	"factory": ["Manual line", "Semi-auto", "Robot line"], "construction": ["Small crew", "Builders", "Heavy plant"],
	"dealer": ["Used lot", "Main dealer", "Luxury showroom"], "gym": ["Studio", "Gym", "Premium club"],
	"it": ["Juniors", "Mixed team", "Seniors"], "hotel": ["Standard", "Suites", "Penthouse"],
	"tv": ["Local", "National", "Premium channel"], "bank": ["Branch", "City branch", "Private bank"],
	"sports": ["Youth", "Pros", "Stars"], "mining": ["Pit", "Shaft", "Deep mine"],
	"oil": ["Onshore well", "Platform", "Deepwater rig"], "airline": ["Regional jet", "Airliner", "Wide-body"],
	"space": ["Small rocket", "Medium", "Heavy reusable"], "fusion": ["Test reactor", "Plant", "Star core"],
	"orbital": ["Small dock", "Yard", "Mega dock"], "gaming": ["Card room", "Gaming floor", "High-roller suite"],
}
# Condition is a bonus earned by a Service tap, never a penalty: just after a
# service a company earns +WELL_KEPT, fading to exactly 1.2's pay at 75%
# (about three days). New companies start at 75%. Ignoring it costs nothing.
const WELL_KEPT := 0.20
const SERVICE_AT := 0.75     # the bonus is gone at this condition; "Service all" shows below it
const SERVICE_H := 0.25      # hours of plain company income for a service from 75% or below
const TWIST_LOCK_S := 43200.0   # a focus, trading spot or night shift can change once every 12 h
# ---- 1.3: twists for the first six ("Normal", saved as "auto" = exactly 1.2's pay) --
# [key, label, short note]
const TWISTS := {
	"shop": [["auto", "Normal", "Normal pay"], ["snacks", "Snacks", "+20% always, expands slower"],
		["gadgets", "Gadgets", "+50% for a day after restock"], ["seasonal", "Seasonal", "+60% weekends, -5% weekdays"]],
	"food": [["auto", "Normal", "Normal pay"], ["offices", "Offices", "+60% weekday lunch, else -5%"],
		["market", "Market", "+20% always, expands slower"], ["festival", "Festival", "+80% Fri to Sun, else -10%"]],
	"factory": [["auto", "Normal", "Normal pay"], ["parts", "Parts", "+20% always, expands slower"],
		["electronics", "Electronics", "+50%, wears faster, expands slower"]],
}
# a6 #6: the always-on choices (Snacks, Market, Parts, Electronics and the
# taxi's night shift) had no real cost, so they were always right. Now the
# company's expansions take this much longer while one is on (Normal and the
# timed choices don't). A trade: more pay now, slower growth.
const TWIST_SLOW_EXP := 1.5
const TWIST_STEADY := ["snacks", "market", "parts", "electronics"]
# Demand (1.12.x fun pass: "the best buy is usually obvious"). Each
# DEMAND_H hours of local time (night, morning, afternoon, evening) two owned
# companies, picked by the clock, are in demand, and the one that pays back
# quickest is quiet (its market is the busiest), so the best buy moves through
# the day and other buys come close to it. Only with DEMAND_MIN companies owned.
const DEMAND_H := 6.0
const DEMAND_MIN := 4
const DEMAND_HOT := 1.3      # in demand: income x1.3
const DEMAND_HOT_N := 2
const DEMAND_SLOW := 0.8     # quiet: income x0.8
const DEMAND_SLOW_N := 1
const TWIST_BOOST := 2.0     # scales every twist's upside (tuning: effort pays)
const JOB_PAY_SCALE := 2.0   # scales contract and project pay (tuning)
const NIGHT_MULT := 1.20     # taxi night shift: pay NIGHT_FROM to NIGHT_TO
const NIGHT_FROM := 20.0     # night shift starts at 8pm (hour of the day)
const NIGHT_TO := 6.0        # ...and ends at 6am
const NIGHT_WEAR := 1.5      # ...and wear while it is on
const ELEC_WEAR := 1.6       # factory electronics wear
const RESTOCK_S := 86400.0   # gadgets pay their bonus this long after a restock
const RESTOCK_COST_H := 1.0 / 6.0   # a restock costs about 10 minutes of the shop's plain income
# Shipping contracts and construction projects: [key, name, hours, pay in
# hours of the company's plain income], before JOB_PAY_SCALE (x2): about +30%
# to +40% of the company for a player who always has one running; nothing lost
# if ignored.
const JOBS := {
	"shipping": [["short", "Local drop", 2.0, 0.4], ["mid", "Regional run", 6.0, 1.1], ["long", "Long haul", 12.0, 2.0]],
	"construction": [["house", "House", 4.0, 0.7], ["offices", "Offices", 12.0, 2.0], ["tower", "Tower", 48.0, 7.5]],
}
# 1.3: shares follow your own companies a little. Each share sector's fair
# price rises by up to SECTOR_LIFT as your companies in that sector grow
# (their stages out of the most they could have). Slow and once only, so
# buying shares just before an expansion can't beat the selling spread.
const SECTOR_LIFT := 0.06
const BIZ_SECTOR := {
	"shop": "Retail", "food": "Food", "taxi": "Transport", "shipping": "Transport", "factory": "Industry",
	"construction": "Industry", "dealer": "Retail", "gym": "Retail", "it": "Tech", "hotel": "Retail",
	"tv": "Tech", "bank": "Finance", "sports": "Retail", "mining": "Industry", "oil": "Energy",
	"airline": "Transport", "space": "Tech", "fusion": "Energy", "orbital": "Tech", "gaming": "Retail",
}
const OFFERS_EVERY_S := 21600.0   # shipping offers refresh every 6 h
const CARGO := ["Furniture", "Fresh food", "Steel", "Electronics", "Books", "Paper", "Machinery", "Clothes", "Timber", "Glass"]

# Company upgrade paths (1.2): five named steps per company, each +25% to
# that company's income (+6% each, 1.2 robot-tuned). Step k (0-based) opens at stage 2k + 2. Made-up names.
const BIZ_UP_STEP := 0.06
const BIZ_UP_MIN_H := 90.0   # a step never pays back faster than this many hours...
const BIZ_UP_X := 1.5        # ...nor faster than a unit at the company's stage (x this)
const BIZ_UPS := {
	"shop": [["Late opening", "Open till ten."], ["Loyalty cards", "Regulars come back."], ["Self checkout", "Shorter queues."], ["Own-label range", "Better margins."], ["Flagship store", "On the high street."]],
	"food": [["Better grills", "Faster service."], ["Lunch rush rota", "Never short at noon."], ["Festival pitches", "Summer crowds."], ["Signature menu", "People ask by name."], ["Truck depot", "Fleet under one roof."]],
	"taxi": [["More drivers", "Every car out all day."], ["Booking app", "Rides at a tap."], ["Airport rank", "Long fares all day."], ["Electric fleet", "Cheaper miles."], ["City contract", "The council calls you."]],
	"shipping": [["Route planner", "Fewer empty miles."], ["Bigger lorries", "More per trip."], ["Night depot", "Round the clock."], ["Cold chain", "Food and medicine too."], ["Port office", "Straight off the ship."]],
	"factory": [["Second shift", "Lines never stop."], ["New presses", "Faster runs."], ["Quality lab", "Fewer returns."], ["Robot cell", "Steady output."], ["Export desk", "Orders from abroad."]],
	"construction": [["Better cranes", "Higher, faster."], ["Site office", "Tighter schedules."], ["Prefab yard", "Walls arrive built."], ["Big tenders", "Schools and stations."], ["Landmark build", "Your name on a skyline."]],
	"dealer": [["Valet bays", "Cars shine on arrival."], ["Trade-in desk", "Easy swaps."], ["Finance team", "Monthly plans."], ["Service centre", "They come back."], ["Showroom tower", "Glass on every floor."]],
	"gym": [["24-hour doors", "Open all night."], ["Class studio", "Spin and box."], ["Personal trainers", "Results people pay for."], ["Spa floor", "Members stay longer."], ["Flagship club", "With a pool."]],
	"it": [["Help desk", "Fast fixes."], ["Cloud racks", "More clients online."], ["Security team", "Banks sign up."], ["Own software", "Licences, not hours."], ["Campus office", "Talent comes to you."]],
	"hotel": [["Room service", "Guests stay in."], ["Rooftop bar", "Locals visit too."], ["Conference hall", "Weekday trade."], ["Spa and pool", "Weekend breaks."], ["Grand suite", "Five stars."]],
	"tv": [["New studio", "More shows a week."], ["Quiz hour", "Prime-time ratings."], ["Sports rights", "Saturday crowds."], ["Drama slate", "Sold abroad."], ["Own channel", "Your logo on every box."]],
	"bank": [["Mobile banking", "Accounts at a tap."], ["Mortgage desk", "Steady interest."], ["Business loans", "Firms bank with you."], ["Private office", "The very rich."], ["Head branch", "Marble and brass."]],
	"sports": [["New pitch", "Better football."], ["Youth academy", "Your own stars."], ["Bigger stand", "More seats sold."], ["Kit deal", "Shirts in every shop."], ["Stadium", "Sold out every week."]],
	"mining": [["Deeper shaft", "Richer seams."], ["Bigger trucks", "More per haul."], ["Wash plant", "Cleaner ore."], ["Rail spur", "Straight to port."], ["Second pit", "Double the dig."]],
	"oil": [["New rig", "More barrels."], ["Pipeline", "Cheaper transport."], ["Refinery unit", "Higher grade."], ["Offshore field", "Deep water."], ["Tanker fleet", "Your own ships."]],
	"airline": [["New routes", "More cities."], ["Lounge", "Business class fills."], ["Bigger jets", "More seats a flight."], ["Cargo wing", "Freight at night."], ["Hub airport", "Everyone changes here."]],
	"gaming": [["Free drinks", "Guests stay longer."], ["Live band", "Busy weekends."], ["Valet parking", "High rollers arrive."], ["Hotel tower", "Guests sleep over."], ["Grand floor", "Lights all night."]],
	"space": [["Reusable boosters", "Cheaper launches."], ["Satellite deals", "Steady contracts."], ["Second pad", "Twice the launches."], ["Crew capsule", "Paying passengers."], ["Orbital station", "Rent in the sky."]],
}
const BIZ_UPS_DEFAULT := [["Better kit", "Faster work."], ["Night crew", "Round the clock."], ["Big contract", "Steady orders."], ["New wing", "Room to grow."], ["Flagship", "Best in the business."]]


static func biz_ups(id: String) -> Array:
	return BIZ_UPS.get(id, BIZ_UPS_DEFAULT)


static var _biz_at := {}     # id -> its record: looked up thousands of times a second
static var _coin_at := {}
static var _stock_at := {}


static func business(id: String) -> Dictionary:
	if _biz_at.is_empty():
		for b in [GAMING] + FRONTIER + BUSINESSES:
			_biz_at[b["id"]] = b
	return _biz_at.get(id, {})


static func edge_draw(edge: float, sweet: float) -> float:
	## Share of the most visitors a house edge draws once settled (0..1):
	## falls smoothly as the edge rises. edge x draw peaks at the sweet spot.
	var r := edge / maxf(sweet, 0.0001)
	return exp(-0.5 * r * r)


static func edge_pay(edge: float, sweet: float, level: float) -> float:
	## Income share at this edge with `level` visitors (as a share of the
	## most), against the settled sweet spot: 1.0 there, less anywhere else.
	var top := sweet * edge_draw(sweet, sweet)
	return clampf(edge * minf(level, edge_draw(edge, sweet)) / maxf(top, 1e-9), 0.0, 1.0)


# ---- what's new (shown from Profile) -------------------------------------
const RELEASE := "1.12"
const WHATS_NEW := [   # five short lines at most: the newest things to try, not a history
	"Blueprints: units and expansions you built before a rebirth are much cheaper to build again.",
	"Run plans: pick the rules of your next run after a rebirth.",
	"The tree: choose which branch your points go to.",
	"The PC and its apps cost the same however rich you are.",
	"Landfall: a strategy game on the PC, with levels, ranks and teams.",
]
# Lines about something only a phone has (the home screen widget): a
# computer leaves them out of What's new. Matched as words in the line.
const WHATS_NEW_PHONE_ONLY := ["widget"]
# Lines about something only a computer has: a phone leaves them out (p1 L4).
# Matched as written ("Casino on PC: ...", "PC: ...").
const WHATS_NEW_PC_ONLY := ["on PC:", "PC:"]


const WHATS_NEW_SHOWN := 5   # a phone's What's new shows this many lines, then "More"


static func whats_new_lines(desktop: bool) -> Array:
	## The notes this device shows, one entry a line.
	return _whats_new_keep(desktop)


static func whats_new_text(desktop: bool) -> String:
	## What's new as one text. Phones: one line each, as always, without the
	## computer-only lines. A computer leaves out phone-only lines and puts a
	## blank line between notes, so a wrapped note never runs into the next.
	var keep := _whats_new_keep(desktop)
	return "\n\n".join(keep) if desktop else "\n".join(keep)


static func _whats_new_keep(desktop: bool) -> Array:
	var keep: Array = []
	for line in WHATS_NEW:
		var other := false
		if desktop:
			for w in WHATS_NEW_PHONE_ONLY:
				if String(line).to_lower().contains(String(w)):
					other = true
		else:
			for w in WHATS_NEW_PC_ONLY:
				if String(line).contains(String(w)):
					other = true
		if not other:
			keep.append(String(line))
	return keep


# What each game pays back over time, as its own info sheet says (the three
# reel slots work theirs out from the reel strips: SlotMath.theoretical()).
# Change a game's return and change it here too (casino_test checks the slots, Plinko and roulette).
const CASINO_RETURN := {
	"forge": 96.2, "classic": 95.8, "neon": 95.55, "vault": 95.7, "crash": 97.0, "plinko": 97.0,
	"roulette": 97.3, "sicbo": 97.2, "blackjack": 99.5, "poker": 99.5, "races": 95.0, "tower": 97.0,
}

# Rakeback (1.11.x, owner: "like some real casinos add rake back"). A share of
# the HOUSE EDGE on each bet, never of the bet: rakeback += stake x edge x
# RAKE_SHARE. RAKE_EDGE is each game's edge in % at its BEST long-run return
# (the best mode or bet, the jackpot's share counted, rounded down), so every
# game still pays back under 100% with rakeback: return R + (100 - R_best) x
# 0.2 < 100 whenever R <= R_best. A bonus buy (a stake past one normal bet that
# isn't a blackjack double or split) uses RAKE_BUY_EDGE (buys pay about 98%).
# Paid in full from the Monday after it was earned (the weekly calendar), or
# at once for RAKE_NOW of it (the rest is lost). See BALANCE.md, Rakeback.
const RAKE_SHARE := 0.20
const RAKE_NOW := 0.90
const RAKE_EDGE := {
	"forge": 3.2, "classic": 3.6, "neon": 3.8, "vault": 3.7, "crash": 2.4, "plinko": 1.2,
	"roulette": 2.1, "sicbo": 2.2, "blackjack": 0.4, "poker": 0.4, "races": 4.3, "tower": 2.5,
}
const RAKE_BUY_EDGE := 1.2
const RAKE_MIN_EDGE := 0.4   # a bet outside a known game (tests): the smallest edge


# ---- 1.8 part 6: make the PC yours (helper W) --------------------------------
# Personalise's wallpapers, in the order it lists them: cosmetic only (no money
# or speed). A free one has price 0; the rest cost one set price each
# (1.12.x, docs/PRICES.md), spread from early to late game so there is always
# one to aim for. Fancier ones cost more. PcStyle draws them (made-up scenes, one red sun each).
const PC_WALLPAPERS := [
	{"id": "dusk", "name": "City at dusk", "price": 0.0},
	{"id": "plain", "name": "Quiet teal", "price": 0.0},
	{"id": "hills", "name": "Hills", "price": 0.0},
	{"id": "harbour", "name": "Harbour", "price": 5.0e4},
	{"id": "towers", "name": "Towers", "price": 1.0e6},
	{"id": "night", "name": "Starry night", "price": 5.0e7},
	{"id": "grid", "name": "Sun grid", "price": 5.0e9},
	{"id": "eclipse", "name": "Eclipse", "price": 5.0e11},
]
# The taskbar's accent (free): ids PcLook maps to colour tokens. No red: red
# is the sun's.
const PC_ACCENTS := [
	{"id": "teal", "name": "Teal"},
	{"id": "felt", "name": "Green"},
	{"id": "slate", "name": "Slate"},
	{"id": "deep", "name": "Deep"},
	{"id": "steel", "name": "Steel"},
]


static func pc_wallpaper(id: String) -> Dictionary:
	for w in PC_WALLPAPERS:
		if String(w["id"]) == id:
			return w
	return {}
