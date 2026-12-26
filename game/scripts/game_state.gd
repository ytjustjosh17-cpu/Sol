extends Node
## Global game state and rules: money, tapping, businesses, investments,
## collections, mergers, achievements, daily tasks, saving.

signal changed
signal goal_done(scope: String, text: String, reward: float)
signal deal_ready(deal: Dictionary)
signal rival_beaten(index: int)
signal golden_sun
signal expansion_done(biz_id: String, stage: int)
signal market_news(item: Dictionary)
signal dividends_paid(amount: float)
signal auto_tapped(count: int, amount: float)
signal editor_left   # the video editor went: nothing in cash or savings for the wage
signal secret_found(name: String, paid: float)   # an easter egg (Data.SECRETS) and the gift it paid (0: none): main says so in a toast
var secrets_held: Array = []   # [name, paid] found before anything listened (never saved)
signal desk_away_changed(away: bool)   # desktop only: the player left the PC (true) or came back (false)
signal game_reset   # Settings > Reset (or a test) wiped the save: pages drop what they remember of the old game

# 1.8: the open game's files (slot 1: these; other slots: user://slots/<n>/, see _use_slot)
var SAVE_PATH := "user://save.json"
var SAVE_TMP := "user://save.json.tmp"
var SAVE_BAK := "user://save.json.bak"
var SAVE_CORRUPT := "user://save.corrupt.json"   # a save that failed to load, kept aside (never loaded)
var SAVE_PRE_RESET := "user://save.pre_reset.json"   # the game just before Settings > Reset
const SAVE_VERSION := 59   # 59: the away card not read yet (away_card, loads as none); 58: each company keeps its build's length (exp_len) and this window's demand (dm, dm_w); 57: the date of the last golden sun (counters.suns_at, loads as 0 = unknown), loan_heat and loan_heat_at (recent borrowing, load as 0: none); 56: Rush and Frenzy timers saved (frenzy_until, rush_until); 55: up to three Casino nights in a first run (1.12.x: casino.night_n); 54: rebirth tree prices grow with depth (1.12: rebirth.earned raised by the owned nodes' new prices); 53: Landfall levels (1.12: lf.xp, rp, xw, ch, look, map, mode, tot; lf.size becomes lf.map); 52: Landfall remembers the troop share and map size (lf.send, lf.size); 51: tired taps removed (counters.tap_heat, tap_heat_at dropped); 50: rebirth points rescaled to the square-root curve (1.11.x, _migrate_v50); 49: a video's seeded luck (lk), edits take half the time (1.11.4); 48: rakeback (casino.rk, rk_wk, rk_ready); 47: the casino's day-by-day result (counters.cas_day); 46: loans run interest by the hour, paid early (bank.loan owed, rate_h, acc, at; old loans keep their payments); 45: Landfall (lf, 1.11); 44: the town map removed (the map field is dropped); 43: megaprojects (mega, C3); 42: the Casino night's state (casino.night, C5); 40: the posting streak's grace day (channel st_g); 39: unlocks, one thing at a time (C1; older saves open everything); 38: Pip, the bot's own PC app, given to saves with Stocks; 37: rebirth points x10 (rbp_x); 36: 20-upload starter boost, the head start (counters.run_earned); 35: the Bot Trader (bot); 34: which Sol wrote the save (sol_version); 33: the channel (Studio, brand deals, starter boost); 32: the town map (map); 31: uploads count by paid time, a take kept on quit; 25: the Casino company's seed (house_seed); 26: Smart spend settings; 27: 1.6 tidy; 28: the PC; 29: videos; 30: better crypto prices (see _migrate)
const CHANGE_EVERY_S := 0.1
const BOOST_MULT := 3.0
const BOOST_LEN_S := 60.0
const BOOST_COOLDOWN_S := 3600.0   # 1.3.x: was 600; 1-minute visits every 11 min reached £10B on day 2.8
const BOOST_PLAY_S := 600.0        # ...or ready again after this much play (a long visit still boosts every ~11 min)
const IBOOST_LEN_S := 4.0 * 3600.0
const IBOOST_COOLDOWN_S := 4.0 * 3600.0
const HISTORY_EVERY_S := 300.0
const HISTORY_MAX := 2100
const WEEK_S := 7.0 * 24.0 * 3600.0
const MARKET_TICK_S := 60.0
const MARKET_HIST := 120   # 1-minute points (2 hours)
const HIST_Q := 96         # 15-minute points (1 day)
const HIST_H := 168        # hourly points (1 week)
const HIST_M := 120        # 6-hour points (30 days, 1.7: the month chart)
const NEWS_MAX := 120  # about 2 days of headlines

# ---- saved state ---------------------------------------------------------
var cash := 0.0
var total_earned := 0.0
var level := 1
var taps := 0
var boost_until := 0.0
var boost_ready_at := 0.0
var boosts_used := 0
var ibost_until := 0.0
var ibost_ready_at := 0.0
var biz := {}          # id -> {name, stage, units, exp_until, invested}
var shares := {}       # sym -> {qty, cost}
var coins := {}        # sym -> {qty, cost}
var prices := {}       # sym -> price (shares and coins)
var price_hist := {}   # sym -> Array of 1-minute prices
var hist_q := {}       # sym -> Array of 15-minute prices
var hist_h := {}       # sym -> Array of hourly prices
var hist_m := {}       # sym -> Array of 6-hourly prices (v30: the month chart)
var rbp_x: int = Data.RBP_SCALE   # v37 (1.8.2): the scale rebirth points are saved at (Data.RBP_SCALE)
var bot := bot_default()   # v35 (1.8): the Bot Trader, shown in Pip since 1.9 (see "the Bot Trader")
var pip := pip_default()   # v38 (1.9): Pip's bubbles setting and what it last saw (see "Pip")
var market := market_default()   # v30: the crypto mood, all-time highs, price alerts, the halving (see "better crypto prices")
var market_plain := false   # tests and the robot (SIM_MKT_PLAIN=1): the market as before 1.7 step 3 (no moods, Bitcoin lead, meme jumps or halving)
var moods := {}        # sym or sector -> news effect on fair price
var coin_shift := {}   # coin -> lasting news effect on its long-run price (log)
var trends := {}       # coin -> current trend per minute
var fair_log := {}     # coin -> log of fair price
var news: Array = []   # newest last: {t, text, sym, pct}
var home := 0         # index into Data.HOMES
var props := {}        # "index" -> {imps: [bool...]}
var items := {}        # "col:index" -> true
var mergers := {}      # id -> true
var synergies := {}    # id -> true (v8)
var miners := {"n": 0, "hash": 0.0}   # all your miners and the cash paid for them (v10)
var mine_target := ""  # the one coin every miner digs up (v10); change it any time
var pc := pc_default()   # 1.7 (v28): the PC, its apps, parts, internet and downloads (see "the PC")
var mine_autosell := false   # 1.7 (v28): mined coins are sold as they come (to cash, or the bank with Auto deposit; a setting: kept by rebirth)
var upgrades := {}     # head office upgrades bought: id -> true (v11)
var away_lv := 0       # Away time steps bought (v22): +1 h on the away cap each
var auto_level := 0    # auto clicker level, 0 = none (v16)
var bank := {"saved": 0.0, "loan": {}}   # savings, and the loan if any (v17)
var _auto_acc := 0.0
var rewards: Array = []  # earned but not yet claimed: {key, kind, title, amount} (v12)
var rebirth := {"count": 0, "earned": 0, "nodes": {}}   # RBP earned in total, tree nodes owned (v13)
var _tree_cache: Array = []   # see _tree_sums()
var _rb_cache := {}      # stat -> summed tree effect; cleared when the tree changes
var casino := {"open": false, "chips": 0.0}   # unlocked?, chips at the cage (v14)
var mine_eff := {}     # coin -> mining speed from news, 1.0 = normal (v9)
var achieved := {}     # id -> true
var counters := {}     # name -> number
var daily := {}        # {day, tasks: [{id, text, goal, progress, reward, done}]}
var weekly := {}       # {week, tasks: [...]}, same shape as daily
var season := {}       # {week, pts, got: [milestone indexes reached]} (v19): weekly points bar
var calendar := {}     # {box: next box 0..6, day: day the last box filled, week: weeks done, key} (v22)
var monthly := {}      # {month, tasks: [...]} (v22), same task shape as daily
var visits: Array = [] # the last few visits, kept on the phone only (v22): see _end_visit
var _visit_start := -1.0   # when this visit began (not saved)
var _last_buy_at := -1.0   # when cash last bought something (not saved)
var _screen := "earn"      # the page on show (Game.note_screen), for the visit notes
var _ns_cache := {}        # next_step() result, and when it was worked out
var _ns_at := -1.0e18
var deal := {}         # the offer waiting for an answer, if any
var deal_wait := 1500.0  # seconds of play until the next deal
var div_hour := -1         # last whole clock hour dividends were paid for (v15)
var _in_offline := false   # dividends paid while away go in the welcome-back note, not a toast
var payouts: Array = []  # [{amount, at}] money owed later by a deal
var history: Array = []
var vibrate := true
var div_reinvest := false   # 1.3: dividends buy more of the same share
var house_seed := 1   # v25: picks this save's casino sweet spot (never shown); kept by rebirth and backups
var auto_deposit := false   # 1.4.x (v24): every pound earned goes straight into savings
var smart_spend := smart_defaults()   # 1.4.x (v26): what Spend smart may buy and how much (smart_clean)
var last_banked := 0.0       # what the last earning put into savings (a tap's "+£" reads it; not saved)
var _bank_pot := 0.0         # banked earnings held until this tick's interest is paid (not saved)
var _hold_bank := false      # true while earnings wait in _bank_pot (inside advance, time away)
var _casino_scan_ms := -100000   # when casino_round_live() last looked for an open game
var _casino_scan := false        # what it found
var reduce_motion := false
var started_at := 0.0
var away_earned := 0.0
var away_seconds := 0.0
var away_unseen := false  # show the welcome-back card once
var last_tap_at := 0.0
var tap_cap := true  # tests switch this off to tap in bulk
var night_owl := true   # tests switch this off: a run between 3 and 4 am local found the Night owl secret (+£500) and broke cash checks
var _tap_tokens := 7.0
var _auto_heat := 0.0     # a1 M7: the auto clicker's own tiredness (never the thumb's)
var _auto_heat_at := -1.0 # now() when it last moved (-1: not read from the save yet)
var _tap_ms := 0
var away_notes: Array = []
var away_parts := {}   # 1.3.x: what the last time away brought, part by part (see apply_offline)
var ui := {}          # remembered screen choices (tabs, chart range)
var streak := 0       # days in a row the game was opened
var streak_day := -1
var streak_unseen: Array = []  # [days, gift] to show once
var streak_lost := 0  # length of a streak that just ended (for the message)
var sun_wait := 900.0   # seconds of play until the next golden sun
var sun_day := -1
var sun_count := 0
# Short buffs from golden suns. Not saved: they end if the app closes.
var frenzy_until := 0.0
var rush_until := 0.0
var _last_now := 0.0
var last_sun := ""        # "cash", "frenzy" or "rush"
var last_tap_crit := false
var _tap_rng := RandomNumberGenerator.new()   # own stream, so markets stay on their seed
var _news_rng := RandomNumberGenerator.new()  # mining news, likewise

# ---- runtime -------------------------------------------------------------
var sim_time := -1.0   # set by the pacing simulator
const SLOW_TICK_S := 0.1   # D1: income, wear and market bookkeeping run this often, not every frame
var _slow_dt := 0.0   # frame time waiting for the next slow tick
var income_per_hour := 0.0
var _income_parts := {}
var _dirty := false
var _save_timer := 0.0
var _save_soon := false
const SAVE_EVERY_S := 30.0
var _hist_timer := 0.0
var _market_timer := 0.0
var _tick_t := -1.0      # time stamp used for news made while fast-forwarding
var _quiet := false       # no news signals while catching up
var _coin_neutral := false   # M2: mining read as if the coin paid normal speed (no news, no halving): "adds nothing"
var _check_timer := 0.0
var _paused_at := 0.0
var _change_pending := false
var _change_timer := 0.0
var _achievements: Array = []
# Desktop (the Windows build): the same rule as Kit.desktop, kept here because
# the rules can't depend on the screen code. Off on phones and in tests unless
# a test or the robot turns it on. See "desktop: away while the PC is open".
var desktop := OS.has_feature("desktop") or OS.get_cmdline_user_args().has("--desktop") or WebHost.on()   # 1.9 web: a hidden tab stops like a left PC
var _desk_press_at := -1.0   # last click, key, wheel or touch (now() clock)
var _desk_input_at := -1.0   # last input of any kind, mouse moves too
var _desk_focus := true      # the window is in front
var _desk_blur_at := -1.0    # when it went to the back
var _desk_seen_at := -1.0    # the last frame the desktop check saw
var _desk_away_at := 0.0     # when away began (0 = here); not saved: saved_at is set to it
var _desk_fps := 60
var _desk_grace := 0.0       # seconds from the last input to going away (paid live)
# PC setting "Keep running when idle" (window.cfg, not the save; set by
# DesktopWindow and Settings): a window left on screen keeps paying live up
# to the away cap, then goes away. The cap is the same, so it pays no more.
var desk_stay_on := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_tap_rng.randomize()
	_news_rng.randomize()
	_achievements = _build_achievements()
	_open_saved_slot()   # 1.8: the game that was open last time
	load_held()
	forget_map_files()


# The town map (1.8 to 1.9) kept the player's rough area and its baked
# streets in files of its own (never the save). The map is gone, so they are
# deleted at start; once they are gone this only checks that the folders are
# missing. Nothing about them is logged but this fixed line.
const OLD_MAP_DIRS := ["user://map"]


static func old_map_dirs() -> Array:
	## user://map everywhere; on Android the map kept its files in the cache
	## folder instead (left out of Android's backup).
	var out: Array = OLD_MAP_DIRS.duplicate()
	if OS.get_name() == "Android":
		out.append(OS.get_cache_dir().path_join("sol_map"))
	return out


static func forget_map_files(dirs: Array = []) -> int:
	## Deletes the old map's files and folders; returns how many folders went.
	var gone := 0
	for d in (dirs if not dirs.is_empty() else old_map_dirs()):
		var dir := String(d)
		if dir == "" or not DirAccess.dir_exists_absolute(dir):
			continue
		for f in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(f))
		if DirAccess.remove_absolute(dir) == OK:
			gone += 1
	if gone > 0:
		GameLog.info("save", "Old town map files deleted")
	return gone


var test_clock_s := 0.0   # tests only: the device clock moved by this many seconds (never saved)


func now() -> float:
	return sim_time if sim_time >= 0.0 else Time.get_unix_time_from_system() + test_clock_s


# ==== tapping and levels =================================================

func tap_value() -> float:
	var v := (Data.tap_base(level) + _ip_plain() * Data.TAP_INCOME_SHARE) * (Data.UP_TAP_X if has_up("tap") else 1.0) * tap_tree_x() * early_mult() * mega_x("tap")   # 1.8.1: the head start lifts taps too
	return v * Data.LF_BOOST_MULT if lf_boost_active() else v   # 1.11: Landfall's x2 (taps and the auto clicker)


func tap_tree_x() -> float:
	## The tree's tap bonus: in full to +100%, then its square root (1.12.x:
	## the whole branch made 7 taps a second pay over 100 times the companies).
	return tap_tree_at(rb("tap")) * mastery_x("tap")


static func tap_tree_at(b: float) -> float:
	return 1.0 + (b if b <= 1.0 else sqrt(b))


static func combo_mult(combo: int) -> float:
	## Keep tapping without a pause and each tap pays more: from a 10 combo it
	## climbs to x3 at 300 (x2 at 155), and stops there (no endless scaling).
	if combo < Data.COMBO_START:
		return 1.0
	var t := clampf(float(combo - Data.COMBO_START) / float(Data.COMBO_FULL - Data.COMBO_START), 0.0, 1.0)
	return 1.0 + (Data.COMBO_MAX_MULT - 1.0) * t


func combo_now(combo: int) -> float:
	## The combo bonus a tap gets now (combo_mult).
	## tap() pays exactly this; the counters on screen show it.
	return combo_mult(combo)


func tap_boosts(combo_x := 1.0) -> Array:
	## Every boost on a tap now, as [name, multiplier] (owner 1.11.x: they add up).
	var out: Array = []
	if boost_active():
		out.append(["Boost", BOOST_MULT])
	if frenzy_active():
		out.append(["Sun", Data.FRENZY_MULT])
	if lf_boost_active():
		out.append(["Landfall", Data.LF_BOOST_MULT])
	var c := clampf(combo_x, 1.0, Data.COMBO_MAX_MULT)
	if c > 1.0:
		out.append(["Combo", c])
	return out


func tap_stack(combo_x := 1.0) -> float:
	## The total tap boost: the sum of every boost on (x3 + x5 + x2 + x3 = x13), x1 with none.
	var sum := 0.0
	for b in tap_boosts(combo_x):
		sum += float(b[1])
	return maxf(1.0, sum)


static func x_text(m: float) -> String:
	## A multiplier as the screens say it: ×13, ×4.5.
	return "×%d" % roundi(m) if absf(m - roundf(m)) < 0.05 else "×%.1f" % m


func tap_boost_x(combo_x := 1.0) -> float:
	## What a tap multiplies tap_value() by: tap_stack, less the Landfall x2
	## tap_value() already holds (so the total is the sum, never x2 twice).
	return tap_stack(combo_x) / (Data.LF_BOOST_MULT if lf_boost_active() else 1.0)


# ---- auto clicker --------------------------------------------------------

func auto_cost() -> float:
	## Price of the next level (0 when maxed).
	return float(Data.AUTO_LEVELS[auto_level][0]) if auto_level < Data.AUTO_LEVELS.size() else 0.0


func auto_rate() -> float:
	## Taps a second at the current level (0 = none).
	return float(Data.AUTO_LEVELS[auto_level - 1][1]) if auto_level > 0 else 0.0


func auto_interval() -> float:
	return 1.0 / auto_rate() if auto_level > 0 else 0.0


func auto_running() -> bool:
	## While you play: up to AUTO_IDLE_S after the last tap (on a PC, also
	## only while active, see desk_active). With Keep clicking while idle
	## (1.10.x, on by default) it runs whenever the game is open and not away.
	if auto_level <= 0:
		return false
	if auto_idle_on():
		return not (desktop and desk_away())
	return now() - last_tap_at <= Data.AUTO_IDLE_S and (not desktop or desk_active())


func auto_idle() -> bool:
	## Clicking on its own with nobody playing (Keep clicking while idle):
	## past AUTO_IDLE_S since the last tap, or on a PC not active.
	return auto_idle_on() and not (now() - last_tap_at <= Data.AUTO_IDLE_S and (not desktop or desk_active()))


func auto_idle_on() -> bool:
	## Settings: Keep clicking while idle (in ui, so it travels with the save).
	return bool(ui.get("auto_idle", true))


func buy_auto() -> bool:
	var c := auto_cost()
	if c <= 0.0 or cash < c:
		return false
	cash -= c
	auto_level += 1
	GameLog.info("earn", "Auto clicker level %d" % auto_level)
	recalc()
	return true


func auto_tick(dt: float) -> int:
	## Taps for you while you play. Each tap is half a normal tap (no big
	## taps, no Frenzy). It tires on its own (see auto_tired); the pacing
	## robot calls this same code each second.
	## Returns how many taps it made.
	if not auto_running() or dt <= 0.0:
		_auto_acc = 0.0
		return 0
	# a1 M7: its own heat (AUTO_HEAT a tap, cooling AUTO_COOL a second, by the
	# clock between runs too). Past AUTO_HEAT_MAX it slows to AUTO_TIRED_RATE
	# taps a second at full pay, so a higher level never pays less than a
	# lower one. Your own taps never tire.
	var t := now()
	if _auto_heat_at < 0.0:
		_auto_heat = _saved_heat("auto_heat", Data.AUTO_COOL)
	else:
		_auto_heat = maxf(0.0, _auto_heat - maxf(minf(dt, 1.0), t - _auto_heat_at) * Data.AUTO_COOL)
	_auto_heat_at = t
	var rate := auto_rate()
	if _auto_heat > Data.AUTO_HEAT_MAX:
		rate = minf(rate, Data.AUTO_TIRED_RATE)
	if auto_idle():
		rate = minf(rate, Data.AUTO_IDLE_RATE)   # nobody there: the slow overnight pace
	_auto_acc += minf(dt, 1.0)
	var iv := 1.0 / rate
	var n := int(_auto_acc / iv + 1e-9)
	if n <= 0:
		return 0
	_auto_acc = maxf(0.0, _auto_acc - float(n) * iv)
	_auto_heat += Data.AUTO_HEAT * float(n)
	counters["auto_heat"] = _auto_heat   # saved with the game: a restart doesn't rest it
	counters["auto_heat_at"] = _auto_heat_at
	var v := tap_value() * Data.AUTO_TAP_SHARE * float(n)
	_earn(v)
	counters["auto_taps"] = int(counters.get("auto_taps", 0)) + n
	auto_tapped.emit(n, v)
	return n


# ---- head office upgrades -------------------------------------------------

func has_up(id: String) -> bool:
	return upgrades.has(id)


func upgrade(id: String) -> Array:
	for u in Data.UPGRADES:
		if u[0] == id:
			return u
	return []


func buy_upgrade(id: String) -> bool:
	var u := upgrade(id)
	if u.is_empty() or has_up(id) or cash < float(u[3]):
		return false
	cash -= float(u[3])
	upgrades[id] = true
	GameLog.info("game", "Head office upgrade: %s" % id)
	recalc()
	return true


func offline_cap_h() -> float:
	return maxf(Data.OFFLINE_CAP_H + float(clampi(away_lv, 0, Data.AWAY_STEP_PRICES.size())) + rb("away"), run_twist_x("away_h"))   # the Hands off plan


func away_steps() -> Dictionary:
	## Away time in Head office: {level, max, hours_now, next_hours, next_price}.
	## next_price is 0 once every step is bought (next_hours then = hours_now).
	var mx := Data.AWAY_STEP_PRICES.size()
	var lv := clampi(away_lv, 0, mx)
	var hn := offline_cap_h()
	var nh := hn
	if lv < mx:
		nh = maxf(hn, Data.OFFLINE_CAP_H + float(lv + 1) + rb("away"))
		if nh <= hn:
			lv = mx   # 1.12.13: the Hands off plan already pays longer, so a step would add nothing this run
	return {"level": lv, "max": mx, "hours_now": hn, "next_hours": nh,
		"next_price": float(Data.AWAY_STEP_PRICES[lv]) if lv < mx else 0.0}


func buy_away_step() -> bool:
	## One more hour of earning while away, for the step's price in cash.
	var st := away_steps()
	if int(st["level"]) >= int(st["max"]) or cash < float(st["next_price"]):
		return false
	_save_soon = true
	cash -= float(st["next_price"])
	away_lv = int(st["level"]) + 1
	_last_buy_at = now()
	_unlock_bought()
	GameLog.info("game", "Away time step %d: away up to %d h" % [away_lv, int(offline_cap_h())])
	_mark()
	return true


func sun_per_day() -> int:
	return Data.SUN_PER_DAY + (Data.UP_SUN if has_up("sun") else 0) + int(rb("sun"))


func manager_cut() -> float:
	if rb("mgr0") > 0.0:
		return 0.0
	return Data.UP_MGR_CUT if has_up("mgr") else Data.MANAGER_CUT


func crit_chance() -> float:
	return Data.CRIT_BASE + Data.CRIT_PER_LEVEL * float(level - 1) + rb("crit")


func crit_mult() -> float:
	return Data.CRIT_MULT * (2.0 if rb("critx") > 0.0 else 1.0)


func frenzy_active() -> bool:
	return now() < frenzy_until


func rush_active() -> bool:
	return now() < rush_until


func level_cost() -> float:
	return Data.level_cost(level)


func level_progress() -> float:
	if level >= Data.MAX_LEVEL:
		return 1.0
	return clampf(cash / level_cost(), 0.0, 1.0)


func can_level_up() -> bool:
	return level < Data.MAX_LEVEL and cash >= level_cost()


func level_up() -> bool:
	if not can_level_up():
		return false
	cash -= level_cost()
	level += 1
	_task_progress("level", 1)
	GameLog.info("game", "Level up to %d" % level)
	_mark()
	return true


func boost_active() -> bool:
	return now() < boost_until


func boost_left() -> float:
	return maxf(0.0, boost_until - now())


func boost_cooldown_left() -> float:
	## Ready an hour after the last boost, or sooner after 10 minutes of play
	## (time with the app open), so only many tiny visits wait longer than before.
	var play := float(counters.get("boost_play", 0.0)) if boost_ready_at > now() else 0.0
	return maxf(0.0, minf(boost_ready_at - now(), play))


func boost_wait_progress() -> float:
	## 0..1 through the boost's wait (for the button's ring): the hour, or the
	## 10 minutes of play when that comes sooner.
	var left := boost_cooldown_left()
	if left <= 0.0:
		return 1.0
	var by_play := float(counters.get("boost_play", 0.0)) < boost_ready_at - now()
	return clampf(1.0 - left / ((BOOST_LEN_S + BOOST_PLAY_S) if by_play else (BOOST_LEN_S + BOOST_COOLDOWN_S)), 0.0, 1.0)


func _boost_play_tick(dt: float) -> void:
	## Play time counts down the boost's wait (only while the app is open).
	var left := float(counters.get("boost_play", 0.0))
	if left > 0.0 and dt > 0.0 and is_finite(dt):
		counters["boost_play"] = maxf(0.0, left - dt)


func boost_ready() -> bool:
	return boost_cooldown_left() <= 0.0


func start_boost() -> bool:
	if not boost_ready():
		return false
	boost_until = now() + BOOST_LEN_S
	boost_ready_at = boost_until + BOOST_COOLDOWN_S
	counters["boost_play"] = BOOST_LEN_S + BOOST_PLAY_S
	boosts_used += 1
	_task_progress("boost", 1)
	_mark()
	return true


func ibost_active() -> bool:
	return now() < ibost_until


func ibost_ready() -> bool:
	return now() >= ibost_ready_at


func ibost_left() -> float:
	return maxf(0.0, ibost_until - now())


func ibost_cooldown_left() -> float:
	return maxf(0.0, ibost_ready_at - now())


func start_ibost() -> bool:
	if not ibost_ready() or biz.is_empty():
		return false
	ibost_until = now() + IBOOST_LEN_S
	ibost_ready_at = ibost_until + IBOOST_COOLDOWN_S
	recalc()
	return true


func auto_rate_now() -> float:
	## Taps a second the auto clicker really makes now: its level's rate, or
	## AUTO_TIRED_RATE once it is tired (a1 M7).
	return minf(auto_rate(), Data.AUTO_TIRED_RATE) if auto_tired() else auto_rate()


func auto_tired() -> bool:
	## The auto clicker has run long enough to slow to AUTO_TIRED_RATE.
	var h := _auto_heat
	if _auto_heat_at < 0.0:
		h = _saved_heat("auto_heat", Data.AUTO_COOL)
	else:
		h = maxf(0.0, h - maxf(0.0, now() - _auto_heat_at) * Data.AUTO_COOL)
	return h > Data.AUTO_HEAT_MAX


func _saved_heat(key: String, cool: float) -> float:
	## a1 H2: the auto clicker's heat kept in counters (saved), cooled by the
	## clock since. A clock set back cools nothing, so a restart never rests it.
	var h := float(counters.get(key, 0.0))
	if not is_finite(h) or h <= 0.0:
		return 0.0
	var gap := now() - float(counters.get(key + "_at", 0.0))
	if not is_finite(gap) or gap < 0.0:
		gap = 0.0
	return clampf(h - gap * cool, 0.0, Data.AUTO_HEAT_MAX * 4.0)


func tap(combo_bonus := 1.0) -> float:
	## At most TAP_CAP_S (7) paid taps a second (faster than any thumb); extra
	## taps still light the tower but earn nothing, silently. Fast tapping
	## never tires: every paid tap pays in full (owner 1.11.x removed "Tired").
	## combo_bonus comes from the tower's combo counter (real taps only; the auto clicker never gets it).
	var t := Time.get_ticks_msec()
	_tap_tokens = minf(Data.TAP_CAP_S, _tap_tokens + float(t - _tap_ms) / 1000.0 * Data.TAP_CAP_S)
	_tap_ms = t
	if _tap_tokens < 1.0 and sim_time < 0.0 and tap_cap:
		return 0.0
	_tap_tokens -= 1.0
	var mult := 1.0
	last_tap_crit = _tap_rng.randf() < crit_chance()
	if last_tap_crit:
		mult *= crit_mult()
		_bump("crits")
	# Boosts add up (owner 1.11.x): the boost x3, a sun's x5, Landfall's x2 and
	# the combo pay their sum (x3 + x5 + x2 + x3 = x13), never the biggest only.
	var v := tap_value() * mult * tap_boost_x(combo_bonus)
	_record("best_tap", v)
	if float(counters.get("tap_day", -1.0)) != float(_today()):
		counters["tap_day"] = float(_today())   # the day's first tap: a few season points, once
		season_add(Data.SEASON_PTS["first_tap"])
	taps += 1
	last_tap_at = now()
	_task_progress("taps", 1)
	_earn(v)
	return v


# ==== businesses ==========================================================

func owns(id: String) -> bool:
	return biz.has(id)


func companies() -> int:
	return biz.size()


func capacity(id: String) -> int:
	return int(biz[id]["stage"]) * Data.UNITS_PER_STAGE if biz.has(id) else 0


func merger_mult(id: String) -> float:
	var m := 1.0
	for mg in Data.MERGERS:
		if mergers.has(mg["id"]) and id in mg["boost"]:
			m *= float(mg["mult"])
	return m


func milestone_mult(id: String) -> float:
	## Owning 5, 25 and 50 units of a company each lift its income (Data.MILESTONES).
	if not biz.has(id):
		return 1.0
	var m := 1.0
	for ms in Data.MILESTONES:
		if int(biz[id]["units"]) >= int(ms[0]):
			m *= float(ms[1])
	return m


func next_milestone(id: String) -> Array:
	## [units needed, multiplier] for the next milestone, or [] at the top.
	if not biz.has(id):
		return []
	for ms in Data.MILESTONES:
		if int(biz[id]["units"]) < int(ms[0]):
			return ms
	return []


func synergy_mult(id: String) -> float:
	var m := 1.0
	for sy in Data.SYNERGIES:
		if sy[4] == id and synergies.has(sy[0]) and biz.has(sy[2]):   # r8: only while you own the company it comes from
			m *= float(sy[5])
	return m


func synergies_from(id: String) -> Array:
	## Synergies you own that stop paying if this company is sold: [[name,
	## the company they boost]].
	var out: Array = []
	for sy in Data.SYNERGIES:
		if sy[2] == id and synergies.has(sy[0]) and biz.has(sy[4]):
			out.append([String(sy[1]), String(biz[sy[4]].get("name", ""))])
	return out


func synergy_ready(sid: String) -> bool:
	## Both companies owned and the source has reached the stage needed.
	var sy := Data.synergy(sid)
	if sy.is_empty() or synergies.has(sid):
		return false
	return biz.has(sy[2]) and biz.has(sy[4]) and int(biz[sy[2]]["stage"]) >= int(sy[3])


func buy_synergy(sid: String) -> bool:
	var sy := Data.synergy(sid)
	if not synergy_ready(sid) or cash < float(sy[6]):
		return false
	cash -= float(sy[6])
	synergies[sid] = true
	GameLog.info("biz", "Synergy bought: %s" % sid)
	recalc()
	return true


func synergies_for(id: String) -> Array:
	## Synergies that boost this company (to list on its page).
	var out: Array = []
	for sy in Data.SYNERGIES:
		if sy[4] == id:
			out.append(sy)
	return out


func ach_bonus() -> float:
	## Small permanent income bonus from achievements, capped. Secrets add none.
	var n := 0
	for k in achieved:
		if not String(k).begins_with("secret_"):
			n += 1
	return minf(Data.ACH_BONUS_CAP, Data.ACH_BONUS * float(n))


var _gm_live := -1.0   # global_mult worked out once while recalc() runs


var _gm_frame := -1     # speed pass: the frame _gm_seen was worked out in
var _gm_seen := 1.0


func global_mult() -> float:
	if _gm_live >= 0.0:
		return _gm_live
	# Kept for the rest of the frame (a page's refresh read it once per
	# company, and per sum: three quarters of biz_income's time); recalc()
	# starts it afresh, and every change to its parts calls recalc().
	if _gm_frame == Engine.get_process_frames():
		return _gm_seen
	var m := 1.0 + ach_bonus()
	for c in collections():
		if collection_done(c["id"]):
			m += float(c["bonus"])
	m += Data.HOME_BONUS * float(home)
	if mergers.has("holding"):
		m *= 2.0
	_gm_seen = m
	_gm_frame = Engine.get_process_frames()
	return m


func early_mult() -> float:
	## The run's pace curve (1.8.1, Data.EARLY_X): a head start that falls, by
	## the log of what this run has earned, to a dip at EARLY_TO, then climbs
	## back to x1 at MID_TO (a rebirth starts it again).
	return early_mult_at(float(counters.get("run_earned", 0.0)))


func early_mult_at(e: float) -> float:
	## The pace curve once this run has earned `e` (early_mult).
	if not (e < Data.MID_TO):
		return 1.0
	# 1.8.1 review: the slower middle is the first run's only. A run after a
	# rebirth passes it again every few days, so the dip took about a third
	# of the rebirth robot's points; later runs keep just the head start.
	var dip := Data.MID_DIP if rebirths() == 0 else 0.0
	if e < Data.EARLY_TO:
		var t := log(maxf(e, Data.EARLY_FROM) / Data.EARLY_FROM) / log(Data.EARLY_TO / Data.EARLY_FROM)
		return lerpf(1.0 + Data.EARLY_X, 1.0 - dip, clampf(t, 0.0, 1.0))
	if dip == 0.0:
		return 1.0
	var u := log(e / Data.EARLY_TO) / log(Data.MID_TO / Data.EARLY_TO)
	return lerpf(1.0 - Data.MID_DIP, 1.0, clampf(u, 0.0, 1.0))


const TWISTED := ["shop", "food", "taxi", "factory"]   # the companies _twist_raw knows; the rest pay x1

# What every company's income shares, worked out once by recalc() (and by it
# alone: _inc_live is only true inside its loop). The sums are those of the
# plain way, in the same order, so the money is the same to the last bit
# (speed_same_test).
var _inc_live := false
var _inc_rb := 0.0       # the tree's income x Mastery's
var _inc_early := 0.0    # the run's pace curve
var _inc_run := 0.0      # the run's twist x the megaproject perks
var _inc_deep := false   # the run's plan pays by stage (plan_stage_x)
var _inc_demand := {}
var _inc_id := ""        # the company the three below are for
var _inc_plain := 0.0
var _inc_x := 0.0


func _inc_start() -> void:
	_inc_demand = demand()   # (may pick a new window's, by plain incomes)
	_inc_rb = (1.0 + rb("income") + rb("all")) * mastery_x("income")
	_inc_early = early_mult()
	_inc_run = run_twist_x("biz") * mega_x("biz")
	_inc_deep = run_twist().has("deep")
	_inc_id = ""
	_inc_live = true


func biz_income(id: String, extras := true) -> float:
	## extras false: the plain income (no condition bonus, twist or x2
	## boost), used for base income, service costs and job pay.
	if not biz.has(id):
		return 0.0
	var s: Dictionary = biz[id]
	var stage := int(s["stage"])
	var v := 0.0
	var x := 0.0
	if _inc_live and _inc_id == id:
		v = _inc_plain
		x = _inc_x
	else:
		var b := Data.business(id)
		var units := int(s["units"])
		var mb := int(s.get("mb", 0))
		var mp := int(s.get("mp", 0))
		# units_eff: a Premium counts as 1.8 Standards
		v = (float(mb) * float(Data.MODELS[0][1]) + float(maxi(0, units - mb - mp)) + float(mp) * float(Data.MODELS[2][1])) * float(b["unit_income"]) * pow(float(b["stage_mult"]), stage - 1)
		v *= 1.0 + Data.BIZ_UP_STEP * float(s.get("ups", 0))
		x = Data.INCOME_SCALE
		if not mergers.is_empty():
			x *= merger_mult(id)
		x *= global_mult()
		x *= milestone_mult(id)
		if not synergies.is_empty():
			x *= synergy_mult(id)
		x *= _inc_rb if _inc_live else (1.0 + rb("income") + rb("all")) * mastery_x("income")
		x *= _inc_early if _inc_live else early_mult()
		if _inc_live:
			_inc_id = id
			_inc_plain = v
			_inc_x = x
	if extras:
		var e := 1.0 + Data.WELL_KEPT * clampf((clampf(float(s.get("cond", 1.0)), 0.0, 1.0) - Data.SERVICE_AT) / (1.0 - Data.SERVICE_AT), 0.0, 1.0)   # cond_factor: 1.3's well-kept bonus...
		if id in TWISTED:
			e *= twist_mult(id)   # ...the business's twist (1.0 when ignored)...
		if id == GAMING_ID:
			e *= house_pay(id)    # ...and the casino's edge
		v *= e
		v *= float(_inc_demand.get(id, 1.0)) if _inc_live else demand_mult(id)   # 1.12.x: in demand or quiet for these few hours
	v *= x
	# C4: this run's twist (and the Specialist plan's say on a stage); C3: megaproject perks
	if _inc_live and not _inc_deep:
		v *= _inc_run
	else:
		v *= run_twist_x("biz") * plan_stage_x(stage) * mega_x("biz")
	if extras and ibost_active():
		v *= 2.0
	if s.get("manager", false) and not s.get("mgr_off", false) and stage < Data.MAX_STAGE:
		v *= 1.0 - manager_cut()  # no cut once fully expanded
	return v


# ==== managers =============================================================

func manager_cost(id: String) -> float:
	if not biz.has(id):
		return 0.0
	var st := mini(int(biz[id]["stage"]), Data.MAX_STAGE - 1)
	return Data.expansion_cost(Data.business(id), st) * Data.MANAGER_COST_X


func has_manager(id: String) -> bool:
	return biz.has(id) and bool(biz[id].get("manager", false))


func hire_manager(id: String) -> bool:
	if not biz.has(id) or has_manager(id) or cash < manager_cost(id):
		return false
	cash -= manager_cost(id)
	biz[id]["manager"] = true
	GameLog.info("biz", "Manager hired for %s" % id)
	recalc()
	return true


func manager_on(id: String) -> bool:
	## Hired and not switched off.
	return has_manager(id) and not bool(biz[id].get("mgr_off", false))


func set_manager_on(id: String, on: bool) -> void:
	## Switch a hired manager off (no expanding, no cut) or back on.
	if has_manager(id):
		biz[id]["mgr_off"] = not on
		recalc()


func sell_price(id: String) -> float:
	return biz_value(id) * 0.5


func sell_business(id: String) -> float:
	## Sells a whole company for half its value. Its units, stage and
	## manager go; partners and mergers stay bought but need it again.
	## Returns all of what was paid: the price and a running job's pay.
	if not biz.has(id) or expanding(id):
		return 0.0
	var v := sell_price(id)
	var jp := sell_job_pay(id)
	if jp > 0.0:
		_pay(jp)   # r7: a running job pays for the time done, as at a rebirth (it was lost)
	biz.erase(id)
	if String(deal.get("id", "")) == id:
		deal = {}   # its offer goes too: it could only be refused, and held up the next one
	cash += v
	GameLog.info("biz", "Sold %s for %s" % [id, money(v + jp)])
	recalc()
	return v + jp


func sell_job_pay(id: String) -> float:
	## What a running job pays if the company is sold now.
	var j := job(id)
	return 0.0 if j.is_empty() else _job_done_pay(j)


# ==== 1.3: models, wear, service, twists and jobs ===========================
# All of it lives inside biz[id] (mb/mp model counts, model, cond, tw, night,
# restock_at, job, job_n), so it resets with the company on a rebirth.
# Defaults (Standard, 100%, Auto, no job) earn exactly what 1.2 did.

func model_of(id: String) -> int:
	## The model new units are bought as: 0 Budget, 1 Standard, 2 Premium.
	return clampi(int(biz[id].get("model", 1)), 0, 2) if biz.has(id) else 1


func set_model(id: String, m: int) -> void:
	if biz.has(id):
		biz[id]["model"] = clampi(m, 0, 2)
		_mark()


func model_name(id: String, m: int) -> String:
	var names: Array = Data.MODEL_NAMES.get(id, Data.MODEL_KEYS)
	return String(names[clampi(m, 0, 2)])


func model_counts(id: String) -> Array:
	## [budget, standard, premium] units.
	if not biz.has(id):
		return [0, 0, 0]
	var s: Dictionary = biz[id]
	var mb := int(s.get("mb", 0))
	var mp := int(s.get("mp", 0))
	return [mb, maxi(0, int(s["units"]) - mb - mp), mp]


func units_eff(id: String) -> float:
	## Units weighted by model income (a Premium counts as 1.8 Standards).
	var c := model_counts(id)
	return float(c[0]) * float(Data.MODELS[0][1]) + float(c[1]) + float(c[2]) * float(Data.MODELS[2][1])


func _leaving_model(id: String) -> int:
	## Which unit a buyer takes: a Standard if there is one, else a Budget,
	## else a Premium.
	var c := model_counts(id)
	if c[1] > 0:
		return 1
	return 0 if c[0] > 0 else 2


func _deal_price(id: String, m: int) -> float:
	## What a buyer pays for one unit of model m: a bit under what that model
	## cost in this slot, so selling and rebuying it always loses a little.
	var b := Data.business(id)
	var k := maxi(0, int(biz[id]["units"]) - 2)
	return Data.unit_price(b, k) * float(Data.MODELS[m][0]) * blueprint_x(id, k) * run_twist_x("unit_x") * 0.95


func _drop_unit(id: String, m: int) -> bool:
	## One unit of model m leaves (a buyer deal). False if there is none.
	var s: Dictionary = biz[id]
	var c := model_counts(id)
	if int(s["units"]) < 2 or c[m] <= 0:
		return false
	match m:
		0:
			s["mb"] = c[0] - 1
		2:
			s["mp"] = c[2] - 1
	s["units"] = int(s["units"]) - 1
	return true


func condition(id: String) -> float:
	return clampf(float(biz[id].get("cond", 1.0)), 0.0, 1.0) if biz.has(id) else 1.0


func cond_factor(id: String) -> float:
	## A bonus earned by servicing, never a penalty: +WELL_KEPT just after a
	## service, fading to exactly 1.2's pay by SERVICE_AT (75%) and below. A
	## new company starts at 75%, so a player who never services earns 1.2's pay.
	return 1.0 + Data.WELL_KEPT * well_kept(id)


func well_kept(id: String) -> float:
	## 0..1: how much of the bonus is left (1 just after a service).
	return clampf((condition(id) - Data.SERVICE_AT) / (1.0 - Data.SERVICE_AT), 0.0, 1.0)


func wear_per_day(id: String) -> float:
	## Condition lost a day: the model mix, sped up by night shifts or electronics.
	if not biz.has(id):
		return 0.0
	var c := model_counts(id)
	var n := float(c[0] + c[1] + c[2])
	if n <= 0.0:
		return 0.0
	var w := (float(c[0]) * float(Data.MODELS[0][2]) + float(c[1]) * float(Data.MODELS[1][2]) + float(c[2]) * float(Data.MODELS[2][2])) / n
	if id == "taxi" and night_on(id):
		w *= Data.NIGHT_WEAR
	if id == "factory" and twist_mode(id) == "electronics":
		w *= Data.ELEC_WEAR
	return w


var _wear_sig := -1.0


func _wear(dt: float) -> void:
	## Wears every company for dt seconds (nothing services automatically).
	if not (dt > 0.0) or not is_finite(dt):
		return
	var sig := 0.0
	var kept := 1.0 - Data.SERVICE_AT
	for id in biz:
		# condition(), wear_per_day() and cond_factor(), worked out in one go
		# (every company, ten times a second).
		var s: Dictionary = biz[id]
		var c := clampf(float(s.get("cond", 1.0)), 0.0, 1.0)
		var a := int(s.get("mb", 0))
		var p := int(s.get("mp", 0))
		var m := maxi(0, int(s["units"]) - a - p)
		var n := float(a + m + p)
		if n > 0.0:
			var w := (float(a) * float(Data.MODELS[0][2]) + float(m) * float(Data.MODELS[1][2]) + float(p) * float(Data.MODELS[2][2])) / n
			if id == "taxi" and night_on(id):
				w *= Data.NIGHT_WEAR
			if id == "factory" and twist_mode(id) == "electronics":
				w *= Data.ELEC_WEAR
			c = maxf(0.0, c - w * dt / 86400.0)
		s["cond"] = c
		sig += 1.0 + Data.WELL_KEPT * clampf((c - Data.SERVICE_AT) / kept, 0.0, 1.0)
	# The bonus fades slowly: recalc only when it has moved a little.
	if absf(sig - _wear_sig) > 0.0005:
		_wear_sig = sig
		recalc()


func service_cost(id: String) -> float:
	## A quarter of an hour of the company's plain income from 75% or below
	## (less if still well kept); the bonus it brings back pays far more.
	if not biz.has(id) or condition(id) >= 0.999:
		return 0.0
	return biz_income(id, false) * Data.SERVICE_H * minf(1.0, (1.0 - condition(id)) / (1.0 - Data.SERVICE_AT))


func service(id: String) -> bool:
	var cost := service_cost(id)
	if cost <= 0.0 or cash < cost:
		return false
	cash -= cost
	biz[id]["cond"] = 1.0
	biz[id]["svc"] = true   # serviced at least once: only these are ever flagged as fading
	_bump("services")
	_task_progress("service", 1)
	_save_soon = true
	GameLog.info("biz", "Serviced %s for %s" % [id, money(cost)])
	recalc()
	return true


func needs_service() -> Array:
	## Companies whose well-kept bonus is fading (under half left), most worn
	## first. Only ones you've serviced before: a player who never services
	## is never nagged (ignoring the feature must cost nothing, not even a nag).
	var out: Array = []
	for id in biz.keys():
		if bool(biz[id].get("svc", false)) and well_kept(id) < 0.5:
			out.append(id)
	out.sort_custom(func(a, b): return condition(a) < condition(b))
	return out


func service_all_cost() -> float:
	var own := _gm_live < 0.0
	if own:
		_gm_live = global_mult()   # once, not once per company
	var t := 0.0
	for id in needs_service():
		t += service_cost(id)
	if own:
		_gm_live = -1.0
	return t


func service_all() -> int:
	## One tap services every flagged company (see needs_service) that cash covers.
	var n := 0
	for id in needs_service():
		if service(id):
			n += 1
	return n


# ---- twists (first six businesses) -----------------------------------------

func twist_mode(id: String) -> String:
	return String(biz[id].get("tw", "auto")) if biz.has(id) else "auto"


func twist_lock_left(id: String) -> float:
	## A focus, trading spot or night shift can change once every 12 h, so the best
	## play is a sensible pick, not re-picking by the clock.
	## r8: nor while an expansion runs: a build started on Auto and switched to a
	## steady spot a second later skipped the longer build that spot costs.
	if not biz.has(id):
		return 0.0
	var at := float(biz[id].get("tw_at", 0.0))
	return maxf(expansion_left(id), at + Data.TWIST_LOCK_S - maxf(now(), float(counters.get("clock_seen", 0.0))))


func _twist_changed(id: String) -> void:
	biz[id]["tw_at"] = maxf(now(), float(counters.get("clock_seen", 0.0)))
	_save_soon = true
	recalc()


func set_twist(id: String, key: String) -> bool:
	if not biz.has(id) or not Data.TWISTS.has(id) or key == twist_mode(id) or twist_lock_left(id) > 0.0:
		return false
	for t in Data.TWISTS[id]:
		if String(t[0]) == key:
			biz[id]["tw"] = key
			_twist_changed(id)
			return true
	return false


func night_on(id: String) -> bool:
	return biz.has(id) and bool(biz[id].get("night", false))


func set_night(id: String, on: bool) -> bool:
	if not biz.has(id) or on == night_on(id) or twist_lock_left(id) > 0.0:
		return false
	biz[id]["night"] = on
	_twist_changed(id)
	return true


func restock_cost(id: String) -> float:
	## Gadgets stock: about 10 minutes of the shop's plain income.
	return biz_income(id, false) * Data.RESTOCK_COST_H if biz.has(id) else 0.0


func restock(id: String) -> bool:
	## Gadgets: one tap (paid) keeps the bonus going for a day. Only the shop
	## has stock, and a restock with more than half a day left does nothing
	## (and costs nothing).
	if not biz.has(id) or id != "shop" or restock_left(id) > Data.RESTOCK_S * 0.5:
		return false
	var c := restock_cost(id)
	if cash < c:
		return false
	cash -= c
	biz[id]["restock_at"] = now()
	_save_soon = true
	recalc()
	return true


func restock_left(id: String) -> float:
	## Never more than one day; a restock stamped in the future (the clock was
	## set back after it) counts as none.
	if not biz.has(id):
		return 0.0
	var at := float(biz[id].get("restock_at", 0.0))
	if at <= 0.0 or at > now() + 60.0:
		return 0.0
	return clampf(at + Data.RESTOCK_S - _tw_now(), 0.0, Data.RESTOCK_S)


var _tw_at := -1.0   # set while pricing time away, so twists use that moment


func _tw_now() -> float:
	return _tw_at if _tw_at >= 0.0 else now()


func local_hour() -> float:
	return fmod(_tw_now() + float(_tz_bias_min) * 60.0, 86400.0) / 3600.0


func local_weekday() -> int:
	## 0 Sunday ... 6 Saturday (1 Jan 1970 was a Thursday).
	return (int(floor((_tw_now() + float(_tz_bias_min) * 60.0) / 86400.0)) + 4) % 7


const TWISTS_BY_CLOCK := ["shop", "food", "taxi"]   # _twist_raw reads the hour or the day (or a restock's time) for these only


func twist_avg(id: String, t0: float, t1: float) -> float:
	## The twist's average pay over a stretch of time (time away is priced
	## by when it happened, not by the moment you come back).
	if not (is_finite(t0) and is_finite(t1)) or t1 <= t0:
		return twist_mult(id)
	var n := clampi(int((t1 - t0) / 900.0), 1, 96)
	var sum := 0.0
	if not (id in TWISTS_BY_CLOCK):   # the same at every hour: no need to ask 96 times
		var same := twist_mult(id)
		for k in n:
			sum += same
		return sum / float(n)
	for k in n:
		_tw_at = t0 + (t1 - t0) * (float(k) + 0.5) / float(n)
		sum += twist_mult(id)
	_tw_at = -1.0
	return sum / float(n)


func twist_mult(id: String) -> float:
	## The twist's pay now. Normal (the default) is always exactly 1.0; the
	## upside of every choice is scaled by TWIST_BOOST (downsides are not).
	var m := _twist_raw(id)
	return 1.0 + (m - 1.0) * Data.TWIST_BOOST if m > 1.0 else m


func _twist_raw(id: String) -> float:
	if not biz.has(id):
		return 1.0
	var wd := local_weekday()
	var h := local_hour()
	match id:
		"shop":
			match twist_mode(id):
				"snacks":
					return 1.10
				"gadgets":
					return 1.25 if restock_left(id) > 0.0 else 1.0
				"seasonal":
					return 1.30 if wd == 0 or wd == 6 else 0.95
		"food":
			match twist_mode(id):
				"offices":
					return 1.30 if wd >= 1 and wd <= 5 and h >= 11.0 and h < 15.0 else 0.95
				"market":
					return 1.10
				"festival":
					return 1.40 if wd == 5 or wd == 6 or wd == 0 else 0.90
		"taxi":
			if night_on(id) and (h >= Data.NIGHT_FROM or h < Data.NIGHT_TO):
				return Data.NIGHT_MULT
		"factory":
			match twist_mode(id):
				"parts":
					return 1.10
				"electronics":
					return 1.25
	return 1.0


# ---- demand (1.12.x fun pass) ----------------------------------------------
# Every Data.DEMAND_H hours of local time, DEMAND_HOT_N owned companies are in
# demand (income x DEMAND_HOT) and DEMAND_SLOW_N are quiet (x DEMAND_SLOW),
# picked by the window and this save's seed. The clock decides, so it can't be
# held, and the hourly recalc (_twist_clock) moves it. r8: each company keeps
# its own pick for the window (biz "dm", "dm_w"), so a restart or selling a
# company never picks again.

var _demand_w := -1   # the window _demand was picked for
var _demand := {}
var _demand_calc := false   # demand() is weighing paybacks: no demand inside
var demand_hold := false   # tests only: no demand, for checks that span hours (never saved)


func demand_h() -> float:
	## Hours between demand changes (the Open market plan is quicker).
	return float(run_twist().get("demand_h", Data.DEMAND_H))


func demand_window() -> int:
	## UTC windows, not local: moving the time zone can't pick another set.
	return int(floor(now() / (demand_h() * 3600.0)))


func demand_left_s() -> float:
	## Seconds until the next demand change.
	var w := demand_h() * 3600.0
	return w - fposmod(now(), w)


func demand() -> Dictionary:
	## id -> multiplier for the companies in demand or quiet now ({} with fewer
	## than Data.DEMAND_MIN companies). Picked once a window, from the real
	## state (never inside a preview or a what-if), and kept until it ends.
	if biz.size() < Data.DEMAND_MIN or demand_hold or _demand_calc:
		return {}
	var w := demand_window()
	var stale := w != _demand_w or _demand.is_empty()
	for id in _demand.keys():
		stale = stale or not biz.has(id)   # a reset or a rebirth since: pick again
	if stale and not _smart_dry:
		_demand_w = w
		_demand = _demand_kept(w)
	return _demand


func _demand_kept(w: int) -> Dictionary:
	## This window's picks as the companies keep them; picked now if none has any.
	var out := {}
	var picked := false
	for id in biz.keys():
		if int(biz[id].get("dm_w", -1)) == w:
			picked = true
			var dm := clampf(float(biz[id].get("dm", 1.0)), float(run_twist().get("slow", Data.DEMAND_SLOW)), float(run_twist().get("hot", Data.DEMAND_HOT)))   # (the run's plan may swing it further)
			if dm != 1.0:
				out[id] = dm
	if picked:
		return out
	out = _demand_pick(w)
	for id in biz.keys():
		biz[id]["dm_w"] = w
		biz[id]["dm"] = float(out.get(id, 1.0))
	return out


func _demand_pick(w: int) -> Dictionary:
	var owned: Array = []
	for b in Data.BUSINESSES:
		if biz.has(String(b["id"])):
			owned.append(String(b["id"]))
	# The quickest-paying company is the busiest market: it goes quiet. The
	# ones in demand are picked by the clock from the rest. So the best buy
	# moves, and other buys come close to it.
	_demand_calc = true
	var pay := {}
	for id in owned:
		var best := INF
		for o in _smart_biz_opts(id, MONEY_MAX):
			best = minf(best, float(o[0]))
		pay[id] = best
	_demand_calc = false
	var by_pay := owned.duplicate()
	by_pay.sort_custom(func(a, b): return float(pay[a]) < float(pay[b]) or (float(pay[a]) == float(pay[b]) and String(a) < String(b)))
	var out := {}
	for i in mini(Data.DEMAND_SLOW_N, by_pay.size()):
		if is_finite(float(pay[by_pay[i]])):
			out[by_pay[i]] = float(run_twist().get("slow", Data.DEMAND_SLOW))
	var rest: Array = owned.filter(func(id): return not out.has(id))
	var rank := {}
	for id in rest:
		rank[id] = hash("%d:%s:%d" % [w, id, house_seed])
	rest.sort_custom(func(a, b): return int(rank[a]) < int(rank[b]))
	for i in mini(Data.DEMAND_HOT_N, rest.size()):
		out[rest[i]] = float(run_twist().get("hot", Data.DEMAND_HOT))
	return out


func demand_mult(id: String) -> float:
	return float(demand().get(id, 1.0))


func demand_tag(id: String) -> String:
	## "In demand", "Quiet" or "" for a company now (the card and Compare say it).
	var m := demand_mult(id)
	if m > 1.0:
		return "In demand"
	if m < 1.0:
		return "Quiet"
	return ""


var _twist_hour := -1
var _demand_seen_w := -1


func _twist_clock() -> void:
	## Twists change with the local hour and day: recalc when the hour turns.
	_tz_refresh()
	var hw := int(floor(_local_now() / 3600.0))
	var dw := demand_window()
	if hw != _twist_hour or dw != _demand_seen_w:
		_twist_hour = hw
		_demand_seen_w = dw   # demand turns on UTC windows (a half-hour time zone's hour doesn't line up)
		recalc()


# ---- jobs: shipping contracts and construction projects ---------------------

func job(id: String) -> Dictionary:
	return biz[id].get("job", {}) if biz.has(id) and typeof(biz[id].get("job")) == TYPE_DICTIONARY else {}


func job_offers(id: String) -> Array:
	## Shipping: three contracts that change every 6 h (seeded, so a reload or
	## restore shows the same ones). Construction: the same three projects.
	if not biz.has(id) or not Data.JOBS.has(id):
		return []
	var kinds: Array = Data.JOBS[id]
	var out: Array = []
	if id == "construction":
		for k in kinds:
			out.append({"key": k[0], "name": k[1], "h": float(k[2]), "pay_h": float(k[3])})
		return out
	var w := int(floor(maxf(now(), float(counters.get("clock_seen", 0.0))) / Data.OFFERS_EVERY_S))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("ship:%d:%d" % [int(started_at), w])
	for i in 3:
		var k: Array = kinds[i]
		var cargo: String = Data.CARGO[rng.randi() % Data.CARGO.size()]
		var f := rng.randf_range(0.9, 1.15)
		out.append({"key": k[0], "name": "%s · %s" % [k[1], cargo], "h": float(k[2]), "pay_h": float(k[3]) * f})
	return out


func job_pay(id: String, offer: Dictionary) -> float:
	## Fixed when the job is taken, from the company's plain income. A hired
	## manager's cut applies even while it is switched off (switching it off
	## just to take a job can't dodge the cut).
	var v := biz_income(id, false) * float(offer["pay_h"]) * Data.JOB_PAY_SCALE
	if has_manager(id) and not manager_on(id) and int(biz[id]["stage"]) < Data.MAX_STAGE:
		v *= 1.0 - manager_cut()
	return v


func start_job(id: String, i: int) -> bool:
	## Takes offer i. One job at a time; it pays into the claim list when done.
	var offers := job_offers(id)
	if not job(id).is_empty() or i < 0 or i >= offers.size():
		return false
	var o: Dictionary = offers[i]
	var pay := job_pay(id, o)
	if pay <= 0.0:
		return false
	# Start from the latest time the game has seen (a clock set back can't
	# make a job end early), like fixed terms.
	var t := maxf(now(), float(counters.get("clock_seen", 0.0)))
	var n := int(biz[id].get("job_n", 0)) + 1
	biz[id]["job_n"] = n
	biz[id]["job"] = {"key": o["key"], "name": o["name"], "start": t, "ends": t + float(o["h"]) * 3600.0, "pay": pay, "n": n}
	_task_progress("job", 1)
	_save_soon = true
	GameLog.info("biz", "%s job started: %s, pays %s" % [id, String(o["name"]), money(pay)])
	_mark()
	return true


func job_left(id: String) -> float:
	var j := job(id)
	return maxf(0.0, float(j.get("ends", 0.0)) - now()) if not j.is_empty() else 0.0


func _hold_timers(sec: float) -> void:
	## A2: time that paid nothing (past the away cap, or a clock set forward)
	## never finishes a company expansion: it is pushed back by that time, as
	## jobs are and as apply_offline's mega_hold does for a megaproject. (Coin
	## stake locks and the x2 boost's wait still run on the clock: holding them
	## would keep a player's own 25 hours away from counting.)
	if not (sec > 0.0) or not is_finite(sec):
		return
	for id in biz.keys():
		if float(biz[id].get("exp_until", 0.0)) > 0.0:
			biz[id]["exp_until"] = float(biz[id]["exp_until"]) + sec
			var ln := float(biz[id].get("exp_len", 0.0))
			if ln > 0.0:   # r8: never more than the build itself takes (a clock set back counted its hour twice)
				biz[id]["exp_until"] = minf(float(biz[id]["exp_until"]), now() + ln)


const NO_TICK := -(1 << 60)
var _jobs_ms := NO_TICK   # the engine's clock at the last _tick_jobs (none yet)
var _pushed_s := 0.0      # how far that _tick_jobs pushed the builds back
var _seen_was := 0.0      # the latest time seen before that _tick_jobs


func _tick_jobs() -> void:
	var t := now()
	var cs_old := float(counters.get("clock_seen", 0.0))
	_seen_was = cs_old
	_see_clock(t)
	# A job's clock runs like income: one absence (or a clock set forward)
	# counts for at most the away cap, and a clock set back never makes the
	# wait longer than the job itself. Time the game has already seen (a clock
	# set back, then forward again) never counts twice.
	var seen := float(counters.get("jobs_seen", t))
	var reseen := clampf(cs_old - seen, 0.0, maxf(0.0, t - seen))
	# r8: but time really spent with the game open does count (the engine's own
	# clock, which the phone's can't move): after a fast clock was put right, a
	# 4 minute build sat still for the whole hour it had been ahead.
	var ms := Time.get_ticks_msec()
	if _jobs_ms != NO_TICK and sim_time < 0.0:
		reseen = maxf(0.0, reseen - float(ms - _jobs_ms) / 1000.0)
	_jobs_ms = ms
	var fresh := maxf(0.0, t - maxf(seen, cs_old))
	var excess := reseen + maxf(0.0, fresh - offline_cap_h() * 3600.0)
	counters["jobs_seen"] = t
	_pushed_s = excess
	if excess > 0.0:
		_hold_timers(excess)
	for id in biz.keys():
		var ln := float(biz[id].get("exp_len", 0.0))
		if ln > 0.0 and float(biz[id].get("exp_until", 0.0)) - t > ln:
			biz[id]["exp_until"] = t + ln   # r8: the clock was set back: a build waits as long as it takes, no longer
		if not biz[id].has("job"):
			continue
		var j := job(id)
		if j.is_empty():
			continue
		var length := float(j["ends"]) - float(j["start"])
		if excess > 0.0:
			j["start"] = float(j["start"]) + excess
			j["ends"] = float(j["ends"]) + excess
		if float(j["ends"]) - t > length:
			j["start"] = t
			j["ends"] = t + length
		if t < float(j["ends"]):
			continue
		biz[id].erase("job")
		_bump("jobs_done")
		add_reward("job:%s:%d:%d:%d" % [id, int(started_at), int(j.get("n", 0)), int(float(j.get("start", 0.0)))], "job", "%s done" % String(j["name"]).get_slice(" · ", 0), float(j["pay"]))


# ---- the Casino company: the house edge (opened by the Sol Casino node) -----
# Income = visitors x stake x edge. Visitors fall as the edge rises
# (Data.edge_draw); edge x visitors peaks at this save's sweet spot, which
# comes from house_seed and is never shown. Visitors leave at once when the
# edge goes up and come back slowly (Data.VIS_TAU_S) when it comes down, and
# pay never passes what the edge draws once settled: no pattern of changes
# beats sitting at the sweet spot. All of it lives in biz["gaming"] ("edge",
# "lv" visitors as a share of the most, "ea" when the edge last changed),
# so it resets with the company; the seed is kept by a rebirth and backups.

const GAMING_ID := "gaming"


static func _house_seed_for(t: float) -> int:
	## The seed a game gets from its start time: unpredictable, but the same
	## every time for the same game (an old save or backup never re-rolls).
	return maxi(1, hash("house:%d" % int(t)) & 0x7fffffff)


func house_sweet() -> float:
	## This save's sweet spot as a share (0.08 to 0.22). Never shown.
	var r := RandomNumberGenerator.new()
	r.seed = house_seed
	return float(r.randi_range(int(Data.EDGE_SWEET[0]), int(Data.EDGE_SWEET[1]))) / 100.0


func house_edge() -> int:
	## The house edge in whole per cent.
	if not biz.has(GAMING_ID):
		return Data.EDGE_START
	var e = biz[GAMING_ID].get("edge", Data.EDGE_START)
	if typeof(e) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(e)):
		return Data.EDGE_START
	return clampi(int(float(e)), Data.EDGE_MIN, Data.EDGE_MAX)


func house_target() -> float:
	## Visitors (share of the most) the edge draws once settled.
	return Data.edge_draw(float(house_edge()) / 100.0, house_sweet())


func house_level() -> float:
	## Visitors now, as a share of the most: never above the settled level.
	if not biz.has(GAMING_ID):
		return house_target()
	var lv = biz[GAMING_ID].get("lv", -1.0)
	var t := house_target()
	if typeof(lv) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(lv)) or float(lv) < 0.0:
		return t
	return clampf(float(lv), 0.0, t)


func house_noise() -> float:
	## Visitors swing a little hour to hour: the same at every edge, never above 1.
	var hr := int(floor(_tw_now() / 3600.0))
	var u := float(absi(hash([house_seed, hr])) % 1000) / 999.0
	return 1.0 - Data.VIS_NOISE * u


func house_pay(id: String) -> float:
	## The casino's income share now (1.0 at the sweet spot once settled,
	## less anywhere else); 1.0 for every other company.
	if id != GAMING_ID or not biz.has(id):
		return 1.0
	return Data.edge_pay(float(house_edge()) / 100.0, house_sweet(), house_level()) * house_noise()


func house_visitors() -> float:
	## Visitors an hour (shown): tables x a stage's pull x visitors now, with
	## the hour's swing, rounded to two figures (a1 M8: a rough count, so
	## two readings can't work out the sweet spot).
	if not biz.has(GAMING_ID):
		return 0.0
	var st := int(biz[GAMING_ID]["stage"])
	var v := units_eff(GAMING_ID) * Data.VIS_PER_TABLE * pow(1.2, st - 1) * house_level() * house_noise()
	if v < 10.0:
		return roundf(v)
	var mag := pow(10.0, floorf(log(v) / log(10.0)) - 1.0)
	return roundf(v / mag) * mag


func house_compare() -> Dictionary:
	## a6 #12: how the edge before this one did, in rough words, so a player
	## can tell which way to move: {edge (0 = none yet), word: "more", "less"
	## or "about the same" (this edge's settled pay against that one's),
	## ready: this edge has been settled long enough to say (2 h of paid time)}.
	if not biz.has(GAMING_ID):
		return {"edge": 0, "word": "", "ready": false}
	var g: Dictionary = biz[GAMING_ID]
	var prev = g.get("prev", {})
	if typeof(prev) != TYPE_DICTIONARY or float((prev as Dictionary).get("avg", -1.0)) < 0.0:
		return {"edge": 0, "word": "", "ready": false}
	var t := float(g.get("acc_t", 0.0))
	var ready := t >= 7200.0 and is_finite(t)
	var cur := float(g.get("acc_p", 0.0)) / maxf(t, 1.0)
	var was := float(prev["avg"])
	var word := "about the same"
	if cur > was * 1.05:
		word = "less"     # the old edge earned less than this one
	elif cur < was * 0.95:
		word = "more"
	return {"edge": int(prev.get("edge", 0)), "word": word if ready else "", "ready": ready}


func edge_lock_left() -> float:
	## The edge can change once every 2 h (like a twist's lock).
	if not biz.has(GAMING_ID):
		return 0.0
	# The stamp lives in counters too, so selling and reopening the casino
	# (or a rebirth) can't clear the lock.
	var at := maxf(float(biz[GAMING_ID].get("ea", 0.0)), float(counters.get("edge_at", 0.0)))
	return maxf(0.0, at + Data.EDGE_LOCK_S - maxf(now(), float(counters.get("clock_seen", 0.0))))


func set_edge(edge: int) -> bool:
	if not biz.has(GAMING_ID) or edge_lock_left() > 0.0:
		return false
	var e := clampi(edge, Data.EDGE_MIN, Data.EDGE_MAX)
	if e == house_edge():
		return false
	var lv := house_level()
	# a6 #12: keep how the old edge did (its average pay share over the paid
	# time it ran, from an hour on), for house_compare().
	var g: Dictionary = biz[GAMING_ID]
	var acc_t := float(g.get("acc_t", 0.0))
	if acc_t >= 3600.0 and is_finite(acc_t):
		g["prev"] = {"edge": house_edge(), "avg": clampf(float(g.get("acc_p", 0.0)) / acc_t, 0.0, 1.0)}
	g["acc_p"] = 0.0
	g["acc_t"] = 0.0
	biz[GAMING_ID]["edge"] = e
	biz[GAMING_ID]["lv"] = minf(lv, house_target())   # a dearer edge: visitors leave at once
	biz[GAMING_ID]["ea"] = maxf(now(), float(counters.get("clock_seen", 0.0)))
	counters["edge_at"] = float(biz[GAMING_ID]["ea"])
	_guard_trade()   # a backup from before can't undo the change (or its lock)
	_save_soon = true
	recalc()
	return true


func _house_level_after(lv: float, dt: float) -> float:
	## Visitors after dt seconds: they come back slowly towards the settled level.
	var t := house_target()
	if lv >= t:
		return t
	return t - (t - lv) * exp(-maxf(0.0, dt) / Data.VIS_TAU_S)


func _house_visitors(dt: float) -> void:
	## Moves the casino's visitors on by dt seconds of paid time.
	if not biz.has(GAMING_ID) or not (dt > 0.0) or not is_finite(dt):
		return
	var lv := house_level()
	var nv := _house_level_after(lv, dt)
	var g: Dictionary = biz[GAMING_ID]
	if nv >= house_target() * 0.98:
		# a6 #12: only settled time counts, so a lower edge isn't judged
		# while its visitors are still coming back.
		g["acc_p"] = float(g.get("acc_p", 0.0)) + Data.edge_pay(float(house_edge()) / 100.0, house_sweet(), nv) * dt
		g["acc_t"] = float(g.get("acc_t", 0.0)) + dt
	biz[GAMING_ID]["lv"] = nv
	if absf(nv - lv) > 0.0005:
		recalc()


func house_avg(t0: float, span: float) -> float:
	## The casino's average income share over `span` seconds of paid time from
	## t0 (time away), with visitors moving as they would have.
	if not biz.has(GAMING_ID) or not (span > 0.0) or not is_finite(span):
		return house_pay(GAMING_ID)
	var n := clampi(int(span / 900.0), 1, 96)
	var e := float(house_edge()) / 100.0
	var sw := house_sweet()
	var lv0 := house_level()
	var sum := 0.0
	for k in n:
		var dt := span * (float(k) + 0.5) / float(n)
		_tw_at = t0 + dt
		sum += Data.edge_pay(e, sw, _house_level_after(lv0, dt)) * house_noise()
	_tw_at = -1.0
	return sum / float(n)


func _managers_work() -> void:
	## Managers start the next expansion as soon as a company is full and
	## there's cash for it. They never buy units. (1.3: they also restock
	## Gadgets; servicing happens as companies wear.)
	if manager_on("shop") and twist_mode("shop") == "gadgets" and restock_left("shop") < 4.0 * 3600.0:
		restock("shop")
	for id in biz.keys():
		if not biz[id].get("manager", false) or int(biz[id]["stage"]) >= Data.MAX_STAGE:
			continue   # (nothing left to expand at the last stage)
		if manager_on(id) and int(biz[id]["units"]) >= capacity(id) and can_expand(id):
			start_expansion(id)


func _managers_away(t0: float, span: float, cash0: float, earned: float) -> Array:
	## a1 M6: what managers did while you were away. Pay came in evenly over
	## the paid time (span seconds from t0), so each expansion starts when the
	## cash then (cash0 plus the pay so far) first covered it, in company
	## order, and runs from that moment for the rest of the paid time; one that
	## would be done by then is finished. r9: time past the away cap never
	## counts, as for a build you start yourself. Returns [expansions started, cash spent].
	var started := 0
	var spent := 0.0
	var t_now := now()
	for id in biz.keys():
		if manager_on(id) and id == "shop" and twist_mode(id) == "gadgets" and restock_left(id) < 4.0 * 3600.0:
			restock(id)
	for id in biz.keys():
		if not (manager_on(id) and int(biz[id]["units"]) >= capacity(id) and can_expand(id)):
			continue
		var c := expansion_cost(id)
		var need := spent + c - cash0   # pay still to come in before this one was covered
		var f := 0.0
		if need > 0.0:
			f = clampf(need / earned, 0.0, 1.0) if earned > 0.0 else 1.0
		var at := minf(t_now, t0 + f * maxf(0.0, span)) if is_finite(t0) else t_now
		var paid_to := minf(t_now, t0 + maxf(0.0, span)) if is_finite(t0) else t_now
		if start_expansion(id):
			biz[id]["exp_until"] = float(biz[id]["exp_until"]) - maxf(0.0, paid_to - at)
			spent += c
			started += 1
	if started > 0:
		_finish_expansions()
	return [started, spent]


# ==== away summary (1.3) ===================================================

func away_summary() -> Dictionary:
	## For the "While you were away" card on Earn: what happened and what waits.
	var waiting := 0.0
	for r in rewards:
		waiting += float(r.get("amount", 0.0))
	var tip := ""
	var st := away_steps()
	if float(st["next_price"]) > 0.0:
		tip = "Head office: away %s for %s" % [_hours_text(float(st["next_hours"])), money_short(float(st["next_price"]))]
	return {"seconds": away_seconds, "earned": away_earned, "notes": away_notes.duplicate(),
		"jobs": unclaimed("job"), "service": needs_service().size(), "rewards": waiting, "count": rewards.size(),
		# 1.3.x: hours past the away cap that earned nothing, and what adds more
		"capped_h": maxf(0.0, away_seconds / 3600.0 - float(away_parts.get("cap_h", offline_cap_h()))), "cap_tip": tip,
		# 1.3.x: each part on its own (income, dividends, mined, staking,
		# interest, deals, loan_repaid, expansions, managers_started, away_h,
		# cap_h, capped_h), and what the claim list holds
		"parts": away_parts.duplicate(), "claim": claim_breakdown()}


func claim_breakdown() -> Dictionary:
	## What waits in the claim list, by kind: {goals, achievements, calendar
	## (calendar gifts), gifts (old streak gifts), terms, jobs, season, days,
	## other, count, total (cash; boosts count 0)}.
	var out := {"goals": 0, "achievements": 0, "calendar": 0, "gifts": 0, "terms": 0, "jobs": 0,
		"season": 0, "days": 0, "other": 0, "count": rewards.size(), "total": 0.0}
	for rw in rewards:
		out["total"] = float(out["total"]) + float(rw.get("amount", 0.0))
		var key := String(rw.get("key", ""))
		var k := String(rw.get("kind", ""))
		if key.begins_with("cal:"):
			k = "calendar"
		var slot := {"goal": "goals", "ach": "achievements", "calendar": "calendar", "streak": "gifts",
			"term": "terms", "job": "jobs", "season": "season", "days": "days"}.get(k, "other") as String
		out[slot] = int(out[slot]) + 1
	return out


# ==== spend smart (1.3; 1.4.x: settings, every kind of buy) ==================
# One tap spends a share of cash (a quarter, half or all, the player's
# setting) on whatever pays back fastest among the kinds the player allows:
# companies (units of the chosen model, expansions, upgrade steps and cheap
# head office upgrades), shares, crypto locks, the bank (savings up to the
# full-rate line, fixed terms) and property. Every option is ranked by hours
# to earn back its price from the income it really adds now (worked out by
# making the change for a moment and putting it back), re-ranked after every
# buy. Only steady income counts (dividends, locks, interest, rent), never a
# price gain. It never sells, borrows or touches a loan, never banks while you
# owe the bank, never goes past a cap and never buys what pays nothing.
# Never casino. What it keeps: the rest of the cash (a quarter keeps 75%).

const SMART_KINDS := ["biz", "shares", "crypto", "bank", "prop"]
const SMART_FRACS := [0.25, 0.5, 1.0]
const SMART_NOTHING_H := 100000.0   # payback past this (about 11 years) counts as paying nothing
const SMART_FULL := 200             # a2 M4: company buys between full re-ranks (and one more at the end)
# 1.11.x (owner: "you spend £1 billion and your income doesn't change"): the
# bank, coin locks and graphics cards keep or grow money but add nothing to
# income an hour, so they only take cash once no buy that raises income pays
# back within SMART_PARK_H. Before, savings (125 h) and terms (70 h) beat
# late company buys and took most of a late press.
const SMART_PARK := ["savings", "term", "loan", "crypto", "gpu", "cool"]
const SMART_PARK_H := 168.0


static func smart_defaults() -> Dictionary:
	## Not set up yet: the first press asks. Companies on (as before 1.4.x).
	return {"set": false, "biz": true, "shares": false, "crypto": false, "bank": false, "prop": false, "frac": 0.5}


static func smart_clean(v) -> Dictionary:
	## A saved or edited settings value made safe: known keys only, switches
	## as true or false, the share one of SMART_FRACS.
	var out := smart_defaults()
	if typeof(v) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = v
	for k in ["set"] + SMART_KINDS:
		if d.has(k) and (typeof(d[k]) == TYPE_BOOL or typeof(d[k]) == TYPE_INT or typeof(d[k]) == TYPE_FLOAT):
			out[k] = bool(d[k])
	var f = d.get("frac", 0.5)
	if typeof(f) == TYPE_FLOAT or typeof(f) == TYPE_INT:
		for x in SMART_FRACS:
			if absf(float(f) - float(x)) < 0.01:
				out["frac"] = float(x)
	return out


func set_smart_spend(v: Dictionary) -> void:
	## Saves the Smart spend settings (and marks it set up).
	var d := v.duplicate()
	d["set"] = true
	smart_spend = smart_clean(d)
	GameLog.info("game", "Smart spend set: %s" % str(smart_spend))
	_mark()
	save_game()


func smart_spend_set() -> bool:
	return bool(smart_spend.get("set", false))

func _income_if(id: String, change: Callable) -> float:
	## This company's income with a change made for a moment (then put back).
	## Put back in place: a page holding biz[id] keeps the live record.
	var s: Dictionary = biz[id]
	var keep: Dictionary = s.duplicate()
	change.call(s)
	var v := biz_income(id)
	s.clear()
	s.merge(keep)
	return v


func expand_gain(id: String, fill := false, now_inc := -1.0) -> float:
	## p1 M1: income an hour the next expansion adds, as biz_income pays it
	## (milestones, the manager's cut ending at the top stage). fill: with the
	## new stage's units bought too (in the company's chosen model).
	if not biz.has(id) or int(biz[id]["stage"]) >= Data.MAX_STAGE:
		return 0.0
	if now_inc < 0.0:
		now_inc = biz_income(id)
	var m := model_of(id)
	return _income_if(id, func(d: Dictionary):
		d["stage"] = int(d["stage"]) + 1
		if fill:
			var add := maxi(0, int(d["stage"]) * Data.UNITS_PER_STAGE - int(d["units"]))
			d["units"] = int(d["units"]) + add
			if m == 0:
				d["mb"] = int(d.get("mb", 0)) + add
			elif m == 2:
				d["mp"] = int(d.get("mp", 0)) + add) - now_inc


func unit_gain(id: String, n := 1, now_inc := -1.0) -> float:
	## Income an hour n more units would add (milestones included), in the
	## company's chosen model. 0 when it isn't owned. now_inc: its income now,
	## when the caller has it.
	if not biz.has(id) or n <= 0:
		return 0.0
	if now_inc < 0.0:
		now_inc = biz_income(id)
	var m := model_of(id)
	return _income_if(id, func(d: Dictionary):
		d["units"] = int(d["units"]) + n
		if m == 0:
			d["mb"] = int(d.get("mb", 0)) + n
		elif m == 2:
			d["mp"] = int(d.get("mp", 0)) + n) - now_inc


func _smart_options(limit: float) -> Array:
	## [payback hours, kind, id, price] for every buy within `limit`.
	var out: Array = []
	for id in biz.keys():
		out.append_array(_smart_biz_opts(id, limit))
	out.append_array(_smart_office(limit))
	return out


func smart_biz_opts(id: String, limit: float) -> Array:
	## [payback hours, kind, id, price] for one company's buys within `limit`
	## (its next unit or expansion, and its next step): the company page's
	## filled pick reads the same list Smart spend weighs.
	return _smart_biz_opts(id, limit)


func _smart_biz_opts(id: String, limit: float) -> Array:
	## One company's options: its next unit or expansion, and its next step.
	var out: Array = []
	if not biz.has(id):
		return out
	var now_inc := biz_income(id)
	var s: Dictionary = biz[id]
	if int(s["units"]) < capacity(id):
		var uo := _smart_unit_opt(id, limit, now_inc)
		if not uo.is_empty():
			out.append(uo)
	elif not expanding(id) and int(s["stage"]) < Data.MAX_STAGE:
		var ec := expansion_cost(id)
		var eg := expand_gain(id, false, now_inc)
		if ec <= limit and eg > 0.0:
			out.append([ec / eg, "expand", id, ec])
	var nx := biz_up_next(id)
	if not nx.is_empty() and bool(nx["ready"]) and float(nx["cost"]) <= limit and float(nx["gain_now"]) > 0.0:
		out.append([float(nx["cost"]) / float(nx["gain_now"]), "step", id, float(nx["cost"])])
	return out


func _smart_office(limit: float) -> Array:
	## 1.11.x: only the head office upgrade that raises income (Better
	## managers), by what it adds. The rest (taps, deals, quicker builds,
	## locks, cards) add nothing an hour, so Smart spend leaves them to the
	## player (it bought them first, at "payback 0", up to a tenth of a press).
	var out: Array = []
	for u in Data.UPGRADES:
		if String(u[0]) != "mgr" or has_up(u[0]) or float(u[3]) > limit:
			continue
		var b0 := 0.0
		for id in biz.keys():
			b0 += biz_income(id)
		upgrades["mgr"] = true
		var b1 := 0.0
		for id in biz.keys():
			b1 += biz_income(id)
		upgrades.erase("mgr")
		if b1 > b0:
			out.append([float(u[3]) / (b1 - b0), "office", "mgr", float(u[3])])
	return out


func _smart_unit_opt(id: String, limit: float, now_inc := -1.0) -> Array:
	## The next unit of this company as a Smart spend option, or [] (full,
	## over the budget, or it adds nothing).
	if not biz.has(id) or int(biz[id]["units"]) >= capacity(id):
		return []
	var p := unit_price(id)
	if p > limit:
		return []
	var pb := float(unit_payback(id, now_inc)["hours"])
	return [pb, "unit", id, p] if pb < INF else []


func unit_payback(id: String, now_inc := -1.0) -> Dictionary:
	## How soon this company's next unit earns back its price: the one sum
	## behind Smart spend, Compare, Business and the company page.
	## {hours (INF: never), gain: what the one unit adds, run_to: 0, or the
	## milestone it leads to when the run of units up to it pays back sooner
	## (then hours is that run's: run_n units for run_price)}.
	## 1.11.x: a unit on the way to a milestone (5, 25, 50 units) is worth
	## the run that reaches it, as the milestone lifts every unit.
	if now_inc < 0.0:
		now_inc = biz_income(id)
	var gain := unit_gain(id, 1, now_inc)
	var out := {"hours": unit_price(id) / gain if gain > 0.0 else INF, "gain": gain, "run_to": 0}
	var nm := next_milestone(id)
	var u := int(biz[id]["units"])
	if not nm.is_empty() and int(nm[0]) - u > 1 and int(nm[0]) <= capacity(id):
		var n := int(nm[0]) - u
		var tot := 0.0
		for k in n:
			tot += unit_cost_at(id, u - 1 + k)
		var g2 := unit_gain(id, n, now_inc)
		if g2 > 0.0 and tot / g2 < float(out["hours"]) * (1.0 - 1e-6):
			out["hours"] = tot / g2
			out["run_to"] = int(nm[0])
			out["run_n"] = n
			out["run_price"] = tot
	return out


func smart_reserve() -> float:
	## a1 M9: what Smart spend keeps back from shares, crypto, the bank and
	## property: the price of the next big step, so a press can't starve it.
	## The most of: a merger whose other needs are all met, the next company
	## to open, and the cheapest expansion a full company is waiting for.
	## Company buys (units, expansions, steps) may still use it.
	var r := 0.0
	for m in Data.MERGERS:
		if not mergers.has(m["id"]) and merger_ready(m):
			r = maxf(r, float(m["cost"]))
	for b in businesses():
		if not biz.has(b["id"]):
			r = maxf(r, float(b["cost"]))
			break
	var ex := INF
	for id in biz.keys():
		if int(biz[id]["units"]) >= capacity(id) and not expanding(id) and int(biz[id]["stage"]) < Data.MAX_STAGE:
			ex = minf(ex, expansion_cost(id))
	if ex < INF:
		r = maxf(r, ex)
	return safe_money(r)


var smart_ranks := 0   # full re-ranks in the last press (a2 M4; the robot and smoke read it)
var smart_why := ""    # p6 F3: why the last press bought nothing ("" when it bought something)
var smart_relock: Array = []   # coins whose running lock the last press started again (all of a coin's lock is one)
var smart_gain_h := 0.0   # the shown income an hour the last press really added (income_shown_h after less before)
var smart_later_h := 0.0  # what its expansions add once built (income_if, as the press ranked them)
var _smart_dry := false   # smart_preview: buys only change the records, then all is put back
var _smart_dry_park := {}  # kind -> what a preview has parked there (its caps don't move in a preview)


static func _smart_pick(opts: Array) -> Array:
	## The option a press buys next: the quickest payback among buys that
	## raise income an hour; parking (SMART_PARK) only when none of those
	## pays back within SMART_PARK_H, or one parks faster than all of them.
	var best: Array = []
	var park: Array = []
	for x in opts:
		if String(x[1]) in SMART_PARK:
			if park.is_empty() or float(x[0]) < float(park[0]):
				park = x
		elif best.is_empty() or float(x[0]) < float(best[0]):
			best = x
	if park.is_empty() or (not best.is_empty() and float(best[0]) <= SMART_PARK_H):
		return best
	if best.is_empty() or float(park[0]) < float(best[0]):
		return park
	return best


func smart_preview(frac := -1.0, allow: Dictionary = {}) -> Dictionary:
	## What a press would do now, without buying anything: {"spend", "gain_h",
	## "later_h"}. It runs the press itself with buys that only change the
	## records (no medals, goals, log or save), then puts every record back,
	## so the sheet's number is the press's own (smoke compares the two).
	var ok := smart_spend if allow.is_empty() else allow
	if frac < 0.0:
		frac = float(ok.get("frac", 0.5))
	var keep := {"cash": cash, "biz": biz.duplicate(true), "shares": shares.duplicate(true), "props": props.duplicate(true), "miners": miners.duplicate(true), "bank": bank.duplicate(true),
		"synergies": synergies.duplicate(true), "upgrades": upgrades.duplicate(true), "why": smart_why, "ranks": smart_ranks,
		"gain": smart_gain_h, "later": smart_later_h, "save": _save_soon}
	_smart_dry = true
	_smart_dry_park = {}
	var got: Array = []
	got = spend_smart(frac, ok)
	var out := {"spend": 0.0, "gain_h": smart_gain_h, "later_h": smart_later_h}
	for g in got:
		out["spend"] = float(out["spend"]) + float(g["spent"])
	_smart_dry = false
	cash = float(keep["cash"])
	_put_back(biz, keep["biz"])
	_put_back(shares, keep["shares"])
	_put_back(props, keep["props"])
	_put_back(miners, keep["miners"])
	_put_back(bank, keep["bank"])
	_put_back(synergies, keep["synergies"])
	_put_back(upgrades, keep["upgrades"])
	smart_why = String(keep["why"])
	smart_ranks = int(keep["ranks"])
	smart_gain_h = float(keep["gain"])
	smart_later_h = float(keep["later"])
	_save_soon = bool(keep["save"])
	recalc()
	return out


func smart_preview_text(frac := -1.0, allow: Dictionary = {}) -> String:
	## The sheet's line: "Next press: £1.2B for +£12.4M/h", from smart_preview.
	var p := smart_preview(frac, allow)
	if float(p["spend"]) < 1.0:
		return "Next press: nothing to buy now"
	var gt := smart_gain_text(float(p["gain_h"]), float(p["later_h"]))
	if gt == "Income the same":
		return "Next press: %s. Income the same" % money_short(float(p["spend"]))
	return "Next press: %s for %s" % [money_short(float(p["spend"])), gt]


static func _put_back(live: Dictionary, was: Dictionary) -> void:
	## Puts a record back in place, keeping each inner Dictionary the same
	## object (a page holding biz[id] keeps the live record).
	for k in live.keys():
		if not was.has(k):
			live.erase(k)
	for k in was.keys():
		if live.has(k) and live[k] is Dictionary and was[k] is Dictionary:
			(live[k] as Dictionary).clear()
			(live[k] as Dictionary).merge(was[k])
		else:
			live[k] = was[k]


func spend_smart(frac: float, allow: Dictionary = {}) -> Array:
	## Spends up to frac (0..1) of cash, quickest payback first, on the kinds
	## `allow` switches on (empty: the saved settings). Returns what it bought:
	## [{"text", "spent", "kind", "id"}], grouped (e.g. "Taxi company: 6 units").
	## kind: "biz" (with the company id), "office", "shares", "crypto",
	## "savings", "term", "loan" (paid early), "prop" or "imp" (a property improvement).
	# Smart spend only ever spends cash, never the bank (the owner's rule: to
	# spend savings, withdraw them first). Every other buy works the same way.
	smart_why = ""
	smart_relock = []
	smart_gain_h = 0.0
	smart_later_h = 0.0
	recalc()   # income now (a boost may have ended since the last recalc), so the change is the press's alone
	var inc0 := income_shown_h()
	if not (frac > 0.0) or not (cash > 0.0):
		smart_why = "No cash to spend yet"
		return []
	var ok_kinds := smart_clean(smart_spend if allow.is_empty() else allow)
	frac = minf(frac, 1.0)
	var keep := cash * (1.0 - frac)
	# a1 M9: shares, crypto, the bank and property leave the next big step's
	# price in cash (smart_reserve); company buys may use it.
	ok_kinds["reserve"] = smart_reserve() if (bool(ok_kinds.get("shares", false)) or bool(ok_kinds.get("crypto", false)) or bool(ok_kinds.get("bank", false)) or bool(ok_kinds.get("prop", false))) else 0.0
	var got := {}   # label -> [count, spent, unit?, kind, id]
	var order: Array = []
	smart_ranks = 0
	var buys := 0
	# a2 M4: every option is priced once, then after a company buy only that
	# company's options are priced again (no other company's income moves);
	# everything is ranked afresh after any other buy and every SMART_FULL
	# company buys (caps follow income). It was all of it after every buy:
	# up to 3000 full re-ranks, about 2 s on a late game.
	var opts: Array = []
	var since_full := SMART_FULL
	# Nothing Spend smart buys moves the global bonus (collections, homes,
	# medals, mergers), so it is worked out once for the press, not on every
	# company's income (it scans every collection).
	_gm_live = -1.0
	_gm_live = global_mult()
	while buys < 3000:
		var lim := cash - keep
		if since_full >= SMART_FULL:
			opts = _smart_all(lim, ok_kinds)
			smart_ranks += 1
			since_full = 0
		else:
			var lim_o := lim - float(ok_kinds.get("reserve", 0.0))
			var fit: Array = []
			for x in opts:
				var xk := String(x[1])
				if xk in SMART_FIRM:
					if float(x[3]) <= lim:
						fit.append(x)
				elif float(x[3]) <= lim_o:
					fit.append(x)
				elif xk in ["shares", "crypto", "savings", "term", "loan"] and lim_o >= 1.0:
					fit.append([x[0], x[1], x[2], lim_o])   # shrinks to the cash left
			opts = fit
		if opts.is_empty():
			if since_full > 0:
				since_full = SMART_FULL   # nothing left from the last ranking: rank afresh once
				continue
			break
		var o: Array = _smart_pick(opts)
		var c0 := cash
		var eg := expand_gain(String(o[2])) if String(o[1]) == "expand" else 0.0
		var bought := _smart_buy(o)
		if _gm_live < 0.0:
			_gm_live = global_mult()   # a buy's recalc() cleared it
		if bought.is_empty() or not (c0 - cash > 0.0):
			if since_full == 0:
				break   # freshly ranked and the best still failed: stop
			since_full = SMART_FULL
			continue
		buys += 1
		smart_later_h += eg
		var label := String(bought[0])
		if not got.has(label):
			got[label] = [0, 0.0, String(o[1]) == "unit", String(bought[1]), String(bought[2])]
			order.append(label)
		got[label][0] += 1
		got[label][1] += c0 - cash
		if String(o[1]) in ["unit", "expand", "step"]:
			var id := String(o[2])
			opts = opts.filter(func(x): return not ((String(x[1]) in ["unit", "expand", "step"] and String(x[2]) == id) or String(x[1]) == "synergy"))
			opts.append_array(_smart_biz_opts(id, cash - keep).filter(func(x): return float(x[0]) <= SMART_NOTHING_H))
			if bool(ok_kinds.get("biz", false)):
				opts.append_array(_smart_synergies(cash - keep).filter(func(x): return float(x[0]) <= SMART_NOTHING_H))   # they follow their company's income
			since_full += 1
		elif not String(o[1]) in ["office", "open", "synergy"]:
			# Shares, crypto, the bank and property never move a company's
			# income, nor each other much: price again only the group just
			# bought from. A share, lock or bank amount past the cash left
			# shrinks to it (a smaller share buy pays back no slower).
			var lim2 := cash - keep - float(ok_kinds.get("reserve", 0.0))
			var grp := String(SMART_GROUP.get(String(o[1]), ""))
			# A property or improvement: only that property's options move.
			var p_i := int(String(o[2]).split(":")[0]) if grp == "prop" else -1
			var kept: Array = []
			for x in opts:
				var xk := String(x[1])
				if String(SMART_GROUP.get(xk, "")) == grp and (p_i < 0 or int(String(x[2]).split(":")[0]) == p_i):
					continue
				if xk in ["prop", "imp"] and float(x[3]) > lim2:
					continue
				if xk in ["shares", "crypto", "savings", "term", "loan"] and float(x[3]) > lim2:
					if lim2 < 1.0:
						continue
					x = [x[0], x[1], x[2], lim2]
				kept.append(x)
			opts = kept
			if p_i >= 0:
				if lim2 >= 1.0:
					opts.append_array(_smart_prop_opts(p_i, lim2).filter(func(x): return float(x[0]) <= SMART_NOTHING_H))
			else:
				opts.append_array(_smart_other(cash - keep, ok_kinds, grp))
			since_full += 1
		else:
			since_full = SMART_FULL
	_gm_live = -1.0
	recalc()
	smart_gain_h = income_shown_h() - inc0
	if not _smart_dry:
		_save_soon = true
	var out: Array = []
	for label in order:
		var n := int(got[label][0])
		# Units read "Food trucks: 15 units", "Car dealer: 1 unit" (never "15 Food trucks units").
		var txt := ("%s: %d unit%s" % [label, n, "" if n == 1 else "s"]) if bool(got[label][2]) else String(label)
		out.append({"text": txt, "spent": float(got[label][1]), "kind": String(got[label][3]), "id": String(got[label][4])})
	if _smart_dry:
		pass
	elif not out.is_empty():
		_bump("spend_smart")
		GameLog.info("game", "Spend smart: %d buys, %s spent, %s/h now, %s/h when built" % [out.size(), money_short(cash_spent_sum(out)), money_short(smart_gain_h), money_short(smart_later_h)])
	else:
		smart_why = _smart_why_text(cash - keep, ok_kinds)
	return out


func _smart_why_text(budget: float, ok: Dictionary) -> String:
	## A few words on why a press bought nothing: the companies wait for
	## expansions, or the best buy costs more than the budget.
	var building := 0
	var full := true
	for id in biz.keys():
		if expanding(id):
			building += 1
		elif int(biz[id]["units"]) < capacity(id) or int(biz[id]["stage"]) < Data.MAX_STAGE:
			full = false
	if building > 0 and full and bool(ok.get("biz", false)):
		return "Waiting for %d expansion%s" % [building, "" if building == 1 else "s"]
	# The best buy past the budget: company buys (not head office, whose
	# payback is "first"), the next company, synergies and property.
	var cand: Array = []
	if bool(ok.get("biz", false)):
		cand = _smart_options(MONEY_MAX).filter(func(o): return String(o[1]) != "office")
		cand.append_array(_smart_open_opt(MONEY_MAX))
		cand.append_array(_smart_synergies(MONEY_MAX))
	if bool(ok.get("prop", false)):
		cand.append_array(_smart_props(MONEY_MAX))
	var best: Array = []
	for o in cand:
		if float(o[3]) > budget and float(o[0]) <= SMART_NOTHING_H and (best.is_empty() or float(o[0]) < float(best[0])):
			best = o
	if best.is_empty():
		return "Nothing worth buying yet"
	return "Saving for %s, %s" % [_smart_name(best), money_short(float(best[3]))]


# ---- Compare (1.12.x fun pass) ---------------------------------------------
# The best buys side by side: company units, expansions and steps, the next
# company, synergies, Head office's Better managers and (once it opens)
# property, by how many hours each takes to pay for itself. The numbers are
# Smart spend's own ([payback h, kind, id, price]) and compare_buy() makes
# exactly that buy, so what the list says is what is paid.

func compare_options(n := 5) -> Array:
	## The n quickest paybacks, affordable or not: [{o, name, what, price,
	## gain, hours, can, tag}], quickest first.
	var cand: Array = _smart_options(MONEY_MAX)
	cand.append_array(_smart_open_opt(MONEY_MAX))
	cand.append_array(_smart_synergies(MONEY_MAX))
	if unlock_open("property"):
		cand.append_array(_smart_props(MONEY_MAX))
	cand = cand.filter(func(o): return is_finite(float(o[0])) and float(o[0]) > 0.0 and float(o[3]) > 0.0)
	cand.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	var out: Array = []
	for o in cand.slice(0, n):
		var k := String(o[1])
		var id := String(o[2])
		var nm := _smart_name(o)
		if k in ["unit", "expand", "step"] and String(biz[id].get("name", "")) != "":
			nm = String(biz[id]["name"])   # the player's own name for it, as on its card
		var d := {"o": o, "name": nm, "what": _compare_what(o), "price": float(o[3]),
			"gain": float(o[3]) / float(o[0]), "hours": float(o[0]), "can": cash >= float(o[3]),
			"tag": demand_tag(id) if k in ["unit", "expand", "step"] else ""}
		d.merge(_compare_run(o), true)
		out.append(d)
	return out


func _compare_run(o: Array) -> Dictionary:
	## r7: a unit near a milestone and a new company are ranked by a run of
	## buys (the units up to it, the first stage filled), so the hours are that
	## run's: {what, gain: what this one buy really adds, run_n: units in the
	## run, run_price: what they all cost}. {} when the buy pays for itself alone.
	var id := String(o[2])
	if String(o[1]) == "unit":
		var up := unit_payback(id)
		if int(up["run_to"]) == 0 or float(up["gain"]) <= 0.0:
			return {}
		return {"what": "Unit, up to %d" % int(up["run_to"]), "gain": up["gain"], "run_n": up["run_n"], "run_price": up["run_price"], "run_to": up["run_to"]}
	if String(o[1]) != "open":
		return {}
	var up := open_payback(id)
	return {"what": "New, with %d units" % int(up["units"]), "gain": open_income_preview(id), "run_n": up["units"], "run_price": up["price"], "run_to": up["units"]}


func _compare_what(o: Array) -> String:
	var id := String(o[2])
	match String(o[1]):
		"unit":
			return "Unit"
		"expand":
			return "Stage %d" % (int(biz[id]["stage"]) + 1)
		"step":
			return String(biz_up_next(id).get("name", "Step"))
		"open":
			return "New company"
		"synergy":
			return "Synergy"
		"office":
			return "Head office"
		"prop":
			return "Property"
		"imp":
			return String(Data.IMPROVEMENTS[int(id.split(":")[1])][0])
	return ""


func compare_buy(o: Array) -> bool:
	## Makes one Compare row's buy (the same call Smart spend makes). False
	## when it can't be made now (cash, room, a build under way) or when it
	## would cost more than the price shown (r8: demand moved under an open card).
	if cash < float(o[3]) or compare_price(o) > float(o[3]) * (1.0 + 1e-9):
		return false
	var r := _smart_buy(o)
	if r.is_empty():
		return false
	recalc()
	save_game()
	return true


func compare_price(o: Array) -> float:
	## What a Compare row's buy costs now (its own price when it isn't one
	## that moves).
	var id := String(o[2])
	match String(o[1]):
		"unit":
			return bulk_cost(id, 1)
		"expand":
			return expansion_cost(id)
		"step":
			return float(biz_up_next(id).get("cost", INF))
	return float(o[3])


func _smart_name(o: Array) -> String:
	## What an option buys, in a word or two ("Laundry", "shares").
	var id := String(o[2])
	match String(o[1]):
		"unit", "expand", "step":
			if biz.has(id) and String(biz[id].get("name", "")) != "":
				return String(biz[id]["name"])   # r6: your company's own name, as the card said it
			return String(Data.business(id).get("name", id))
		"open":
			return String(Data.business(id).get("name", id))
		"synergy":
			return String(Data.synergy(id)[1])
		"office":
			return String(upgrade(id)[1])
		"prop":
			return String(Data.property(int(id))[0])
		"imp":
			return String(Data.property(int(id.split(":")[0]))[0])
		"term":
			return "a term"
		"gpu", "cool":
			return String(Data.PC_PARTS[String(o[1])]["name"]).to_lower()
	return String(o[1])


static func cash_spent_sum(got: Array) -> float:
	var t := 0.0
	for g in got:
		t += float(g["spent"])
	return t


func smart_spendable() -> float:
	## What Spend smart can use: cash only (savings must be withdrawn first).
	return maxf(cash, 0.0)


func spend_smart_now() -> Array:
	## The Spend smart button: the saved share of cash on the saved kinds.
	return spend_smart(float(smart_spend.get("frac", 0.5)), smart_spend)


static func smart_summary(got: Array, most := 4, gain_h := NAN, later_h := 0.0) -> String:
	## One short line for the toast, from what was really bought:
	## "Spent £4.2M: 3 companies, shares. +£12.4M/h". At most `most` parts
	## (the last then reads "more"), so it fits a narrow phone; 2 or fewer
	## (a phone) with the income change: just "Spent £4.2M: +£12.4M/h".
	## Only savings, a term or the loan: "Banked".
	var total := 0.0
	var firms := {}
	var seen := {}
	var banked := true
	for g in got:
		total += float(g["spent"])
		var k := String(g.get("kind", "biz"))
		if k == "biz":
			firms[String(g.get("id", ""))] = true
		seen[k] = int(seen.get(k, 0)) + 1
		if not k in ["savings", "term", "loan"]:
			banked = false
	var head := "%s %s" % ["Banked" if banked and not got.is_empty() else "Spent", money_short(total)]
	var gt := smart_gain_text(gain_h, later_h, most <= 2)
	if most <= 2 and gt != "":
		return "%s. %s" % [head, gt] if gt == "Income the same" else "%s: %s" % [head, gt]
	var parts: Array = []
	if not firms.is_empty():
		parts.append("%d compan%s" % [firms.size(), "y" if firms.size() == 1 else "ies"])
	if seen.has("office"):
		parts.append("head office")
	for k in [["shares", "shares"], ["crypto", "crypto"], ["savings", "savings"], ["term", "a term"], ["loan", "the loan"]]:
		if seen.has(k[0]):
			parts.append(String(k[1]))
	if seen.has("prop"):
		var n := int(seen["prop"])
		parts.append("%d propert%s" % [n, "y" if n == 1 else "ies"])
	if seen.has("imp"):
		parts.append("improvements")
	if seen.has("pc"):
		parts.append("PC parts")
	if parts.size() > most:
		parts = parts.slice(0, maxi(1, most - 1)) + ["more"]
	var line := "%s: %s" % [head, ", ".join(parts)]
	# 1.11.x: and what it did to income an hour (the press's real change).
	return line if gt == "" else "%s. %s" % [line, gt]


static func smart_gain_text(gain_h: float, later_h := 0.0, short := false) -> String:
	## "+£12.4M/h", "+£12.4M/h, +£3M/h when built", "+£3M/h when built" or
	## "Income the same" (NAN: nothing to say). short (a phone's toast):
	## "+£12.4M/h" (the now part alone) and "+£3M/h later".
	if is_nan(gain_h):
		return ""
	var now_s := "+%s/h" % money_short(gain_h) if gain_h >= 0.01 else ""
	var later_s := ("+%s/h %s" % [money_short(later_h), "later" if short else "when built"]) if later_h >= 0.01 else ""
	if now_s != "" and later_s != "":
		return now_s if short else "%s, %s" % [now_s, later_s]   # a phone's toast: one number
	if now_s == "" and later_s == "":
		return "Income the same"
	return now_s + later_s


func _smart_all(limit: float, ok: Dictionary) -> Array:
	## [payback hours, kind, id, price] for every allowed buy within `limit`
	## that adds income. Shares, coins and the bank are bought in one piece
	## up to the cap or the budget (price = that amount).
	var out: Array = []
	if not (limit >= 1.0):
		return out
	if bool(ok.get("biz", true)):
		out = _smart_options(limit)
		out.append_array(_smart_open_opt(limit))
		out.append_array(_smart_synergies(limit))
		out = out.filter(func(o): return float(o[0]) <= SMART_NOTHING_H)
	out.append_array(_smart_other(limit, ok))
	return out


func _smart_open_opt(limit: float) -> Array:
	## p1 M6, p6 F3: the next company to open, as one Smart spend option. Its
	## payback is for opening it and filling its first stage (a lone first
	## unit would look far too slow next to the units of a company you have),
	## at the price of the opening alone. [] when the next one is over budget.
	for b in businesses():
		var id := String(b["id"])
		if biz.has(id):
			continue
		if float(b["cost"]) > limit:
			return []
		var h := float(open_payback(id)["hours"])
		return [[h, "open", id, float(b["cost"])]] if h < INF else []
	return []


func open_payback(id: String) -> Dictionary:
	## How soon a company you don't have pays for itself once its first stage
	## is full: the one sum behind Smart spend, Compare and New company.
	## {hours (INF: never), units, price: the opening and those units, first:
	## what the first unit alone earns an hour}.
	var c := float(Data.business(id)["cost"])
	var dc := _demand_calc
	_demand_calc = true   # a what-if company: demand is never picked from it
	biz[id] = {"name": "", "stage": 1, "units": 1, "exp_until": 0.0, "invested": c, "cond": Data.SERVICE_AT}
	var cap := capacity(id)
	var first := biz_income(id)
	var all := c
	for k in range(1, cap):
		all += unit_cost_at(id, k - 1)
	biz[id]["units"] = cap
	var inc := biz_income(id)
	biz.erase(id)
	_demand_calc = dc
	return {"hours": all / inc if inc > 0.0 else INF, "units": cap, "price": all, "first": first}


func _smart_synergies(limit: float) -> Array:
	## p1 M6: synergies ready to buy, by the income they add to their company.
	var out: Array = []
	for sy in Data.SYNERGIES:
		var c := float(sy[6])
		if c <= limit and synergy_ready(String(sy[0])):
			var gain := biz_income(String(sy[4])) * (float(sy[5]) - 1.0)
			if gain > 0.0:
				out.append([c / gain, "synergy", String(sy[0]), c])
	return out


const SMART_GROUP := {"prop": "prop", "imp": "prop", "savings": "bank", "term": "bank", "loan": "bank", "crypto": "crypto", "shares": "shares", "gpu": "pc", "cool": "pc"}
const SMART_FIRM := ["unit", "expand", "step", "office", "open", "synergy"]   # company buys: they may use the reserve


func _smart_other(limit: float, ok: Dictionary, only := "") -> Array:
	## The options that aren't company buys: property, the bank, crypto locks
	## and shares, within `limit` less the reserve (a1 M9). `only`: just one
	## group ("prop", "bank", "crypto" or "shares"; see SMART_GROUP).
	var out: Array = []
	limit -= float(ok.get("reserve", 0.0))   # a1 M9: the rest stays for the next big step
	# V8: graphics cards and cooling ride on the crypto switch.
	var pc_ok := bool(ok.get("crypto", false)) and (only == "" or only == "pc")
	if only != "":
		var one := ok.duplicate()
		for k in ["prop", "bank", "crypto", "shares"]:
			one[k] = bool(ok.get(k, false)) and k == only
		ok = one
	for k in ["prop", "bank"]:   # C1: not before they open
		if bool(ok.get(k, false)) and not unlock_open("property" if k == "prop" else "bank"):
			ok = ok.duplicate()
			ok[k] = false
	if bool(ok.get("prop", false)) and limit >= 1.0:
		out.append_array(_smart_props(limit))
	if bool(ok.get("bank", false)) and loan().is_empty() and cash > 0.0 and limit >= 1.0:
		# Savings: the full rate up to the full-rate line (above it, nothing).
		var room := minf(limit, auto_deposit_room() - _smart_parked("savings"))
		if room >= 1.0:
			out.append([1.0 / Data.BANK_RATE_H, "savings", "", room])
		# Fixed terms pay at the end: hours = days x 24 / the rate. A term
		# blocks a loan, so none while a loan would pay for itself.
		var tl := minf(limit, term_cap_left() - _smart_parked("term"))
		if tl >= 1.0 and clock_behind_s() <= 60.0 and not (loan_block_reason() == "" and loan_worth_it(loan_limit())):
			for r in Data.TERMS:
				out.append([float(r[0]) * 24.0 / float(r[1]), "term", str(int(r[0])), tl])
	if bool(ok.get("bank", false)) and not loan().is_empty() and loan_interest_rate() > 0.0 and cash > 0.0 and limit >= 1.0:
		# 1.11.x: paying the loan early saves its interest an hour on each
		# pound, so it "pays back" in 1 / rate hours, like savings.
		var lo := minf(limit, loan_owed())
		if lo >= 1.0:
			out.append([1.0 / loan_interest_rate(), "loan", "", lo])
	if bool(ok.get("crypto", false)) and limit >= 1.0 and trade_block_reason("coin") == "":   # 1.7: only with Coin Wallet
		var room_h := stake_room_left()   # £ an hour more locks can still earn
		room_h -= _smart_parked("crypto_h")   # r18: one cap for every coin (each had its own: £14.9M said, £1.5M taken)
		for c in Data.COINS:
			var sr := stake_rate(c[0])
			# A lock that has ended waits for Unlock: adding to it would lock
			# all of it again.
			var ready := staked(c[0]) > 0.0 and stake_left(c[0]) <= 0.0
			if sr > 0.0 and price(c[0]) > 0.0 and room_h > 0.0 and not ready:
				var amt := minf(limit, room_h / sr)
				if amt >= 1.0:
					out.append([1.0 / sr, "crypto", String(c[0]), amt])
	if bool(ok.get("shares", false)) and limit >= 1.0 and trade_block_reason("share") == "":   # 1.7: only with Stocks
		var sh := _smart_share(limit)
		if not sh.is_empty():
			out.append(sh)
	if pc_ok and limit >= 1.0:
		out.append_array(_smart_pc(limit))
	# Never what pays (next to) nothing: over SMART_NOTHING_H to pay back.
	return out.filter(func(o): return float(o[0]) <= SMART_NOTHING_H)


func _smart_parked(k: String) -> float:
	## What a preview has put into savings, terms or locks (£ an hour) so far:
	## their caps don't move in it. r18: off the cap alone; off the cash left
	## too, it counted twice.
	return float(_smart_dry_park.get(k, 0.0)) if _smart_dry else 0.0


const SMART_PC_MAX_H := 72.0   # V8: a part must pay back within 3 days (the robot's own rule for cards)


func _smart_pc(limit: float) -> Array:
	## V8: the next graphics card, by the mining it really adds (after power,
	## the cap and the sale spread), once the PC and Crypto Miner are in and
	## Auto-sell turns mining into cash (like every Smart spend option, only
	## steady cash counts: without it mined coins sit in the wallet, and the
	## robot measured cards bought with them 2.8 days later to 90%). Cooling when it
	## lifts the cap, or when the next card is too hot: then cooling and that
	## card together, by what the card adds after the cooling (like opening a
	## company with its first stage).
	var out: Array = []
	if _mine_app_reason() != "" or mine_target == "" or not mine_autosell:
		return out
	var sell := 1.0 - Data.SELL_SPREAD
	var cp := part_price("gpu")
	if part_block_reason("gpu") == "" and cp <= limit:
		var g := part_gain("gpu") * sell
		if g > 0.0 and cp / g <= SMART_PC_MAX_H:
			out.append([cp / g, "gpu", "", cp])
	var kp := part_price("cool")
	if part_block_reason("cool") == "" and kp > 0.0 and kp <= limit:
		var g := part_gain("cool") * sell
		var cost := kp
		if g <= 0.0 and part_block_reason("gpu").begins_with("Too hot") and kp + cp <= limit:
			var keep := miners.duplicate()
			miners["cool"] = miner_up_level("cool") + 1
			g = miner_gain() * sell
			miners = keep
			cost = kp + cp
		if g > 0.0 and cost / g <= SMART_PC_MAX_H:
			out.append([cost / g, "cool", "", kp])
	return out


func _smart_props(limit: float) -> Array:
	## Properties not owned yet (day-one rent, what the shop shows) and
	## improvements to ones you own, by the rent they really add.
	var out: Array = []
	var sh := _rent_shared()
	for i in range(property_count()):
		out.append_array(_smart_prop_opts(i, limit, sh))
	return out


func _smart_prop_opts(i: int, limit: float, sh: Array = []) -> Array:
	## One property: buying it, or its improvements once owned. `sh`: the
	## _rent_shared() of a walk over them all.
	var out: Array = []
	if not prop_owned(i):
		var r := rent_quote(i)
		if prop_price(i) <= limit and r > 0.0:
			out.append([prop_price(i) / r, "prop", str(i), prop_price(i)])
		return out
	var imps: Array = props[str(i)]["imps"]
	var base := -1.0   # its rent now: worked out only if something is left to add
	var price := prop_price(i)
	for k in range(imps.size()):
		var c := price * float(Data.IMPROVEMENTS[k][1])
		if imps[k] or c > limit:
			continue
		if base < 0.0:
			if sh.is_empty():
				sh = _rent_shared()
			base = _rent_of(i, sh)
		imps[k] = true
		var gain := _rent_of(i, sh) - base
		imps[k] = false
		if gain > 0.0:
			out.append([c / gain, "imp", "%d:%d" % [i, k], c])
	return out


func _div_if(sym: String, amt: float) -> float:
	## Dividends an hour if `amt` more of this share were bought now (the
	## held days blend down, the caps and sector bonus move, as a real buy).
	var keep := shares.duplicate(true)
	var p := price(sym)
	if not shares.has(sym):
		shares[sym] = {"qty": 0.0, "cost": 0.0}
	var q0 := float(shares[sym]["qty"])
	var add := amt / p
	shares[sym]["held"] = _held_s(shares[sym], Data.SHARE_HOLD_DAYS) * (q0 / (q0 + add))
	shares[sym]["qty"] = q0 + add
	var v := dividends_per_hour()
	shares = keep
	return v


func sector_bonus_if(sym: String, amt: float) -> Dictionary:
	## The sector bonus on every share now and after buying `amt` more of this
	## one, as paid: {now, after, lost: sectors that would fall under
	## SHARE_SECTOR_MIN of your shares}. Changes nothing.
	var out := {"now": 0.0, "after": 0.0, "lost": 0}
	var p := price(sym)
	if p <= 0.0 or amt <= 0.0:
		return out
	var keep := shares
	_sb_seen = {}
	out["now"] = portfolio_bonus()
	var n := share_sectors_held().size()
	shares = keep.duplicate(true)
	if not shares.has(sym):
		shares[sym] = {"qty": 0.0, "cost": 0.0}
	var q0 := float(shares[sym]["qty"])
	shares[sym]["held"] = _held_s(shares[sym], Data.SHARE_HOLD_DAYS) * (q0 / (q0 + amt / p))
	shares[sym]["qty"] = q0 + amt / p
	_sb_seen = {}
	out["after"] = portfolio_bonus()
	out["lost"] = maxi(0, n - share_sectors_held().size())
	shares = keep
	_sb_seen = {}
	return out


func _smart_share(limit: float) -> Array:
	## The share that pays back fastest, with how much to buy: the most (up
	## to the budget) that still pays within 5% of a small buy's payback, so
	## a cap is never bought past.
	var now_d := dividends_per_hour()
	var best: Array = []
	# A small buy, well inside the dividend cap (an hour of the cap's pay).
	var top := maxf(Data.DIV_CAP_FLOOR, Data.DIV_CAP * cap_biz_h())
	var probe := minf(limit, maxf(1.0, minf(limit * 0.01, top)))
	for st in Data.STOCKS:
		var p := price(st[0])
		if p <= 0.0:
			continue
		var g := _div_if(st[0], probe) - now_d
		if g > 0.0 and (best.is_empty() or probe / g < float(best[0])):
			best = [probe / g, "shares", String(st[0]), probe]
	if best.is_empty():
		return best
	var amt := limit
	for i in 64:
		if amt <= probe:
			break
		var g := _div_if(String(best[2]), amt) - now_d
		if g > 0.0 and amt / g <= float(best[0]) * 1.05:
			return [amt / g, "shares", best[2], amt]
		amt *= 0.5
	return best


func _smart_buy(o: Array) -> Array:
	## Makes one buy from _smart_all. Returns [label, kind, id] or [] when
	## it could not be made.
	if _smart_dry:
		var r := _smart_dry_buy(o)
		if not r.is_empty() and not String(o[1]) in ["unit", "expand"]:
			recalc()   # as the real buy does (dividends, rent and the caps read fresh)
		return r
	var id := String(o[2])
	var amt := float(o[3])
	match String(o[1]):
		"unit":
			if buy_unit(id, false):
				return [String(Data.business(id)["name"]), "biz", id]
		"expand":
			var label := "%s to stage %d" % [String(Data.business(id)["name"]), int(biz[id]["stage"]) + 1]
			if start_expansion(id):
				return [label, "biz", id]
		"step":
			var label := "%s: %s" % [String(Data.business(id)["name"]), String(biz_up_next(id).get("name", ""))]
			if buy_biz_up(id):
				return [label, "biz", id]
		"office":
			var label := "Head office: %s" % String(upgrade(id)[1])
			if buy_upgrade(id):
				return [label, "office", id]
		"open":
			var b := Data.business(id)
			if not b.is_empty() and open_business(id, String((b.get("names", [b["name"]]) as Array)[0])):
				return ["Opened %s" % String(b["name"]), "biz", id]
		"synergy":
			var sy := Data.synergy(id)
			if buy_synergy(id):
				return ["Synergy: %s" % String(sy[1]), "biz", String(sy[4])]
		"savings":
			if deposit(amt):
				return ["Savings", "savings", ""]
		"term":
			if open_term(int(id), amt):
				return ["%s-day term" % id, "term", id]
		"loan":
			if pay_loan(amt) > 0.0:
				return ["Loan paid early", "loan", ""]
		"shares":
			if buy_asset("share", id, amt):
				return ["Shares", "shares", ""]
		"crypto":
			var before := holding(coins, id)
			var running := staked(id) > 0.0 and stake_left(id) > 0.0
			if buy_asset("coin", id, amt):
				var free := holding(coins, id)
				# Lock only what this press bought, never coins you already held.
				if free > 0.0 and stake(id, (free - before) / free):
					if running and not id in smart_relock:
						smart_relock.append(id)
					return ["Crypto locks", "crypto", ""]
				return ["Crypto", "crypto", ""]
		"prop":
			if buy_property(int(id)):
				return [String(Data.property(int(id))[0]), "prop", id]
		"gpu", "cool":
			if buy_part(String(o[1])):
				return [String(Data.PC_PARTS[String(o[1])]["name"]) + "s" if String(o[1]) == "gpu" else String(Data.PC_PARTS["cool"]["name"]), "pc", ""]
		"imp":
			var ik := id.split(":")
			if improve_property(int(ik[0]), int(ik[1])):
				return ["%s: %s" % [String(Data.property(int(ik[0]))[0]), String(Data.IMPROVEMENTS[int(ik[1])][0])], "imp", ik[0]]
	return []


func _smart_dry_buy(o: Array) -> Array:
	## smart_preview's buy: the same change to the records the real buy makes
	## (cash, units, stage timer, steps, synergies, shares, property), with no
	## medals, goals, log or save. Parking only takes the cash.
	var id := String(o[2])
	var amt := float(o[3])
	var k := String(o[1])
	var label := k
	var kind := k
	match k:
		"unit":
			if not biz.has(id) or int(biz[id]["units"]) >= capacity(id) or cash < unit_price(id):
				return []
			var p := unit_price(id)
			var s: Dictionary = biz[id]
			cash -= p
			s["units"] = int(s["units"]) + 1
			match model_of(id):
				0:
					s["mb"] = int(s.get("mb", 0)) + 1
				2:
					s["mp"] = int(s.get("mp", 0)) + 1
			s["invested"] = float(s["invested"]) + p
			return [String(Data.business(id)["name"]), "biz", id]
		"expand":
			if not can_expand(id):
				return []
			cash -= expansion_cost(id)
			biz[id]["exp_len"] = expansion_seconds(id)
			biz[id]["exp_until"] = now() + float(biz[id]["exp_len"])
			return ["%s to stage %d" % [String(Data.business(id)["name"]), int(biz[id]["stage"]) + 1], "biz", id]
		"step":
			var nx := biz_up_next(id)
			if nx.is_empty() or not bool(nx["ready"]) or cash < float(nx["cost"]):
				return []
			cash -= float(nx["cost"])
			biz[id]["ups"] = biz_up_level(id) + 1
			return ["%s: %s" % [String(Data.business(id)["name"]), String(nx["name"])], "biz", id]
		"office":
			var u := upgrade(id)
			if u.is_empty() or has_up(id) or cash < float(u[3]):
				return []
			cash -= float(u[3])
			upgrades[id] = true
			return ["Head office: %s" % String(u[1]), "office", id]
		"open":
			var b := Data.business(id)
			if b.is_empty() or biz.has(id) or cash < float(b["cost"]):
				return []
			cash -= float(b["cost"])
			biz[id] = {"name": "", "stage": 1, "units": 1, "exp_until": 0.0, "invested": float(b["cost"]), "cond": Data.SERVICE_AT}
			if id == GAMING_ID:
				biz[id]["edge"] = Data.EDGE_START
				biz[id]["lv"] = house_target()
			return ["Opened %s" % String(b["name"]), "biz", id]
		"synergy":
			var sy := Data.synergy(id)
			if not synergy_ready(id) or cash < float(sy[6]):
				return []
			cash -= float(sy[6])
			synergies[id] = true
			return ["Synergy: %s" % String(sy[1]), "biz", String(sy[4])]
		"shares":
			var p := price(id)
			amt = minf(amt, cash)
			if p <= 0.0 or not (amt > 0.0):
				return []
			if not shares.has(id):
				shares[id] = {"qty": 0.0, "cost": 0.0}
			var q0 := float(shares[id]["qty"])
			var add := amt / p
			shares[id]["held"] = _held_s(shares[id], Data.SHARE_HOLD_DAYS) * (q0 / (q0 + add))
			shares[id]["qty"] = q0 + add
			shares[id]["cost"] = float(shares[id]["cost"]) + amt
			cash -= amt
			return ["Shares", "shares", ""]
		"prop":
			var i := int(id)
			if prop_owned(i) or cash < prop_price(i):
				return []
			cash -= prop_price(i)
			props[str(i)] = {"imps": [false, false, false, false, false], "held": 0.0}
			return [String(Data.property(i)[0]), "prop", id]
		"imp":
			var ik := id.split(":")
			var i := int(ik[0])
			var c := prop_price(i) * float(Data.IMPROVEMENTS[int(ik[1])][1])
			var imps: Array = props[str(i)]["imps"]
			if imps[int(ik[1])] or cash < c:
				return []
			cash -= c
			imps[int(ik[1])] = true
			return ["%s: %s" % [String(Data.property(i)[0]), String(Data.IMPROVEMENTS[int(ik[1])][0])], "imp", ik[0]]
		"gpu", "cool":
			# As buy_part: a press buys card after card while each still pays, so
			# the next one is priced from these (one a preview said £25K, took £471K).
			amt = part_price(k)
			if part_block_reason(k) != "" or not (amt > 0.0) or cash < amt:
				return []
			cash -= amt
			if k == "gpu":
				miners["n"] = rigs_total() + 1
				miners["hash"] = float(miners.get("hash", 0.0)) + amt
			else:
				miners["cool"] = miner_up_level("cool") + 1
			return [String(Data.PC_PARTS[k]["name"]), "pc", ""]
	# Parking (savings, a term, the loan, coin locks): the cash
	# goes, nothing an hour changes, and that kind is full for the preview.
	amt = minf(amt, cash)
	if not (amt > 0.0):
		return []
	cash -= amt
	if k == "loan":
		if amt >= loan_owed() - 0.005:
			bank["loan"] = {}   # r18: paid off, so savings and terms open, as in the press (it said half of what went)
		return [label, kind, ""]
	if k == "crypto":
		k = "crypto_h"
		amt *= stake_rate(id)
	# They share one cap each, so what went in comes off the next quote.
	_smart_dry_park[k] = float(_smart_dry_park.get(k, 0.0)) + amt
	return [label, kind, ""]


# ==== deals ================================================================

const DEAL_LIFE_S := 1800.0   # wave 4: an offer lapses after 30 minutes of play (it never did, so its price went stale)


func tick_deals(dt: float) -> void:
	## Only counts time with the app open, so deals never pile up while away.
	if not deal.is_empty():
		if _deal_costs_mile(deal):
			decline_deal()   # r7: units bought since put the company on a bonus: the sale would lose it
			_mark()
			return
		# An offer goes stale (its price was set when it came): after DEAL_LIFE_S
		# of play it lapses, and a fresh one can follow.
		deal["age"] = float(deal.get("age", 0.0)) + dt
		if float(deal["age"]) >= DEAL_LIFE_S:
			decline_deal()
			_mark()
		return
	if biz.is_empty():
		return
	deal_wait -= dt
	if deal_wait <= 0.0:
		deal_wait = randf_range(Data.DEAL_EVERY_MIN[0], Data.DEAL_EVERY_MIN[1]) * 60.0 * (1.0 - Data.UP_DEALS if has_up("deals") else 1.0) * (1.0 - minf(0.5, rb("deals")))
		deal = roll_deal()
		if not deal.is_empty():
			deal_ready.emit(deal)


func _deal_costs_mile(d: Dictionary) -> bool:
	## Selling a unit to this buyer would drop the company below a milestone.
	var id := String(d.get("id", ""))
	if String(d.get("kind", "")) != "buyer" or not biz.has(id):
		return false
	return Data.MILESTONES.any(func(ms): return int(biz[id]["units"]) == int(ms[0]))


func roll_deal() -> Dictionary:
	var ids: Array = biz.keys()
	ids.shuffle()
	var id: String = ids[0]
	var name := String(biz[id]["name"])
	var inc := maxf(_ip_plain(), 100.0)
	var kinds := ["order"]
	# A buyer only if selling one unit doesn't drop you below a milestone.
	var at_mile := false
	for ms in Data.MILESTONES:
		if int(biz[id]["units"]) == int(ms[0]):
			at_mile = true
	if int(biz[id]["units"]) >= 2 and not at_mile:
		kinds.append("buyer")
	if int(biz[id]["stage"]) < Data.MAX_STAGE and not expanding(id) and float(biz[id].get("discount", 1.0)) >= 1.0:
		kinds.append("supplier")
	match kinds[randi() % kinds.size()]:
		"buyer":
			# The buyer takes one particular unit (a Standard first), priced by
			# its own model, never by the model picked for new buys.
			var lm := _leaving_model(id)
			var price := _deal_price(id, lm)
			return {"kind": "buyer", "id": id, "value": price, "model": lm,
				"title": "A buyer for one %s" % model_name(id, lm), "text": "%s · they pay %s" % [name, money_short(price)],
				"yes": "Sell for " + money_short(price)}
		"supplier":
			return {"kind": "supplier", "id": id, "value": expansion_cost(id) * 0.25,
				"title": "Expansion discount", "text": "%s · 25%% off" % name,
				"yes": "Take it"}
	var cost := inc / 6.0  # ten minutes of income
	return {"kind": "order", "id": id, "value": cost,
		"title": "Quick deal", "text": "%s · pay %s now, get %s in 1 h" % [name, money_short(cost), money_short(cost * 1.3)],
		"yes": "Pay " + money_short(cost)}


func accept_deal() -> bool:
	_save_soon = true   # a money action: save within a second (closing the app can't undo it)
	if deal.is_empty():
		return false
	var d := deal
	var id := String(d["id"])
	var ok := false
	if biz.has(id) and not _deal_costs_mile(d):
		match d["kind"]:
			"buyer":
				var lm := int(d.get("model", _leaving_model(id)))
				# Priced again now (units may have changed since the offer):
				# never more than offered.
				var price := minf(float(d["value"]), _deal_price(id, lm))
				var pk := maxi(0, int(biz[id]["units"]) - 2)
				var paid := Data.unit_price(Data.business(id), pk) * float(Data.MODELS[lm][0]) * blueprint_x(id, pk) * run_twist_x("unit_x")
				if _drop_unit(id, lm):
					biz[id]["invested"] = maxf(0.0, float(biz[id]["invested"]) - paid)
					_pay(price)
					ok = true
			"supplier":
				if not expanding(id) and int(biz[id]["stage"]) < Data.MAX_STAGE:
					biz[id]["discount"] = 0.75
					ok = true
			"order":
				if cash >= float(d["value"]):
					cash -= float(d["value"])
					payouts.append({"amount": float(d["value"]) * 1.3, "at": now() + ORDER_PAY_S, "id": id})
					ok = true
	deal = {}
	if ok:
		_bump("deals")
		_task_progress("deal", 1)
		recalc()
	return ok


# ==== golden sun ============================================================

func tick_sun(dt: float) -> void:
	## Counts play time only. Signals the screen to float a sun across.
	if biz.is_empty():
		return
	if _today() > sun_day:   # r7: forward only, like goals (a clock set back gave the day's suns again)
		sun_day = _today()
		sun_count = 0
	if sun_count >= sun_per_day():
		return
	sun_wait -= dt
	if sun_wait <= 0.0:
		sun_wait = randf_range(Data.SUN_EVERY_MIN[0], Data.SUN_EVERY_MIN[1]) * 60.0
		sun_count += 1
		golden_sun.emit()


func catch_sun() -> float:
	## The player tapped the sun: a cash prize (minutes of income), or a short
	## buff: Frenzy (taps ×5 for 20 s) or Rush (+1× income for 10 min).
	## Returns the cash paid (0 for a buff); last_sun says which it was.
	_save_soon = true   # a money action: save within a second (closing the app can't undo it)
	if sim_time < 0.0:
		_guard_soft()   # an older code can't come back to catch it again; an older copy can (today's suns stay caught)
	_bump("suns")
	counters["suns_at"] = now()   # R2: Records shows when the last one was caught
	counters["suns_today"] = float(suns_caught_today() + 1)
	counters["suns_today_day"] = float(_today())
	_task_progress("sun", 1)
	season_add(Data.SEASON_PTS["sun"])
	var pick := _tap_rng.randf()
	if pick >= Data.SUN_CASH_CHANCE:
		if pick < Data.SUN_CASH_CHANCE + Data.SUN_FRENZY_CHANCE:
			last_sun = "frenzy"
			frenzy_until = maxf(frenzy_until, now()) + Data.FRENZY_S   # a second buff adds on, never cuts one short
		else:
			last_sun = "rush"
			rush_until = maxf(rush_until, now()) + Data.RUSH_S
		_mark()
		return 0.0
	last_sun = "cash"
	var r := _tap_rng.randf()
	var mins := 10.0
	for p in Data.SUN_PRIZES:
		if r < float(p[0]):
			mins = float(p[1])
			break
		r -= float(p[0])
	var v := maxf(100.0, _ip_plain() * mins / 60.0)
	_pay(v)
	return v


func decline_deal() -> void:
	_save_soon = true   # a money action: save within a second (closing the app can't undo it)
	deal = {}


const ORDER_PAY_S := 3600.0   # an order deal pays this long after you take it


func _pay_out(all := false) -> void:
	## Pays the order deals that are due (all: every one now, before a rebirth).
	var t := now()
	for i in range(payouts.size() - 1, -1, -1):
		# Taken on a fast clock since put right: never longer than an order takes.
		if float(payouts[i]["at"]) > t + ORDER_PAY_S:
			payouts[i]["at"] = t + ORDER_PAY_S
		if all or t >= float(payouts[i]["at"]):
			_pay(float(payouts[i]["amount"]))
			payouts.remove_at(i)


func payouts_total() -> float:
	## Order deals still to pay: money owed to you, so net worth counts it.
	var v := 0.0
	for po in payouts:
		v += float(po.get("amount", 0.0))
	return safe_money(v)


func next_payout(id := "") -> Dictionary:
	## The next order deal to pay (for one company, or any): {amount, left
	## (seconds)}, or {} when none waits. Older saves' orders have no company.
	var best := {}
	for po in payouts:
		if id != "" and String(po.get("id", "")) != id:
			continue
		var left := maxf(0.0, float(po.get("at", 0.0)) - now())
		if best.is_empty() or left < float(best["left"]):
			best = {"amount": float(po.get("amount", 0.0)), "left": left}
	return best


# ==== rivals ================================================================

func rivals_beaten() -> int:
	## Rivals you've passed. Once passed they stay passed, even if spending
	## drops your net worth for a while.
	return maxi(_rivals_live(), int(counters.get("rivals", 0)))


func _rivals_live() -> int:
	var nw := net_worth()
	var n := 0
	for r in Data.RIVALS:
		if nw >= float(r[2]):
			n += 1
	return n


func _check_rivals() -> void:
	var n := _rivals_live()
	var best := int(counters.get("rivals", 0))
	if n > best:
		counters["rivals"] = float(n)
		for i in range(best, n):
			rival_beaten.emit(i)


func open_business(id: String, name: String) -> bool:
	var b := Data.business(id)
	if b.is_empty() or biz.has(id) or cash < float(b["cost"]):
		return false
	if b in Data.FRONTIER and rb("u_frontier") <= 0.0:
		return false   # Frontier companies open with the tree unlock
	if id == GAMING_ID and not casino_full():
		return false   # the Casino company opens with the Sol Casino node
	cash -= float(b["cost"])
	biz[id] = {"name": name, "stage": 1, "units": 1, "exp_until": 0.0, "invested": float(b["cost"]), "cond": Data.SERVICE_AT}   # new: plain pay until serviced
	if id == GAMING_ID:
		biz[id]["edge"] = Data.EDGE_START
		biz[id]["lv"] = house_target()
	GameLog.info("biz", "Opened %s (%s) for %s" % [name, id, money(b["cost"])])
	_unlock_bought()
	recalc()
	return true


func open_income_preview(id: String) -> float:
	## What the company's first unit really pays an hour once opened: the same
	## sum biz_income makes (INCOME_SCALE, mergers, synergies, homes, the tree,
	## the x2 boost), worked out by opening it for a moment and putting it back.
	var b := Data.business(id)
	if b.is_empty():
		return 0.0
	if biz.has(id):
		return biz_income(id)
	# It may be the one that starts demand (Data.DEMAND_MIN): the sum then has
	# the picks opening it would make, and they are put back after it. Looking
	# once kept them, and a restart paid the new company less than it said.
	demand()   # a new window: picked from the companies you really have
	var d0 := _demand
	var w0 := _demand_w
	var kept := {}
	for k in biz.keys():
		kept[k] = [biz[k].get("dm_w"), biz[k].get("dm")]
	biz[id] = {"name": "", "stage": 1, "units": 1, "exp_until": 0.0, "invested": float(b["cost"]), "cond": Data.SERVICE_AT}
	var v := biz_income(id)
	biz.erase(id)
	_demand = d0
	_demand_w = w0
	for k in kept:
		for i in 2:
			var f: String = ["dm_w", "dm"][i]
			if kept[k][i] == null:
				biz[k].erase(f)
			else:
				biz[k][f] = kept[k][i]
	return v


func unit_price(id: String) -> float:
	## The next unit of the company's chosen model (Budget x0.55, Premium x1.8).
	return unit_cost_at(id, int(biz[id]["units"]) - 1) if biz.has(id) else 0.0


func unit_cost_at(id: String, k: int) -> float:
	## What unit number k + 2 costs now (k: units owned less one, as in
	## Data.unit_price): its model, and the blueprint price if a past run had it.
	return Data.unit_price(Data.business(id), k) * _model_price(id) * blueprint_x(id, k) * run_twist_x("unit_x")


# ---- blueprints ------------------------------------------------------------
# What you built in an earlier run is cheaper and quicker to build again
# (Data.BLUEPRINT_X, BLUEPRINT_T); new ground costs the full price, so a run
# gets back to the old peak quickly and slows down past it. The best stage of
# each company lives in rebirth["bp"] ({id: stage}, kept by a rebirth like
# the tree); only a rebirth adds to it.

func blueprint_stage(id: String) -> int:
	## The furthest stage of this company in an earlier run (0: never owned),
	## at most BLUEPRINT_MAX.
	var m = rebirth.get("bp", {})
	if typeof(m) != TYPE_DICTIONARY:
		return 0
	var v = (m as Dictionary).get(id, 0)
	return clampi(int(v), 0, Data.BLUEPRINT_MAX) if (typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT) and is_finite(float(v)) else 0


func blueprint_x(id: String, k: int) -> float:
	## The price multiplier for the unit after k + 1 owned: cheap inside the
	## unit room of the best stage of an earlier run.
	var st := blueprint_stage(id)
	return Data.BLUEPRINT_X if st > 0 and k + 1 < st * Data.UNITS_PER_STAGE else 1.0


func blueprint_next(id: String) -> bool:
	## This company's next stage was built in an earlier run.
	return biz.has(id) and int(biz[id]["stage"]) < blueprint_stage(id)


func blueprint_text(id: String) -> String:
	## What the blueprint gives a company you own, in one line ("" if none is
	## left to use). The numbers come from Data.
	var st := blueprint_stage(id)
	if not biz.has(id) or st <= 0:
		return ""
	var off := int(round((1.0 - Data.BLUEPRINT_X) * 100.0))
	if blueprint_next(id):
		return "You built this up to stage %d before: %d%% cheaper, and %d%% quicker to build." % [st, off, int(round((1.0 - Data.BLUEPRINT_T) * 100.0))]
	return "You had these units before: %d%% cheaper." % off if blueprint_x(id, int(biz[id]["units"]) - 1) < 1.0 else ""


func _blueprints_save(d: Dictionary, bp) -> Dictionary:
	## The best stages so far and this run's (d: its companies).
	var out := {}
	for b in businesses():
		var id := String(b["id"])
		var old = (bp as Dictionary).get(id, 0) if typeof(bp) == TYPE_DICTIONARY else 0
		var best := int(old) if typeof(old) == TYPE_INT or typeof(old) == TYPE_FLOAT else 0
		if d.has(id):
			best = maxi(best, int(d[id]["stage"]))
		if best > 0:
			out[id] = clampi(best, 1, Data.MAX_STAGE)
	return out


func _model_price(id: String) -> float:
	return float(Data.MODELS[model_of(id)][0])


func bulk_count(id: String, want: int) -> int:
	## How many units a ×want buy gets: no more than the room left, and for
	## want <= 0 ("Max") as many as the cash covers.
	if not biz.has(id):
		return 0
	var room := capacity(id) - int(biz[id]["units"])
	if want > 0:
		return clampi(want, 0, room)
	var n := 0
	var total := 0.0
	while n < room:
		var p := unit_cost_at(id, int(biz[id]["units"]) - 1 + n)
		if total + p > cash:
			break
		total += p
		n += 1
	return n


func bulk_cost(id: String, n: int) -> float:
	## Exact price of the next n units (each costs 13% more than the last).
	if not biz.has(id) or n <= 0:
		return 0.0
	var total := 0.0
	for k in n:
		total += unit_cost_at(id, int(biz[id]["units"]) - 1 + k)
	return total


func buy_units(id: String, n: int) -> int:
	## Buys exactly n units if all are affordable (same cost as bulk_cost); else none.
	if n <= 0 or bulk_count(id, n) < n or cash < bulk_cost(id, n):
		return 0
	var got := 0
	for k in n:
		if buy_unit(id, false):
			got += 1
	if got > 0:
		recalc()   # once for the whole batch, not once per unit
	return got


func buy_unit(id: String, do_recalc := true) -> bool:
	if not biz.has(id):
		return false
	var s: Dictionary = biz[id]
	if int(s["units"]) >= capacity(id):
		return false
	var p := unit_price(id)
	if cash < p:
		return false
	cash -= p
	s["units"] = int(s["units"]) + 1
	match model_of(id):
		0:
			s["mb"] = int(s.get("mb", 0)) + 1
		2:
			s["mp"] = int(s.get("mp", 0)) + 1
	s["invested"] = float(s["invested"]) + p
	_bump("units_bought")
	_task_progress("units", 1)
	if do_recalc:
		recalc()
	return true


func expansion_cost(id: String) -> float:
	if not biz.has(id):
		return 0.0
	return Data.expansion_cost(Data.business(id), int(biz[id]["stage"])) * float(biz[id].get("discount", 1.0)) * (Data.BLUEPRINT_X if blueprint_next(id) else 1.0) * run_twist_x("exp_x")


func twist_slows(id: String) -> bool:
	## a6 #6: an always-on twist (or the night shift) is on: expansions take
	## Data.TWIST_SLOW_EXP times as long.
	return biz.has(id) and (twist_mode(id) in Data.TWIST_STEADY or night_on(id))


func expansion_seconds(id: String) -> float:
	var k := (1.0 - Data.UP_FAST if has_up("fast1") else 1.0) * (1.0 - Data.UP_FAST if has_up("fast2") else 1.0) * (1.0 - minf(0.5, rb("speed")))
	if twist_slows(id):
		k *= Data.TWIST_SLOW_EXP
	if blueprint_next(id):
		k *= Data.BLUEPRINT_T
	k *= run_twist_x("exp_t")
	return Data.expansion_minutes(Data.business(id), int(biz[id]["stage"])) * 60.0 * k if biz.has(id) else 0.0


func expansions_within(sec: float) -> int:
	## r8: how many expansions could finish in this many seconds, every company
	## building without a pause (goals never ask for more).
	var n := 0
	for id in biz.keys():
		if id == GAMING_ID:
			continue   # (it doesn't count towards expansion goals)
		var st := int(biz[id]["stage"])
		var one := expansion_seconds(id) / maxf(1e-6, Data.expansion_minutes(Data.business(id), st))
		var t := 0.0
		if expanding(id):
			t = expansion_left(id)
			if t > sec:
				continue
			n += 1
			st += 1
		while st < Data.MAX_STAGE:
			t += one * Data.expansion_minutes(Data.business(id), st)
			if t > sec:
				break
			n += 1
			st += 1
	return n


func expansion_total(id: String) -> float:
	## How long the build under way takes in all (fixed when it started).
	var ln := float(biz[id].get("exp_len", 0.0)) if biz.has(id) else 0.0
	return maxf(ln if ln > 0.0 else expansion_seconds(id), expansion_left(id))


func expanding(id: String) -> bool:
	return biz.has(id) and float(biz[id]["exp_until"]) > 0.0


func expansion_left(id: String) -> float:
	return maxf(0.0, float(biz[id]["exp_until"]) - now()) if expanding(id) else 0.0


func can_expand(id: String) -> bool:
	return biz.has(id) and not expanding(id) and int(biz[id]["stage"]) < Data.MAX_STAGE and cash >= expansion_cost(id)


func start_expansion(id: String) -> bool:
	if not can_expand(id):
		return false
	var c := expansion_cost(id)
	cash -= c
	biz[id]["invested"] = float(biz[id]["invested"]) + c
	biz[id]["discount"] = 1.0
	biz[id]["exp_len"] = expansion_seconds(id)
	biz[id]["exp_until"] = now() + float(biz[id]["exp_len"])
	if String(deal.get("kind", "")) == "supplier" and String(deal.get("id", "")) == id:
		deal = {}   # r8: the offer was for this build; kept, it took more off the next, dearer one
	if demand_mult(id) > 1.0:
		_bump("hot_exp")   # the Open market plan's steps
	GameLog.info("biz", "Expansion started: %s to stage %d (%s)" % [id, int(biz[id]["stage"]) + 1, clock(expansion_seconds(id))])
	_mark()
	return true


func _finish_expansions() -> Array:
	## Returns when each one was done (the casino's own aren't counted anywhere).
	var t := now()
	var at: Array = []
	for id in biz.keys():
		var s: Dictionary = biz[id]
		if float(s["exp_until"]) > 0.0 and t >= float(s["exp_until"]):
			if id != GAMING_ID:
				at.append(float(s["exp_until"]) - _pushed_s)   # (the unpaid time past the away cap came after it)
			s["exp_until"] = 0.0
			s["stage"] = int(s["stage"]) + 1
			GameLog.info("biz", "Expansion done: %s now stage %d" % [id, s["stage"]])
			_bump("expansions")
			if id == GAMING_ID:
				_bump("gaming_exp")   # tree content: not counted towards the expansion medals
			_task_progress("expand", 1)
			recalc()
			expansion_done.emit(id, int(s["stage"]))
	return at


# ---- company upgrade paths (1.2) ------------------------------------------
# Five named steps per company (Data.BIZ_UPS), +6% of its income each. Step
# k opens at stage 2k + 2. Price: the extra income times the slower of a unit's
# payback at this stage (x1.5) and 90 h, so a step never beats buying units. The
# spend counts in `invested` like units do: net worth doesn't dip when you
# buy one, and selling the company returns half of it.

func biz_up_level(id: String) -> int:
	return int(biz[id].get("ups", 0)) if biz.has(id) else 0


func _unit_payback_h(id: String) -> float:
	## Payback of the last unit slot at this stage (not the next cheap one), so
	## the price doesn't depend on how many units you hold right now.
	var u := int(biz[id]["units"])
	var per_unit := biz_income(id) / maxf(house_pay(id), 1e-6) / float(maxi(u, 1))   # the casino: priced as if at its best, whatever the edge
	if per_unit <= 0.0:
		return Data.BIZ_UP_MIN_H
	var cap := maxi(capacity(id), 1)
	return Data.unit_price(Data.business(id), cap - 1) / per_unit


func biz_up_next(id: String) -> Dictionary:
	## The next step, or {} when all five are done (or the company isn't owned):
	## {index, name, line, cost, gain_now, need_stage, ready}
	if not biz.has(id):
		return {}
	var k := biz_up_level(id)
	var steps := Data.biz_ups(id)
	if k >= steps.size():
		return {}
	var gain := biz_up_gain(id)
	# Priced from what the company makes with every unit slot filled, so buying
	# steps with one unit and filling up later isn't a cheap trick.
	var u := maxi(int(biz[id]["units"]), 1)
	var full_gain := gain / maxf(house_pay(id), 1e-6) / float(u) * float(maxi(capacity(id), u))   # a starved casino can't buy steps cheap
	var hours := maxf(Data.BIZ_UP_MIN_H, _unit_payback_h(id) * Data.BIZ_UP_X)
	var need := 2 * k + 2
	return {"index": k, "name": String(steps[k][0]), "line": String(steps[k][1]),
		"cost": maxf(float(Data.business(id)["cost"]), full_gain * hours), "gain_now": gain,
		"need_stage": need, "ready": int(biz[id]["stage"]) >= need}


func biz_up_gain(id: String) -> float:
	## Extra income an hour the next step adds now.
	if not biz.has(id):
		return 0.0
	var k := biz_up_level(id)
	return biz_income(id) * Data.BIZ_UP_STEP / (1.0 + Data.BIZ_UP_STEP * float(k))


func biz_income_after_up(id: String) -> float:
	## This company's income an hour once the next step is bought.
	return biz_income(id) + biz_up_gain(id)


func buy_biz_up(id: String) -> bool:
	var nx := biz_up_next(id)
	if nx.is_empty() or not bool(nx["ready"]):
		return false
	var c := float(nx["cost"])
	if cash < c:
		return false
	_save_soon = true
	cash -= c
	biz[id]["ups"] = biz_up_level(id) + 1
	biz[id]["invested"] = float(biz[id]["invested"]) + c
	_bump("biz_ups")
	GameLog.info("game", "%s: %s (%s)" % [String(biz[id]["name"]), String(nx["name"]), money(c)])
	recalc()
	return true


func biz_value(id: String) -> float:
	return float(biz[id]["invested"]) * 0.6 if biz.has(id) else 0.0


# ==== shares and coins ====================================================

func price(sym: String) -> float:
	return float(prices.get(sym, 0.0))


func _stock(sym: String) -> Array:
	return Data.stock(sym)


func _coin(sym: String) -> Array:
	return Data.coin(sym)


func holding(book: Dictionary, sym: String) -> float:
	## Free (sellable) amount.
	return float(book[sym]["qty"]) if book.has(sym) else 0.0


func staked(sym: String) -> float:
	return float(coins[sym].get("staked", 0.0)) if coins.has(sym) else 0.0


func stake_left(sym: String) -> float:
	return maxf(0.0, float(coins[sym].get("stake_until", 0.0)) - now()) if coins.has(sym) else 0.0


func stake_rate(sym: String) -> float:
	var c := _coin(sym)
	return (float(c[4]) if c.size() > 4 else 0.0) * Data.STAKE_RATE_X * (1.0 + Data.UP_LOCK if has_up("lock") else 1.0) * (1.0 + rb("stake"))


func stake(sym: String, fraction: float) -> bool:
	## Locks coins for 24 hours; they earn more coins while locked.
	_save_soon = true   # a money action: save within a second (closing the app can't undo it)
	if trade_block_reason("coin") != "":
		return false   # 1.7: locking lives in Coin Wallet
	var free := holding(coins, sym)
	var q := free * clampf(fraction, 0.0, 1.0) if is_finite(fraction) else 0.0
	if not (q > 0.0) or not coins.has(sym):
		return false
	coins[sym]["qty"] = free - q
	coins[sym]["staked"] = staked(sym) + q
	# Adding to a stake starts a fresh 24 h for all of it, so a tiny early
	# lock can't let a big one skip most of the wait.
	coins[sym]["stake_until"] = now() + Data.STAKE_LOCK_H * 3600.0
	GameLog.info("invest", "Staked %s %s" % [str(snappedf(q, 0.0001)), sym])
	_guard_trade()   # r6: an older code can't undo the 24 h lock
	recalc()
	return true


func unstake(sym: String) -> bool:
	_save_soon = true   # a money action: save within a second (closing the app can't undo it)
	if staked(sym) <= 0.0 or stake_left(sym) > 0.0:
		return false
	coins[sym]["qty"] = holding(coins, sym) + staked(sym)
	coins[sym]["staked"] = 0.0
	recalc()
	return true


func stake_earn_per_hour(sym: String) -> float:
	## What one coin's stake really earns per hour, after the cap.
	var p := price(sym)
	if p <= 0.0:
		return 0.0
	return staked(sym) * stake_rate(sym) * p * _stake_scale()


func _stake_raw() -> float:
	## What locked coins would pay an hour with no limit.
	var raw := 0.0
	for c in coins.keys():
		raw += staked(c) * stake_rate(c) * price(c)
	return raw


func _stake_scale(extra_sym := "", extra_qty := 0.0) -> float:
	## Staking pays at most STAKE_CAP of hourly income across ALL coins together.
	## extra_qty: as if that many more extra_sym coins were locked (for previews).
	var raw := _stake_raw()
	if extra_sym != "" and extra_qty > 0.0:
		raw += extra_qty * stake_rate(extra_sym) * price(extra_sym)
	if raw <= 0.0:
		return 1.0
	# 1.4: against base income, so the x2 income boost can't double the room.
	return minf(1.0, maxf(cap_income(), 200.0) * Data.STAKE_CAP / raw)


func stake_rate_day(sym: String, extra_qty := 0.0) -> float:
	## What locked coins of this kind really earn a day, as a percent of their
	## value (after the cap shared by all locks). extra_qty: as if that many
	## more were locked now (the lock sheet's preview).
	return stake_rate(sym) * _stake_scale(sym, extra_qty) * 24.0 * 100.0


func staking_per_hour() -> float:
	## Value of staking rewards per hour at today's prices (capped like _accrue).
	## The cap's scale is worked out once, not once per coin.
	var sc := _stake_scale()
	var v := 0.0
	for sym in coins.keys():
		var p := price(sym)
		if p > 0.0:
			v += staked(sym) * stake_rate(sym) * p * sc
	return v

func stake_room_left() -> float:
	## £ an hour that more locks could still earn before the cap shared by all
	## locks (STAKE_CAP of base income) is reached.
	return maxf(0.0, maxf(cap_income(), 200.0) * Data.STAKE_CAP - staking_per_hour())


func stake_payback_days(sym: String) -> float:
	## Days a lock of this coin takes to earn its own value again in coins, at
	## today's rate after the cap (ignores price moves). INF when it earns nothing.
	var d := stake_rate_day(sym)
	return 100.0 / d if d > 0.0 else INF


func coin_day_swing(sym: String) -> float:
	## How far this coin's price typically moves in a day, in percent: the
	## root mean square of 24-hour moves, measured over 60 days of the real
	## market (random walk, trends and news together; about 1,650 x its
	## volatility). BTC about 13%, SOL and ETH about 20%, SHIB and PEPE 50 to 58%.
	## The risk to set against a lock's pay.
	var c := _coin(sym)
	return float(c[3]) * Data.COIN_SWING_X * 100.0 if not c.is_empty() else 0.0


func miner_payback_h() -> float:
	## Hours the next miner takes to earn its price, after the mining cap.
	## INF when it would add nothing (the cap is reached) or all are bought.
	if rigs_total() >= Data.RIG_MAX:
		return INF
	var g := miner_gain()
	return rig_price() / g if g > 0.0 else INF

# ---- mining ----------------------------------------------------------------

func rigs_total() -> int:
	return int(miners.get("n", 0))


func rig_price() -> float:
	## The next miner. Climbs with every miner you own.
	return Data.RIG_BASE * pow(Data.RIG_GROWTH, rigs_total())


func rig_count(sym: String) -> int:
	## Miners digging this coin (all of them if it's the target, else none).
	return rigs_total() if sym == mine_target else 0


func set_mine_target(sym: String) -> bool:
	## Every miner switches to this coin. Free, any time.
	if _coin(sym).is_empty():
		return false
	mine_target = sym
	_save_soon = true   # r14: closed hard within 30 s, it was the old coin again
	if not coins.has(sym):
		coins[sym] = {"qty": 0.0, "cost": 0.0}
	GameLog.info("invest", "Miners now mine %s" % sym)
	recalc()
	return true


func miner_block_reason() -> String:
	## a3 M7: "" when a miner can be bought; otherwise why not (for the page).
	## At the mining cap one more miner adds nothing, so it isn't sold, unless
	## more miners open the next cooling level (that is what lifts the cap).
	## 1.7: a miner is a graphics card in the PC: it needs the Crypto Miner
	## app, and a card that would make the PC too hot isn't sold.
	var app_why := _mine_app_reason()
	if app_why != "":
		return app_why
	if rigs_total() >= Data.RIG_MAX:
		return "All miners bought"
	if _heat_for(rigs_total() + 1, miner_up_level("cool")) > Data.HOT_AT:
		return "Too hot. Better cooling first."
	if miner_gain() > 0.0:
		return ""
	if miner_up_level("cool") < miner_up_max("cool") and rigs_total() < miner_up_need("cool"):
		return ""
	if miner_up_level("cool") < miner_up_max("cool"):
		return "Mining is at its cap. Better cooling lifts it."
	return "Mining is at its cap. More miners add nothing."


func buy_miner() -> bool:
	if miner_block_reason() != "":
		return false
	var p := rig_price()
	if cash < p:
		return false
	if mine_target == "":
		set_mine_target(_first_coin_owned())
	cash -= p
	_save_soon = true
	miners["n"] = rigs_total() + 1
	miners["hash"] = float(miners.get("hash", 0.0)) + p
	GameLog.info("invest", "Miner bought (%s), mining %s" % [money(p), mine_target])
	recalc()
	return true


func buy_rig(sym: String) -> bool:
	## Older name: aim the miners at this coin (only if none chosen yet), then buy one.
	if mine_target == "" and not _coin(sym).is_empty():
		set_mine_target(sym)
	return buy_miner()


func _first_coin_owned() -> String:
	for c in Data.COINS:
		if holding(coins, c[0]) + staked(c[0]) > 0.0:
			return c[0]
	return "BTC"


func miner_gain() -> float:
	## Extra mining value per hour the next miner would really add (after the cap).
	var before := mining_value_per_hour()
	var keep := miners.duplicate()
	var keep_t := mine_target
	if mine_target == "":
		mine_target = _first_coin_owned()   # what the first miner would mine
	var p := rig_price()   # the miner you're buying: priced before the count goes up
	miners = keep.duplicate()
	miners["n"] = rigs_total() + 1
	miners["hash"] = float(keep.get("hash", 0.0)) + p
	var after := mining_value_per_hour()
	miners = keep
	mine_target = keep_t
	# At the cap both are the cap, bar a rounding crumb: that crumb sold cards
	# that add nothing.
	return after - before if after - before > maxf(1e-6, before * 1e-9) else 0.0


func rig_gain(_sym: String = "") -> float:
	return miner_gain()


# ---- miner upgrades (1.2) -------------------------------------------------
# Kept inside `miners` ("speed", "cool"), so they save, load and reset on a
# rebirth with the miners themselves. Old saves simply have level 0.

func miner_up_level(kind: String) -> int:
	return int(miners.get(kind, 0))


func miner_up_max(kind: String) -> int:
	return int(Data.MINER_UPS[kind]["max"])


func miner_up_cost(kind: String) -> float:
	## Faster chips (the processor) and cooling: a set price for each level
	## (1.12.x, docs/PRICES.md; it was hours of mining or company income).
	var u: Dictionary = Data.MINER_UPS[kind]
	var k := miner_up_level(kind)
	if k >= int(u["max"]):
		return 0.0
	return float(u["prices"][k])


func miner_up_need(kind: String) -> int:
	## Miners needed before the next level opens (cooling: 10, 20, 30), so it
	## can't be bought cheaply with one miner and kept all run.
	if kind == "cool":
		return 10 * (miner_up_level(kind) + 1)
	return 1


func buy_miner_up(kind: String) -> bool:
	if not Data.MINER_UPS.has(kind) or rigs_total() < miner_up_need(kind) or _mine_app_reason() != "":
		return false
	var c := miner_up_cost(kind)
	if c <= 0.0 or cash < c:
		return false
	_save_soon = true
	cash -= c
	miners[kind] = miner_up_level(kind) + 1
	GameLog.info("invest", "Miner upgrade %s to level %d (%s)" % [kind, miner_up_level(kind), money(c)])
	recalc()
	return true


func _mine_raw_value() -> float:
	## Mining value per hour in £ before the cap. Each miner earns the same in £
	## whichever coin it digs, so switching coins never changes what you earn.
	## M2: with _coin_neutral the coin's speed (mining news, the halving) is
	## left out, so what parts cost and whether they add anything can't be
	## moved by a free coin switch.
	if not mining_on():
		return 0.0
	return float(miners.get("hash", 0.0)) * Data.MINE_YIELD * (1.0 if _coin_neutral else coin_mine_mult(mine_target)) * (1.0 + Data.UP_MINE if has_up("mine") else 1.0) \
		* (1.0 + float(Data.MINER_UPS["speed"]["step"]) * miner_up_level("speed"))


func _mine_scale() -> float:
	## 1.2 balance: mining pays at most a share of what your companies earn
	## (Data.MINE_CAP: a quarter, 23% since 1.8's cheaper power)
	## (never less than £2K an hour), so miners help but can't outrun the rest.
	var raw := _mine_boosted()
	if raw <= 0.0:
		return 1.0
	return minf(1.0, _mine_cap_value() / raw)


func _mine_cap_value() -> float:
	return maxf(Data.MINE_CAP_FLOOR, mine_cap() * cap_biz_h())


func mine_cap() -> float:
	## Share of company income all mining can pay (cooling upgrades raise it,
	## and a1 M13: the tree's mining nodes too, a point for each +100%, so
	## they still add something once mining is at its cap). 1.8: each power
	## supply level lifts it too (Data.PSU_CAP_STEP).
	return Data.MINE_CAP + float(Data.MINER_UPS["cool"]["step"]) * miner_up_level("cool") + Data.MINE_CAP_TREE * rb("mine") \
		+ Data.PSU_CAP_STEP * part_level("psu")


func mine_per_hour(sym: String) -> float:
	## Coins of this kind mined per hour (only the target coin is mined).
	if sym != mine_target or price(sym) <= 0.0:
		return 0.0
	return mining_value_per_hour() / price(sym)


func mining_value_per_hour() -> float:
	return _mine_boosted() * _mine_scale() * run_twist_x("mine") * mega_x("mine")   # C4: Crypto boom pays after the cap


func _mine_boosted() -> float:
	## Mining before the cap with every bonus in, the tree's too, so the cap
	## holds after all of them (before 1.4.x the tree multiplied after it).
	## 1.7: a hot PC is slowed, and power is taken off, both before the cap.
	return mine_gross_h() * (1.0 - power_share())


func mine_gross_h() -> float:
	## Mining a hour before power and the cap (a hot PC already slowed).
	return _mine_raw_value() * (1.0 + rb("mine")) * (1.0 - Data.HOT_SLOW if pc_hot() else 1.0)


func mining_capped() -> bool:
	return _mine_scale() < 0.999


# ==== the PC (1.7, step 1) ===================================================
# One saved record, `pc` (REBIRTH_RESET): owned, installed apps, the parts that
# aren't mining hardware, the internet level and downloads in progress. The
# mining parts live in `miners` as before (gpu = miner count, cpu = Faster
# chips, cool = Better cooling), so the mining cap, the tree's mining nodes
# and the Head office bonus hold unchanged. Downloads move on paid time only
# (_accrue: play, and time away up to the away cap), so a clock set forward,
# a pull-back or a restored backup can't finish one early.

signal pc_changed
signal app_installed_sig(id: String)

const TRADE_APP := {"share": "stocks", "coin": "wallet"}


static func pc_default() -> Dictionary:
	return {"owned": false, "apps": {}, "parts": {}, "net": 0, "installs": [], "heat": 0.1}


static func _pc_clean(v) -> Dictionary:
	## A saved pc record made safe: known apps and parts, levels in range,
	## downloads with numbers. Anything else takes its default.
	var out := pc_default()
	if typeof(v) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = v
	out["owned"] = bool(d.get("owned", false)) if typeof(d.get("owned")) in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT] else false
	if typeof(d.get("apps")) == TYPE_DICTIONARY:
		for id in d["apps"].keys():
			var a := Data.pc_app(String(id))
			if not a.is_empty() and not bool(a["builtin"]):
				out["apps"][String(id)] = true
	if typeof(d.get("parts")) == TYPE_DICTIONARY:
		for id in d["parts"].keys():
			var k := String(id)
			if Data.PC_PARTS.has(k) and k not in ["gpu", "cpu", "cool"] and _num(d["parts"][id]):
				out["parts"][k] = clampi(int(d["parts"][id]), 0, int(Data.PC_PARTS[k]["max"]))
	if _num(d.get("net")):
		out["net"] = clampi(int(d["net"]), 0, Data.NET_LEVELS.size() - 1)
	if typeof(d.get("installs")) == TYPE_ARRAY:
		for it in d["installs"]:
			if typeof(it) != TYPE_DICTIONARY or typeof(it.get("id")) != TYPE_STRING or not _num(it.get("mb")) or not _num(it.get("left")):
				continue
			var id := String(it["id"])
			if Data.pc_app(id).is_empty() or out["apps"].has(id):
				continue
			out["installs"].append({"id": id, "mb": maxf(0.0, float(it["mb"])), "left": clampf(float(it["left"]), 0.0, maxf(0.0, float(it["mb"])))})
	if _num(d.get("heat")):
		out["heat"] = clampf(float(d["heat"]), 0.0, 1.0)
	if _num(d.get("refund")) and float(d["refund"]) > 0.0:
		out["refund"] = float(d["refund"])
	for k in ["refund_seen", "refund_pending"]:
		if d.has(k) and typeof(d[k]) in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT]:
			out[k] = bool(d[k])
	return out


func pc_owned() -> bool:
	return bool(pc.get("owned", false))


func pc_price() -> float:
	## Cheap, so it comes on day 1; after a rebirth a small flat price.
	if rebirths() > 0:
		return Data.PC_REBIRTH_PRICE
	return Data.PC_PRICE


func can_buy_pc() -> bool:
	return not pc_owned() and cash >= pc_price() and unlock_open("pc")   # C1: with the first company


func pc_buy_problem() -> String:
	## Why Buy a PC does nothing now ("" when it can buy): the unlock first,
	## then the money. A failed buy once always said "Need -£200 more".
	if pc_owned():
		return ""
	var lock := unlock_block("pc")
	if lock != "":
		return lock
	return "Need %s more" % money_short(pc_price() - cash) if cash < pc_price() else ""


func buy_pc() -> bool:
	if not can_buy_pc():
		return false
	var p := pc_price()
	_save_soon = true
	cash -= p
	pc["owned"] = true
	_last_buy_at = now()
	_unlock_bought()
	GameLog.info("pc", "PC bought (%s)" % money(p))
	_pc_done()
	return true


func _pc_done() -> void:
	recalc()
	pc_changed.emit()


# ---- apps ----

func app_installed(id: String) -> bool:
	var a := Data.pc_app(id)
	if a.is_empty() or not pc_owned():
		return false
	return bool(a["builtin"]) or (pc.get("apps", {}) as Dictionary).has(id)


func _install_of(id: String) -> Dictionary:
	for it in pc.get("installs", []):
		if String(it["id"]) == id:
			return it
	return {}


func app_installing(id: String) -> float:
	## Download progress 0..1, or -1 when it isn't downloading.
	var it := _install_of(id)
	if it.is_empty():
		return -1.0
	var mb := float(it["mb"])
	return clampf(1.0 - float(it["left"]) / mb, 0.0, 1.0) if mb > 0.0 else 1.0


func app_install_left_s(id: String) -> float:
	## Seconds of play (or away time within the cap) the download still needs.
	var it := _install_of(id)
	if it.is_empty():
		return 0.0
	return float(it["left"]) * 8.0 / net_mbps()


func app_price(id: String) -> float:
	var a := Data.pc_app(id)
	if a.is_empty() or bool(a["builtin"]):
		return 0.0
	return float(a["price"])   # 1.12.x: one set price (docs/PRICES.md)


func _app_mb(id: String) -> float:
	## Download size as it really downloads: after a rebirth, step-1 apps
	## come PC_REBIRTH_FAST times faster.
	var a := Data.pc_app(id)
	if a.is_empty():
		return 0.0
	var mb := float(a["size_mb"])
	if rebirths() > 0 and int(a["step"]) <= 1:
		mb /= Data.PC_REBIRTH_FAST
	return mb


func app_install_secs(id: String) -> float:
	## How long a download would take now, from its size and the internet speed.
	return _app_mb(id) * 8.0 / net_mbps()


func app_block_reason(id: String) -> String:
	## "" when the app can be bought now (cash aside: pages compare app_price
	## with cash themselves, as for every other buy).
	var a := Data.pc_app(id)
	if a.is_empty():
		return "Unknown app"
	if not pc_owned():
		return "Needs a PC"
	if app_installed(id):
		return "Installed"
	if app_installing(id) >= 0.0:
		return "Installing"
	if int(a["step"]) > Data.PC_STEP:
		return "Coming soon"
	var need := String(a.get("needs", ""))
	if need != "" and not app_installed(need):
		return "Needs %s first" % String(Data.pc_app(need)["name"])
	if id == "mail" and int(channel.get("uploaded", 0)) <= 0:
		return "After your first upload"
	return ""


func buy_app(id: String) -> bool:
	## Pays and starts the download (instant when it would take under a second).
	if app_block_reason(id) != "":
		return false
	var p := app_price(id)
	if p > 0.0 and cash < p:   # a free app needs no cash, even with cash in the minus
		return false
	_save_soon = true
	cash -= p
	_last_buy_at = now()
	_unlock_bought()
	var secs := app_install_secs(id)
	if p > 0.0:
		GameLog.info("pc", "App %s bought (%s), %.0f s to install" % [id, money(p), secs])
	else:
		GameLog.info("pc", "App %s added (free), %.0f s to install" % [id, secs])
	if secs < 1.0:
		_finish_install(id)
	else:
		var mb := _app_mb(id)
		pc["installs"].append({"id": id, "mb": mb, "left": mb})
	_pc_done()
	return true


func _finish_install(id: String) -> void:
	pc["apps"][id] = true
	GameLog.info("pc", "App %s installed" % id)
	app_installed_sig.emit(id)


func _tick_installs(dt: float) -> void:
	## Paid time only (called from _accrue).
	var list: Array = pc.get("installs", [])
	if list.is_empty() or not (dt > 0.0):
		return
	var rate := net_mbps() / 8.0   # MB a second
	var done: Array = []
	for it in list:
		it["left"] = maxf(0.0, float(it["left"]) - rate * dt)
		if float(it["left"]) <= 0.0:
			done.append(it)
	if done.is_empty():
		return
	for it in done:
		list.erase(it)
		_finish_install(String(it["id"]))
	_save_soon = true
	_pc_done()


func trade_block_reason(kind: String) -> String:
	## Why shares ("share") or coins ("coin") can't be bought, locked or
	## swapped ("" when they can): they live in apps on the PC.
	var app := String(TRADE_APP.get(kind, ""))
	if app == "":
		return ""
	if not pc_owned():
		return "Needs a PC"
	if not app_installed(app):
		return "Needs the Stocks app" if app == "stocks" else "Needs Coin Wallet"
	return ""


func _mine_app_reason() -> String:
	if not pc_owned():
		return "Needs a PC"
	if not app_installed("miner"):
		return "Needs the Crypto Miner app"
	return ""


func mining_on() -> bool:
	return mine_target != "" and rigs_total() > 0 and app_installed("miner")


# ---- internet ----

func net_level() -> int:
	return clampi(int(pc.get("net", 0)), 0, Data.NET_LEVELS.size() - 1)


func net_mbps() -> float:
	return float(Data.NET_LEVELS[net_level()]["mbps"])


func net_price() -> float:
	## The next level (0 at the top).
	var n := net_level() + 1
	if n >= Data.NET_LEVELS.size():
		return 0.0
	return float(Data.NET_LEVELS[n]["price"])


func net_block_reason() -> String:
	if not pc_owned():
		return "Needs a PC"
	if net_level() >= Data.NET_LEVELS.size() - 1:
		return "Fastest already"
	if not app_installed("speed"):
		return "Needs the Speed Test app"
	return ""


func buy_net() -> bool:
	if net_block_reason() != "":
		return false
	var p := net_price()
	if cash < p:
		return false
	_save_soon = true
	cash -= p
	pc["net"] = net_level() + 1
	_last_buy_at = now()
	_unlock_bought()
	GameLog.info("pc", "Internet now %s (%s)" % [String(Data.NET_LEVELS[net_level()]["name"]), money(p)])
	_pc_done()
	return true


# ---- parts ----

func part_level(id: String) -> int:
	match id:
		"gpu":
			return rigs_total()
		"cpu":
			return miner_up_level("speed")
		"cool":
			return miner_up_level("cool")
	return int((pc.get("parts", {}) as Dictionary).get(id, 0))


func part_max(id: String) -> int:
	match id:
		"gpu":
			return Data.RIG_MAX
		"cpu":
			return miner_up_max("speed")
		"cool":
			return miner_up_max("cool")
	return int(Data.PC_PARTS[id]["max"]) if Data.PC_PARTS.has(id) else 0


func part_price(id: String) -> float:
	## The next level's price (0 at the top).
	if not Data.PC_PARTS.has(id) or part_level(id) >= part_max(id):
		return 0.0
	match id:
		"gpu":
			return rig_price()
		"cpu":
			return miner_up_cost("speed")
		"cool":
			return miner_up_cost("cool")
	return float(Data.PC_PARTS[id]["prices"][part_level(id)])   # 1.12.x: a set price a level


func part_block_reason(id: String) -> String:
	## "" when the next level can be bought now (cash aside, as app_block_reason).
	if not Data.PC_PARTS.has(id):
		return "Unknown part"
	if not pc_owned():
		return "Needs a PC"
	if int(Data.PC_PARTS[id].get("step", 1)) > Data.PC_STEP:
		return "Coming soon"
	if part_level(id) >= part_max(id):
		return "Top level"
	match id:
		"gpu":
			return miner_block_reason()
		"cam", "storage":
			if not app_installed("camera"):
				return "Needs the Camera app"
		"ram":
			if not app_installed("editor"):
				return "Needs the Video Editor app"
		"cpu", "psu":
			var why := _mine_app_reason()
			if why != "":
				return why
			if rigs_total() <= 0:
				return "Buy a graphics card first"
			# D7: never sold while it adds nothing (mining at its cap; the
			# processor also speeds up edits once the Video Editor is in).
			if (id == "psu" or not app_installed("editor")) and (_adds_nothing(id, false) or _adds_nothing(id, true)):
				return "Adds nothing at the cap"
		"cool":
			var why := _mine_app_reason()
			if why != "":
				return why
			if rigs_total() < miner_up_need("cool"):
				return "Opens at %d graphics cards" % miner_up_need("cool")
	return ""


func _adds_nothing(id: String, neutral: bool) -> bool:
	## Mining at its cap and the next level adding nothing; neutral: as if
	## the coin mined at normal speed (M2: switching to a slow coin lifted
	## the cap for a moment, and the level then added nothing after).
	_coin_neutral = neutral
	var out := mining_capped() and part_gain(id) < 0.01
	_coin_neutral = false
	return out


func part_gain(id: String) -> float:
	## Mining £ an hour the next level really adds (after power and the cap).
	if not Data.PC_PARTS.has(id) or part_level(id) >= part_max(id):
		return 0.0
	if id == "gpu":
		return miner_gain()
	if id not in ["cpu", "cool", "psu"]:
		return 0.0
	var before := mining_value_per_hour()
	var keep_m := miners.duplicate()
	var keep_p: Dictionary = (pc["parts"] as Dictionary).duplicate()
	match id:
		"cpu":
			miners["speed"] = miner_up_level("speed") + 1
		"cool":
			miners["cool"] = miner_up_level("cool") + 1
		"psu":
			pc["parts"]["psu"] = part_level("psu") + 1
	var after := mining_value_per_hour()
	miners = keep_m
	pc["parts"] = keep_p
	return maxf(0.0, after - before)


func part_gain_text(id: String) -> String:
	## What the next level adds, from the real numbers.
	if not Data.PC_PARTS.has(id):
		return ""
	if int(Data.PC_PARTS[id].get("step", 1)) > Data.PC_STEP:
		return "Coming soon"
	if part_level(id) >= part_max(id):
		return "Top level"
	match id:
		"cam":
			var at := VID_CAM_SHOW
			return "A %d score records at %d (now %d)" % [at, cam_quality(at, part_level("cam") + 1), cam_quality(at)]
		"storage":
			return "Keep %d recordings (now %d)" % [rec_slots(part_level("storage") + 1), rec_slots()]
		"ram":
			return "Edit %d videos at once (now %d)" % [edit_slots(part_level("ram") + 1), edit_slots()]
	var g := part_gain(id)
	var ph := "/h" if Kit.desktop else " an hour"
	match id:
		"cool":
			var pts := int(round(float(Data.MINER_UPS["cool"]["step"]) * 100.0))
			var room := cards_room(part_level("cool") + 1)
			if g > 0.0:
				return "+%s%s mining · cap +%d points · room for %d cards" % [money_short(g), ph, pts, room]
			return "Mining cap +%d points · room for %d cards" % [pts, room]
		"psu":
			# 1.8: power is small now; the level mainly lifts the cap.
			var shf := power_share_at(part_level("psu") + 1) * 100.0
			var sh := ("%d" % int(round(shf))) if absf(shf - round(shf)) < 0.05 else ("%.1f" % shf)
			var cp := int(round(Data.PSU_CAP_STEP * 100.0))
			var capt := (" · cap +%d points" % cp) if cp > 0 else ""
			if g > 0.0:
				return "+%s%s mining%s · power %s%%" % [money_short(g), ph, capt, sh]
			return "Power %s%% of mining%s" % [sh, capt]
	if id == "cpu" and g < 0.01 and app_installed("editor"):
		# Of today's speed: 20 points on top of the levels and cards you have.
		return "Edits %d%% faster" % int(round(Data.VID_EDIT_CPU / edit_speed_cool() * 100.0))
	if id == "gpu" and g < 0.01 and miner_up_level("cool") < miner_up_max("cool") and rigs_total() < miner_up_need("cool"):
		# D7: at the cap a card adds nothing, but it brings cooling closer.
		var more := miner_up_need("cool") - rigs_total()
		return "At the cap · cooling opens at %d more card%s" % [more, "" if more == 1 else "s"]
	return ("+%s%s mining" % [money_short(g), ph]) if g > 0.0 else "Adds nothing now"


func buy_part(id: String) -> bool:
	if part_block_reason(id) != "":
		return false
	var p := part_price(id)
	if p <= 0.0 or cash < p:
		return false
	var ok := false
	match id:
		"gpu":
			ok = buy_miner()
		"cpu":
			ok = buy_miner_up("speed")
		"cool":
			ok = buy_miner_up("cool")
		_:
			_save_soon = true
			cash -= p
			pc["parts"][id] = part_level(id) + 1
			GameLog.info("pc", "Part %s to level %d (%s)" % [id, part_level(id), money(p)])
			ok = true
	if ok:
		_last_buy_at = now()
		_unlock_bought()
		_pc_done()
	return ok


# ---- power and heat ----

static func power_share_at(psu: int) -> float:
	return float(Data.POWER_SHARE[clampi(psu, 0, Data.POWER_SHARE.size() - 1)])


func power_share() -> float:
	return power_share_at(part_level("psu"))


static func _heat_for(cards: int, cool: int) -> float:
	if cards <= 0:
		return 0.1
	var room := float(Data.HEAT_ROOM[clampi(cool, 0, Data.HEAT_ROOM.size() - 1)])
	return clampf(0.1 + 0.5 * float(cards) / room, 0.0, 1.0)


static func cards_room(cool: int) -> int:
	## The most graphics cards this cooling level keeps cool (heat at most
	## HOT_AT): 21, 36, then every card (RIG_MAX). The number the page shows.
	var n := 0
	while n < Data.RIG_MAX and _heat_for(n + 1, cool) <= Data.HOT_AT:
		n += 1
	return n


func pc_heat() -> float:
	## 0..1: idle 0.1, more with every graphics card mining, less with cooling.
	if not pc_owned() or not mining_on():
		return 0.1
	return _heat_for(rigs_total(), miner_up_level("cool"))


func pc_hot() -> bool:
	return pc_heat() > Data.HOT_AT


func mine_hashrate() -> float:
	## The shown hash rate (MH/s) from the parts: cards and processor.
	if rigs_total() <= 0:
		return 0.0
	return float(miners.get("hash", 0.0)) * Data.MINE_YIELD * (1.0 + float(Data.MINER_UPS["speed"]["step"]) * miner_up_level("speed")) * Data.HASH_PER_GBP_H


func mine_power_cost_h() -> float:
	## Power an hour, already taken off before the cap (shown, never billed).
	return mine_gross_h() * power_share()


func mine_net_h() -> float:
	## What mining really pays an hour: after power and the cap, and after the
	## sell spread when Auto-sell turns the coins into cash.
	return mining_value_per_hour() * ((1.0 - Data.SELL_SPREAD) if mine_autosell else 1.0)


func set_mine_autosell(on: bool) -> void:
	mine_autosell = on
	_save_soon = true
	_mark()
	pc_changed.emit()


func _mine_pay(sym: String, got: float) -> void:
	## Mined coins go to the wallet, or are sold with Auto-sell (at the same
	## spread as a sale, booked as crypto profit like one). The sale is pay
	## that comes in by itself, so with Auto deposit on it goes to the bank
	## like every other earning (_bank_in), else to cash.
	counters["mined_value"] = float(counters.get("mined_value", 0.0)) + got * price(sym)
	if mine_autosell:
		var v := safe_money(got * price(sym) * (1.0 - Data.SELL_SPREAD))
		cash = safe_money(cash + (_bank_in(v) if auto_deposit else v))
		_bump("crypto_profit", v)
		_bump("mined_sold", v)   # the sold part of mining (the away card: already in what came in, cash or bank)
		_mark()
		return
	if not coins.has(sym):
		coins[sym] = {"qty": 0.0, "cost": 0.0}
	var free := free_coins(sym)
	coins[sym]["qty"] = holding(coins, sym) + got
	coins[sym]["free"] = free + got


# ---- old saves (v28) ----

func pc_refund() -> float:
	## The cash old miners were refunded with on the update, while the
	## player hasn't seen the note yet (0 otherwise). For the away card.
	if bool(pc.get("refund_seen", false)):
		return 0.0
	return float(pc.get("refund", 0.0))


func pc_refund_seen() -> void:
	if pc.has("refund"):
		pc["refund_seen"] = true
		_save_soon = true


const OLD_UP_REFUND := 0.3   # share of today's upgrade price refunded (today's overpays 3 to 4 times)


func old_miner_spend() -> float:
	## What the miners and miner upgrades in `miners` cost, never more than
	## was paid: the miners at the cash the save records for them (`hash`;
	## RIG_BASE x RIG_GROWTH^i each if it records none), and each upgrade
	## level at its price formula's floor (min x growth^level). An upgrade's
	## real price came from mining or company income at the time, which the
	## save doesn't keep; today's would refund 3 to 4 times what the robot
	## paid (measured), so new money. 1.7 (owner: "refund the money"): a
	## level comes back at OLD_UP_REFUND of today's price, but at least its
	## floor. No cap (owner's call: "refund the money ... so their save isn't
	## broken"): the save can't tell when a level was bought, and honest 1.6
	## players paid up to 10^8 times the floor, so a cap would short them.
	var n := rigs_total()
	var total := float(miners.get("hash", 0.0))
	if not (total > 0.0):
		total = 0.0
		for i in n:
			total += Data.RIG_BASE * pow(Data.RIG_GROWTH, i)
	for kind in ["speed", "cool"]:
		var u: Dictionary = Data.MINER_UPS[kind]
		var base := _mine_raw_value() if kind == "speed" else cap_biz_h()
		var today := maxf(float(u["min"]), base * float(u["hours"]))
		for k in clampi(miner_up_level(kind), 0, int(u["max"])):
			var g := pow(float(u["growth"]), k)
			total += maxf(float(u["min"]) * g, OLD_UP_REFUND * today * g)
	return safe_money(total)


func _pc_refund_now() -> void:
	## 1.7 (owner): old miners and their upgrades come back as cash, once;
	## mining starts again from no parts (the apps stay installed).
	if not bool(pc.get("refund_pending", false)):
		return
	pc.erase("refund_pending")
	var amt := old_miner_spend()
	miners = {"n": 0, "hash": 0.0}
	cash = safe_money(cash + amt)
	if amt > 0.0:
		pc["refund"] = amt
		pc["refund_seen"] = false
	GameLog.info("save", "Old miners refunded: %s" % money(amt))
	_save_soon = true
	recalc()


static func _migrate_v28(d: Dictionary) -> void:
	## 1.7: shares, coins and mining move into the PC. Anyone who held shares,
	## coins (free or locked) or had miners gets the PC free with the apps
	## they need; anyone with miners gets all three, and their miners and
	## upgrades are refunded in cash once on load (_pc_refund_now).
	var mi = d.get("miners", {})
	var had_m := typeof(mi) == TYPE_DICTIONARY and _num(mi.get("n", 0)) and float(mi.get("n", 0)) > 0.0
	var had_s := false
	var sh = d.get("shares", {})
	if typeof(sh) == TYPE_DICTIONARY:
		for k in sh.keys():
			if typeof(sh[k]) == TYPE_DICTIONARY and _num(sh[k].get("qty", 0.0)) and float(sh[k].get("qty", 0.0)) > 0.0:
				had_s = true
	var had_c := false
	var co = d.get("coins", {})
	if typeof(co) == TYPE_DICTIONARY:
		for k in co.keys():
			var c = co[k]
			if typeof(c) == TYPE_DICTIONARY and _num(c.get("qty", 0.0)) and _num(c.get("staked", 0.0)) and float(c.get("qty", 0.0)) + float(c.get("staked", 0.0)) > 0.0:
				had_c = true
	var p := pc_default()
	if had_m or had_s or had_c:
		p["owned"] = true
		if had_s or had_m:
			p["apps"]["stocks"] = true
		if had_c or had_m:
			p["apps"]["wallet"] = true
		if had_m:
			p["apps"]["miner"] = true
			p["refund_pending"] = true
	d["pc"] = p
	d["mine_autosell"] = false


static func _migrate_v38(d: Dictionary) -> void:
	## 1.9 Part B: the Bot Trader moved into its own PC app, Pip (free, needs
	## Stocks). A save with Stocks installed gets Pip installed too, so a bot
	## with money in keeps Deposit and Withdraw one tap away, and Pip's own
	## record (bubbles on, nothing seen yet). Nothing else changes.
	d["pip"] = pip_default()
	var p = d.get("pc")
	if typeof(p) != TYPE_DICTIONARY or typeof(p.get("apps")) != TYPE_DICTIONARY:
		return
	if (p["apps"] as Dictionary).has("stocks"):
		p["apps"]["pip"] = true


func _pc_saved() -> Dictionary:
	## The pc record as saved: the heat as it is now (the thermometer's last reading).
	pc["heat"] = pc_heat()
	return pc


func _pc_grant(apps: Array) -> void:
	## Tests and fixtures: the PC with these apps installed, free.
	pc["owned"] = true
	for a in apps:
		pc["apps"][String(a)] = true
	_pc_done()


# ==== videos (1.7 step 2) ===================================================
# Record (Camera) -> edit (Video Editor) -> upload (VidTube) -> views, pay and
# subscribers. Every timer (edits, uploads, views, sponsor deadlines) runs on
# the channel's own clock, channel.t, which moves by paid time only (_accrue:
# play, and time away up to the away cap). So a clock set forward or back, a
# pull-back or a restored backup can't finish an edit or upload early or add
# views. Nothing here uses the shared random numbers: the trend, titles,
# viral roll and sponsors come from seeded generators of their own, so a
# backup can't re-roll them and the robot without videos plays as before.

signal video_changed

const VID_CAM_SHOW := 60   # part_gain_text("cam"): what a score of 60 records at

var recordings: Array = []   # v29: recordings waiting for an edit: [{id, topic, len (1..3 rounds), score (raw), q (after the webcam), quick}]
var videos: Array = []       # v29: edits, uploads and the channel's videos (see _vid_from)
var channel := channel_default()   # v29: the VidTube channel and the editing skill


static func channel_default() -> Dictionary:
	return {"name": "", "subs": 0.0, "views": 0.0, "likes": 0.0, "xp": 0.0, "t": 0.0, "next_id": 1,
		"recorded": 0, "mg_n": 0, "mg_sum": 0.0, "edited": 0, "uploaded": 0,
		"sponsors": [], "sp_wait": Data.VID_SPONSOR_EVERY_S, "up_pday": -1, "up_n": 0, "tday": -1, "best": {}, "take": {},
		# v33 (1.8): starter boost, streak, promotions, the editor, goals, the 30-day chart, Mail
		"boost_n": 0, "st_day": -1, "st_n": 0, "st_best": 0, "st_g": -1, "pr_pday": -1, "pr_n": 0, "promos": 0, "promo_hits": 0,
		"ed": -1, "hired": 0, "ed_paid": 0.0, "viral_n": 0, "vd_best": 0.0, "days": [], "goals": [], "mail_del": []}


static func _flag(v) -> bool:
	return bool(v) if typeof(v) in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT] else false


static func _fnum(d: Dictionary, k: String, def := 0.0) -> float:
	## A finite, non-negative number from a saved record (its default otherwise).
	var v = d.get(k)
	if _num(v) and is_finite(float(v)):
		return maxf(0.0, float(v))
	return def


static func clean_channel_name(s: String) -> String:
	## A channel name as kept: one line, no hidden characters, at most 24 letters.
	var out := ""
	for ch in s.strip_edges():
		var c := ch.unicode_at(0)
		if c >= 32 and c != 127 and not (c >= 0x200B and c <= 0x200F) and not (c >= 0x2028 and c <= 0x202E) and not (c >= 0x2060 and c <= 0x2069) and c != 0xFEFF:
			out += ch
	return out.substr(0, 24).strip_edges()


static func _chan_clean(v) -> Dictionary:
	var out := channel_default()
	if typeof(v) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = v
	if typeof(d.get("name")) == TYPE_STRING:
		out["name"] = clean_channel_name(String(d["name"]))
	for k in ["subs", "views", "likes", "xp", "t", "mg_sum"]:
		out[k] = _fnum(d, k)
	out["subs"] = minf(float(out["subs"]), Data.VID_SUBS_MAX)
	out["sp_wait"] = clampf(_fnum(d, "sp_wait", Data.VID_SPONSOR_EVERY_S), 0.0, Data.VID_SPONSOR_EVERY_S)
	for k in ["next_id", "recorded", "mg_n", "edited", "uploaded", "up_n", "boost_n", "st_n", "st_best", "pr_n", "promos", "promo_hits", "hired", "viral_n"]:
		out[k] = int(_fnum(d, k))
	out["boost_n"] = mini(int(out["boost_n"]), Data.VID_START_BOOST.size())
	for k in ["ed_paid", "vd_best"]:
		out[k] = _fnum(d, k)
	var paid_now := int(floor(float(out["t"]) / Data.VID_DAY_S))
	for k in ["st_day", "pr_pday", "st_g"]:
		if _num(d.get(k)) and is_finite(float(d[k])):
			out[k] = mini(int(d[k]), paid_now)
	if _num(d.get("ed")):
		out["ed"] = clampi(int(d["ed"]), -1, Data.VID_EDITORS.size() - 1)
	if typeof(d.get("days")) == TYPE_ARRAY:
		for e in d["days"]:
			if typeof(e) == TYPE_ARRAY and e.size() == 3 and _num(e[0]) and _num(e[1]) and _num(e[2]) and is_finite(float(e[1])) and is_finite(float(e[2])):
				out["days"].append([mini(int(e[0]), paid_now), maxf(0.0, float(e[1])), maxf(0.0, float(e[2]))])
		out["days"] = (out["days"] as Array).slice(maxi(0, (out["days"] as Array).size() - Data.VID_DAYS_KEEP))
	for k in ["goals", "mail_del"]:
		if typeof(d.get(k)) == TYPE_ARRAY:
			for g in d[k]:
				if typeof(g) == TYPE_STRING and String(g).length() <= 32 and String(g) not in out[k]:
					out[k].append(String(g))
	out["goals"] = (out["goals"] as Array).filter(func(g): return Data.VID_GOALS.any(func(x): return String(x["id"]) == String(g)))
	out["mail_del"] = (out["mail_del"] as Array).slice(0, 64)
	out["next_id"] = maxi(1, int(out["next_id"]))
	out["mg_sum"] = minf(float(out["mg_sum"]), 100.0 * float(out["mg_n"]))   # an average never over 100
	if _num(d.get("tday")):
		out["tday"] = int(d["tday"])
	# 1.7.x (E2): the paid day of the last upload (channel.t / VID_DAY_S), never past now.
	if _num(d.get("up_pday")) and is_finite(float(d["up_pday"])):
		out["up_pday"] = mini(int(d["up_pday"]), int(floor(float(out["t"]) / Data.VID_DAY_S)))
	# 1.7.x: a take under way when the game was last saved (see pending_take).
	var tk = d.get("take")
	if typeof(tk) == TYPE_DICTIONARY and typeof(tk.get("topic")) == TYPE_STRING and String(tk["topic"]) in Data.VID_TOPICS \
			and _num(tk.get("len")) and _num(tk.get("score")):
		out["take"] = {"topic": String(tk["topic"]), "len": clampi(int(tk["len"]), 1, 3), "score": clampi(int(tk["score"]), 0, 100)}
	var b = d.get("best")
	if typeof(b) == TYPE_DICTIONARY and typeof(b.get("title")) == TYPE_STRING and _num(b.get("views")):
		out["best"] = {"title": String(b["title"]), "views": _fnum(b, "views"), "topic": String(b.get("topic", "")) if typeof(b.get("topic")) == TYPE_STRING else ""}
	if typeof(d.get("sponsors")) == TYPE_ARRAY:
		for sp in d["sponsors"]:
			if typeof(sp) != TYPE_DICTIONARY or typeof(sp.get("topic")) != TYPE_STRING or String(sp["topic"]) not in Data.VID_TOPICS:
				continue
			if not (_num(sp.get("id")) and _num(sp.get("pay")) and _num(sp.get("ends"))):
				continue
			var acc := _flag(sp.get("accepted"))
			var st := String(sp.get("state", "")) if typeof(sp.get("state")) == TYPE_STRING else ""
			if st not in DEAL_STATES:
				st = "deal" if acc else "offer"   # an offer saved before 1.8
			out["sponsors"].append({"id": int(sp["id"]), "topic": String(sp["topic"]), "from": String(sp.get("from", "")).substr(0, 40) if typeof(sp.get("from")) == TYPE_STRING else "",
				"pay": _fnum(sp, "pay"), "ends": float(sp["ends"]) if is_finite(float(sp["ends"])) else 0.0, "accepted": st != "offer", "state": st,
				"len": clampi(int(_fnum(sp, "len", 1.0)), 1, 3), "q": clampi(int(_fnum(sp, "q")), 0, 100), "got": _fnum(sp, "got"), "vid": int(_fnum(sp, "vid"))})
	return out


static func _recs_clean(v) -> Array:
	var out: Array = []
	if typeof(v) != TYPE_ARRAY:
		return out
	for r in v:
		if typeof(r) != TYPE_DICTIONARY or typeof(r.get("topic")) != TYPE_STRING or String(r["topic"]) not in Data.VID_TOPICS:
			continue
		if not (_num(r.get("id")) and _num(r.get("len")) and _num(r.get("score")) and _num(r.get("q"))):
			continue
		out.append({"id": int(r["id"]), "topic": String(r["topic"]), "len": clampi(int(r["len"]), 1, 3),
			"score": clampi(int(r["score"]), 0, 100), "q": clampi(int(r["q"]), 0, 100), "quick": _flag(r.get("quick")),
			"rt": _fnum(r, "rt")})   # 1.8: the channel clock when it was recorded (the editor waits for it)
	return out


const VID_STATES := ["editing", "edited", "uploading", "live", "done"]
# 1.8: sb starter boost; vc the viral chance it was uploaded with; pr_* a
# promotion (pr_t0 its start on the channel clock, pr_v/pr_s/pr_l/pr_p the
# extra views, subscribers, likes and pay it brings, pr_f the share in so
# far, pr_k its size + 1, 0 none; pr_luck), pv its views so far; pr_n
# promotions it has had (seeds the next); ed 1 when an editor made it;
# t_up the channel clock when it went live; pr_a0 its age when promoted
# (where its chart shades the window).
const VID_NUMS := ["work", "left", "age", "views", "likes", "subs", "pot", "rpm", "subs_pot", "likes_pot", "vx", "earned", "mb", "sp_pay", "sp_amt",
	"sb", "vc", "lk", "pr_t0", "pr_v", "pr_s", "pr_l", "pr_p", "pr_f", "pr_k", "pr_luck", "pv", "pr_n", "ed", "t_up", "pr_a0"]
const DEAL_STATES := ["offer", "deal", "up", "ready", "done", "gone"]   # up: its video is uploading


static func _vids_clean(v) -> Array:
	var out: Array = []
	if typeof(v) != TYPE_ARRAY:
		return out
	for r in v:
		if typeof(r) != TYPE_DICTIONARY or typeof(r.get("topic")) != TYPE_STRING or String(r["topic"]) not in Data.VID_TOPICS:
			continue
		if typeof(r.get("state")) != TYPE_STRING or String(r["state"]) not in VID_STATES:
			continue
		if not (_num(r.get("id")) and _num(r.get("len")) and _num(r.get("q"))):
			continue
		var o := {"id": int(r["id"]), "topic": String(r["topic"]), "len": clampi(int(r["len"]), 1, 3), "q": clampi(int(r["q"]), 0, 100),
			"rec_q": clampi(int(_fnum(r, "rec_q", float(r["q"]))), 0, 100), "state": String(r["state"]),
			"title_i": clampi(int(_fnum(r, "title_i")), 0, 2), "thumb_i": clampi(int(_fnum(r, "thumb_i")), 0, 2),
			"title": String(r.get("title", "")) if typeof(r.get("title")) == TYPE_STRING else "",
			"trend": _flag(r.get("trend")), "viral": _flag(r.get("viral")), "sponsor": int(_fnum(r, "sponsor"))}
		for k in VID_NUMS:
			o[k] = _fnum(r, k, 1.0 if k in ["vx", "sb", "lk"] else 0.0)
		o["views"] = minf(float(o["views"]), float(o["pot"]))
		o["sb"] = clampf(float(o["sb"]), 1.0, float(Data.VID_START_BOOST[0]))
		o["pr_f"] = clampf(float(o["pr_f"]), 0.0, 1.0)
		o["pr_k"] = clampi(int(o["pr_k"]), 0, Data.VID_PROMO.size())
		o["vc"] = clampf(float(o["vc"]), 0.0, Data.VID_VIRAL_MAX)
		o["lk"] = clampf(float(o["lk"]), float(Data.VID_LUCK_CLAMP[0]), float(Data.VID_LUCK_CLAMP[1]))
		out.append(o)
	return out


func _vids_saved() -> Array:
	## The videos as saved: every number to six figures (a full list of 100
	## kept the save and backup code four times bigger than it needs).
	var out: Array = []
	for v in videos:
		var c: Dictionary = v.duplicate()
		for k in VID_NUMS:
			if c.has(k):
				c[k] = sig6(float(c[k]))
		out.append(c)
	return out


func _vid_fix_ids() -> void:
	## next_id stays above every id in use (a damaged save can't reuse one).
	var top := 0
	for r in recordings:
		top = maxi(top, int(r["id"]))
	for v in videos:
		top = maxi(top, int(v["id"]))
	channel["next_id"] = maxi(int(channel.get("next_id", 1)), top + 1)


func _vid_done() -> void:
	_save_soon = true
	_mark()
	video_changed.emit()


func _guard_video() -> void:
	## After a recording or an upload, no backup saved before it may come back
	## into this game, so a score or views already given can't be taken again
	## (like a trade).
	if sim_time >= 0.0:
		return
	_guard_load()
	_guard[str(int(started_at)) + "v"] = _guard_tick()
	_guard_write()


# ---- topics and trends ----

static func topic_name(topic: String) -> String:
	return String(Data.VID_TOPIC_NAMES.get(topic, topic))


func trending_topics() -> Array:
	## One or two topics trend each day (seeded by the day, so a restart or a
	## backup can't re-roll them). A strong crypto mood makes Crypto trend.
	# The latest day seen: setting the clock back can't bring back an old trend.
	var day := maxi(_today(), int(channel.get("tday", -1)))
	channel["tday"] = day
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("trend:%d:%d" % [house_seed, day])
	var out: Array = []
	if absf(market_mood() - 50.0) >= Data.VID_TREND_MOOD:
		out.append("crypto")
	var n := 1 + rng.randi_range(0, 1)
	var pool: Array = Data.VID_TOPICS
	var tries := 0
	while out.size() < n and tries < 32:
		tries += 1
		var t: String = pool[rng.randi_range(0, pool.size() - 1)]
		if t not in out:
			out.append(t)
	return out


func is_trending(topic: String) -> bool:
	return topic in trending_topics()


# ---- recording (Camera) ----

func cam_quality(score: int, cam := -1) -> int:
	## A mini-game score as recorded with the webcam and mic (level cam, now
	## when -1): each level closes VID_CAM_STEP of the gap to 100.
	var lv := part_level("cam") if cam < 0 else cam
	var s := clampi(score, 0, 100)
	return clampi(int(floor(float(s) + float(100 - s) * Data.VID_CAM_STEP * float(lv) + 0.0001)), 0, 100)


func rec_slots(storage := -1) -> int:
	## Recordings (and videos not uploaded yet) the PC can hold.
	var lv := part_level("storage") if storage < 0 else storage
	return Data.VID_REC_BASE + Data.VID_REC_PER_LEVEL * lv


func rec_used() -> int:
	var n := recordings.size()
	for v in videos:
		if String(v["state"]) in ["editing", "edited", "uploading"]:
			n += 1
	return n


func rec_room() -> int:
	return maxi(0, rec_slots() - rec_used())


func record_block_reason() -> String:
	if not pc_owned():
		return "Needs a PC"
	if not app_installed("camera"):
		return "Needs the Camera app"
	if rec_room() <= 0:
		return "Storage full. Edit or upload first" if not recordings.is_empty() or app_installed("tube") else "Storage full. Get VidTube to upload"
	return ""


func recording_by_id(id: int) -> Dictionary:
	for r in recordings:
		if int(r["id"]) == id:
			return r
	return {}


func record_video(topic: String, length: int, score) -> bool:
	## A recording from the mini-game (the Camera's rounds, averaged by the
	## page): score is a whole number 0..100, length 1, 2 or 3 rounds.
	if typeof(score) != TYPE_INT or int(score) < 0 or int(score) > 100:
		return false
	if not _rec_ok(topic, length):
		return false
	channel["mg_n"] = int(channel.get("mg_n", 0)) + 1
	channel["mg_sum"] = float(channel.get("mg_sum", 0.0)) + float(score)
	_add_recording(topic, length, int(score), false)
	return true


static func calm_score(score: int) -> int:
	## A round played on Calm counts VID_CALM_SHARE of its score (rounded
	## down): the take, the webcam and the Quick record average all use it.
	return clampi(int(floor(float(clampi(score, 0, 100)) * Data.VID_CALM_SHARE + 0.0001)), 0, 100)


func quick_record_ready() -> bool:
	return int(channel.get("mg_n", 0)) >= Data.VID_QUICK_AFTER


func quick_record_left() -> int:
	## Mini-game recordings still needed before Quick record opens.
	return maxi(0, Data.VID_QUICK_AFTER - int(channel.get("mg_n", 0)))


func mini_game_avg() -> float:
	var n := int(channel.get("mg_n", 0))
	return float(channel.get("mg_sum", 0.0)) / float(n) if n > 0 else 0.0


func quick_record_score() -> int:
	## Your average mini-game score less a tenth (rounded down: never above
	## the average), before the webcam.
	return clampi(int(floor(mini_game_avg() * Data.VID_QUICK_SHARE + 0.0001)), 0, 100)


func quick_record(topic: String, length: int) -> bool:
	## Owner: after VID_QUICK_AFTER recordings, record without the mini-game.
	if not quick_record_ready() or not _rec_ok(topic, length):
		return false
	_add_recording(topic, length, quick_record_score(), true)
	return true


func _rec_ok(topic: String, length: int) -> bool:
	return topic in Data.VID_TOPICS and length >= 1 and length <= 3 and record_block_reason() == ""


func _add_recording(topic: String, length: int, score: int, quick: bool) -> void:
	var id := int(channel.get("next_id", 1))
	channel["next_id"] = id + 1
	recordings.append({"id": id, "topic": topic, "len": length, "score": score, "q": cam_quality(score), "quick": quick, "rt": float(channel.get("t", 0.0))})
	channel["recorded"] = int(channel.get("recorded", 0)) + 1
	_task_progress("record", 1.0)
	_guard_video()
	GameLog.info("video", "Recorded %s %s, score %d%s" % [topic, String(Data.VID_LENGTHS[length - 1]["name"]), score, " (quick)" if quick else ""])
	_vid_done()


# ---- a take kept on quit (E3) ----
# The Camera window keeps the take under way here once a round has begun
# (the score so far, rounds not played as 0). Every save writes it, so a
# quit, a phone killed while paused, or a crash keeps the take: the next
# load records it. The window clears it when the take ends or is left
# (it records the take itself then), so a take is never recorded twice.

signal leaving   # the app is pausing or closing: emitted just before that save


func set_pending_take(topic: String, length: int, score: int) -> void:
	if topic not in Data.VID_TOPICS or length < 1 or length > 3:
		return
	# Saved within a second (the Camera calls this only when the take's
	# score changes), so a hard kill with no pause first keeps the take as
	# it was, never an older, better score.
	_save_soon = true
	channel["take"] = {"topic": topic, "len": length, "score": clampi(score, 0, 100)}


func clear_pending_take() -> void:
	channel["take"] = {}


func pending_take() -> Dictionary:
	return channel.get("take", {})


func _keep_pending_take() -> void:
	## On load: a take left by a quit becomes a recording (if there is room).
	var tk: Dictionary = channel.get("take", {})
	channel["take"] = {}
	if tk.is_empty() or record_block_reason() != "":
		return
	GameLog.info("video", "A take left by a quit is kept")
	record_video(String(tk["topic"]), int(tk["len"]), int(tk["score"]))


func delete_recording(id: int) -> bool:
	## Frees its storage (the recording is gone).
	var r := recording_by_id(id)
	if r.is_empty():
		return false
	recordings.erase(r)
	# E4: a deleted recording un-counts (Record medals and goals), so record
	# and delete can't farm them. The mini-game average keeps it (deleting a
	# bad take never cleans the Quick record score).
	channel["recorded"] = maxi(0, int(channel.get("recorded", 0)) - 1)
	_task_undo("record")
	_vid_done()
	return true


# ---- editing (Video Editor) ----

func skill_level(xp := -1.0) -> int:
	var x := float(channel.get("xp", 0.0)) if xp < 0.0 else xp
	return clampi(1 + int(floor(sqrt(maxf(0.0, x) / Data.VID_XP_K) + 0.000001)), 1, Data.VID_SKILL_MAX)


static func skill_xp_for(lv: int) -> float:
	## Editing points needed in all for level lv.
	return Data.VID_XP_K * pow(float(maxi(0, lv - 1)), 2.0)


func skill_progress() -> float:
	## 0..1 towards the next level (1 at the top).
	var lv := skill_level()
	if lv >= Data.VID_SKILL_MAX:
		return 1.0
	var a := skill_xp_for(lv)
	return clampf((float(channel.get("xp", 0.0)) - a) / (skill_xp_for(lv + 1) - a), 0.0, 1.0)


func skill_effects(lv := -1) -> Array:
	## The editing effects unlocked at this skill level: [{level, name, pts}].
	var l := skill_level() if lv < 0 else lv
	var out: Array = []
	for e in Data.VID_EFFECTS:
		if int(e["level"]) <= l:
			out.append(e)
	return out


func next_effect() -> Dictionary:
	for e in Data.VID_EFFECTS:
		if int(e["level"]) > skill_level():
			return e
	return {}


func final_quality(rec_q: int, lv := -1) -> int:
	## A recording's quality after an edit at skill level lv (now when -1):
	## the skill closes up to VID_SKILL_GAP of the gap to 100, effects add
	## their points. 0..100.
	var l := skill_level() if lv < 0 else lv
	var q := float(clampi(rec_q, 0, 100))
	q += (100.0 - q) * Data.VID_SKILL_GAP * float(l - 1) / float(Data.VID_SKILL_MAX - 1)
	for e in skill_effects(l):
		q += float(e["pts"])
	return clampi(int(floor(q + 0.0001)), 0, 100)


func edit_slots(ram := -1) -> int:
	var lv := part_level("ram") if ram < 0 else ram
	return 1 + lv


func editing_count() -> int:
	var n := 0
	for v in videos:
		if String(v["state"]) == "editing":
			n += 1
	return n


func edit_speed() -> float:
	## How fast edits run: processor and graphics cards help, a hot PC slows it.
	return edit_speed_cool() * ((1.0 - Data.HOT_SLOW) if pc_hot() else 1.0)


func edit_speed_cool() -> float:
	return 1.0 + Data.VID_EDIT_CPU * float(part_level("cpu")) + Data.VID_EDIT_GPU * float(mini(part_level("gpu"), Data.VID_EDIT_GPU_MAX))


static func edit_base_s(length: int) -> float:
	return float(Data.VID_LENGTHS[clampi(length, 1, 3) - 1]["edit_min"]) * 60.0


func edit_secs(rec_id: int) -> float:
	## How long editing this recording would take now (paid time).
	var r := recording_by_id(rec_id)
	if r.is_empty():
		return 0.0
	return edit_base_s(int(r["len"])) / edit_speed()


func edit_block_reason(rec_id: int) -> String:
	if not app_installed("editor"):
		return "Needs the Video Editor app"
	if recording_by_id(rec_id).is_empty():
		return "No such recording"
	if editing_count() >= edit_slots():
		return "Editing %d at once. More memory edits more" % edit_slots() if edit_slots() > 1 else "Already editing one. More memory edits more"
	return ""


func edit_video(rec_id: int) -> bool:
	## Starts an edit (a timed job on paid time). The final quality is fixed
	## now, from the recording and today's skill and effects.
	if edit_block_reason(rec_id) != "":
		return false
	var r := recording_by_id(rec_id)
	_start_edit(r, final_quality(int(r["q"])), false)
	_vid_done()
	return true


func _start_edit(r: Dictionary, q: int, by_editor: bool) -> void:
	recordings.erase(r)
	var base := edit_base_s(int(r["len"]))
	var v := {"id": int(r["id"]), "topic": String(r["topic"]), "len": int(r["len"]), "rec_q": int(r["q"]), "q": q,
		"state": "editing", "work": base, "left": base, "title_i": 0, "thumb_i": 0, "title": "", "trend": false, "viral": false, "sponsor": 0}
	for k in VID_NUMS:
		if not v.has(k):
			v[k] = 1.0 if k in ["vx", "sb", "lk"] else 0.0
	v["ed"] = 1.0 if by_editor else 0.0
	videos.append(v)
	GameLog.info("video", "Editing video %d (%s)%s" % [int(r["id"]), clock(base / edit_speed()), " by your editor" if by_editor else ""])


func video_by_id(id: int) -> Dictionary:
	for v in videos:
		if int(v["id"]) == id:
			return v
	return {}


func edit_progress(id: int) -> float:
	## 0..1 while editing; 1 once edited; -1 when it isn't an edit.
	var v := video_by_id(id)
	if v.is_empty():
		return -1.0
	if String(v["state"]) != "editing":
		return 1.0
	return clampf(1.0 - float(v["left"]) / maxf(1.0, float(v["work"])), 0.0, 1.0)


func edit_left_s(id: int) -> float:
	var v := video_by_id(id)
	if v.is_empty() or String(v["state"]) != "editing":
		return 0.0
	return float(v["left"]) / (edit_speed() * (editor_speed() if float(v.get("ed", 0.0)) > 0.0 else 1.0))


func edit_free_in_s() -> float:
	## Paid seconds until an edit slot frees (0 when one is free now): the
	## soonest edit to finish (Camera's "the editor is busy", 1.9.2).
	if editing_count() < edit_slots():
		return 0.0
	var best := INF
	for v in videos:
		if String(v["state"]) == "editing":
			best = minf(best, edit_left_s(int(v["id"])))
	return best if is_finite(best) else 0.0


func _edit_done(v: Dictionary) -> void:
	v["state"] = "edited"
	v["left"] = 0.0
	if float(v.get("ed", 0.0)) > 0.0:
		# An editor's edit: no skill for you, and not one of your edits (medals,
		# goals). It counts for the editor goal (pt3 E: hiring and letting go
		# at once won it free; now it needs an edit they finished and were paid for).
		channel["hired"] = int(channel.get("hired", 0)) + 1
		return
	var before := skill_level()
	channel["xp"] = float(channel.get("xp", 0.0)) + Data.VID_XP_ROUND * float(v["len"])
	channel["edited"] = int(channel.get("edited", 0)) + 1
	_task_progress("edit", 1.0)
	if skill_level() > before:
		GameLog.info("video", "Editing skill now level %d" % skill_level())


# ---- uploading (VidTube) ----

func _title_picks(id: int) -> Array:
	## The three title choices a video offers (indexes into its topic's list).
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("title:%d:%d" % [house_seed, id])
	var idx := [0, 1, 2, 3, 4, 5]
	for i in range(idx.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = idx[i]
		idx[i] = idx[j]
		idx[j] = t
	return idx.slice(0, 3)


func title_options(id: int) -> Array:
	## Three made-up titles for this video (from its topic).
	var v := video_by_id(id)
	if v.is_empty():
		return []
	var list: Array = Data.VID_TITLES[String(v["topic"])]
	var out: Array = []
	for i in _title_picks(id):
		out.append(String(list[i][0]))
	return out


func _vid_perm(id: int, what: String) -> Array:
	## A seeded order of 0, 1, 2 for this video (its id, topic and length),
	## so no option slot is always best (owner, 1.8).
	var v := video_by_id(id)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:%d:%d:%s:%d" % [what, house_seed, id, String(v.get("topic", "")), int(v.get("len", 1))])
	var idx := [0, 1, 2]
	for i in range(2, 0, -1):
		var j := rng.randi_range(0, i)
		var t = idx[i]
		idx[i] = idx[j]
		idx[j] = t
	return idx


func thumb_order(id: int) -> Array:
	## The thumbnail styles (Data.VID_THUMBS indexes) in the order this
	## video shows them.
	return _vid_perm(id, "torder")


func _catchy(id: int) -> int:
	## The title choice that pulls more on a day its topic trends: the
	## catchiest of the three (Data.VID_TITLES' number), -1 if none is.
	var v := video_by_id(id)
	if v.is_empty():
		return -1
	var list: Array = Data.VID_TITLES[String(v["topic"])]
	var best := -1
	var hi := 1.05
	var picks := _title_picks(id)
	for i in 3:
		var f := float(list[picks[i]][1])
		if f > hi:
			hi = f
			best = i
	return best


func title_fit(id: int, i: int) -> float:
	## How well title choice i pulls views (and pay) for this video: one of
	## Data.VID_TITLE_FITS in a seeded order. On a day the topic trends, the
	## catchiest title pulls VID_TREND_TITLE more.
	var v := video_by_id(id)
	if v.is_empty() or i < 0 or i > 2:
		return 1.0
	var f := float(Data.VID_TITLE_FITS[_vid_perm(id, "tfit")[i]])
	if i == _catchy(id) and is_trending(String(v["topic"])):
		f *= Data.VID_TREND_TITLE
	return f


func thumb_fit(id: int, style: int) -> float:
	## How well thumbnail style `style` (Data.VID_THUMBS) suits this video.
	if video_by_id(id).is_empty() or style < 0 or style > 2:
		return 1.0
	return float(Data.VID_THUMB_FITS[_vid_perm(id, "hfit")[style]])


func combo_pair(id: int) -> Array:
	## [title_i, style] of the pair that suits each other.
	var c := _vid_perm(id, "combo")
	return [int(c[0]), int(c[1])]


func combo_fit(id: int, title_i: int, style: int) -> float:
	## One seeded title and thumbnail pair suits each other: VID_COMBO_X.
	var c := combo_pair(id)
	return Data.VID_COMBO_X if title_i == int(c[0]) and style == int(c[1]) else 1.0


func pick_fit(id: int, title_i: int, style: int) -> float:
	return title_fit(id, title_i) * thumb_fit(id, style) * combo_fit(id, title_i, style)


func title_best(id: int, title_i: int, style: int) -> bool:
	## No other title gets more views with this thumbnail (the suited pair
	## counted), so "could fit better" always means another title would do
	## better here, and the best pick always earns the title's viral share.
	for t in 3:
		if pick_fit(id, t, style) > pick_fit(id, title_i, style) + 1e-9:
			return false
	return true


func thumb_best(id: int, title_i: int, style: int) -> bool:
	## The same for the thumbnail, with this title.
	for h in 3:
		if pick_fit(id, title_i, h) > pick_fit(id, title_i, style) + 1e-9:
			return false
	return true


func best_pick(id: int) -> Array:
	## [title_i, style] with the most views (the robot's careful pick).
	var best := [0, 0]
	var hi := -1.0
	for t in 3:
		for h in 3:
			var f := pick_fit(id, t, h)
			if f > hi + 1e-9:
				hi = f
				best = [t, h]
	return best


func upload_block_reason(id: int) -> String:
	if not app_installed("tube"):
		return "Needs the %s app" % Data.TUBE_NAME
	var v := video_by_id(id)
	if v.is_empty():
		return "No such video"
	match String(v["state"]):
		"editing":
			return "Still editing"
		"uploading":
			return "Uploading"
		"live", "done":
			return "Already uploaded"
	return ""


static func upload_mb(length: int) -> float:
	return float(Data.VID_LENGTHS[clampi(length, 1, 3) - 1]["mb"])


func upload_mbps() -> float:
	## A video's upload speed: the internet's, never under VID_UP_MIN_MBPS
	## (1.8: on Dial-up a Normal video took 4 hours, one at a time, so a new
	## channel's videos sat uploading for days).
	return maxf(net_mbps(), Data.VID_UP_MIN_MBPS)


func upload_secs(id: int) -> float:
	## How long the upload takes at today's internet speed.
	var v := video_by_id(id)
	if v.is_empty():
		return 0.0
	return upload_mb(int(v["len"])) * 8.0 / upload_mbps()


func upload_progress(id: int) -> float:
	var v := video_by_id(id)
	if v.is_empty():
		return -1.0
	match String(v["state"]):
		"uploading":
			return clampf(1.0 - float(v["left"]) / maxf(0.001, float(v["mb"])), 0.0, 1.0)
		"live", "done":
			return 1.0
	return 0.0


func upload_left_s(id: int) -> float:
	## Seconds of paid time left, counting the uploads ahead of it (one at a time).
	var mb := 0.0
	for v in videos:
		if String(v["state"]) == "uploading":
			mb += float(v["left"])
			if int(v["id"]) == id:
				return mb * 8.0 / upload_mbps()
	return 0.0


func monetised() -> bool:
	return float(channel.get("subs", 0.0)) >= Data.VID_PAY_SUBS_MIN


func subs_factor(subs := -1.0) -> float:
	## Pay grows a little with the channel: 1 + VID_PAY_SUBS x log10(subs / 1,000).
	var s := float(channel.get("subs", 0.0)) if subs < 0.0 else subs
	return 1.0 + Data.VID_PAY_SUBS * log(maxf(1.0, s / 1000.0)) / log(10.0)


func _paid_day() -> int:
	## The day of paid time we are in (channel.t, which only play and the
	## away pay move): the upload limit's "day" (E2).
	return int(floor(float(channel.get("t", 0.0)) / Data.VID_DAY_S))


func uploads_today() -> int:
	## Uploads in this day of paid time (E2: a day is VID_DAY_S of channel.t,
	## never the calendar, so a clock set forward or back moves nothing).
	return int(channel.get("up_n", 0)) if int(channel.get("up_pday", -1)) == _paid_day() else 0


func upload_soft(n := -1) -> float:
	## The day's soft limit: the first VID_FULL_DAY uploads get their full
	## views and pay, the nth (VID_FULL_DAY / n)^2 of them (n = the next upload
	## when -1), so a day's videos add up to at most about twice VID_FULL_DAY
	## full ones however many are made.
	var k := uploads_today() + 1 if n < 0 else n
	return minf(1.0, pow(float(Data.VID_FULL_DAY) / float(maxi(1, k)), 2.0))


func video_views_pay_h() -> float:
	## What the videos out now would pay an hour from their views (as if the
	## channel had VID_PAY_SUBS_MIN subscribers). Uploads count as just
	## live, so a batch uploaded at once can't all see the same low share.
	var h := 0.0
	for v in videos:
		var st := String(v["state"])
		if st == "live" or st == "uploading":
			var age := maxf(0.0, float(v["age"])) if st == "live" else 0.0
			# (1.8: the limit keeps the one-day curve, so a fresh upload's quick
			# first hours don't hold back the next one uploaded with it.)
			h += float(v["pot"]) * exp(-age / Data.VID_TAU) / Data.VID_TAU * 3600.0 * float(v["rpm"]) / 1000.0
	return h   # 1.8 play test: a promotion's ad pay is its price coming back, outside the share limit


func video_sponsor_h() -> float:
	## Sponsor pay counted as a rate for the share limit (E1): each deal's pay
	## spread over its video's view curve (paid at once, counted like views).
	var h := 0.0
	for v in videos:
		var st := String(v["state"])
		if (st == "live" or st == "uploading") and float(v.get("sp_amt", 0.0)) > 0.0:
			var age := maxf(0.0, float(v["age"])) if st == "live" else 0.0
			h += float(v["sp_amt"]) * exp(-age / Data.VID_TAU) / Data.VID_TAU * 3600.0
	return h


func video_share() -> float:
	## All video money an hour as a share of reward income (E1): views,
	## sponsors (spread as above) and merch before the limit.
	return (video_views_pay_h() + video_sponsor_h() + _merch_full_h()) / maxf(1.0, reward_income())


func video_rate_soft() -> float:
	## The second soft limit: 1 while video money (views, sponsors and merch)
	## is at most VID_SOFT_SHARE of reward income an hour, (VID_SOFT_SHARE /
	## share)^2 above it. New uploads' views pay and sponsor pay, and merch
	## now, all shrink by it.
	var share := video_share()
	return 1.0 if share <= Data.VID_SOFT_SHARE else pow(Data.VID_SOFT_SHARE / share, 2.0)


static func sponsor_fit(length: int, q: int) -> float:
	## The share of a deal's offer a video earns (E1): the offer is what a
	## good Long video earns (quality VID_SPONSOR_GOOD or more); shorter or
	## weaker ones get less, a score-0 Short a tenth.
	var lv: Dictionary = Data.VID_LENGTHS[clampi(length, 1, 3) - 1]
	var qf := minf(1.0, pow(float(clampi(q, 0, 100)) / Data.VID_SPONSOR_GOOD, 2.0))
	return float(lv["sponsor"]) * (Data.VID_SPONSOR_FLOOR + (1.0 - Data.VID_SPONSOR_FLOOR) * qf)


func _sponsor_for(v: Dictionary) -> Dictionary:
	## The accepted deal this video would carry ({} if none): its topic, at
	## least its length and quality, the one due soonest.
	var best := {}
	for sp in channel.get("sponsors", []):
		if String(sp.get("state", "")) == "deal" and deal_fits(sp, v) and (best.is_empty() or float(sp["ends"]) < float(best["ends"])):
			best = sp
	return best


static func deal_fits(sp: Dictionary, v: Dictionary) -> bool:
	## Whether a video meets a deal: its topic, at least its length and quality.
	return String(sp["topic"]) == String(v["topic"]) and int(v["len"]) >= int(sp.get("len", 1)) and int(v["q"]) >= int(sp.get("q", 0))


# ---- viral chance (1.8, Part 2b) ----

func streak_days() -> int:
	## Upload days in a row (days of paid time), counting today or yesterday.
	var d := int(channel.get("st_day", -1))
	if d < 0:
		return 0
	var gap := _paid_day() - d
	return int(channel.get("st_n", 0)) if gap <= 1 or (gap == 2 and grace_ready()) else 0


func grace_ready() -> bool:
	## C6: one missed day does not break the posting streak, once a week. The
	## day the grace was last used (channel st_g, in paid days) must be
	## Data.VID_GRACE_EVERY days back; a new channel has its grace.
	var g := int(channel.get("st_g", -1))
	return g < 0 or _paid_day() - g >= Data.VID_GRACE_EVERY


func grace_back_days() -> int:
	## Paid days until the grace day is back (0 when it is ready).
	var g := int(channel.get("st_g", -1))
	return 0 if g < 0 else maxi(0, Data.VID_GRACE_EVERY - (_paid_day() - g))


func promo_running() -> bool:
	for v in videos:
		if _promo_on(v):
			return true
	return false


func viral_parts(id: int, title_i: int, thumb_i: int) -> Array:
	## What feeds this upload's viral chance: [{key, text, pts (its share
	## now), max (its most), hint (how to get it)}], in the order shown.
	var v := video_by_id(id)
	if v.is_empty():
		return []
	var P: Dictionary = Data.VID_VIRAL_PTS
	var out: Array = []
	var q := float(v["q"])
	var qs := clampf((q - float(Data.VID_VIRAL_Q[0])) / (float(Data.VID_VIRAL_Q[1]) - float(Data.VID_VIRAL_Q[0])), 0.0, 1.0)
	out.append({"key": "quality", "text": "Take quality %d" % int(q), "pts": float(P["quality"]) * qs, "max": float(P["quality"]), "hint": "A better take and edit"})
	var topic := String(v["topic"])
	out.append({"key": "trend", "text": "%s trending today" % topic_name(topic) if is_trending(topic) else "Topic not trending", "pts": float(P["trend"]) if is_trending(topic) else 0.0, "max": float(P["trend"]), "hint": "Record a trending topic"})
	var tbest := title_best(id, title_i, thumb_i)
	var hbest := thumb_best(id, title_i, thumb_i)
	out.append({"key": "title", "text": "Title fits the topic" if tbest else "Title could fit better", "pts": float(P["title"]) if tbest else 0.0, "max": float(P["title"]), "hint": "Try another title"})
	out.append({"key": "thumb", "text": "Thumbnail fits" if hbest else "Thumbnail could fit better", "pts": float(P["thumb"]) if hbest else 0.0, "max": float(P["thumb"]), "hint": "Try another thumbnail"})
	var want := int(Data.VID_TOPIC_LEN.get(topic, 2))
	var len_ok := int(v["len"]) == want
	out.append({"key": "length", "text": "%s suits %s" % [String(Data.VID_LENGTHS[want - 1]["name"]), topic_name(topic)] if len_ok else "%s suits %s best" % [String(Data.VID_LENGTHS[want - 1]["name"]), topic_name(topic)],
		"pts": float(P["length"]) if len_ok else 0.0, "max": float(P["length"]), "hint": "Record it %s" % String(Data.VID_LENGTHS[want - 1]["name"]).to_lower()})
	# The streak this upload would make (today's upload counts).
	var st := streak_days()
	if int(channel.get("st_day", -1)) != _paid_day():
		st += 1
	var sts := clampf(float(st - 1) / float(Data.VID_VIRAL_STREAK - 1), 0.0, 1.0) if Data.VID_VIRAL_STREAK > 1 else 1.0
	out.append({"key": "streak", "text": "Posting streak: %d play day%s" % [st, "" if st == 1 else "s"], "pts": float(P["streak"]) * sts, "max": float(P["streak"]), "hint": "Upload every play day"})
	var pr := promo_running()
	out.append({"key": "promo", "text": "A promotion is running" if pr else "No promotion running", "pts": float(P["promo"]) if pr else 0.0, "max": float(P["promo"]), "hint": "Promote a video in Studio"})
	var subs := float(channel.get("subs", 0.0))
	var sm := 1.0 if subs < float(Data.VID_VIRAL_SMALL[0]) else (0.5 if subs < float(Data.VID_VIRAL_SMALL[1]) else 0.0)
	out.append({"key": "small", "text": "Small channel lift" if sm > 0.0 else "Big channel: no lift", "pts": float(P["small"]) * sm, "max": float(P["small"]), "hint": "New channels get a small lift"})
	return out


func viral_chance(id: int, title_i: int, thumb_i: int) -> float:
	## The chance this upload goes viral (0..VID_VIRAL_MAX): what the upload
	## screen shows and what the roll uses.
	if video_by_id(id).is_empty():
		return 0.0
	var c := Data.VID_VIRAL_BASE
	for p in viral_parts(id, title_i, thumb_i):
		c += float(p["pts"])
	return clampf(c, 0.0, Data.VID_VIRAL_MAX)


func _viral_x(id: int, chance: float) -> float:
	## The viral roll, seeded by the game and the video's id: a restored backup
	## or a second upload of the same video gets the same answer.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("viral:%d:%d" % [int(started_at), id])
	var hit := rng.randf() < chance
	var x := lerpf(float(Data.VID_VIRAL_X[0]), float(Data.VID_VIRAL_X[1]), rng.randf())
	return x if hit else 1.0


func starter_boost() -> float:
	## The starter boost the next upload gets (1 = none): once per save.
	var n := int(channel.get("boost_n", 0))
	return float(Data.VID_START_BOOST[n]) if n < Data.VID_START_BOOST.size() else 1.0


func video_luck(id: int) -> float:
	## The video's seeded luck (1.11.4): one roll a video, fixed by the game
	## and its id (a restored backup, another title or a second look can't
	## re-roll it). Log-normal around 1 (Data.VID_LUCK_SD), clamped.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("luck:%d:%d" % [int(started_at), id])
	return clampf(exp(rng.randfn(0.0, Data.VID_LUCK_SD)), float(Data.VID_LUCK_CLAMP[0]), float(Data.VID_LUCK_CLAMP[1]))


static func luck_range() -> Array:
	## The middle of the luck the upload screen shows as a range: [low, high].
	return [maxf(float(Data.VID_LUCK_CLAMP[0]), exp(-Data.VID_RANGE_Z * Data.VID_LUCK_SD)),
		minf(float(Data.VID_LUCK_CLAMP[1]), exp(Data.VID_RANGE_Z * Data.VID_LUCK_SD))]


static func thumb_style(style: int) -> Dictionary:
	return Data.VID_THUMB_STYLE[clampi(style, 0, Data.VID_THUMB_STYLE.size() - 1)]


static func views_pay_h(views: float, length: int) -> float:
	## Hours of reward income these views pay (1.11.4: pay is for views only,
	## so equal views pay the same whatever the subscribers): VID_RPM_H a
	## 1,000 views x the length's rpm, bending towards VID_PAY_CAP_H x that
	## rpm, then a slow tail (VID_PAY_TAIL x ln) so more views, a better
	## video or a viral hit still pay a little more.
	var r := float(Data.VID_LENGTHS[clampi(length, 1, 3) - 1]["rpm"])
	var raw := maxf(0.0, views) / 1000.0 * Data.VID_RPM_H * r
	var cap := Data.VID_PAY_CAP_H * r
	return raw / sqrt(1.0 + pow(raw / cap, 2.0)) * (1.0 + Data.VID_PAY_TAIL * log(1.0 + raw / cap))


func views_pay(views: float, length: int, soft := -1.0) -> float:
	## What these views pay in all today (soft: the share limit,
	## video_rate_soft, -1 for today's; the day's upload limit is already in
	## the views). The one formula the preview, the upload and the tests use.
	var sf := video_rate_soft() if soft < 0.0 else soft
	return safe_money(reward_income() * views_pay_h(views, length) * sf)


func upload_pay(views: float, length: int, day_soft: float, rate_soft: float) -> float:
	## What an upload's views pay (1.11.4): views_pay of the views before the
	## day's upload limit, times both limits. Below the bend this is just
	## views_pay of the views (the limit cut the views already); past it the
	## limit cuts pay as much as views, so ten uploads a day never pay ten
	## big videos. Same conditions (the same upload of the day, the same
	## share), equal views pay the same, whatever the subscribers.
	var d := clampf(day_soft, 1.0e-6, 1.0)
	return views_pay(views / d, length, d * rate_soft)


func _reach(subs: float) -> float:
	## Views a video reaches from the channel (before quality and choices).
	return Data.VID_BASE_VIEWS + maxf(0.0, subs * Data.VID_VIEWS_PER_SUB / (1.0 + subs / Data.VID_SUB_SAT))


func upload_preview(id: int, title_i: int, thumb_i: int) -> Dictionary:
	## What an upload with these choices would get, as upload_video fixes it
	## (1.11.4): {views (the middle estimate, luck 1, no viral hit, with the
	## starter boost), lo and hi (the range shown, Game.luck_range()), pay
	## (what the middle estimate pays), pay_lo, pay_hi, rpm (pay per 1,000
	## views at the middle), subs (new subscribers, middle), paid (always:
	## views pay from the first), trend, soft (both soft limits together, 1 =
	## full), sponsor (a deal's pay), viral (the chance), boost (the starter
	## boost on the views, 1 = none), fit (title x thumbnail x pair), style
	## (the thumbnail style's views factor)}.
	var v := video_by_id(id)
	if v.is_empty():
		return {}
	var lv: Dictionary = Data.VID_LENGTHS[int(v["len"]) - 1]
	var qf := float(v["q"]) / 100.0
	var subs := float(channel.get("subs", 0.0))
	var trend := is_trending(String(v["topic"]))
	var pf := pick_fit(id, title_i, thumb_i)
	var st := thumb_style(thumb_i)
	var fit := pf * float(st["views"]) * (Data.VID_TREND_X if trend else 1.0)
	var soft := upload_soft()
	var rate_soft := video_rate_soft()
	# 1.8.1: the starter boost lifts the base views only (not the subscribers'
	# share), so it is the whole boost on a new channel and next to none on a big one.
	var reach := _reach(subs)
	var boost := 1.0 + (starter_boost() - 1.0) * Data.VID_BASE_VIEWS / reach
	var views := reach * (0.3 + 0.7 * qf * qf) * float(lv["views"]) * fit * soft * boost
	var lr := luck_range()
	var sf := soft * rate_soft   # both limits together (sponsor pay, the "soft" shown)
	# The views already carry the day's limit: upload_pay counts it once (1.11.4 review).
	var pay := upload_pay(views, int(v["len"]), soft, rate_soft)
	var sub_rate := (float(Data.VID_SUB_RATE[0]) + float(Data.VID_SUB_RATE[1]) * qf * qf) * float(st["subs"])
	# An accepted deal it meets: its offer x how good the video is x both soft limits.
	var sp := _sponsor_for(v)
	var sp_pay := 0.0 if sp.is_empty() else safe_money(float(sp["pay"]) * sponsor_fit(int(v["len"]), int(v["q"])) * sf)
	return {"views": views, "lo": views * float(lr[0]), "hi": views * float(lr[1]),
		"pay": pay, "pay_lo": upload_pay(views * float(lr[0]), int(v["len"]), soft, rate_soft), "pay_hi": upload_pay(views * float(lr[1]), int(v["len"]), soft, rate_soft),
		"rpm": pay / maxf(1.0, views) * 1000.0, "subs": views * sub_rate, "paid": true, "trend": trend, "soft": sf, "day_soft": soft, "pay_soft": rate_soft,
		"sponsor": sp_pay, "viral": viral_chance(id, title_i, thumb_i), "boost": boost, "fit": pf, "style": float(st["views"])}


func upload_choices(id: int, title_i: int, thumb_i: int) -> Dictionary:
	## Each upload option's likely views (1.11.4, the upload screen): titles
	## with today's thumbnail, thumbnails with today's title. {titles: [{lo,
	## hi, views, best}], thumbs: [... by style, with subs]}. best: the most
	## expected views in its row (ties all say so), as the screen marks it.
	var out := {"titles": [], "thumbs": []}
	if video_by_id(id).is_empty():
		return out
	var tb := -1.0
	for t in 3:
		var p := upload_preview(id, t, thumb_i)
		out["titles"].append({"lo": float(p["lo"]), "hi": float(p["hi"]), "views": float(p["views"])})
		tb = maxf(tb, float(p["views"]))
	for t in out["titles"]:
		t["best"] = float(t["views"]) >= tb - 1e-6
	var hb := -1.0
	for h in 3:
		var p := upload_preview(id, title_i, h)
		out["thumbs"].append({"lo": float(p["lo"]), "hi": float(p["hi"]), "views": float(p["views"]), "subs": float(p["subs"])})
		hb = maxf(hb, float(p["views"]))
	for h in out["thumbs"]:
		h["best"] = float(h["views"]) >= hb - 1e-6
	return out


func best_reach(id: int) -> Array:
	## The title and thumbnail style with the most expected views: [title, style].
	var best := [0, 0]
	var hi := -1.0
	if video_by_id(id).is_empty():
		return best
	for t in 3:
		for h in 3:
			var vw := float(upload_preview(id, t, h)["views"])
			if vw > hi + 1e-6:
				hi = vw
				best = [t, h]
	return best


func upload_video(id: int, title_i: int, thumb_i: int) -> bool:
	## Starts the upload (internet speed, one at a time). Views, pay per 1,000
	## views and the viral roll are fixed now (upload_preview shows them).
	## thumb_i is the style (Data.VID_THUMBS), whatever order it was shown in.
	if upload_block_reason(id) != "" or title_i < 0 or title_i > 2 or thumb_i < 0 or thumb_i > 2:
		return false
	var v := video_by_id(id)
	var pre := upload_preview(id, title_i, thumb_i)
	_guard_video()   # its views are fixed now: no going back to try another title or thumbnail
	var pd := _paid_day()
	if pd != int(channel.get("up_pday", -1)):
		channel["up_pday"] = pd
		channel["up_n"] = 0
	channel["up_n"] = int(channel.get("up_n", 0)) + 1
	# The posting streak (days of paid time in a row with an upload).
	var sd := int(channel.get("st_day", -1))
	if sd != pd:
		if sd >= 0 and sd == pd - 2 and grace_ready():
			channel["st_g"] = pd   # C6: one missed day, the streak holds; the grace is used up for a week
			channel["st_n"] = int(channel.get("st_n", 0)) + 1
		else:
			channel["st_n"] = int(channel.get("st_n", 0)) + 1 if sd == pd - 1 and sd >= 0 else 1
		channel["st_day"] = pd
		channel["st_best"] = maxi(int(channel.get("st_best", 0)), int(channel["st_n"]))
	var qf := float(v["q"]) / 100.0
	var boost := float(pre["boost"])
	if starter_boost() > 1.0:
		channel["boost_n"] = int(channel.get("boost_n", 0)) + 1   # counted now: queued uploads each take the next
	var vx := _viral_x(id, float(pre["viral"]))
	var lk := video_luck(id)
	v["state"] = "uploading"
	v["title_i"] = title_i
	v["thumb_i"] = thumb_i
	v["title"] = String(title_options(id)[title_i])
	v["trend"] = bool(pre["trend"])
	v["vx"] = vx
	v["viral"] = vx > 1.0
	v["vc"] = float(pre["viral"])
	v["sb"] = boost
	v["lk"] = lk
	v["pot"] = float(pre["views"]) * lk * vx
	# 1.11.4: pay is for views only: these views at today's rate and soft
	# limits (equal views, equal pay), kept as its pay per 1,000 views.
	v["rpm"] = upload_pay(float(v["pot"]), int(v["len"]), float(pre["day_soft"]), float(pre["pay_soft"])) / maxf(1.0, float(v["pot"])) * 1000.0
	v["subs_pot"] = float(v["pot"]) * (float(Data.VID_SUB_RATE[0]) + float(Data.VID_SUB_RATE[1]) * qf * qf) * float(thumb_style(thumb_i)["subs"])
	v["likes_pot"] = float(v["pot"]) * (float(Data.VID_LIKE_RATE[0]) + float(Data.VID_LIKE_RATE[1]) * qf)
	v["mb"] = upload_mb(int(v["len"]))
	v["left"] = float(v["mb"])
	# An accepted deal it meets rides on it: claimable in Mail once it is
	# live, at what the preview said (E1: quality and the soft limits).
	var sp := _sponsor_for(v)
	if not sp.is_empty():
		v["sponsor"] = int(sp["id"])
		v["sp_pay"] = float(pre["sponsor"])
		v["sp_amt"] = float(pre["sponsor"])
		sp["state"] = "up"   # on its way up (saved as a deal; see _chan_clean)
		sp["vid"] = id
	_last_buy_at = now()
	_unlock_bought()
	GameLog.info("video", "Uploading video %d, %s" % [id, clock(upload_secs(id))])
	_vid_done()
	return true


func _upload_done(v: Dictionary) -> void:
	v["state"] = "live"
	v["left"] = 0.0
	v["age"] = 0.0
	v["t_up"] = float(channel.get("t", 0.0))
	channel["uploaded"] = int(channel.get("uploaded", 0)) + 1
	_task_progress("upload", 1.0)
	var sp := float(v.get("sp_pay", 0.0))
	if sp > 0.0:
		# 1.8 (owner): the deal's pay waits in Mail to be claimed.
		v["sp_pay"] = 0.0
		var rec := _sponsor(int(v.get("sponsor", 0)))
		if rec.is_empty():
			# An upload started before 1.8 (its offer went when it started).
			var nid := int(channel.get("next_id", 1))
			channel["next_id"] = nid + 1
			rec = {"id": nid, "topic": String(v["topic"]), "from": "A sponsor", "pay": sp, "ends": 0.0, "accepted": true, "state": "ready", "len": 1, "q": 0, "got": 0.0, "vid": int(v["id"])}
			channel["sponsors"].append(rec)
			v["sponsor"] = nid
		rec["state"] = "ready"
		rec["got"] = sp
		rec["vid"] = int(v["id"])
		GameLog.info("video", "Brand deal ready to claim: %s" % money(sp))
	if bool(v["viral"]):
		channel["viral_n"] = int(channel.get("viral_n", 0)) + 1
		GameLog.info("video", "Video %d went viral (x%.1f)" % [int(v["id"]), float(v["vx"])])


# ---- views, pay, subscribers ----

static func view_share(age: float) -> float:
	## The share of a video's views in by this age (paid seconds): 1.8, two
	## curves: VID_FAST_SHARE comes within the first hours (VID_TAU_FAST, so
	## views tick up while you watch), the rest over a few days (VID_TAU).
	if age >= Data.VID_DONE_TAU * Data.VID_TAU:
		return 1.0
	var a := maxf(0.0, age)
	return Data.VID_FAST_SHARE * (1.0 - exp(-a / Data.VID_TAU_FAST)) + (1.0 - Data.VID_FAST_SHARE) * (1.0 - exp(-a / Data.VID_TAU))


static func _age_for_share(share: float) -> float:
	## The age at which view_share reaches share (bisection; 0..1).
	var lo := 0.0
	var hi := Data.VID_DONE_TAU * Data.VID_TAU
	if share <= 0.0:
		return 0.0
	for i in 60:
		var mid := (lo + hi) * 0.5
		if view_share(mid) < share:
			lo = mid
		else:
			hi = mid
	return hi


static func view_rate(age: float) -> float:
	## The share of its views a video gets a second at this age (view_share's slope).
	if age >= Data.VID_DONE_TAU * Data.VID_TAU:
		return 0.0
	var a := maxf(0.0, age)
	return Data.VID_FAST_SHARE * exp(-a / Data.VID_TAU_FAST) / Data.VID_TAU_FAST + (1.0 - Data.VID_FAST_SHARE) * exp(-a / Data.VID_TAU) / Data.VID_TAU


func video_curve(id: int, points := 24) -> Array:
	## Views at evenly spaced ages from the upload to now (for the small graph).
	var v := video_by_id(id)
	var out: Array = []
	if v.is_empty() or String(v["state"]) not in ["live", "done"]:
		return out
	var n := maxi(2, points)
	for i in n:
		out.append(float(v["pot"]) * view_share(float(v["age"]) * float(i) / float(n - 1)))
	return out


func video_pay_per_hour() -> float:
	## What videos pay an hour now (views pay and merch), for Stats.
	var h := _promo_pay_h()
	for v in videos:
		if String(v["state"]) == "live":
			h += float(v["pot"]) * view_rate(float(v["age"])) * 3600.0 * float(v["rpm"]) / 1000.0
	return merch_per_hour() + h


func video_earned() -> float:
	## Everything videos have paid: views, sponsors and merch.
	return float(counters.get("video_earned", 0.0)) + float(counters.get("sponsor_earned", 0.0)) + float(counters.get("merch_earned", 0.0))


func award_level(subs := -1.0) -> int:
	## Creator awards reached: 0 none, 1 Silver, 2 Gold, 3 Diamond.
	var s := float(channel.get("subs", 0.0)) if subs < 0.0 else subs
	var n := 0
	for a in Data.VID_AWARDS:
		if s >= float(a[0]):
			n += 1
	return n


func merch_open() -> bool:
	return app_installed("tube") and float(channel.get("subs", 0.0)) >= Data.VID_MERCH_SUBS


func _merch_full_h() -> float:
	## Merch an hour before the share limit.
	if not merch_open():
		return 0.0
	return reward_income() * float(Data.VID_MERCH_SHARE[clampi(award_level() - 1, 0, Data.VID_MERCH_SHARE.size() - 1)])


func merch_per_hour() -> float:
	## What merch pays an hour now (E1: it shrinks with the share limit, like
	## a new video's views).
	var m := _merch_full_h()
	if m <= 0.0:
		return 0.0
	return safe_money(m * video_rate_soft())


func _run_videos(dt: float) -> void:
	## With an editor hired, a long step (time away) stops at each moment an
	## edit ends or a recording has waited long enough, so the editor does the
	## same work away as in play (one step once meant one edit for a whole
	## night, at the full wage).
	if is_finite(dt):
		for i in 200:
			var e := _editor_next_s() + 0.05
			if e >= dt:
				break
			_tick_videos(e)
			dt -= e
	_tick_videos(dt)


func _editor_next_s() -> float:
	## Paid seconds until the hired editor can finish or start something.
	var best := INF
	if editor_tier() < 0 or not app_installed("editor"):
		return best
	var spd := edit_speed()
	for v in videos:
		if String(v["state"]) == "editing":
			best = minf(best, float(v["left"]) / (spd * (editor_speed() if float(v.get("ed", 0.0)) > 0.0 else 1.0)))
	var t := float(channel.get("t", 0.0))
	for r in recordings:
		var left := Data.VID_ED_WAIT_S - (t - float(r.get("rt", 0.0)))
		if left > 0.0:
			best = minf(best, left)
	return best


func _tick_videos(dt: float) -> void:
	## Paid time only (called from _accrue, through _run_videos).
	if not (dt > 0.0) or not is_finite(dt):
		return
	channel["t"] = float(channel.get("t", 0.0)) + dt
	var moved := false
	if not videos.is_empty():
		var spd := edit_speed()
		for v in videos:
			if String(v["state"]) == "editing":
				v["left"] = maxf(0.0, float(v["left"]) - dt * spd * (editor_speed() if float(v.get("ed", 0.0)) > 0.0 else 1.0))
				if float(v["left"]) <= 0.0:
					_edit_done(v)
					moved = true
		var budget := dt
		var rate := upload_mbps() / 8.0   # MB a second
		for v in videos:
			if budget <= 0.0:
				break
			if String(v["state"]) == "uploading":
				var need := float(v["left"]) / rate
				if need <= budget:
					budget -= need
					_upload_done(v)
					v["age"] = -(dt - budget)   # live only for what is left of this step
					moved = true
				else:
					v["left"] = float(v["left"]) - budget * rate
					budget = 0.0
		var pay := _tick_promos(float(channel["t"]))
		var best: Dictionary = channel.get("best", {})
		for v in videos:
			if String(v["state"]) != "live":
				continue
			var a0 := float(v["age"])
			var a1 := a0 + dt
			var frac := view_share(a1) - view_share(a0)   # (a0 < 0: it went live during this step)
			v["age"] = a1
			if a1 >= Data.VID_DONE_TAU * Data.VID_TAU:
				v["state"] = "done"
				moved = true
			if frac <= 0.0:
				continue
			var dv := float(v["pot"]) * frac
			v["views"] = minf(float(v["pot"]), float(v["views"]) + dv)
			v["likes"] = float(v["likes"]) + float(v["likes_pot"]) * frac
			v["subs"] = float(v["subs"]) + float(v["subs_pot"]) * frac
			channel["views"] = float(channel.get("views", 0.0)) + dv
			channel["likes"] = float(channel.get("likes", 0.0)) + float(v["likes_pot"]) * frac
			channel["subs"] = minf(Data.VID_SUBS_MAX, float(channel.get("subs", 0.0)) + float(v["subs_pot"]) * frac)
			var p := dv * float(v["rpm"]) / 1000.0   # 1.11.4: views pay from the first
			v["earned"] = float(v["earned"]) + p
			pay += p
			_vday_add(dv, p)
		for v in videos:
			if String(v["state"]) in ["live", "done"] and video_views(v) > float(best.get("views", 0.0)):
				best = {"title": String(v["title"]), "views": video_views(v), "topic": String(v["topic"])}
		channel["best"] = best
		if pay > 0.0:
			pay = safe_money(pay)
			_bump("video_earned", pay)
			_earn(pay)
		_trim_videos()
	if _editor_tick(dt):
		moved = true
	var m := merch_per_hour() * dt / 3600.0
	if m > 0.0:
		_bump("merch_earned", m)
		_earn(m)
	if _tick_sponsors(dt):
		moved = true
	if moved:
		_vid_done()


func _trim_videos() -> void:
	## At most VID_KEEP videos are kept: the oldest finished ones go first
	## (their views and subscribers are already in the channel's totals),
	## then the oldest still getting views (what they had left is lost).
	## Recordings in progress (editing, edited, uploading) always stay.
	if videos.size() <= Data.VID_KEEP:
		return
	for st in ["done", "live"]:
		var i := 0
		while videos.size() > Data.VID_KEEP and i < videos.size():
			if String(videos[i]["state"]) == st:
				videos.remove_at(i)
			else:
				i += 1


# ---- brand deals (Mail; 1.8: owner) ----
# An offer arrives as an email (state "offer"): a made-up sender, a topic,
# sometimes a length or a quality, the pay (up to: a good Long video earns it
# all, see sponsor_fit) and a time to answer. Accept: a deal ("deal") with a
# time to upload a video that meets it; Decline: it goes. A matching upload
# carries it ("up"); once the video is live the money waits in Mail
# ("ready") until Claim ("done"). An offer or deal not met in time ends
# politely ("gone"): nothing lost but the deal. Every email can be deleted;
# Mail asks first for a deal under way or money still to claim. All on the
# channel's paid clock.

func sponsors() -> Array:
	## Every brand deal email: [{id, topic, from, pay, ends (channel clock),
	## accepted, state, len, q, got (to claim), vid}], oldest first.
	return channel.get("sponsors", [])


func deals_open() -> Array:
	## Offers and deals under way (what counts towards VID_SPONSOR_MAX).
	return sponsors().filter(func(sp): return String(sp.get("state", "")) in ["offer", "deal", "up"])


func deals_ready() -> Array:
	return sponsors().filter(func(sp): return String(sp.get("state", "")) == "ready")


func deal_money() -> float:
	## Brand deal money waiting to be claimed.
	var t := 0.0
	for sp in deals_ready():
		t += float(sp.get("got", 0.0))
	return t


func sponsor_left_s(id: int) -> float:
	## Paid time left to answer an offer, or to upload an accepted deal's video.
	var sp := _sponsor(id)
	if sp.is_empty() or String(sp.get("state", "")) not in ["offer", "deal"]:
		return 0.0
	return maxf(0.0, float(sp["ends"]) - float(channel.get("t", 0.0)))


func _sponsor(id: int) -> Dictionary:
	for sp in sponsors():
		if int(sp["id"]) == id:
			return sp
	return {}


func accept_sponsor(id: int) -> bool:
	## Say yes: upload a video that meets it within VID_SPONSOR_DUE_S.
	var sp := _sponsor(id)
	if sp.is_empty() or String(sp.get("state", "")) != "offer" or not app_installed("mail"):
		return false
	sp["accepted"] = true
	sp["state"] = "deal"
	sp["ends"] = float(channel.get("t", 0.0)) + Data.VID_SPONSOR_DUE_S
	_vid_done()
	return true


func decline_sponsor(id: int) -> bool:
	## Say no to an offer: the email goes.
	var sp := _sponsor(id)
	if sp.is_empty() or String(sp.get("state", "")) != "offer":
		return false
	channel["sponsors"].erase(sp)
	_vid_done()
	return true


func claim_deal(id: int) -> float:
	## Claim a finished deal's money (Mail's Claim). Returns what was paid.
	var sp := _sponsor(id)
	if sp.is_empty() or String(sp.get("state", "")) != "ready":
		return 0.0
	var amt := safe_money(float(sp.get("got", 0.0)))
	sp["state"] = "done"
	sp["got"] = 0.0
	_save_soon = true
	if amt > 0.0:
		_bump("sponsor_earned", amt)
		_earn(amt)
		GameLog.info("video", "Brand deal claimed: %s" % money(amt))
	_vid_done()
	return amt


func delete_mail(id: int) -> bool:
	## Deletes a brand deal email whatever its state (Mail asks first when it
	## is a deal under way or money to claim: deal_delete_warning).
	var sp := _sponsor(id)
	if sp.is_empty():
		return false
	if String(sp.get("state", "")) == "up":
		var v := video_by_id(int(sp.get("vid", 0)))
		if not v.is_empty():
			v["sp_pay"] = 0.0   # its video is still going up: no claim will come
	channel["sponsors"].erase(sp)
	_vid_done()
	return true


func deal_delete_warning(id: int) -> String:
	## "" when an email can go without asking; else what deleting it loses.
	var sp := _sponsor(id)
	match String(sp.get("state", "")):
		"ready":
			return "You haven't claimed %s yet. Delete it and lose that money?" % money_short(float(sp.get("got", 0.0)))
		"deal", "up":
			return "This deal is under way. Delete it and lose the deal?"
	return ""


func delete_note(key: String) -> void:
	## Hides one of Mail's notes (they are made from the channel).
	var dl: Array = channel.get("mail_del", [])
	if key != "" and key not in dl and dl.size() < 64:
		dl.append(key)
	channel["mail_del"] = dl
	_vid_done()


func note_deleted(key: String) -> bool:
	return key in (channel.get("mail_del", []) as Array)


func clear_old_mail(note_keys: Array) -> int:
	## Mail's Clear old: claimed and ended deals and the notes listed go.
	## Offers, deals under way and money to claim stay.
	var n := 0
	for sp in sponsors().duplicate():
		if String(sp.get("state", "")) in ["done", "gone"]:
			channel["sponsors"].erase(sp)
			n += 1
	for k in note_keys:
		if not note_deleted(String(k)):
			(channel["mail_del"] as Array).append(String(k))
			n += 1
	_vid_done()
	return n


func _tick_sponsors(dt: float) -> bool:
	var moved := false
	var t := float(channel.get("t", 0.0))
	var list: Array = channel.get("sponsors", [])
	for sp in list:
		var st := String(sp.get("state", ""))
		if st in ["offer", "deal"] and float(sp["ends"]) <= t:
			sp["state"] = "gone"   # ends politely: nothing lost but the deal
			moved = true
		elif st == "up":
			var v := video_by_id(int(sp.get("vid", 0)))
			if v.is_empty() or String(v["state"]) != "uploading":
				sp["state"] = "gone"   # its video went (a rebirth or the list's limit)
				moved = true
	_trim_mail()
	if not app_installed("mail") or not monetised():
		return moved
	var w := float(channel.get("sp_wait", Data.VID_SPONSOR_EVERY_S)) - dt
	while w <= 0.0:
		w += Data.VID_SPONSOR_EVERY_S
		if deals_open().size() < Data.VID_SPONSOR_MAX:
			_new_sponsor()
			moved = true
	channel["sp_wait"] = w
	return moved


func _trim_mail() -> void:
	## At most VID_MAIL_KEEP emails: claimed and ended ones go first.
	var list: Array = channel.get("sponsors", [])
	var i := 0
	while list.size() > Data.VID_MAIL_KEEP and i < list.size():
		if String(list[i].get("state", "")) in ["done", "gone"]:
			list.remove_at(i)
		else:
			i += 1


func _new_sponsor() -> void:
	var id := int(channel.get("next_id", 1))
	channel["next_id"] = id + 1
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("sponsor:%d:%d" % [int(started_at), id])
	var topic: String = Data.VID_TOPICS[rng.randi_range(0, Data.VID_TOPICS.size() - 1)]
	var names: Array = Data.VID_BRANDS.get(topic, Data.VID_SPONSOR_NAMES)
	var from: String = names[rng.randi_range(0, names.size() - 1)]
	var pay := safe_money(Data.VID_SPONSOR_H * reward_income() * subs_factor())
	# Some ask for a length (Normal or Long) or a quality too.
	var r := rng.randf()
	var need_len := 2 if r < 0.25 else (3 if r < 0.4 else 1)
	var need_q := Data.VID_DEAL_Q if rng.randf() < 0.3 else 0
	channel["sponsors"].append({"id": id, "topic": topic, "from": from, "pay": pay,
		"ends": float(channel.get("t", 0.0)) + Data.VID_SPONSOR_WAIT_S, "accepted": false, "state": "offer", "len": need_len, "q": need_q, "got": 0.0, "vid": 0})
	GameLog.info("video", "Sponsor offer: %s video for %s" % [topic, money(pay)])


# ---- the channel ----

func set_channel_name(s: String) -> void:
	channel["name"] = clean_channel_name(s)
	_vid_done()


func channel_name() -> String:
	var n := String(channel.get("name", ""))
	return n if n != "" else "Your channel"


func apps_installed_count() -> int:
	## Apps bought and installed (not the built-in ones, nor Pip: "medal" false).
	var n := 0
	for a in Data.PC_APPS:
		if not bool(a["builtin"]) and bool(a.get("medal", true)) and app_installed(String(a["id"])):
			n += 1
	return n


# ==== VidTube Studio (1.8, PLAN_1.8.md Part 2) ===============================

# ---- promote a video (in-game cash only) ----

func _promo_on(v: Dictionary) -> bool:
	return int(v.get("pr_k", 0)) > 0 and float(v.get("pr_f", 0.0)) < 1.0


func promo_price(size: int, id := -1) -> float:
	## 1.8.1: what the extra views are worth at the video's own pay per 1,000
	## views, x Data.VID_PROMO_SHARE (1.10.5), between the floor
	## (Data.VID_PROMO_MIN) and h hours of income.
	## No video (id -1): the most it can cost.
	var si := clampi(size, 0, Data.VID_PROMO.size() - 1)
	var p: Dictionary = Data.VID_PROMO[si]
	# The floor grows with the size, so Small < Medium < Big on a small income too (pt3 F).
	var floor_p := Data.VID_PROMO_MIN * float(p["h"]) / float(Data.VID_PROMO[0]["h"])
	var top := maxf(floor_p, float(p["h"]) * reward_income())
	var v := video_by_id(id) if id >= 0 else {}
	if v.is_empty():
		return safe_money(top)
	return safe_money(clampf(Data.VID_PROMO_SHARE * _promo_worth(v, si), floor_p, top))


func _promo_worth(v: Dictionary, size: int) -> float:
	## What a promotion's extra views are worth at the video's own pay per
	## 1,000 views (0 before pay starts).
	if not monetised():
		return 0.0
	return float(Data.VID_PROMO[size]["views"]) * _promo_reach(v) * maxf(0.0, float(v.get("rpm", 0.0))) / 1000.0


func promos_today() -> int:
	return int(channel.get("pr_n", 0)) if int(channel.get("pr_pday", -1)) == _paid_day() else 0


func promo_block_reason(id: int, size := 0) -> String:
	## Why this video can't be promoted now ("" = it can if you can pay;
	## pages compare promo_price with cash, as for every buy).
	if not app_installed("studio"):
		return "Needs %s Studio" % Data.TUBE_NAME
	if size < 0 or size >= Data.VID_PROMO.size():
		return "No such promotion"
	var v := video_by_id(id)
	if v.is_empty():
		return "No such video"
	if String(v["state"]) != "live":
		return "Only videos still getting views"
	if int(v.get("pr_k", 0)) > 0:
		return "Already promoted"   # one promotion a video
	if promos_today() >= Data.VID_PROMO_DAY:
		return "%d a play day: more in the next" % Data.VID_PROMO_DAY
	return ""


func _promo_reach(v: Dictionary) -> float:
	## What the video reaches on its own today: base views with its quality and length.
	var subs := float(channel.get("subs", 0.0))
	var qf := float(v["q"]) / 100.0
	var lv: Dictionary = Data.VID_LENGTHS[clampi(int(v["len"]), 1, 3) - 1]
	return (Data.VID_BASE_VIEWS + subs * Data.VID_VIEWS_PER_SUB / (1.0 + subs / Data.VID_SUB_SAT)) * (0.3 + 0.7 * qf * qf) * float(lv["views"])


func _promo_luck(v: Dictionary) -> float:
	## Seeded by the game, the video and how many times it was promoted, so
	## a restored backup gets the same result.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("promo:%d:%d:%d" % [int(started_at), int(v["id"]), int(v.get("pr_n", 0))])
	var r := rng.randf()
	return float(Data.VID_PROMO_LUCK[0]) + float(Data.VID_PROMO_LUCK[1]) * r * r


func promo_preview(id: int, size: int) -> Dictionary:
	## What a promotion would bring, as promote() fixes it: {price, views
	## (on average), lo, hi (views range), subs (on average), pay (ad pay on
	## average, 0 before pay starts), pay_lo, pay_hi, hours (its window)}.
	var v := video_by_id(id)
	if v.is_empty() or size < 0 or size >= Data.VID_PROMO.size():
		return {}
	var p: Dictionary = Data.VID_PROMO[size]
	var price := promo_price(size, id)
	var views := float(p["views"]) * _promo_reach(v)
	var qf := float(v["q"]) / 100.0
	# 1.10.5: VID_PROMO_PAY of the price, never more than the extra views are
	# worth, but never under the price (a floor price breaks even on average,
	# as before). Never cut by the share limit (it is your price coming back).
	var pay := safe_money(clampf(_promo_worth(v, size), price, price * Data.VID_PROMO_PAY)) if monetised() else 0.0
	var a := float(Data.VID_PROMO_LUCK[0])
	var b := a + float(Data.VID_PROMO_LUCK[1])
	return {"price": price, "views": views, "lo": views * a, "hi": views * b,
		"subs": views * (float(Data.VID_SUB_RATE[0]) + float(Data.VID_SUB_RATE[1]) * qf * qf),
		"pay": pay, "pay_lo": pay * a, "pay_hi": pay * b, "hours": Data.VID_PROMO_S / 3600.0}


func promote(id: int, size: int) -> bool:
	## Pays for a promotion: extra views (and their subscribers and ad pay)
	## spread over VID_PROMO_S of paid time. The result is luck: from about
	## a third of the average to more than twice it.
	if promo_block_reason(id, size) != "":
		return false
	var pre := promo_preview(id, size)
	var price := float(pre["price"])
	if cash < price:
		return false
	var v := video_by_id(id)
	if sim_time < 0.0:
		_guard_strict()   # a money action: an older backup can't come back to roll it again
	_save_soon = true
	cash -= price
	_last_buy_at = now()
	_unlock_bought()
	_bump("promo_spent", price)
	var luck := _promo_luck(v)
	var qf := float(v["q"]) / 100.0
	v["pr_n"] = float(v.get("pr_n", 0.0)) + 1.0
	v["pr_k"] = float(size + 1)
	v["pr_t0"] = float(channel.get("t", 0.0))
	v["pr_a0"] = maxf(0.0, float(v["age"]))
	v["pr_f"] = 0.0
	v["pr_luck"] = luck
	v["pr_v"] = float(pre["views"]) * luck
	v["pr_s"] = float(v["pr_v"]) * (float(Data.VID_SUB_RATE[0]) + float(Data.VID_SUB_RATE[1]) * qf * qf)
	v["pr_l"] = float(v["pr_v"]) * (float(Data.VID_LIKE_RATE[0]) + float(Data.VID_LIKE_RATE[1]) * qf)
	v["pr_p"] = float(pre["pay"]) * luck
	var pd := _paid_day()
	if int(channel.get("pr_pday", -1)) != pd:
		channel["pr_pday"] = pd
		channel["pr_n"] = 0
	channel["pr_n"] = int(channel.get("pr_n", 0)) + 1
	channel["promos"] = int(channel.get("promos", 0)) + 1
	if luck >= Data.VID_PROMO_HIT:
		channel["promo_hits"] = int(channel.get("promo_hits", 0)) + 1
	GameLog.info("video", "Promoted video %d (%s, %s): %s extra views" % [id, String(Data.VID_PROMO[size]["name"]), money(price), group(int(v["pr_v"]))])
	_vid_done()
	return true


func promo_left_s(id: int) -> float:
	var v := video_by_id(id)
	if v.is_empty() or not _promo_on(v):
		return 0.0
	return maxf(0.0, float(v["pr_t0"]) + Data.VID_PROMO_S - float(channel.get("t", 0.0)))


func video_views(v: Dictionary) -> float:
	## All of a video's views so far: its own and a promotion's.
	return float(v.get("views", 0.0)) + float(v.get("pv", 0.0))


func _promo_pay_h() -> float:
	## Promotions' ad pay an hour now (counted with views pay).
	var h := 0.0
	for v in videos:
		if _promo_on(v):
			h += float(v["pr_p"]) / Data.VID_PROMO_S * 3600.0
	return h


func _tick_promos(t: float) -> float:
	## Moves every running promotion to channel time t; returns its pay.
	var pay := 0.0
	for v in videos:
		if not _promo_on(v):
			continue
		var f1 := clampf((t - float(v["pr_t0"])) / Data.VID_PROMO_S, 0.0, 1.0)
		var df := f1 - float(v["pr_f"])
		v["pr_f"] = f1
		if df <= 0.0:
			continue
		var dv := float(v["pr_v"]) * df
		v["pv"] = float(v.get("pv", 0.0)) + dv
		v["subs"] = float(v["subs"]) + float(v["pr_s"]) * df
		v["likes"] = float(v["likes"]) + float(v["pr_l"]) * df
		channel["views"] = float(channel.get("views", 0.0)) + dv
		channel["likes"] = float(channel.get("likes", 0.0)) + float(v["pr_l"]) * df
		channel["subs"] = minf(Data.VID_SUBS_MAX, float(channel.get("subs", 0.0)) + float(v["pr_s"]) * df)
		var p := float(v["pr_p"]) * df
		v["earned"] = float(v["earned"]) + p
		pay += p
		_vday_add(dv, p)
	return pay


# ---- the channel's days (Studio's chart) ----

func _vday_add(views: float, pay: float) -> void:
	## Adds to today's entry (days of paid time) of the channel's daily chart.
	var d := _paid_day()
	var days: Array = channel.get("days", [])
	if days.is_empty() or int(days[-1][0]) != d:
		days.append([d, 0.0, 0.0])
		while days.size() > Data.VID_DAYS_KEEP:
			days.remove_at(0)
	var e: Array = days[-1]
	e[1] = float(e[1]) + views
	e[2] = float(e[2]) + pay
	channel["days"] = days
	channel["vd_best"] = maxf(float(channel.get("vd_best", 0.0)), float(e[1]))


func channel_days(n := 30) -> Array:
	## The last n days of paid time, oldest first: [{day (0 = today, -1
	## yesterday...), views, pay}]; days with nothing are 0.
	var today := _paid_day()
	var by := {}
	for e in channel.get("days", []):
		by[int(e[0])] = e
	var out: Array = []
	for i in range(n - 1, -1, -1):
		var e = by.get(today - i)
		out.append({"day": -i, "views": float(e[1]) if e != null else 0.0, "pay": float(e[2]) if e != null else 0.0})
	return out


func views_today() -> float:
	var days: Array = channel.get("days", [])
	return float(days[-1][1]) if not days.is_empty() and int(days[-1][0]) == _paid_day() else 0.0


func pay_days(n: int) -> float:
	## Video pay in the last n days of paid time (today included).
	var t := 0.0
	var today := _paid_day()
	for e in channel.get("days", []):
		if int(e[0]) > today - n:
			t += float(e[2])
	return t


# ---- a video's chart ----

func video_chart(id: int) -> Dictionary:
	## Bars for a video's chart, every number the game's: {unit ("hour" or
	## "day"), bars [{views, past (true: in already)}], total (views in so
	## far, as video_views), pot (all it will get), now (bars in), promo
	## [first bar, last bar] or []}. Hourly for the first two days, then daily.
	var v := video_by_id(id)
	if v.is_empty() or String(v["state"]) not in ["live", "done"]:
		return {}
	var age := maxf(0.0, float(v["age"]))
	var daily := age >= 2.0 * 86400.0 or String(v["state"]) == "done"
	var step := 86400.0 if daily else 3600.0
	var span := Data.VID_DONE_TAU * Data.VID_TAU if daily else 48.0 * 3600.0
	var n := int(ceil(span / step))
	var p0 := float(v.get("pr_a0", 0.0))
	var has_pr := int(v.get("pr_k", 0)) > 0
	var bars: Array = []
	var pr_bars: Array = []
	var now_age := age if String(v["state"]) == "live" else span
	for i in n:
		var a0 := float(i) * step
		var a1 := a0 + step
		var vw := float(v["pot"]) * (view_share(a1) - view_share(a0))
		if has_pr:
			var o := maxf(0.0, minf(a1, p0 + Data.VID_PROMO_S) - maxf(a0, p0))
			if o > 0.0:
				vw += float(v["pr_v"]) * o / Data.VID_PROMO_S
				if pr_bars.is_empty():
					pr_bars = [i, i]
				pr_bars[1] = i
		bars.append({"views": vw, "past": a1 <= now_age + 0.001})
	var in_n := clampi(int(floor(now_age / step + 0.0001)), 0, n)
	return {"unit": "day" if daily else "hour", "bars": bars, "total": video_views(v), "pot": float(v["pot"]) + (float(v["pr_v"]) if has_pr else 0.0),
		"now": in_n, "promo": pr_bars, "age": now_age}


# ---- the editor (Team) ----

func editor_tier() -> int:
	return int(channel.get("ed", -1))


func editor_level(tier := -1) -> int:
	## An editor's skill level: their own, never closer than VID_ED_GAP to yours.
	var t := editor_tier() if tier < 0 else tier
	if t < 0 or t >= Data.VID_EDITORS.size():
		return 1
	return clampi(mini(int(Data.VID_EDITORS[t]["level"]), skill_level() - Data.VID_ED_GAP), 1, Data.VID_SKILL_MAX)


func editor_quality(rec_q: int, tier := -1) -> int:
	## A recording's quality after this editor's edit: their level, and
	## effects only up to VID_ED_FX_LV, at least a point under yours.
	var l := editor_level(tier)
	var q := float(clampi(rec_q, 0, 100))
	q += (100.0 - q) * Data.VID_SKILL_GAP * float(l - 1) / float(Data.VID_SKILL_MAX - 1)
	for e in skill_effects(mini(l, Data.VID_ED_FX_LV)):
		q += float(e["pts"])
	# Always a little under yours at your best (never above a take's own score).
	var mine := final_quality(rec_q)
	return clampi(mini(int(floor(q + 0.0001)), maxi(clampi(rec_q, 0, 100), mine - 1)), 0, 100)


func editor_speed(tier := -1) -> float:
	var t := editor_tier() if tier < 0 else tier
	return float(Data.VID_EDITORS[t]["speed"]) if t >= 0 and t < Data.VID_EDITORS.size() else 1.0


func editor_wage_h(tier := -1) -> float:
	var t := editor_tier() if tier < 0 else tier
	if t < 0 or t >= Data.VID_EDITORS.size():
		return 0.0
	return safe_money(float(Data.VID_EDITORS[t]["wage"]) * reward_income())


func hire_block_reason(tier: int) -> String:
	if not app_installed("studio"):
		return "Needs %s Studio" % Data.TUBE_NAME
	if not app_installed("editor"):
		return "Needs the Video Editor app"
	if tier < 0 or tier >= Data.VID_EDITORS.size():
		return "No such editor"
	if editor_tier() == tier:
		return "Hired"
	return ""


func hire_editor(tier: int) -> bool:
	## Hires (or swaps to) an editor. No fee: the wage runs from now on paid time.
	if hire_block_reason(tier) != "":
		return false
	_save_soon = true
	_editor_drop_job(true)   # a swap: the old editor's edit goes back (pt3 E), the new one takes it
	channel["ed"] = tier
	GameLog.info("video", "Hired a %s editor" % String(Data.VID_EDITORS[tier]["name"]))
	_editor_jobs()
	_vid_done()
	return true


func fire_editor() -> bool:
	if editor_tier() < 0:
		return false
	_save_soon = true
	_editor_drop_job(false)
	channel["ed"] = -1
	GameLog.info("video", "Let the editor go")
	_vid_done()
	return true


func _editor_drop_job(swap: bool) -> void:
	## pt3 E: an editor who leaves (let go, swapped or unpaid) stops their
	## edit, unpaid work and all: the recording goes back to Video Editor as
	## it was, so a goal or an edit never comes free. A swap hands it to the
	## new editor at once (it has waited already); otherwise it waits again.
	var t := float(channel.get("t", 0.0))
	for v in videos.duplicate():
		if String(v["state"]) != "editing" or float(v.get("ed", 0.0)) <= 0.0:
			continue
		videos.erase(v)
		var q := clampi(int(v.get("rec_q", 0)), 0, 100)
		recordings.append({"id": int(v["id"]), "topic": String(v["topic"]), "len": clampi(int(v["len"]), 1, 3), "score": q, "q": q, "quick": false,
			"rt": maxf(0.0, t - Data.VID_ED_WAIT_S) if swap else t})
		GameLog.info("video", "The editor's edit of video %d goes back to Video Editor" % int(v["id"]))


func editor_short() -> bool:
	## The channel earns less an hour than the wage (the rest comes from cash).
	return editor_tier() >= 0 and video_pay_per_hour() < editor_wage_h()


func _editor_busy() -> bool:
	for v in videos:
		if String(v["state"]) == "editing" and float(v.get("ed", 0.0)) > 0.0:
			return true
	return false


func _editor_jobs() -> bool:
	## The editor edits one recording at a time: the oldest that has waited
	## VID_ED_WAIT_S of paid time (so it works while you are away, and never
	## takes a take you are about to edit yourself), when an edit slot is free.
	if editor_tier() < 0 or not app_installed("editor") or _editor_busy() or editing_count() >= edit_slots():
		return false
	var t := float(channel.get("t", 0.0))
	for r in recordings:
		if t - float(r.get("rt", 0.0)) >= Data.VID_ED_WAIT_S:
			_start_edit(r, editor_quality(int(r["q"])), true)
			return true
	return false


var editor_gone := false   # they left while Sol was opening: main says so then


func _editor_tick(dt: float) -> bool:
	## Paid time: the wage, then any work waiting. Can't pay: they leave.
	if editor_tier() < 0:
		return false
	var w := editor_wage_h() * dt / 3600.0
	if w > 0.0:
		# Auto deposit keeps cash at £0: what cash can't cover comes out of
		# savings then (the editor left at once, with any sum in the bank).
		var short := w - clampf(cash, 0.0, w)
		if short > 0.0 and (not banking() or savings() + _bank_pot < short):
			_editor_drop_job(false)
			channel["ed"] = -1
			GameLog.info("video", "The editor left: no cash for the wage")
			editor_gone = true
			editor_left.emit()
			return true
		cash -= w - short
		if short > 0.0:
			var held := minf(short, _bank_pot)   # earned this step, not in savings yet
			_bank_pot -= held
			bank["saved"] = safe_money(savings() - (short - held))
		channel["ed_paid"] = float(channel.get("ed_paid", 0.0)) + w
		_bump("editor_paid", w)
	return _editor_jobs()


# ---- channel goals (golden suns, never a multiplier) ----

func channel_goals() -> Array:
	## [{id, text, goal, now, done, claimed}] in Data.VID_GOALS order.
	var best: Dictionary = channel.get("best", {})
	var now_of := {"views_day": float(channel.get("vd_best", 0.0)), "videos10": float(channel.get("uploaded", 0)),
		"editor": float(channel.get("hired", 0)), "promo_hit": float(channel.get("promo_hits", 0)), "viral": float(channel.get("viral_n", 0)),
		"streak7": float(channel.get("st_best", 0)), "views1m": float(best.get("views", 0.0))}
	var out: Array = []
	for g in Data.VID_GOALS:
		var id := String(g["id"])
		var n := minf(float(now_of.get(id, 0.0)), float(g["goal"]))
		out.append({"id": id, "text": String(g["text"]), "goal": float(g["goal"]), "now": n, "done": n >= float(g["goal"]),
			"claimed": id in (channel.get("goals", []) as Array)})
	return out


func channel_goals_ready() -> int:
	return channel_goals().filter(func(g): return bool(g["done"]) and not bool(g["claimed"])).size()


func claim_channel_goal(id: String) -> bool:
	## A done goal's golden sun, caught for you (once): its prize is a golden
	## sun's (catch_sun: cash or a short buff; last_sun says which). Never a
	## multiplier that lasts.
	for g in channel_goals():
		if String(g["id"]) == id and bool(g["done"]) and not bool(g["claimed"]):
			(channel["goals"] as Array).append(id)
			_save_soon = true
			goal_sun_paid = catch_sun()
			_vid_done()
			return true
	return false


var goal_sun_paid := 0.0   # the cash the last goal's sun paid (0 for a buff)


func _videos_rebirth() -> void:
	## Rebirth (owner): the channel keeps VID_REBIRTH_SUBS of its subscribers
	## and half its editing skill level. Recordings, edits and uploads in
	## progress go with the PC; uploaded videos stay on the channel as its
	## back catalogue but stop getting views (and pay). Offers go.
	channel["subs"] = floor(float(channel.get("subs", 0.0)) * Data.VID_REBIRTH_SUBS)
	var keep_lv := maxi(1, int(floor(float(skill_level()) * Data.VID_REBIRTH_SKILL)))
	channel["xp"] = minf(float(channel.get("xp", 0.0)), skill_xp_for(keep_lv))
	# Brand deals go, money not yet claimed with them (it was the old run's
	# cash, and cash resets). 1.8: the editor goes with the PC, and
	# promotions stop with the views. 1.8.1 (owner): the starter boost and
	# the posting streak start again (the boost lifts only base views, so a
	# big channel can't farm it).
	channel["boost_n"] = 0
	channel["st_n"] = 0
	channel["st_day"] = -1
	channel["st_g"] = -1
	channel["sponsors"] = []
	channel["sp_wait"] = Data.VID_SPONSOR_EVERY_S
	channel["take"] = {}
	channel["ed"] = -1
	var kept: Array = []
	for v in videos:
		if String(v["state"]) in ["live", "done"]:
			v["state"] = "done"
			if _promo_on(v):
				v["pr_f"] = 1.0
			kept.append(v)
	videos = kept
	recordings = []


static func _migrate_v31(d: Dictionary, today: int) -> void:
	## 1.7.x (E2): the day's uploads count by days of paid time (channel.t),
	## not the calendar. Today's uploads carry over into this paid day (the
	## update never hands out a fresh day); an older day's count goes.
	## No take was under way in an older save.
	var ch = d.get("channel")
	if typeof(ch) != TYPE_DICTIONARY:
		return
	var n := 0
	if _num(ch.get("up_n")) and _num(ch.get("up_day")) and int(ch["up_day"]) >= today:
		n = clampi(int(ch["up_n"]), 0, 1000)
	var t := float(ch.get("t", 0.0)) if _num(ch.get("t")) and is_finite(float(ch["t"])) else 0.0
	ch["up_pday"] = int(floor(t / Data.VID_DAY_S))
	ch["up_n"] = n
	ch.erase("up_day")
	ch["take"] = {}


static func _migrate_v36(d: Dictionary) -> void:
	## 1.8.1: the starter boost now covers the first 20 uploads: a channel
	## gets the rest of it (by its uploads so far). The head start is for new
	## runs: a run already under way is past it (run_earned at MID_TO).
	var ch = d.get("channel")
	if typeof(ch) == TYPE_DICTIONARY:
		var n := int(ch.get("boost_n", 0)) if _num(ch.get("boost_n")) else 0
		var up := int(ch.get("uploaded", 0)) if _num(ch.get("uploaded")) else 0
		ch["boost_n"] = clampi(maxi(n, up), 0, Data.VID_START_BOOST.size())
	if typeof(d.get("counters")) != TYPE_DICTIONARY:
		d["counters"] = {}
	var c: Dictionary = d["counters"]
	if not _num(c.get("run_earned")):
		c["run_earned"] = Data.MID_TO


static func _migrate_v33(d: Dictionary) -> void:
	## 1.8: the channel's Studio, brand deals and starter boost. A channel
	## with 3 or more uploads (counting ones going up) gets no starter boost;
	## fewer: only the rest of it. Offers and deals keep their state; the
	## rest starts empty (channel_default via _chan_clean).
	var ch = d.get("channel")
	if typeof(ch) != TYPE_DICTIONARY:
		return
	var n := int(ch.get("uploaded", 0)) if _num(ch.get("uploaded")) else 0
	if typeof(d.get("videos")) == TYPE_ARRAY:
		for v in d["videos"]:
			if typeof(v) == TYPE_DICTIONARY and String(v.get("state", "")) == "uploading":
				n += 1
	ch["boost_n"] = clampi(n, 0, Data.VID_START_BOOST.size())
	# Live videos switch to the 1.8 curve where the old one left them: the
	# age is moved so the new curve's share in equals the old one's (views
	# in so far, and still to come, stay as they were).
	if typeof(d.get("videos")) == TYPE_ARRAY:
		for v in d["videos"]:
			if typeof(v) == TYPE_DICTIONARY and String(v.get("state", "")) == "live" and _num(v.get("age")) and float(v["age"]) > 0.0:
				v["age"] = _age_for_share(1.0 - exp(-float(v["age"]) / Data.VID_TAU))
	if typeof(ch.get("sponsors")) == TYPE_ARRAY:
		for sp in ch["sponsors"]:
			if typeof(sp) == TYPE_DICTIONARY:
				sp["state"] = "deal" if bool(sp.get("accepted", false)) else "offer"


static func _migrate_v29(d: Dictionary) -> void:
	## 1.7 step 2: videos. Nothing recorded yet: an empty channel.
	d["recordings"] = []
	d["videos"] = []
	d["channel"] = channel_default()


func avg_price(book: Dictionary, sym: String) -> float:
	if not book.has(sym):
		return 0.0
	var q := float(book[sym]["qty"]) + float(book[sym].get("staked", 0.0))
	return float(book[sym]["cost"]) / q if q > 0.0 else 0.0


func change_pct(sym: String, minutes: int) -> float:
	## Price change over the last `minutes`, using the best history available.
	var series: Array
	var back := 0
	if minutes <= MARKET_HIST:
		series = price_hist.get(sym, [])
		back = minutes
	elif minutes <= HIST_Q * 15:
		series = hist_q.get(sym, [])
		back = minutes / 15
	elif minutes <= HIST_H * 60:
		series = hist_h.get(sym, [])
		back = minutes / 60
	else:
		series = hist_m.get(sym, [])   # 1.7: the month
		back = minutes / 360
	if series.size() < 2:
		return 0.0
	var a: float = series[maxi(0, series.size() - 1 - back)]
	return (price(sym) - a) / a * 100.0 if a > 0.0 else 0.0


func series(sym: String, range_name: String) -> Array:
	match range_name:
		"1D":
			return hist_q.get(sym, [])
		"1W":
			return hist_h.get(sym, [])
		"1M":
			return hist_m.get(sym, [])
	return price_hist.get(sym, [])


func sector_of(sym: String) -> String:
	var s := _stock(sym)
	return s[4] if s.size() > 4 else ""


func market_mood() -> float:
	## 0 = fear, 100 = greed, from the last day of crypto moves.
	var total := 0.0
	for c in Data.COINS:
		total += clampf(change_pct(c[0], 1440), -30.0, 30.0)
	return clampf(50.0 + total / float(Data.COINS.size()) * 2.0, 0.0, 100.0)


func buy_asset(kind: String, sym: String, amount_cash: float, count_task := true) -> bool:
	## Buys `amount_cash` worth of a share or coin. 1.7: only with its app
	## on the PC (trade_block_reason says why not).
	_save_soon = true   # a money action: save within a second (closing the app can't undo it)
	if trade_block_reason(kind) != "":
		return false
	var p := price(sym)
	if p <= 0.0 or not (amount_cash > 0.0) or cash < amount_cash - 0.001:
		return false
	amount_cash = minf(amount_cash, cash)
	var book: Dictionary = shares if kind == "share" else coins
	if not book.has(sym):
		book[sym] = {"qty": 0.0, "cost": 0.0}
	if kind == "share":
		# 1.4: new shares join at 0 days, so the holding's days blend down (a
		# few old shares can't lend their days to a big new buy). Reinvested
		# dividends (count_task false) keep the days.
		var q0 := float(book[sym]["qty"])
		var add := amount_cash / p
		book[sym]["held"] = _held_s(book[sym], Data.SHARE_HOLD_DAYS) * (q0 / (q0 + add) if count_task else 1.0)
	else:
		book[sym]["free"] = free_coins(sym)   # before the cost changes
	book[sym]["qty"] = float(book[sym]["qty"]) + amount_cash / p
	book[sym]["cost"] = float(book[sym]["cost"]) + amount_cash
	cash -= amount_cash
	if count_task and amount_cash >= maxf(100.0, income_per_hour / 6.0):
		_task_progress("invest", 1)  # pennies don't count
	if count_task:
		_guard_trade()   # the automatic dividend buy isn't a trade
	recalc()
	return true


var _sold_cost := 0.0   # the cost basis the last sell_asset took off (a swap carries it over)
var _sold_free := 0.0   # r7: how much of that sale (0 to 1) was coins that cost nothing (mined, lock pay)


func free_coins(sym: String) -> float:
	## r7: how many of these coins cost nothing (mined, or paid for locking).
	## Selling them is pay, not a trade, so Best trade leaves them out. A
	## holding from before this was kept: all free when it cost nothing.
	if not coins.has(sym):
		return 0.0
	var c: Dictionary = coins[sym]
	var total := float(c["qty"]) + float(c.get("staked", 0.0))
	return clampf(float(c.get("free", total if float(c["cost"]) <= 0.0 else 0.0)), 0.0, total)


func sell_asset(kind: String, sym: String, fraction: float, swap := false) -> float:
	## swap: part of a coin swap: no profit or loss is booked (the cost basis
	## moves to the new coin), so a swap can't win the crypto profit medals.
	_save_soon = true   # a money action: save within a second (closing the app can't undo it)
	var book: Dictionary = shares if kind == "share" else coins
	if not book.has(sym) or not is_finite(fraction) or not (price(sym) > 0.0):
		return 0.0   # never sell for nothing (a price of 0 is a load glitch, not a price)
	fraction = clampf(fraction, 0.0, 1.0)
	var qty := float(book[sym]["qty"]) * fraction
	var total := float(book[sym]["qty"]) + float(book[sym].get("staked", 0.0))
	var cost := float(book[sym]["cost"]) * (qty / total if total > 0.0 else 0.0)
	var got := qty * price(sym) * (1.0 - Data.SELL_SPREAD)
	cash += got
	_sold_cost = cost
	var free := free_coins(sym) if kind == "coin" else 0.0
	_sold_free = free / total if total > 0.0 else 0.0
	if not swap:
		if kind == "coin":
			_bump("crypto_profit", got - cost)  # losses count too
		_record("best_trade", got * (1.0 - _sold_free) - cost)   # r7: only what was bought
	if kind == "coin":
		book[sym]["free"] = maxf(0.0, free - qty * _sold_free)
	book[sym]["qty"] = float(book[sym]["qty"]) - qty
	book[sym]["cost"] = float(book[sym]["cost"]) - cost
	if float(book[sym]["qty"]) <= 1e-9 and float(book[sym].get("staked", 0.0)) <= 1e-9:
		book.erase(sym)
	if got > 0.0:
		_guard_trade()
	recalc()
	return got


func convert_coin(from: String, to: String, fraction: float) -> float:
	## Swap free coins of one kind for another: sold at the usual spread,
	## then bought at the other coin's price. Returns how many `to` coins you got.
	if from == to or _coin(to).is_empty() or holding(coins, from) <= 0.0 or trade_block_reason("coin") != "":
		return 0.0   # 1.7: checked first, so a refused buy can't leave the swap half done
	var before := holding(coins, to)
	# Cash in the minus stays as it was: a swap spends no cash, but the sale
	# used to pay the minus off and leave nothing to buy the new coin with.
	var under := minf(0.0, cash)
	cash -= under
	var got := sell_asset("coin", from, fraction, true)
	if got <= 0.0:
		cash += under
		return 0.0
	var basis := _sold_cost
	var free := _sold_free
	if buy_asset("coin", to, got) and coins.has(to):
		# The new coins carry what the old ones cost (mined coins cost
		# nothing), so profit is only booked on a real sale.
		coins[to]["cost"] = maxf(0.0, float(coins[to]["cost"]) - got + basis)
		coins[to]["free"] = free_coins(to) + maxf(0.0, holding(coins, to) - before) * free
	cash += under
	_bump("conversions")   # the pacing robot's habit check reads it
	GameLog.info("invest", "Converted %s to %s (%s)" % [from, to, money(got)])
	return holding(coins, to) - before


func book_value(book: Dictionary) -> float:
	var v := 0.0
	for sym in book.keys():
		v += (float(book[sym]["qty"]) + float(book[sym].get("staked", 0.0))) * price(sym)
	return safe_money(v)


func book_cost(book: Dictionary) -> float:
	var v := 0.0
	for sym in book.keys():
		v += float(book[sym]["cost"])
	return v


var _div_cache := {}   # sym -> dividend_rate, for pages (cleared on every change, step and recalc)


func dividend_rate(sym: String) -> float:
	## Pay per share per hour for one company, as it is paid to you now: the
	## base rate (_div_base) plus 1.4's holding and sector bonuses
	## (share_bonus). A share you don't hold gets the sector bonus only.
	## Pages read it many times a refresh: kept until the next change (p2 S1),
	## but worked out afresh inside dividends_per_hour (and its what-ifs).
	var live := not _sb_live.is_empty() or _gm_live >= 0.0
	var key := [price(sym), float(shares[sym].get("qty", 0.0)) if shares.has(sym) else 0.0,
		float(shares[sym].get("held", 0.0)) if shares.has(sym) else 0.0, shares.size()]
	if not live and _div_cache.has(sym) and _div_cache[sym][0] == key:
		return float(_div_cache[sym][1])
	var v := _div_base(sym) * (1.0 + share_bonus(sym)) * dividend_cap_scale()
	if not live:
		_div_cache[sym] = [key, v]
	return v


func dividend_cap_scale() -> float:
	## What the dividend cap (DIV_CAP of company income) leaves of every
	## dividend now: 1.0 = paid in full.
	return float(_share_bonus_parts()["total"])


func dividends_capped() -> bool:
	## True when dividends have reached DIV_CAP of company income.
	return dividend_cap_scale() < 0.999


func _div_base(sym: String) -> float:
	## Each company has its own rate, worked on its base price, or on the live
	## price when that is lower: a share bought in a dip pays its usual yield
	## on what you paid, never double (1.3.x). Global and tree bonuses apply.
	if _dv_live and _dv_base.has(sym):
		return _dv_base[sym]
	var s := _stock(sym)
	if s.is_empty():
		return 0.0
	var p := price(sym)
	var on := minf(float(s[2]), p) if p > 0.0 else float(s[2])
	var v := on * Data.div_yield_day(float(s[3])) / 24.0 * global_mult() * (1.0 + rb("div") + rb("all")) * mastery_x("div")
	if _dv_live:
		_dv_base[sym] = v
	return v


func dividend_rate_day(sym: String) -> float:
	## What a share pays a day as a percent of its price now (2.5 = 2.5%).
	var p := price(sym)
	return dividend_rate(sym) * 24.0 / p * 100.0 if p > 0.0 else 0.0


func dividends_per_hour() -> float:
	# The global bonus is the same for every share: work it out once here
	# (it scans every collection), not once per share. Likewise the sector
	# count and the bonus cap's scale.
	var own := _gm_live < 0.0
	if own:
		_gm_live = global_mult()
	_dv_base = {}
	_dv_live = true   # each share's base rate and holding bonus: once, not three times
	_sb_live = _share_bonus_parts()
	var sec := float(_sb_live["sector"])
	var scale := float(_sb_live["scale"])
	var total := float(_sb_live["total"])
	var v := 0.0
	for sym in shares.keys():
		v += float(shares[sym]["qty"]) * (_div_base(sym) * (1.0 + (share_hold_bonus(sym) + sec) * scale) * total)   # as dividend_rate(sym)
	_dv_live = false
	_sb_live = {}
	if own:
		_gm_live = -1.0
	return v


# ---- reasons to hold shares (1.4) --------------------------------------------
# Each holding counts the days you have kept it ("held", seconds of paid time:
# play, and time away up to the away cap; see _accrue). +15% dividends a day
# up to +150% at 10 days. Every sector you hold after the first adds +8% to all
# dividends (Data.SHARE_*). Together the bonuses pay at most DIV_BONUS_CAP of company income
# (base dividends are never cut, so no save earns less than before).

var _sb_seen := {}   # _share_bonus_parts() this frame
var _sb_frame := -1
var _dv_live := false
var _dv_base := {}   # sym -> _div_base, and "_" -> the tree's part, while dividends_per_hour runs
var _sb_live := {}   # _share_bonus_parts() worked out once while dividends_per_hour runs


func _hold_on(rec: Dictionary, most: float, dt: float) -> void:
	## `dt` more seconds of keeping a share or a property, up to `most`.
	var h = rec.get("held", 0.0)
	if h is float and h >= 0.0 and h <= most:
		rec["held"] = minf(most, h + dt)
	else:
		rec["held"] = minf(most, _held_s(rec, most / 86400.0) + dt)


func _held_s(rec: Dictionary, max_days: float) -> float:
	var h = rec.get("held", 0.0)
	if typeof(h) != TYPE_FLOAT and typeof(h) != TYPE_INT:
		return 0.0
	return clampf(float(h), 0.0, max_days * 86400.0) if is_finite(float(h)) else 0.0


func share_held_days(sym: String) -> float:
	## Days of paid time you have kept this holding (0 to SHARE_HOLD_DAYS).
	return _held_s(shares[sym], Data.SHARE_HOLD_DAYS) / 86400.0 if shares.has(sym) else 0.0


func share_hold_bonus(sym: String) -> float:
	## Extra dividends from holding, before the cap: 0.0 to 1.0 (+100%).
	return Data.SHARE_HOLD_STEP * share_held_days(sym)


func share_sectors_held() -> Array:
	## Sectors that count for the sector bonus: each at least SHARE_SECTOR_MIN
	## of your shares' value.
	var by := {}
	var total := 0.0
	for sym in shares.keys():
		var st := _stock(sym)
		if st.is_empty():
			continue
		var v := float(shares[sym]["qty"]) * price(sym)
		by[st[4]] = float(by.get(st[4], 0.0)) + v
		total += v
	var out: Array = []
	if total <= 0.0:
		return out
	for sec in Data.SECTORS:
		if float(by.get(sec, 0.0)) >= total * Data.SHARE_SECTOR_MIN:
			out.append(sec)
	return out


func share_sector_bonus() -> float:
	## Extra dividends on every share from holding several sectors, before
	## the cap: +8% for each after the first (Data.SHARE_SECTOR_STEP).
	return Data.SHARE_SECTOR_STEP * float(maxi(0, share_sectors_held().size() - 1))


func _share_bonus_parts() -> Dictionary:
	## {sector: the sector bonus, scale: what the bonus cap leaves of every
	## bonus (0..1), total: what the dividend cap leaves of all dividends (0..1)}.
	if not _sb_live.is_empty():
		return _sb_live
	# Kept for the rest of the frame, as global_mult(): a page asks for every
	# share's rate, and each looks at every share (half of what opening Invest
	# cost). Every change to a holding calls recalc(), which clears it with
	# the rates; dividends_per_hour and its what-ifs always work it out.
	var keep := not _dv_live and _gm_live < 0.0
	if keep and _sb_frame == Engine.get_process_frames() and not _sb_seen.is_empty():
		return _sb_seen
	var sec := share_sector_bonus()
	var raw := 0.0
	var base := 0.0
	for sym in shares.keys():
		var bq := float(shares[sym]["qty"]) * _div_base(sym)
		base += bq
		raw += bq * (share_hold_bonus(sym) + sec)
	var biz_h := cap_biz_h()
	var cap := Data.DIV_BONUS_CAP * biz_h
	var scale := minf(1.0, cap / raw) if raw > 0.0 else 1.0
	# 1.4 taper: all dividends together pay at most DIV_CAP of company income
	# (never under DIV_CAP_FLOOR), so reinvesting can't snowball past it.
	var all_div := base + raw * scale
	var top := maxf(Data.DIV_CAP_FLOOR, Data.DIV_CAP * biz_h)
	var total := minf(1.0, top / all_div) if all_div > 0.0 else 1.0
	var out := {"sector": sec, "scale": scale, "total": total if is_finite(total) else 0.0, "use": all_div / top}
	if keep:
		_sb_seen = out
		_sb_frame = Engine.get_process_frames()
	return out


func share_bonus(sym: String) -> float:
	## The holding and sector bonuses this share's dividends really get now,
	## after the cap (0.5 = +50%).
	var parts := _share_bonus_parts()
	return (share_hold_bonus(sym) + float(parts["sector"])) * float(parts["scale"])


func share_bonus_capped() -> bool:
	## True when the bonuses are cut back by DIV_BONUS_CAP.
	return float(_share_bonus_parts()["scale"]) < 0.999


func next_dividend_in() -> float:
	## Seconds until the next payout (on the hour).
	return 3600.0 - fmod(now(), 3600.0)


var _div_live := 0   # hours of dividends paid live since the last touch: part of the away cap (apply_offline)


func _pay_dividends() -> void:
	## Shares pay once an hour, on the hour, for the shares you hold then.
	## Time away pays the hours missed, up to the away cap.
	# Paid time, like loans and terms: a clock set back never lowers the hour
	# marker, so setting it back and forward again can't pay the same hours twice.
	var h := int(floor(maxf(now(), float(counters.get("clock_seen", 0.0))) / 3600.0))
	if div_hour < 0 or h < div_hour:
		if div_hour < 0 or div_hour > h + 1:
			div_hour = h   # first run, or the trusted clock itself was pulled back (_see_clock)
		return
	if h == div_hour:
		return
	var hours := mini(h - div_hour, maxi(0, int(ceil(offline_cap_h())) - _div_live))
	div_hour = h
	var v := dividends_per_hour() * float(hours)
	if v <= 0.0:
		return
	var parts := {}   # each share's own part, before any buy moves the rates (at the cap a bit was left in cash)
	if div_reinvest:
		for sym in shares.keys():
			parts[sym] = float(shares[sym]["qty"]) * dividend_rate(sym) * float(hours)
	_earn(v, div_reinvest)   # reinvested: into cash, so it can buy the shares
	counters["dividends_earned"] = float(counters.get("dividends_earned", 0.0)) + v
	if div_reinvest:
		# Each share's dividend buys more of that share (at the usual price).
		var reinvested := 0.0
		for sym in shares.keys():
			# Never more than was paid; a penny short still buys (the last
			# share's part missed the cash by rounding and was left unbought).
			var part := minf(float(parts[sym]), v - reinvested)
			if part > 0.0 and cash >= part - 0.01:
				part = minf(part, cash)
				if buy_asset("share", sym, part, false):   # automatic: not an "invest" goal
					reinvested += part
		if reinvested > 0.0:
			_bump("div_reinvested", reinvested)   # only what was really bought
	if not _in_offline:
		dividends_paid.emit(v)


var _market_run: MarketRun = null


func _market_tick(minutes := 1) -> void:
	## One market step of `minutes` (1 normally): MarketRun has the rules of
	## how prices move.
	_runner().tick(minutes)


func _runner() -> MarketRun:
	if _market_run == null:
		_market_run = MarketRun.new(self)
	return _market_run


static var _sector_most := {}


func sector_lifts() -> Dictionary:
	## Every sector's lift in one pass over your companies.
	if _sector_most.is_empty():
		for bd in Data.BUSINESSES:
			var sec := String(Data.BIZ_SECTOR.get(String(bd["id"]), ""))
			if sec != "":
				_sector_most[sec] = int(_sector_most.get(sec, 0)) + Data.MAX_STAGE
	var have := {}
	for id in biz.keys():
		var sec := String(Data.BIZ_SECTOR.get(id, ""))
		if sec != "":
			have[sec] = int(have.get(sec, 0)) + int(biz[id]["stage"])
	var out := {}
	for sec in _sector_most.keys():
		# The lift never falls within a run (a high-water mark): selling a
		# company and rebuilding it can't pump a sector you hold shares in.
		var live := 1.0 + Data.SECTOR_LIFT * float(have.get(sec, 0)) / float(_sector_most[sec])
		var key := "lift_" + String(sec)
		var hi := maxf(live, float(counters.get(key, 1.0)))
		counters[key] = hi
		out[sec] = hi
	return out


func sector_lift(sector: String) -> float:
	## 1.3: how much your own companies lift a share sector (1.0 to 1 + SECTOR_LIFT):
	## their stages out of the most every company in that sector could have,
	## and never lower than it has been this run.
	return float(sector_lifts().get(sector, 1.0))


func _catch_up(quarters: int, end_t: float, then := 0) -> void:
	## Fast-forwards the market in 15-minute steps without news pop-ups.
	## then: the single minutes the caller runs straight after.
	_quiet = true
	_runner().run(quarters, 15, true, end_t, then)
	_tick_t = -1.0
	_quiet = false


static func sig6(v: float) -> float:
	## Six significant figures, as a number whose JSON text is short.
	if v == 0.0 or not is_finite(v):
		return v
	var d := 5 - int(floor(log(absf(v)) / log(10.0) + 1e-9))
	if d >= 0:
		return String.num(v, mini(d, 15)).to_float()
	var p := pow(10.0, float(-d))
	return roundf(v / p) * p


static func _sig(v: float) -> float:
	## Keeps 5 significant figures so the save file stays small.
	if v <= 0.0:
		return v
	var step := pow(10.0, floor(log(v) / log(10.0) + 1e-9) - 4.0)
	return snappedf(v, step)


func _news_event() -> void:
	## News moves the price straight away, so only people who already own it gain.
	## Ups and downs are the same size in log terms, so news gives no free edge.
	var r := randf()
	var item := {}
	var sym := ""
	var f := 1.0
	if r < 0.55:
		var st: Array = Data.STOCKS[randi() % Data.STOCKS.size()]
		var up := randf() < 0.5
		f = 1.0 + randf_range(0.04, 0.16)
		f = f if up else 1.0 / f
		sym = st[0]
		moods[sym] = float(moods.get(sym, 1.0)) * f
		prices[sym] = price(sym) * f
		var tmpl: Array = Data.NEWS_STOCK_UP if up else Data.NEWS_STOCK_DOWN
		item = {"text": tmpl[randi() % tmpl.size()] % st[1], "sym": sym}
	elif r < 0.75:
		var sec: String = Data.SECTORS[randi() % Data.SECTORS.size()]
		var up := randf() < 0.5
		f = 1.0 + randf_range(0.03, 0.09)
		f = f if up else 1.0 / f
		sym = sec
		moods[sec] = float(moods.get(sec, 1.0)) * f
		for st in Data.STOCKS:
			if st[4] == sec:
				prices[st[0]] = price(st[0]) * f
		var tmpl: Array = Data.NEWS_SECTOR_UP if up else Data.NEWS_SECTOR_DOWN
		item = {"text": tmpl[randi() % tmpl.size()] % sec, "sym": sec}
	elif r < 0.85 and rigs_total() > 0 and _news_rng.randf() < 0.5:
		# Mining news: a coin's mining speeds up or slows down for a while
		# (any coin, so it can be worth switching your miners).
		var ms: String = Data.COINS[_news_rng.randi() % Data.COINS.size()][0]
		var mup := _news_rng.randf() < 0.5
		var eff0 := float(mine_eff.get(ms, 1.0))
		mine_eff[ms] = clampf(eff0 * (1.5 if mup else 0.5), 0.25, 2.0)
		f = float(mine_eff[ms]) / eff0   # shown as the change in mining speed
		sym = ms
		var mt: Array = Data.NEWS_MINE_UP if mup else Data.NEWS_MINE_DOWN
		item = {"text": mt[_news_rng.randi() % mt.size()] % _coin(ms)[1], "sym": ms, "mine": mup}
	else:
		var c: Array = Data.COINS[randi() % Data.COINS.size()]
		var up := randf() < 0.5
		f = 1.0 + randf_range(0.15, 0.5) * (1.0 if market_plain else Data.COIN_NEWS_X) * float(c[3]) / Data.COIN_RISK_MID
		f = (f if up else 1.0 / f) * (1.0 if market_plain else fair_move(f))   # H1: fair in money
		sym = c[0]
		fair_log[sym] = float(fair_log.get(sym, log(float(c[2])))) + log(f)
		coin_shift[sym] = float(coin_shift.get(sym, 0.0)) + log(f)  # news sticks, not a quick bounce
		prices[sym] = price(sym) * f
		var tmpl: Array = Data.NEWS_COIN_UP if up else Data.NEWS_COIN_DOWN
		item = {"text": tmpl[randi() % tmpl.size()] % c[1], "sym": sym}
	item["pct"] = (f - 1.0) * 100.0
	item["t"] = _tick_t if _tick_t >= 0.0 else now()
	news.append(item)
	_heavy_cache.clear()
	while news.size() > NEWS_MAX:
		news.pop_front()
	_bump("news_total")
	if not _quiet:
		market_news.emit(item)


func news_for(sym: String) -> Array:
	var out: Array = []
	var sec := sector_of(sym)
	for i in range(news.size() - 1, -1, -1):
		if news[i]["sym"] == sym or (sec != "" and news[i]["sym"] == sec):
			out.append(news[i])
	return out


func _init_market() -> void:
	for s in Data.STOCKS:
		if not prices.has(s[0]):
			prices[s[0]] = float(s[2])
	for c in Data.COINS:
		if not prices.has(c[0]):
			prices[c[0]] = float(c[2])
	if price_hist.is_empty() or hist_h.is_empty():
		# Give a new market a week of believable history.
		var saved := prices.duplicate()
		_catch_up(HIST_H * 4, now() - 7200.0, 120)
		_quiet = true
		_runner().run(120, 1)
		_quiet = false
		news.clear()
		_heavy_cache.clear()
		_end_on(saved)
	# A coin or share added in an update gets its own believable back history,
	# so its charts aren't empty on an old save.
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	for list in [Data.STOCKS, Data.COINS]:
		for a in list:
			var sym: String = a[0]
			if hist_h.has(sym) and not (hist_h[sym] as Array).is_empty():
				continue
			var vol: float = float(a[3]) * 0.2 if list == Data.COINS else 0.006
			for spec in [[price_hist, MARKET_HIST, 1.0], [hist_q, HIST_Q, 15.0], [hist_h, HIST_H, 60.0]]:
				var arr: Array = []
				var lp := log(price(sym))
				for i in int(spec[1]):
					arr.push_front(_sig(exp(lp)))
					lp += rng.randfn(0.0, vol * sqrt(float(spec[2])))
				(spec[0] as Dictionary)[sym] = arr
	# 1.7 step 3: the month chart (6-hourly) and each coin's all-time high.
	if not bool(market.get("m_built", false)) or hist_m.size() < Data.STOCKS.size() + Data.COINS.size():
		_build_hist_m()
	_ath_from_history()


func _end_on(saved: Dictionary) -> void:
	## After building history for an older save, keep the prices the player
	## saw: scale each history so it ends on the saved price.
	var ticks := float(counters.get("market_ticks", 0))
	for sym in saved.keys():
		var want := float(saved[sym])
		var now_p := price(sym)
		if want <= 0.0 or now_p <= 0.0 or not prices.has(sym):
			continue
		var f := want / now_p
		_heavy_cache.clear()
		for store in [price_hist, hist_q, hist_h, hist_m]:
			var h: Array = store.get(sym, [])
			for i in range(h.size()):
				h[i] = _sig(float(h[i]) * f)
		prices[sym] = want
		(market["ath"] as Dictionary).erase(sym)   # rebuilt from the scaled history
		var st := _stock(sym)
		if not st.is_empty():
			moods[sym] = clampf(want / (float(st[2]) * exp(Data.STOCK_GROWTH * ticks) * float(moods.get(st[4], 1.0))), 0.2, 5.0)
		elif not _coin(sym).is_empty():
			fair_log[sym] = log(want)


# ==== better crypto prices (1.7 step 3) =====================================
# One saved record, `market` (v30), kept through a rebirth, a reset and a
# restore like the prices (it is the world, not your save): the crypto mood,
# each coin's all-time high, price alerts and the Bitcoin halving. Moods and
# meme jumps draw their own random numbers (seeded by the save and the minute),
# so the shared ones, and so the robot's seeds, are untouched; `market_plain`
# turns every new move off. Moods move with the prices (a clock set forward
# moves them as time away does, at most a week; set back, nothing), and the
# halving counts paid time only. Nothing shown here tells you where prices go:
# a mood's tilt and the sharp move that ends it cancel on average, Bitcoin
# leads in the same minute (never later), and the halving moves mining only.
# (r13: the alerts are the exception: each game has its own, so a reset or
# another game's restore never brings the last game's.)

static func market_default() -> Dictionary:
	return {"mood": "calm", "since": 0.0, "ath": {}, "alerts": [], "halve": {"era": 0, "t": 0.0}, "m_built": false}


static func _market_clean(v) -> Dictionary:
	## A saved market record made safe: a known mood, numbers that are
	## numbers, alerts for real coins, at most ALERT_MAX of them.
	var d := market_default()
	if typeof(v) != TYPE_DICTIONARY:
		return d
	if Data.MOODS.has(String(v.get("mood", ""))):
		d["mood"] = String(v["mood"])
	var since = v.get("since", 0.0)
	if typeof(since) in [TYPE_FLOAT, TYPE_INT] and is_finite(float(since)):
		d["since"] = float(since)
	if typeof(v.get("ath")) == TYPE_DICTIONARY:
		for sym in (v["ath"] as Dictionary).keys():
			var a = v["ath"][sym]
			if not Data.coin(String(sym)).is_empty() and typeof(a) in [TYPE_FLOAT, TYPE_INT] and is_finite(float(a)) and float(a) > 0.0:
				d["ath"][String(sym)] = float(a)
	if typeof(v.get("alerts")) == TYPE_ARRAY:
		for al in v["alerts"]:
			if typeof(al) != TYPE_DICTIONARY or (d["alerts"] as Array).size() >= Data.ALERT_MAX:
				continue
			var at = al.get("at", 0.0)
			if Data.coin(String(al.get("sym", ""))).is_empty() or not (typeof(at) in [TYPE_FLOAT, TYPE_INT]) or not is_finite(float(at)) or float(at) <= 0.0:
				continue
			(d["alerts"] as Array).append({"sym": String(al["sym"]), "at": float(at), "above": bool(al.get("above", true))})
	if typeof(v.get("halve")) == TYPE_DICTIONARY:
		var era = v["halve"].get("era", 0)
		var t = v["halve"].get("t", 0.0)
		if typeof(era) in [TYPE_FLOAT, TYPE_INT] and is_finite(float(era)):
			d["halve"]["era"] = clampi(int(era), 0, 100000)
		if typeof(t) in [TYPE_FLOAT, TYPE_INT] and is_finite(float(t)):
			d["halve"]["t"] = clampf(float(t), 0.0, Data.HALVING_DAYS * 86400.0)
	d["m_built"] = bool(v.get("m_built", false))
	return d


static func _migrate_v30(d: Dictionary) -> void:
	## 1.7 step 3: a calm market, no alerts, the halving clock at nought.
	## The month chart and the all-time highs are built from the price
	## history on load (_init_market), so they start from what the save had.
	d["market"] = market_default()
	d["hist_m"] = {}


func coin_mood() -> String:
	## The crypto mood now: "calm", "bull", "crash" or "frenzy" (Data.MOODS).
	if market_plain:
		return "calm"
	var id := String(market.get("mood", "calm"))
	return id if Data.MOODS.has(id) else "calm"


func mood_name(id := "") -> String:
	return String(Data.MOODS[id if Data.MOODS.has(id) else coin_mood()]["name"])


func mood_blurb(id := "") -> String:
	return String(Data.MOODS[id if Data.MOODS.has(id) else coin_mood()]["blurb"])


func mood_age_s() -> float:
	## How long this mood has lasted (says nothing about when it ends).
	return maxf(0.0, now() - float(market.get("since", 0.0)))


static func coin_beta(sym: String) -> float:
	## How much of a coin's random move is Bitcoin's (same minute): 1 for BTC.
	return float(Data.COIN_BETA.get(sym, 0.5))


static func mood_scale(sym: String) -> float:
	## A mood's tilt and end move for this coin, against a middling coin:
	## riskier coins move more, coins that follow Bitcoin less move less.
	var c := Data.coin(sym)
	return float(c[3]) / Data.COIN_RISK_MID * coin_beta(sym) if not c.is_empty() else 0.0


static func mood_tilt(lift: float, p_end: float, sym: String) -> float:
	## H1: a coin's log tilt this step in a mood with this lift and chance of
	## ending: set so the tilt and the sharp move back at the end cancel in
	## money (expected price flat), not only in log terms. 0 with no lift.
	if lift == 0.0 or p_end <= 0.0:
		return 0.0
	return -log(1.0 - p_end + p_end * exp(-lift * mood_scale(sym)))


static func fair_move(f: float) -> float:
	## H1: the factor for a jump of f up or 1/f down at even odds (news, meme
	## jumps) made fair in money: both sides scaled by 1 / cosh(log f), so the
	## expected price after it is the price before (a 30% news move reads
	## about +26% or -25%).
	return 1.0 / cosh(log(maxf(f, 1e-9)))


static func mood_end_chance(id: String, m: float) -> float:
	## The chance a mood ends within m minutes: the same every minute.
	return 1.0 - exp(-m / (float(Data.MOODS[id]["hours"]) * 60.0))


func _mood_ends(id: String, rng: RandomNumberGenerator) -> void:
	## The mood `id` ends in this market step: the coins give its lift back
	## at once, then the next mood is drawn. The market tilts each coin by
	## mood_tilt() while a mood lasts (H1), so on average the tilt and the end
	## cancel in money, whatever the mood shows.
	var lift := float(Data.MOODS[id]["lift"])
	if lift != 0.0:
		for c in Data.COINS:
			var f := exp(-lift * mood_scale(c[0]))
			fair_log[c[0]] = float(fair_log.get(c[0], log(float(c[2])))) + log(f)
			prices[c[0]] = price(c[0]) * f
	var total := 0.0
	for k in Data.MOOD_ORDER:
		if k != id:
			total += float(Data.MOODS[k]["weight"])
	var pick := rng.randf() * total
	var next := id
	for k in Data.MOOD_ORDER:
		if k == id:
			continue
		next = k
		pick -= float(Data.MOODS[k]["weight"])
		if pick < 0.0:
			break
	market["mood"] = next
	market["since"] = _tick_t if _tick_t >= 0.0 else now()
	var text: String = Data.MOOD_NEWS[next]
	if Data.MOOD_END.has(id):
		text = "%s. Now: %s" % [Data.MOOD_END[id], mood_name(next)]
	_add_news({"text": text, "sym": "", "pct": 0.0, "mood": next}, true)


func _add_news(item: Dictionary, signal_it: bool) -> void:
	## A headline into the feed (stamped with the step's time), counted so
	## pages refresh. signal_it false: a quiet note (price alerts).
	item["t"] = _tick_t if _tick_t >= 0.0 else now()
	news.append(item)
	_heavy_cache.clear()
	while news.size() > NEWS_MAX:
		news.pop_front()
	_bump("news_total")
	if signal_it and not _quiet:
		market_news.emit(item)


static func news_is_coin(item: Dictionary) -> bool:
	## Crypto news: about a coin, or the crypto mood.
	return item.has("mood") or not Data.coin(String(item.get("sym", ""))).is_empty()


static func news_size(item: Dictionary) -> String:
	## "Small", "Big" or "Huge" from the move a headline caused (Data.NEWS_SIZE);
	## a mood change is Huge, mining news Big; a price alert has no size.
	if item.has("alert"):
		return ""
	if item.has("mood"):
		return "Huge"
	if item.has("mine"):
		return "Big"
	var p := absf(float(item.get("pct", 0.0)))
	if p < Data.NEWS_SIZE[0]:
		return "Small"
	return "Big" if p < Data.NEWS_SIZE[1] else "Huge"


func _market_after() -> void:
	## After each market step: all-time highs, then price alerts.
	var highs: Dictionary = market["ath"]
	for c in Data.COINS:
		var p := price(c[0])
		if p > float(highs.get(c[0], 0.0)):
			highs[c[0]] = p
	var alerts: Array = market["alerts"]
	if alerts.is_empty():
		return
	var keep: Array = []
	for al in alerts:
		var sym := String(al["sym"])
		var p := price(sym)
		var hit := p >= float(al["at"]) if bool(al["above"]) else p <= float(al["at"])
		if not hit:
			keep.append(al)
			continue
		_add_news({"text": "%s is %s %s" % [sym, "over" if bool(al["above"]) else "under", alert_money(float(al["at"]))],
			"sym": sym, "pct": 0.0, "alert": true, "above": bool(al["above"])}, false)
	market["alerts"] = keep


static func alert_money(v: float) -> String:
	## An alert's price as the news and the page say it.
	return money_short(v) if v >= 1000.0 else CUR + _price_figs(v)


static func _price_figs(v: float) -> String:
	## A small price with three significant figures (0.00000812, 1.23, 140).
	if v <= 0.0:
		return "0"
	var d := maxi(0, 2 - int(floor(log(v) / log(10.0) + 1e-9)))
	return String.num(v, mini(d, 12))


func ath(sym: String) -> float:
	## The highest price this coin has reached (in any history kept, then every step).
	return maxf(float((market["ath"] as Dictionary).get(sym, 0.0)), price(sym))


func ath_under_pct(sym: String) -> float:
	## How far under its all-time high the coin is now, in % (0 at the high).
	var a := ath(sym)
	return (1.0 - price(sym) / a) * 100.0 if a > 0.0 else 0.0


# ---- price alerts ----

func alert_block_reason() -> String:
	## "" when one more alert can be set.
	var why := trade_block_reason("coin")
	if why != "":
		return why
	if (market["alerts"] as Array).size() >= Data.ALERT_MAX:
		return "Up to %d alerts" % Data.ALERT_MAX
	return ""


func add_alert(sym: String, at: float) -> bool:
	## Tell me when sym crosses `at` (over it if that is above today's price,
	## else under it): a quiet line in the news, never a pop-up. One use.
	if Data.coin(sym).is_empty() or not is_finite(at) or at <= 0.0 or alert_block_reason() != "" or price(sym) <= 0.0:
		return false
	for al in market["alerts"]:
		if String(al["sym"]) == sym and absf(float(al["at"]) - at) <= at * 1e-9:
			return false   # that one is set already
	(market["alerts"] as Array).append({"sym": sym, "at": at, "above": at > price(sym)})
	_save_soon = true
	_mark()
	return true


func alert_price(sym: String, pct: float) -> float:
	## A price pct% from today's, rounded to three figures (what a choice shows is what it sets).
	return sig3(price(sym) * (1.0 + pct / 100.0))


static func sig3(v: float) -> float:
	if v <= 0.0 or not is_finite(v):
		return v
	return snappedf(v, pow(10.0, floor(log(v) / log(10.0) + 1e-9) - 2.0))


func alerts_for(sym: String) -> Array:
	## This coin's alerts: [{sym, at, above}], in the order set.
	return (market["alerts"] as Array).filter(func(al): return String(al["sym"]) == sym)


func remove_alert(sym: String, at: float) -> bool:
	var alerts: Array = market["alerts"]
	for i in alerts.size():
		if String(alerts[i]["sym"]) == sym and absf(float(alerts[i]["at"]) - at) <= at * 1e-9:
			alerts.remove_at(i)
			_save_soon = true
			_mark()
			return true
	return false


# ---- the Bitcoin halving ----

func halving_era() -> int:
	return int(market["halve"]["era"])


func halving_left_s() -> float:
	## Paid seconds until Bitcoin's next halving.
	return maxf(0.0, Data.HALVING_DAYS * 86400.0 - float(market["halve"]["t"]))


func btc_mine_mult() -> float:
	## Bitcoin mining's pay against other coins: HALVING_LOW just after a
	## halving, climbing to twice that just before the next.
	if market_plain:
		return 1.0
	return Data.HALVING_LOW * pow(2.0, clampf(float(market["halve"]["t"]) / (Data.HALVING_DAYS * 86400.0), 0.0, 1.0))


func coin_mine_mult(sym: String) -> float:
	## How fast mining this coin pays now, 1 = normal: mining news, and for
	## Bitcoin the halving. The Miner and the robot read this one number.
	return float(mine_eff.get(sym, 1.0)) * (btc_mine_mult() if sym == "BTC" else 1.0)


func _tick_halving(dt: float) -> void:
	## Paid time only (_accrue), so a clock moved, a pull-back or a restored
	## backup brings no halving closer or further.
	if market_plain or not (dt > 0.0) or not is_finite(dt):
		return
	var span := Data.HALVING_DAYS * 86400.0
	var t := float(market["halve"]["t"]) + dt
	while t >= span:
		t -= span
		market["halve"]["era"] = halving_era() + 1
		_add_news({"text": "Bitcoin halving: mining Bitcoin now pays half", "sym": "BTC", "pct": -50.0, "mine": false, "halving": true}, true)
	market["halve"]["t"] = t


# ---- the month chart ----

func _build_hist_m() -> void:
	## Each coin and share's 6-hourly history: every 6th hourly point it has,
	## then (before that) a believable walk that ends where those begin.
	## Once per save (old saves, a new market), and for anything added later.
	var rng := RandomNumberGenerator.new()
	rng.seed = 910
	var built := bool(market.get("m_built", false))
	for list in [Data.STOCKS, Data.COINS]:
		for a in list:
			var sym: String = a[0]
			if built and hist_m.has(sym) and not (hist_m[sym] as Array).is_empty():
				continue
			var hh: Array = hist_h.get(sym, [])
			var arr: Array = []
			var i := hh.size() - 1
			while i >= 0 and arr.size() < HIST_M:
				arr.push_front(float(hh[i]))
				i -= 6
			var vol: float = float(a[3]) * 0.2 if list == Data.COINS else 0.006
			var lp := log(float(arr[0]) if not arr.is_empty() and float(arr[0]) > 0.0 else maxf(price(sym), 1e-12))
			while arr.size() < HIST_M:
				lp += rng.randfn(0.0, vol * sqrt(360.0))
				arr.push_front(_sig(exp(lp)))
			hist_m[sym] = arr
	market["m_built"] = true
	_heavy_cache.clear()


func _ath_from_history() -> void:
	## A coin's all-time high starts at the highest price in any history kept.
	var highs: Dictionary = market["ath"]
	for c in Data.COINS:
		var sym: String = c[0]
		if highs.has(sym):
			continue
		var hi := price(sym)
		for store in [price_hist, hist_q, hist_h, hist_m]:
			for v in (store as Dictionary).get(sym, []):
				hi = maxf(hi, float(v))
		highs[sym] = hi


# ==== property ============================================================

func prop_owned(i: int) -> bool:
	return props.has(str(i))


func prop_price(i: int) -> float:
	return float(Data.property(i)[2])


# ---- tree unlock content: the lists the player can use right now ----------

func businesses() -> Array:
	var out: Array = Data.BUSINESSES
	if casino_full():   # the Casino company sits by price, after the hotel
		out = Data.BUSINESSES.duplicate()
		var at := 0
		for i in out.size():
			if String(out[i]["id"]) == Data.GAMING_AFTER:
				at = i + 1
		out.insert(at, Data.GAMING)
	return out + Data.FRONTIER if rb("u_frontier") > 0.0 else out


func property_count() -> int:
	return Data.PROPERTIES.size() + (Data.ISLES.size() if rb("u_isles") > 0.0 else 0)


func collections() -> Array:
	return Data.COLLECTIONS + [Data.RELICS] if rb("u_relics") > 0.0 else Data.COLLECTIONS


func rent_quote(i: int) -> float:
	## Rent a property would pay with no improvements: what the shop shows
	## before you buy it (includes tree bonuses, like prop_rent).
	return prop_price(i) * Data.rent_rate(i) * global_mult() * (1.0 + rb("rent") + rb("all")) * mastery_x("rent") * run_twist_x("rent") * mega_x("rent") + prop_lease()


func prop_lease() -> float:
	## What your companies pay a property an hour to lease space (1.12.x): Data.PROP_LEASE of plain
	## company income (no boosts, twists or demand), the same for each one.
	## It is rent, so a run plan's rent bonus counts here too, and the plan's
	## own cut to companies doesn't: "Rent x2" doubles all of it (1.12.13:
	## Landlord could lower the rent of a few cheap homes).
	## r7: so do Mastery's Rent ranks and a megaproject's Rent perk ("Rent +12%"
	## paid +0.3%: late on the leases are 98% of rent). Mastery's Everything is
	## in the company income already.
	return Data.PROP_LEASE * maxf(0.0, float(_income_parts.get("plain", 0.0))) * run_twist_x("rent") / maxf(0.01, run_twist_x("biz")) * mastery_own_x("rent") * mega_x("rent")


func prop_rent(i: int) -> float:
	if not prop_owned(i):
		return 0.0
	return prop_price(i) * Data.rent_rate(i) * (1.0 + prop_extra(i)) * (1.0 + property_rent_growth(i)) * global_mult() * (1.0 + rb("rent") + rb("all")) * mastery_x("rent") * run_twist_x("rent") * mega_x("rent") + prop_lease()


func prop_held_days(i: int) -> float:
	## Days of paid time you have owned this property (0 to PROP_GROW_DAYS).
	return _held_s(props[str(i)], Data.PROP_GROW_DAYS) / 86400.0 if prop_owned(i) else 0.0


func property_rent_growth(i: int) -> float:
	## How much a property's rent has grown since you bought it (1.4, settled
	## tenants): 0.0 to 1.0 (+4% a day, double after 25 days).
	return Data.PROP_RENT_GROW * prop_held_days(i)


func property_value_growth(i: int) -> float:
	## How much a property's value has grown since you bought it: 0.0 to 0.25.
	return Data.PROP_VALUE_GROW * prop_held_days(i)


func property_rent_full(i: int) -> float:
	## The rent this property will pay once fully grown, with today's
	## improvements and bonuses (what it is heading for).
	var t := prop_lease()   # 1.12.x: the lease doesn't grow with the days
	if not prop_owned(i):
		return (rent_quote(i) - t) * (1.0 + Data.PROP_RENT_GROW * Data.PROP_GROW_DAYS) + t
	return (prop_rent(i) - t) / (1.0 + property_rent_growth(i)) * (1.0 + Data.PROP_RENT_GROW * Data.PROP_GROW_DAYS) + t


func prop_payback_h(i: int) -> float:
	## Hours a property's rent takes to earn back its price: today's rent if
	## you own it, else what it would pay the day you buy it.
	var r := prop_rent(i) if prop_owned(i) else rent_quote(i)
	return prop_price(i) / r if r > 0.0 else INF


func prop_value(i: int) -> float:
	var pr = props.get(str(i))
	if pr == null:
		return 0.0
	var price := prop_price(i)
	var v := price
	var imps: Array = pr["imps"]
	for k in imps.size():
		if imps[k]:
			v += price * float(Data.IMPROVEMENTS[k][1])
	return v * (1.0 + Data.PROP_VALUE_GROW * (_held_s(pr, Data.PROP_GROW_DAYS) / 86400.0))   # property_value_growth(i)


func buy_property(i: int) -> bool:
	_save_soon = true   # a money action: save within a second (closing the app can't undo it)
	if i < 0 or i >= property_count() or prop_owned(i) or cash < prop_price(i) or not unlock_open("property"):
		return false
	cash -= prop_price(i)
	props[str(i)] = {"imps": [false, false, false, false, false], "held": 0.0}
	GameLog.info("invest", "Bought property %d (%s)" % [i, Data.property(i)[0]])
	_task_progress("invest", 1)
	_guard_soft()   # a set price: going back to an older copy gains nothing
	recalc()
	return true


func improve_property(i: int, k: int) -> bool:
	_save_soon = true   # a money action: save within a second (closing the app can't undo it)
	if not prop_owned(i) or k < 0 or k >= Data.IMPROVEMENTS.size():
		return false
	var imps: Array = props[str(i)]["imps"]
	var c := prop_price(i) * float(Data.IMPROVEMENTS[k][1])
	if imps[k] or cash < c:
		return false
	cash -= c
	imps[k] = true
	recalc()
	return true


func sell_property_value(i: int) -> float:
	return prop_value(i) * (1.0 - Data.SELL_TAX)


func sell_property(i: int) -> float:
	_save_soon = true   # a money action: save within a second (closing the app can't undo it)
	if not prop_owned(i):
		return 0.0
	var got := sell_property_value(i)
	GameLog.info("invest", "Sold property %d for %s" % [i, money(got)])
	cash += got
	props.erase(str(i))
	_guard_soft()   # a set price: going back to an older copy gains nothing
	recalc()
	return got


func props_owned() -> int:
	return props.size()


func props_value() -> float:
	var v := 0.0
	for k in props.keys():
		v += prop_value(int(k))
	return v


func rent_per_hour() -> float:
	## Every property's prop_rent(), with what they all share worked out once.
	if props.is_empty():
		return 0.0
	var sh := _rent_shared()
	var v := 0.0
	for k in props.keys():
		var i := int(k)
		if prop_owned(i):
			v += _rent_of(i, sh)
	return v


func _rent_shared() -> Array:
	## What every property's rent shares: worked out once for a walk over them.
	return [global_mult(), 1.0 + rb("rent") + rb("all"), mastery_x("rent"), run_twist_x("rent"), mega_x("rent"), prop_lease()]   # r7: Mastery's rent ranks were left out, so they paid nothing


func _rent_of(i: int, sh: Array) -> float:
	## prop_rent(i) of an owned property, the shared part given (same order of
	## sums, so the same to the last bit: speed_same_test).
	return prop_price(i) * Data.rent_rate(i) * (1.0 + prop_extra(i)) * (1.0 + property_rent_growth(i)) * float(sh[0]) * float(sh[1]) * float(sh[2]) * float(sh[3]) * float(sh[4]) + float(sh[5])


func prop_extra(i: int) -> float:
	## The extra rent from a property's improvements (0.15 = 15%).
	var extra := 0.0
	var imps: Array = props[str(i)]["imps"]
	for k in range(imps.size()):
		if imps[k]:
			extra += float(Data.IMPROVEMENTS[k][2])
	return extra


# ==== collections =========================================================

func item_owned(col: String, i: int) -> bool:
	return items.has("%s:%d" % [col, i])


func collection(col: String) -> Dictionary:
	for c in Data.COLLECTIONS:
		if c["id"] == col:
			return c
	return Data.RELICS if col == "relics" else {}


func collection_count(col: String) -> int:
	var n := 0
	for i in range(collection(col).get("items", []).size()):
		if item_owned(col, i):
			n += 1
	return n


func collection_done(col: String) -> bool:
	var all: Array = collection(col).get("items", [])
	return not all.is_empty() and collection_count(col) == all.size()


func buy_item(col: String, i: int) -> bool:
	if col == "relics" and rb("u_relics") <= 0.0:
		return false
	var all: Array = collection(col).get("items", [])
	if i < 0 or i >= all.size():
		return false   # no such item
	var p: float = all[i][1]
	if item_owned(col, i) or cash < p:
		return false
	cash -= p
	items["%s:%d" % [col, i]] = true
	_task_progress("item", 1)
	recalc()
	return true


func sell_item(col: String, i: int) -> float:
	if not item_owned(col, i):
		return 0.0
	var got: float = float(collection(col)["items"][i][1]) * Data.ITEM_RESALE
	items.erase("%s:%d" % [col, i])
	cash += got
	_task_undo("item")   # 1.11.4 (audit): buy, sell and buy again never counts twice for a goal
	_save_soon = true
	recalc()
	return got


# ==== bulk actions ===========================================================

func fill_all(most := INF) -> int:
	## Buys outlets across all companies, cheapest first, until the money, the
	## space or `most` (the price a button showed) runs out. Returns how many.
	var n := 0
	var spent := 0.0
	while n < 1000:
		var best := ""
		var best_p := INF
		for id in biz.keys():
			if int(biz[id]["units"]) < capacity(id) and unit_price(id) < best_p:
				best = id
				best_p = unit_price(id)
		if best == "" or spent + best_p > most * (1.0 + 1e-9) or not buy_unit(best, false):
			break
		spent += best_p
		n += 1
	if n > 0:
		recalc()
	return n


func expandable() -> Array:
	## Full companies whose next expansion you can start right now.
	var out: Array = []
	for id in biz.keys():
		if int(biz[id]["units"]) >= capacity(id) and can_expand(id):
			out.append(id)
	return out


func expand_all(most := INF) -> int:
	## Starts them cheapest first, for no more than `most` (a button's price).
	var n := 0
	var spent := 0.0
	var ids := expandable()
	ids.sort_custom(func(a, b): return expansion_cost(a) < expansion_cost(b))
	for id in ids:
		var c := expansion_cost(id)
		if spent + c <= most * (1.0 + 1e-9) and start_expansion(id):
			spent += c
			n += 1
	return n


func next_achievement() -> Dictionary:
	## The locked achievement you're closest to, with how far along you are.
	var best := {}
	var best_p := -1.0
	for a in _achievements:
		if achieved.has(a["id"]):
			continue
		var p := clampf(metric(a["m"]) / float(a["goal"]), 0.0, 0.999)
		if p > best_p:
			best_p = p
			best = a
	if best.is_empty():
		return {}
	return {"title": best["title"], "progress": best_p, "how": ach_how(String(best["m"]))}


# ---- secrets (easter eggs) -------------------------------------------------

func secrets_found() -> Dictionary:
	## Secret id -> when found. Saved as numbers in counters ("secret_<id>"),
	## so a rebirth keeps them and no save field is added.
	var out := {}
	for sd in Data.SECRETS:
		var k := "secret_" + String(sd[0])
		if float(counters.get(k, 0.0)) > 0.0:
			out[String(sd[0])] = float(counters[k])
	return out


static func secret_name(id: String) -> String:
	for s in Data.SECRETS:
		if String(s[0]) == id:
			return String(s[1])
	return ""


func find_secret(id: String) -> bool:
	## Marks a secret found (once ever: a rebirth keeps it). True the first
	## time. Unknown ids do nothing. Each secret but the logo (its own gift,
	## claim_logo_egg) pays secret_gift() then, once per save: the mark is
	## in counters (kept by a rebirth), a clock change can't clear it, and
	## the restore guard stops an older backup coming back to find it again.
	if secret_name(id) == "" or secrets_found().has(id):
		return false
	counters["secret_" + id] = maxf(1.0, now())
	var v := 0.0
	if id != "logo":
		v = secret_gift()
		counters["egg_paid_" + id] = v
		_gift_pay(v)
	GameLog.info("game", "Secret found")
	_save_soon = true
	_mark()   # the Secrets medal climbs on the next achievement check
	if secret_found.get_connections().is_empty():
		secrets_held.append([secret_name(id), v])   # w4: found while loading (back after a week): main says so once it listens
	else:
		secret_found.emit(secret_name(id), v)
	return true


func secret_toast(n: String, paid: float) -> String:
	## "Secret found: Sunburn. +£1.2K" (paid: the gift find_secret paid).
	return "Secret found: %s. +%s" % [n, money_short(paid)] if paid > 0.0 else "Secret found: " + n


func secret_gift() -> float:
	## What a secret pays when first found: about half an hour of reward income.
	return safe_money(maxf(Data.SECRET_GIFT_FLOOR, reward_income() * Data.SECRET_GIFT_MIN / 60.0))


func secret_paid(id: String) -> float:
	## What a found secret paid (the logo: every run's gift added up). -1 when
	## unknown: found before 1.11.2, when secrets paid nothing (no back pay).
	return float(counters.get("egg_paid_" + id, -1.0))


func _gift_pay(v: float) -> void:
	## A secret's gift: paid now, kept out of rebirth points (the run's start
	## worth grows by it, like the rebirth gift's companies), and marked so an
	## older backup can't come back to pay it again.
	if v <= 0.0:
		return
	if sim_time < 0.0:
		_guard_soft()
	counters["run_start_cash"] = run_start_worth() + v
	_pay(v)


func logo_egg_ready() -> bool:
	## The Sol logo's gift: not yet taken in this rebirth run (a rebirth clears the mark).
	return float(counters.get("egg_logo", 0.0)) <= 0.0


func logo_egg_amount() -> float:
	return safe_money(maxf(0.0, net_worth()) * Data.EGG_LOGO_SHARE)


func claim_logo_egg(shown := -1.0) -> float:
	## Pays the gift once per rebirth run (a rebirth clears the mark; the
	## secret stays found). 0 if taken.
	## shown: the amount the sheet said, paid as shown (never more than a
	## fifth over today's 5%, so an old sheet can't pay a bigger worth).
	if not logo_egg_ready():
		return 0.0
	var v := logo_egg_amount()
	if shown >= 0.0:
		v = minf(shown, v * 1.2)
	counters["egg_logo"] = 1.0
	counters["egg_paid_logo"] = maxf(0.0, secret_paid("logo")) + safe_money(v)
	_gift_pay(v)
	_save_soon = true
	GameLog.info("game", "Logo gift claimed (%s)" % money(v))
	find_secret("logo")
	return v


func _secret_checks() -> void:
	## Night owl: playing (a tap in the last minute) between 3 and 4 am.
	if not night_owl or secrets_found().has("night") or now() - last_tap_at > 60.0:
		return
	var h := int(Time.get_datetime_dict_from_unix_time(int(_local_now()))["hour"])
	if h >= int(Data.EGG_NIGHT[0]) and h < int(Data.EGG_NIGHT[1]):
		find_secret("night")


func medal_how(m: String) -> String:
	## Same as ach_how (medals are achievements grouped by what they measure).
	return ach_how(m)


func suns_caught_today() -> int:
	## Golden suns caught today (sun_count counts the suns that came).
	return int(counters.get("suns_today", 0)) if int(counters.get("suns_today_day", -1)) == _today() else 0


func ach_how(m: String) -> String:
	## A short plain line on how to earn achievements of this kind ("" if none).
	var t := String(Data.ACH_HOW.get(m, ""))
	return t % sun_per_day() if t.contains("%d") else t


# ==== waiting time ===========================================================

func eta(cost: float) -> String:
	## Roughly how long until you can afford something (see afford_text).
	return afford_text(cost)


func afford_text(cost: float) -> String:
	## Roughly how long until you can afford something. Early on, when tapping
	## for a couple of minutes beats an hour of company income, it says how
	## long to tap ("4 min of tapping"), but only if a steady pace gets there
	## within TAP_PLAN_S (about 13 minutes); otherwise it's the wait from income alone.
	## Empty if you can already afford it, or there's no way to say.
	var plan := afford_plan(cost)
	var s := float(plan["s"])
	if s <= 0.0 or s == INF:
		return ""
	if Kit.desktop:
		# A computer: the one duration style ("45m", "3h 20m", "2d 5h").
		return UI.dur(s) + (" of tapping" if bool(plan["tap"]) else "")
	if bool(plan["tap"]):
		if s < 60.0:
			return "under a minute of tapping"
		return "%d min of tapping" % int(ceil(s / 60.0))
	if s < 60.0:
		return "under a minute"
	if s < 3600.0:
		return "%d min" % int(ceil(s / 60.0))
	if s < 48.0 * 3600.0:
		return "%d h" % int(ceil(s / 3600.0))
	return "%d days" % int(ceil(s / 86400.0))


func tap_pace_per_s() -> float:
	## What steady tapping (Data.TAP_PACE a second, no combo, crit or boost) pays a second.
	return tap_value() * Data.TAP_PACE


func tapping_beats_income() -> bool:
	## Companies earn less in an hour than TAP_BEATS_S seconds of steady tapping
	## (TAP_BEATS_NOW_S while you are tapping: "17 min" for a buy a minute of
	## taps away was no help).
	var tapping := last_tap_at > 0.0 and now() - last_tap_at <= Data.TAP_NOW_S
	return income_per_hour < tap_pace_per_s() * (Data.TAP_BEATS_NOW_S if tapping else Data.TAP_BEATS_S)


func afford_plan(cost: float) -> Dictionary:
	## {s: seconds until cash covers cost (0 now, INF never), tap: true when that
	## time is tapping at a steady pace (income keeps coming in meanwhile)}.
	var need := cost - cash
	if need <= 0.0:
		return {"s": 0.0, "tap": false}
	if tapping_beats_income():
		var ts := need / (tap_pace_per_s() + maxf(0.0, income_per_hour) / 3600.0)
		if ts <= Data.TAP_PLAN_S:
			return {"s": ts, "tap": true}
	if income_per_hour <= 0.0:
		return {"s": INF, "tap": false}
	return {"s": need / income_per_hour * 3600.0, "tap": false}


# ==== next goal =============================================================

func next_goal() -> Dictionary:
	## The cheapest next big step, shown on the Earn screen so there's always
	## something to save for. tab: which tab opens when tapped.
	var c: Array = []
	for b in businesses():
		if not biz.has(b["id"]):
			c.append({"icon": "business", "text": String(b["name"]), "cost": float(b["cost"]), "tab": 1})
			break
	for id in biz.keys():
		if int(biz[id]["units"]) < capacity(id):
			c.append({"icon": "business", "text": "+1 unit · %s" % biz[id]["name"], "cost": unit_price(id), "tab": 1})
	if next_home_cost() > 0.0:
		c.append({"icon": "home", "text": String(Data.HOMES[home + 1][0]), "cost": next_home_cost(), "tab": 3})
	for i in range(property_count()):
		if not prop_owned(i):
			c.append({"icon": "invest", "text": String(Data.property(i)[0]), "cost": prop_price(i), "tab": 2})
	for m in Data.MERGERS:
		if mergers.has(m["id"]):
			continue
		if merger_ready(m):
			c.append({"icon": "pie", "text": String(m["name"]), "cost": float(m["cost"]), "tab": 1})
			continue
		# Not ready: show the next thing it needs that money can buy.
		for n in m["needs"]:
			var st := need_status(n)
			if st[0]:
				continue
			if n[0] == "shares" or n[0] == "crypto":
				# 1.7: never ask for shares or coins before their app is
				# installed: ask for the PC or the app first.
				var app := "stocks" if n[0] == "shares" else "wallet"
				if not pc_owned():
					c.append({"icon": "invest", "text": "A PC for %s" % m["name"], "cost": pc_price(), "tab": 2})
				elif not app_installed(app):
					if app_block_reason(app) == "":
						c.append({"icon": "invest", "text": "%s for %s" % [String(Data.pc_app(app)["name"]), m["name"]], "cost": app_price(app), "tab": 2})
				else:
					var have := book_value(shares if n[0] == "shares" else coins)
					c.append({"icon": "invest", "text": "%s for %s" % [st[1], m["name"]], "cost": float(n[1]) - have, "tab": 2})
			break
		break
	if c.is_empty():
		return {}
	# Skip small stuff: a goal should be worth saving for.
	var big: Array = c.filter(func(g): return float(g["cost"]) >= cash * 0.1)
	if not big.is_empty():
		c = big
	var best: Dictionary = c[0]
	for g in c:
		if float(g["cost"]) < float(best["cost"]):
			best = g
	return best


# ==== next step (1.3.x) =======================================================
# One line for Earn that always says what to do next. In order: something
# ready now (a reward to claim, a useful buy you can afford), else the next
# useful buy and when you can afford it, else a daily goal, else what a
# rebirth would give. When the next buy is a long way off and nothing waits
# (you're stuck), it suggests the cheapest useful step instead. Every price and
# time shown is the real one. Worked out at most every few seconds.

const NEXT_STEP_EVERY_S := 3.0


func next_step() -> Dictionary:
	## {text, kind ("ready", "wait", "goal", "rebirth", "hint"), target (a
	## company id, or "goals", "achievements", "business", "office", "bank",
	## "rebirth", or ""), cost (the real price, 0 if none), wait_s}.
	var t := now()
	if not _ns_cache.is_empty() and absf(t - _ns_at) < NEXT_STEP_EVERY_S:
		return _ns_cache
	_ns_cache = _work_out_next_step()
	_ns_at = t
	return _ns_cache


func _ns_make(text: String, kind: String, target := "", cost := 0.0, wait_s := 0.0) -> Dictionary:
	return {"text": text, "kind": kind, "target": target, "cost": cost, "wait_s": wait_s}


func _buy_text(o: Array) -> String:
	var id := String(o[2])
	match String(o[1]):
		"unit":
			return "Buy a unit for %s" % String(biz[id]["name"])
		"expand":
			return "Expand %s to stage %d" % [String(biz[id]["name"]), int(biz[id]["stage"]) + 1]
		"step":
			return "Upgrade %s" % String(biz[id]["name"])
		"office":
			return "Buy %s" % String(upgrade(id)[1])
		"open":
			return "Open %s" % String(Data.business(id)["name"])
		"away":
			return "Away time %s" % _hours_text(float(away_steps()["next_hours"]))
		"merge":
			for m in Data.MERGERS:
				if String(m["id"]) == id:
					return "Merge into %s" % String(m["name"])
		"mega":
			var nx := mega_next()
			if not nx.is_empty():
				return "Build %s stage %d" % [String(Data.MEGAPROJECTS[int(nx["i"])]["name"]), int(nx["stage"]) + 1]
	return ""


static func _hours_text(h: float) -> String:
	## A whole number of hours: "8h", one style on phones and computers
	## (the away card shows it beside UI.dur's own).
	return UI.dur(h * 3600.0)


static func tap_words() -> String:
	## The first thing to do: tap on a phone, click or Space on a computer.
	return "Click the tower or press Space" if Kit.desktop else "Tap the tower to earn"


static func _wait_text(s: float) -> String:
	if Kit.desktop:
		return UI.dur(s)   # a computer: "45m", "3h 59m", "2d 5h"
	if s < 60.0:
		return "under a minute"
	if s < 3600.0:
		return "%d min" % int(ceil(s / 60.0))
	var m := int(ceil(s / 60.0))
	if m % 60 == 0:
		return "%d h" % (m / 60)
	return "%d h %d min" % [m / 60, m % 60]


func _work_out_next_step() -> Dictionary:
	# 1. Rewards waiting.
	if not rewards.is_empty():
		var total := 0.0
		for rw in rewards:
			total += float(rw.get("amount", 0.0))
		var first: Dictionary = rewards[0]
		var target := "goals"
		match String(first.get("kind", "")):
			"job":
				target = String(first.get("key", "")).get_slice(":", 1)
			"ach":
				target = "goals" if unlock_open("goals") else "achievements"   # the one place to claim
		var txt := ("Collect %s" % money_short(total)) if total > 0.0 else "Collect %d reward%s" % [rewards.size(), "" if rewards.size() == 1 else "s"]
		return _ns_make(txt, "ready", target, 0.0, 0.0)
	# The buys that pay back (best first). A company not yet open counts too.
	var opts := _smart_options(INF).filter(func(o): return String(o[1]) != "office")
	opts.sort_custom(func(x, y): return float(x[0]) < float(y[0]))
	for b in businesses():
		if not biz.has(b["id"]):
			opts.append([INF, "open", String(b["id"]), float(b["cost"])])
			break
	if biz.is_empty() and not opts.is_empty():
		var o0: Array = opts[-1]
		if cash >= float(o0[3]):
			return _ns_make("%s · %s" % [_buy_text(o0), money_short(float(o0[3]))], "ready", "business", float(o0[3]))
		var w0 := _afford_s(float(o0[3]))
		if w0 == INF:
			return _ns_make(tap_words(), "wait", "", float(o0[3]), w0)
		return _ns_make("%s in %s" % [_buy_text(o0), _wait_words(float(o0[3]), w0)], "wait", "business", float(o0[3]), w0)
	# 2. A useful buy you can afford now (best payback first).
	for o in opts:
		if float(o[3]) <= cash and String(o[1]) != "open":
			return _ns_make("%s · %s" % [_buy_text(o), money_short(float(o[3]))], "ready", String(o[2]), float(o[3]))
	# 3. The next buy: the cheapest of the few that pay back best (and a new
	# company or the next Away time step if cheaper).
	var cand: Array = opts.filter(func(o): return String(o[1]) != "open").slice(0, 5)
	for o in opts:
		if String(o[1]) == "open":
			cand.append(o)
	var aw := away_steps()
	if float(aw["next_price"]) > 0.0:
		cand.append([INF, "away", "away", float(aw["next_price"])])
	# 1.11.4 (audit): a merger that is ready and the next megaproject stage
	# are steps too, so late game never falls back to "Tap the tower".
	for m in Data.MERGERS:
		if not mergers.has(String(m["id"])) and merger_ready(m):
			cand.append([INF, "merge", String(m["id"]), float(m["cost"])])
	var mx := mega_next()
	if not mx.is_empty():
		cand.append([INF, "mega", "mega", float(mx["cost"])])
	var best: Array = []
	for o in cand:
		if best.is_empty() or float(o[3]) < float(best[3]):
			best = o
	var wait_s := _afford_s(float(best[3])) if not best.is_empty() else INF
	if not best.is_empty() and float(best[3]) <= cash:
		var tg := "office" if String(best[1]) == "away" else ("business" if String(best[1]) in ["open", "merge", "mega"] else String(best[2]))
		return _ns_make("%s · %s" % [_buy_text(best), money_short(float(best[3]))], "ready", tg, float(best[3]))
	# 4. Stuck: the next buy is far off. Offer a cheaper useful step.
	if wait_s > stuck_after_s():
		var h := _hint()
		if not h.is_empty():
			return h
	if not best.is_empty() and wait_s < INF:
		var tg2 := "office" if String(best[1]) == "away" else ("business" if String(best[1]) in ["open", "merge", "mega"] else String(best[2]))
		return _ns_make("%s in %s" % [_buy_text(best), _wait_words(float(best[3]), wait_s)], "wait", tg2, float(best[3]), wait_s)
	# 5. Nothing left to buy: a daily goal, then what a rebirth would give.
	var g := _goal_step()
	if not g.is_empty():
		return g
	if rebirth_good_time():   # C2: only when the Rebirth page says Good time
		return _ns_make("Rebirth now for %s points" % group(rebirth_pending()), "rebirth", "rebirth")
	return _ns_make(tap_words(), "goal", "")


func _afford_s(cost: float) -> float:
	## Seconds until cash covers `cost` (0 if it already does): steady tapping
	## when that's quicker early on (afford_plan), else income alone.
	return float(afford_plan(cost)["s"])


func _wait_words(cost: float, s: float) -> String:
	## "12 min", or "4 min of tapping" when the wait is tapping time.
	return _wait_text(s) + (" of tapping" if bool(afford_plan(cost)["tap"]) else "")


func _goal_step() -> Dictionary:
	if daily.is_empty() or not unlock_open("goals"):
		return {}
	var tasks: Array = daily.get("tasks", [])
	var done := 0
	var open := ""
	for tk in tasks:
		if bool(tk.get("done", false)):
			done += 1
		elif open == "":
			open = Data.act_words(String(tk["text"]))
	if open == "":
		return {}
	return _ns_make("Daily goals %d of %d · %s" % [done, tasks.size(), open], "goal", "goals")


func service_gain_pct(id: String) -> int:
	## What a service adds now, in whole percent (1.11.4, audit: the hint said
	## the full WELL_KEPT whatever the condition): the well-kept bonus still
	## missing.
	return int(round(Data.WELL_KEPT * (1.0 - well_kept(id)) * 100.0))


func _hint() -> Dictionary:
	## The cheapest useful step while the next buy is far off ({} if none).
	# Service the biggest worn company you can pay for.
	var sid := ""
	for id in biz.keys():
		var c := service_cost(id)
		if condition(id) < 0.9 and c > 0.0 and c <= cash and (sid == "" or biz_income(id) > biz_income(sid)):
			sid = id
	if sid != "":
		return _ns_make("Service %s: +%d%% · %s" % [String(biz[sid]["name"]), service_gain_pct(sid), money_short(service_cost(sid))], "hint", sid, service_cost(sid))
	var jid := _job_free()
	if jid != "":
		return _ns_make("Start a contract at %s" % String(biz[jid]["name"]), "hint", jid)
	var g := _goal_step()
	if not g.is_empty():
		g["kind"] = "hint"
		return g
	if loan().is_empty() and cash >= 1000.0 and term_cap_left() >= 1000.0 and unlock_open("bank"):
		return _ns_make("Lock cash for 1 day: +%d%%" % int(round(float(Data.TERMS[0][1]) * 100.0)), "hint", "bank")
	if rebirth_good_time():
		return _ns_make("Rebirth now for %s points" % group(rebirth_pending()), "hint", "rebirth")
	return {}


# ==== visit notes (1.3.x, on the phone only) ===================================
# The last few visits: when, how long, the page you left from, cash and
# rewards waiting as you left, minutes since your last buy, and how many
# useful buys you could afford. Nothing is sent anywhere; the problem report
# shows a short summary (play_summary) only if you choose to copy it. The game
# uses it to tell when you're stuck sooner for players who visit briefly.

func note_screen(name: String) -> void:
	## Pages call this when they open, so a visit note knows where you left.
	_screen = name.substr(0, 24)


func _start_visit() -> void:
	_visit_start = now()


func _end_visit() -> void:
	if _visit_start < 0.0:
		return
	var t := now()
	var length := t - _visit_start
	if length >= 1.0 and length < 86400.0:
		var waiting := 0.0
		for rw in rewards:
			waiting += float(rw.get("amount", 0.0))
		var since := length if _last_buy_at < _visit_start else t - _last_buy_at
		var afford := 0
		if not biz.is_empty():
			for o in _smart_options(cash):
				if String(o[1]) != "office":
					afford += 1
		visits.append({"start": _visit_start, "len": length, "exit": _screen, "cash": cash,
			"claim": waiting, "since_buy": since / 60.0, "afford": afford})
		while visits.size() > Data.VISITS_KEEP:
			visits.pop_front()
	_visit_start = -1.0


func _visit_lengths() -> Array:
	var out: Array = []
	for vn in visits:
		out.append(float(vn.get("len", 0.0)))
	out.sort()
	return out


func stuck_after_s() -> float:
	## How far off the next buy can be before Earn suggests something cheaper:
	## STUCK_PER_VISIT of your usual visits, between STUCK_MIN_S and STUCK_S
	## (STUCK_S until there are a few visits to go on).
	var lens := _visit_lengths()
	if lens.size() < 3:
		return Data.STUCK_S
	return clampf(float(lens[lens.size() / 2]) * Data.STUCK_PER_VISIT, Data.STUCK_MIN_S, Data.STUCK_S)


func play_summary() -> String:
	## A few lines for the problem report: how visits usually go. No names,
	## times of day or anything personal.
	if visits.is_empty():
		return "Visits: none noted yet"
	var lens := _visit_lengths()
	var n := visits.size()
	var short := 0
	var stuck := 0
	var waiting := 0
	var exits := {}
	for vn in visits:
		if float(vn.get("len", 0.0)) < 60.0:
			short += 1
		if int(vn.get("afford", 0)) == 0:
			stuck += 1
		if float(vn.get("claim", 0.0)) > 0.0:
			waiting += 1
		var e := String(vn.get("exit", "?"))
		exits[e] = int(exits.get(e, 0)) + 1
	var keys := exits.keys()
	keys.sort_custom(func(a, b): return int(exits[a]) > int(exits[b]))
	var top: Array = []
	for k in keys.slice(0, 3):
		top.append("%s %d" % [k, int(exits[k])])
	return "Visits noted: %d, usually %s\nUnder a minute: %d%%; left with nothing to buy: %d%%; left with rewards waiting: %d%%\nLeft from: %s" % [
		n, _wait_text(float(lens[n / 2])), int(round(100.0 * short / n)), int(round(100.0 * stuck / n)),
		int(round(100.0 * waiting / n)), ", ".join(top)]


# ==== home ================================================================

func home_value() -> float:
	return float(Data.HOMES[home][2])


func next_home_cost() -> float:
	return float(Data.HOMES[home + 1][2]) if home + 1 < Data.HOMES.size() else -1.0


func move_home() -> bool:
	## Moves one step up the ladder. The old home isn't sold: you keep it.
	var c := next_home_cost()
	if c < 0.0 or cash < c:
		return false
	cash -= c
	home += 1
	GameLog.info("game", "Moved to %s" % Data.HOMES[home][0])
	recalc()
	return true


func items_value() -> float:
	var v := 0.0
	for k in items.keys():
		var parts: PackedStringArray = k.split(":")
		v += float(collection(parts[0])["items"][int(parts[1])][1])
	return v


# ==== mergers =============================================================

func need_status(n: Array) -> Array:
	## Returns [done: bool, label: String, have: String, progress: float].
	match n[0]:
		"biz":
			var b := Data.business(n[1])
			var st := int(biz[n[1]]["stage"]) if biz.has(n[1]) else 0
			return [st >= int(n[2]), "%s at stage %d" % [b["name"], n[2]], "stage %d" % st if st > 0 else "not owned", clampf(float(st) / float(n[2]), 0, 1)]
		"props":
			return [props_owned() >= int(n[1]), "Own %d properties" % n[1], "%d" % props_owned(), clampf(float(props_owned()) / float(n[1]), 0, 1)]
		"shares":
			var v := book_value(shares)
			return [v >= float(n[1]), "Shares worth %s" % money_short(n[1]), money_short(v), clampf(v / float(n[1]), 0, 1)]
		"crypto":
			var v := book_value(coins)
			return [v >= float(n[1]), "Crypto worth %s" % money_short(n[1]), money_short(v), clampf(v / float(n[1]), 0, 1)]
		"collection":
			var c := collection(n[1])
			var k := collection_count(n[1])
			return [collection_done(n[1]), "Complete %s" % c["name"], "%d of %d" % [k, c["items"].size()], float(k) / float(c["items"].size())]
		"mergers":
			return [mergers.size() >= int(n[1]), "%d other mergers" % n[1], "%d" % mergers.size(), clampf(float(mergers.size()) / float(n[1]), 0, 1)]
	return [false, "?", "", 0.0]


func merger_ready(m: Dictionary) -> bool:
	for n in m["needs"]:
		if not need_status(n)[0]:
			return false
	return true


func merge(id: String) -> bool:
	for m in Data.MERGERS:
		if m["id"] == id:
			if mergers.has(id) or not merger_ready(m) or cash < float(m["cost"]):
				return false
			cash -= float(m["cost"])
			mergers[id] = true
			GameLog.info("game", "Merger done: %s" % id)
			recalc()
			return true
	return false


# ==== totals ==============================================================

func business_value() -> float:
	var v := 0.0
	for id in biz.keys():
		v += biz_value(id)
	return v


func net_worth() -> float:
	## (A Casino night's chips count only up to the pile, so a win that can't
	## be cashed is never wealth.)
	return safe_money(cash + (minf(chips(), night_keep()) if night_active() else chips()) + savings() + terms_total() + terms_waiting() + payouts_total() - loan_owed() + business_value() + book_value(shares) + book_value(coins) + bot_value() + props_value() + items_value() + home_value() + mega_value())


func terms_waiting() -> float:
	## Ended fixed terms waiting in the claim list (your money plus interest):
	## still yours, so net worth (and a rebirth's RBP) count them (a1 M12).
	var v := 0.0
	for r in rewards:
		if String(r.get("kind", "")) == "term":
			v += float(r.get("amount", 0.0))
	return safe_money(v)


func business_per_hour() -> float:
	return float(_income_parts.get("biz", 0.0))


func cap_biz_h() -> float:
	## The company income the dividend and mining limits read: never the x2
	## (r8: it doubled both limits, so capped dividends paid double too).
	return business_per_hour() / (2.0 if ibost_active() else 1.0)


func income_shown_h() -> float:
	## V2: the income an hour Earn and Stats show: companies, dividends and
	## rent, plus what videos pay an hour now (views and merch; sponsors are
	## one-off) and a Rush while it runs (r11: it paid double and no figure
	## said so). Display only: rewards, caps and loans still use income_per_hour.
	return safe_money(income_per_hour + video_pay_per_hour() + (rush_per_hour() if rush_active() else 0.0))


func business_shown_h() -> float:
	## Company income as shown: with a Rush while it runs.
	return safe_money(business_per_hour() + (float(rush_parts()[0]) if rush_active() else 0.0))


func rent_shown_h() -> float:
	return safe_money(rent_per_hour() + (float(rush_parts()[1]) if rush_active() else 0.0))


func recalc() -> void:
	# Every company, share and property uses the same global bonus: work it
	# out once here instead of ~60 times (it scans every collection).
	_gm_live = -1.0
	_gm_frame = -1
	_gm_live = global_mult()
	var b := 0.0
	var plain := 0.0
	_inc_start()
	for id in biz.keys():
		b += biz_income(id)
		plain += biz_income(id, false)
	_inc_live = false
	_income_parts["biz"] = b   # the share bonus cap reads this company income
	_income_parts["plain"] = safe_money(plain)   # 1.12.x: leases read plain company income
	var d := dividends_per_hour()
	var r := rent_per_hour()
	b = safe_money(b)
	d = safe_money(d)
	r = safe_money(r)
	_income_parts = {"biz": b, "div": d, "rent": r, "plain": safe_money(plain)}
	_div_cache.clear()
	_sb_seen = {}
	_lf_x = lf_mult()   # 1.11: Landfall's x2 on companies and rent (dividends come on the hour)
	_lf_e = _lf_extra_h()
	_lf_b = lf_income_bonus() * (b / (2.0 if ibost_active() else 1.0) + r)   # 1.12: the level bonus, on plain companies and rent (like the x2)
	income_per_hour = safe_money(b + d + r) if _lf_e == 0.0 and _lf_b == 0.0 else safe_money(b + d + r + _lf_e + _lf_b)
	cash = safe_money(cash)   # 1.4: never NaN or past MONEY_MAX
	_gm_live = -1.0
	_mark()


# ==== completion ==========================================================

func completion() -> float:
	## 0..1 share of the game finished.
	var bz := 0.0
	for b in Data.BUSINESSES:
		if biz.has(b["id"]):
			var s: Dictionary = biz[b["id"]]
			bz += 0.5 * float(s["stage"]) / Data.MAX_STAGE + 0.5 * float(s["units"]) / float(Data.MAX_STAGE * Data.UNITS_PER_STAGE)
	bz /= Data.BUSINESSES.size()
	var mg := float(mergers.size()) / Data.MERGERS.size()
	# Tree unlock content (island estates, relics, frontier) is a bonus: only
	# the base game counts, so a later run's % means the same as the first.
	var base_props := 0
	for k in props.keys():
		if int(k) < Data.PROPERTIES.size():
			base_props += 1
	var pr := float(base_props) / Data.PROPERTIES.size()
	var total_items := 0
	for c in Data.COLLECTIONS:
		total_items += c["items"].size()
	var base_items := 0
	for k in items.keys():
		if not String(k).begins_with("relics:"):
			base_items += 1
	var it := float(base_items) / float(total_items)
	var ac_n := 0
	for a in _achievements:
		if achieved.has(a["id"]) and String(a["m"]) not in Data.MEDALS_EXTRA:
			ac_n += 1
	var ac := float(ac_n) / float(maxi(1, ach_counted_total()))
	var lv := float(level - 1) / float(Data.MAX_LEVEL - 1)
	var hm := float(home) / float(Data.HOMES.size() - 1)
	return 0.36 * bz + 0.15 * mg + 0.15 * pr + 0.15 * it + 0.10 * ac + 0.04 * lv + 0.05 * hm


# ==== achievements ========================================================

func _build_achievements() -> Array:
	var a: Array = []
	for t in [100, 1000, 10000, 50000]:
		a.append({"id": "taps_%d" % t, "title": "%s taps" % group(t), "m": "taps", "goal": float(t)})
	for e in [4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 20]:  # up to £100Qi, so the late game still has goals
		var g := pow(10.0, e)
		a.append({"id": "worth_%d" % e, "title": "Net worth %s" % money_short(g), "m": "worth", "goal": g})
	for n in [1, 3, 6, 11, Data.BUSINESSES.size()]:
		a.append({"id": "biz_%d" % n, "title": "%d compan%s" % [n, "y" if n == 1 else "ies"], "m": "biz", "goal": float(n)})
	for n in [10, 30, 60, 99]:
		a.append({"id": "stages_%d" % n, "title": "%d expansions" % n, "m": "expansions", "goal": float(n)})
	for n in [1, 5, 10, 20]:
		a.append({"id": "props_%d" % n, "title": "%d propert%s" % [n, "y" if n == 1 else "ies"], "m": "props", "goal": float(n)})
	for e in [4, 7, 10, 12]:
		a.append({"id": "shares_%d" % e, "title": "Shares worth %s" % money_short(pow(10.0, e)), "m": "shares", "goal": pow(10.0, e)})
	for e in [3, 6, 9]:
		a.append({"id": "crypto_%d" % e, "title": "%s crypto profit" % money_short(pow(10.0, e)), "m": "crypto_profit", "goal": pow(10.0, e)})
	for e in [3, 6, 9]:
		a.append({"id": "div_%d" % e, "title": "%s in dividends" % money_short(pow(10.0, e)), "m": "dividends", "goal": pow(10.0, e)})
	for e in [3, 6]:
		a.append({"id": "stake_%d" % e, "title": "%s from locked coins" % money_short(pow(10.0, e)), "m": "stake_earned", "goal": pow(10.0, e)})
	for n in [1, 3, 6]:
		a.append({"id": "cols_%d" % n, "title": "%d collection%s done" % [n, "" if n == 1 else "s"], "m": "collections", "goal": float(n)})
	for n in [1, 25, 60]:
		a.append({"id": "suns_%d" % n, "title": "Catch %d golden sun%s" % [n, "" if n == 1 else "s"], "m": "suns", "goal": float(n)})
	for n in [1, 10, 25]:
		a.append({"id": "deals_%d" % n, "title": "%d deal%s" % [n, "" if n == 1 else "s"], "m": "deals", "goal": float(n)})
	for n in [1, 5, 11]:
		a.append({"id": "managers_%d" % n, "title": "%d manager%s" % [n, "" if n == 1 else "s"], "m": "managers", "goal": float(n)})
	for n in [1, 5, 10, 13, 20, 30]:
		a.append({"id": "rivals_%d" % n, "title": "Beat %d rival%s" % [n, "" if n == 1 else "s"], "m": "rivals", "goal": float(n)})
	for n in [10, 50]:
		a.append({"id": "goals_%d" % n, "title": "%d goals done" % n, "m": "goals", "goal": float(n)})
	for n in [1, 4, 8]:
		a.append({"id": "home_%d" % n, "title": Data.HOMES[n][0], "m": "home", "goal": float(n)})
	for n in range(1, Data.MEGAPROJECTS.size() + 1):   # C3: each finished megaproject
		a.append({"id": "mega_%d" % n, "title": "%d megaproject%s" % [n, "" if n == 1 else "s"], "m": "megas", "goal": float(n)})
	for n in [1, 3, 6]:
		a.append({"id": "merge_%d" % n, "title": "%d merger%s" % [n, "" if n == 1 else "s"], "m": "mergers", "goal": float(n)})
	for n in [5, 10, 20, 25]:
		a.append({"id": "level_%d" % n, "title": "Level %d" % n, "m": "level", "goal": float(n)})
	for n in [1, 5, 10]:
		a.append({"id": "syn_%d" % n, "title": "%d synerg%s" % [n, "y" if n == 1 else "ies"], "m": "synergies", "goal": float(n)})
	for n in [1, 10, 17]:
		a.append({"id": "mile_%d" % n, "title": "%d full compan%s" % [n, "y" if n == 1 else "ies"], "m": "full50", "goal": float(n)})
	# The last one is every Head office upgrade (Away time steps are counted
	# apart). It keeps its old id "office_10" so saves keep it; it used to ask
	# for 10 when there are only 8, so it could never be won.
	for pair in [["office_1", 1], ["office_5", 5], ["office_10", Data.UPGRADES.size()]]:
		var n: int = pair[1]
		a.append({"id": pair[0], "title": "%d head office upgrade%s" % [n, "" if n == 1 else "s"], "m": "upgrades", "goal": float(n)})
	for n in [10, 100]:
		a.append({"id": "boosts_%d" % n, "title": "%d boosts" % n, "m": "boosts", "goal": float(n)})
	for n in range(1, Data.SECRETS.size() + 1):   # secrets: never says how (an extra)
		a.append({"id": "secret_%d" % n, "title": "Secret #%d" % n, "m": "secrets", "goal": float(n)})
	# 1.7: videos and apps (extras: completion() leaves them out, Data.MEDALS_EXTRA).
	for n in [1, 25, 100, 500]:
		a.append({"id": "rec_%d" % n, "title": "Record %d video%s" % [n, "" if n == 1 else "s"], "m": "recorded", "goal": float(n)})
	for n in [1, 25, 100, 500]:
		a.append({"id": "edit_%d" % n, "title": "Edit %d video%s" % [n, "" if n == 1 else "s"], "m": "edited", "goal": float(n)})
	for n in [1, 25, 100, 500]:
		a.append({"id": "upload_%d" % n, "title": "Upload %d video%s" % [n, "" if n == 1 else "s"], "m": "uploaded", "goal": float(n)})
	a.append({"id": "subs_1k", "title": "%s subscribers" % group(int(Data.VID_PAY_SUBS_MIN)), "m": "subs", "goal": Data.VID_PAY_SUBS_MIN})
	for aw in Data.VID_AWARDS:
		a.append({"id": "award_%s" % String(aw[1]).to_lower(), "title": "%s creator award" % String(aw[1]), "m": "subs", "goal": float(aw[0])})
	for n in [6, 9]:
		a.append({"id": "apps_%d" % n, "title": "%d apps installed" % n, "m": "apps", "goal": float(n)})
	return a


func achievements() -> Array:
	return _achievements


func ach_counted_total() -> int:
	## Achievements completion() counts: all but the extras (videos and apps).
	var n := 0
	for a in _achievements:
		if String(a["m"]) not in Data.MEDALS_EXTRA:
			n += 1
	return n


func metric(m: String) -> float:
	match m:
		"taps": return float(taps)
		"worth": return _nw_check if _nw_check >= 0.0 else net_worth()
		"megas": return float(counters.get("megas_done", 0.0))   # C3: finished, in all runs
		"secrets": return float(secrets_found().size())
		"biz": return float(biz.size() - (1 if biz.has(GAMING_ID) else 0))   # the Casino company is tree content: not a step to "17 companies"
		"expansions": return float(counters.get("expansions", 0)) - float(counters.get("gaming_exp", 0))
		"props": return float(props.size())
		"shares": return book_value(shares)
		"crypto_profit": return float(counters.get("crypto_profit", 0.0))
		"dividends": return float(counters.get("dividends_earned", 0.0))
		"stake_earned": return float(counters.get("stake_earned", 0.0))
		"collections":
			var n := 0
			for c in Data.COLLECTIONS:
				if collection_done(c["id"]):
					n += 1
			return float(n)
		"mergers": return float(mergers.size())
		"home": return float(home)
		"deals": return float(counters.get("deals", 0))
		"suns": return float(counters.get("suns", 0))
		"rivals": return float(rivals_beaten())
		"goals": return float(counters.get("goals_done", 0))
		"managers":
			var n := 0
			for id in biz.keys():
				if has_manager(id) and id != GAMING_ID:
					n += 1
			return float(n)
		"level": return float(level)
		"boosts": return float(boosts_used)
		"recorded": return float(channel.get("recorded", 0))
		"edited": return float(channel.get("edited", 0))
		"uploaded": return float(channel.get("uploaded", 0))
		"subs": return float(channel.get("subs", 0.0))
		"apps": return float(apps_installed_count())
		"synergies": return float(synergies.size())
		# r8: free managers from the tree make Better managers "Not needed": it counts, or the last medal can't be won.
		"upgrades": return float(upgrades.size() + int(rb("mgr0") > 0.0 and not has_up("mgr")))
		"full50":
			var n := 0
			for id in biz.keys():
				if id != GAMING_ID and int(biz[id]["units"]) >= Data.MAX_STAGE * Data.UNITS_PER_STAGE:
					n += 1
			return float(n)
	return 0.0


var _nw_check := -1.0   # net worth worked out once per achievement check


static func medal_floor(a: Dictionary) -> float:
	## The least a net worth or rival medal pays: 1% of the net worth it asks
	## for (1.8, the owner's report: "Net worth £10B" paid £500 when a coin
	## jump came before company income). Normal play pays about 3% there
	## anyway (an hour of income), so the pace doesn't move.
	match String(a.get("m", "")):
		"worth":
			return Data.MEDAL_FLOOR_SHARE * float(a["goal"])
		"rivals":
			var n := clampi(int(a["goal"]), 1, Data.RIVALS.size())
			return Data.MEDAL_FLOOR_SHARE * float(Data.RIVALS[n - 1][2])
	return 0.0


func _check_achievements() -> void:
	_secret_checks()
	var got := false
	_nw_check = net_worth()   # up to 16 worth goals read it; work it out once
	_track_run(_nw_check)
	for a in _achievements:
		if achieved.has(a["id"]):
			continue
		if metric(a["m"]) >= float(a["goal"]):
			achieved[a["id"]] = true
			got = true
			GameLog.info("game", "Achievement: %s" % a["title"])
			if String(a["m"]) == "secrets":
				continue   # a secret is its own reward: no cash, no claim
			var reward := maxf(maxf(500.0, reward_income() * 1.0), medal_floor(a))
			add_reward("ach:" + String(a["id"]), "ach", String(a["title"]), reward)   # waits for a tap
	_nw_check = -1.0
	if got:
		recalc()  # each achievement adds a little to all income


# ==== daily tasks =========================================================

func local_date(unix: float) -> Dictionary:
	## The date and time a player reads for a moment, in their own time zone.
	return Time.get_datetime_dict_from_unix_time(int(unix + float(_tz_bias_min) * 60.0))


func _local_now() -> float:
	## Days and weeks roll over at local midnight, not UTC.
	return now() + float(_tz_bias_min) * 60.0


var _tz_bias_min := int(Time.get_time_zone_from_system().get("bias", 0))
var _tz_ms := 0   # when the time zone was last read (a2 L12: summer time or travel moved it until a restart)


func _tz_refresh() -> void:
	## Reads the time zone again once a minute while playing (never in the
	## robot or tests, which set their own).
	if sim_time >= 0.0:
		return
	var t := Time.get_ticks_msec()
	if _tz_ms > 0 and t - _tz_ms < 60000:
		return
	_tz_ms = t
	var b := int(Time.get_time_zone_from_system().get("bias", _tz_bias_min))
	if b != _tz_bias_min:
		_tz_bias_min = b
		_twist_hour = -1   # the local hour moved: twists recalc


func _today() -> int:
	return int(_local_now() / 86400.0)


func _check_streak() -> void:
	## The first open of each new day: the streak (a record only since 1.3.x:
	## missing a day costs nothing), days played, and the next calendar box.
	var today := _today()
	if today <= streak_day:
		# a3 M6: today's box waited for the first-time guide; fill it once the
		# guide is over (the same day only: a clock set back fills nothing).
		if today == streak_day and int(calendar.get("day", -1)) < today and not _gifts_held():
			_fill_calendar(today)
		return  # same day, or the clock went backwards
	streak = streak + 1 if streak_day == today - 1 else 1
	streak_lost = 0   # nothing is lost by missing a day, so nothing to report
	streak_day = today
	_record("best_streak", float(streak))
	_count_day()
	if not _gifts_held():
		_fill_calendar(today)


func _guide_holds_gifts() -> bool:
	## a3 M6: a brand-new game shows the guide, a next step and a gift at once.
	## The day's calendar gift waits until the guide is over (guide.gd sets
	## ui.guide_step while it runs and ui.guide_done at the end). Only a new
	## game (no taps, no company yet) or a guide on screen holds it, so the
	## robot and old saves are never held.
	if bool(ui.get("guide_done", false)):
		return false
	if int(counters.get("days_played", 0.0)) > 1:
		return false   # only on a new game's first day (a guide replayed later holds nothing)
	if ui.has("guide_step"):
		return true
	return taps == 0 and biz.is_empty() and int(counters.get("days_played", 0.0)) <= 1


# ---- days played (1.2) -----------------------------------------------------
# One more each new calendar day the game is opened (a clock set back counts
# nothing). Never resets, not even on a rebirth. Milestones pay about a
# streak gift each, through the claim list.

func _count_day() -> void:
	counters["days_played"] = float(counters.get("days_played", 0.0)) + 1.0
	_ensure_monthly()
	_advance(monthly, "days", 1.0, "monthly")
	var n := int(counters["days_played"])
	if n in Data.DAYS_MILESTONES:
		add_reward("days:%d" % n, "days", "%d days played" % n, maxf(Data.DAYS_REWARD_MIN, reward_income() * Data.DAYS_REWARD_H))


func days_played() -> int:
	return int(counters.get("days_played", 0.0))


func next_days_milestone() -> int:
	## The next milestone day, or 0 once all are passed.
	for m in Data.DAYS_MILESTONES:
		if days_played() < int(m):
			return int(m)
	return 0


# ---- rank title, showcase and medals (1.2, no money) ------------------------

func rank_title(nw := -1.0) -> Dictionary:
	## {title, next_title ("" at the top), next_at, progress 0..1 on a log scale}
	if nw < 0.0:
		nw = net_worth()
	var i := 0
	for k in range(Data.RANKS.size()):
		if nw >= float(Data.RANKS[k][0]):
			i = k
	var out := {"title": String(Data.RANKS[i][1]), "next_title": "", "next_at": 0.0, "progress": 1.0}
	if i + 1 < Data.RANKS.size():
		var lo := maxf(1.0, float(Data.RANKS[i][0]))
		var hi := float(Data.RANKS[i + 1][0])
		out["next_title"] = String(Data.RANKS[i + 1][1])
		out["next_at"] = hi
		out["progress"] = clampf(log(maxf(nw, 1.0) / lo) / log(hi / lo), 0.0, 1.0)
	return out


func showcase() -> Array:
	## Up to four item keys ("watches:2") chosen for Profile; ones no longer owned drop out.
	var out: Array = []
	for k in ui.get("showcase", []):
		if items.has(String(k)) and out.size() < Data.SHOWCASE_MAX:
			out.append(String(k))
	return out


func set_showcase(keys: Array) -> void:
	var out: Array = []
	for k in keys:
		if items.has(String(k)) and not out.has(String(k)) and out.size() < Data.SHOWCASE_MAX:
			out.append(String(k))
	ui["showcase"] = out
	_mark()


func medal_groups() -> Array:
	## Achievements grouped by what they measure, for medals that climb a tier
	## at a time. Ids, rewards and the income bonus are unchanged.
	## [{metric, title, tiers: [{id, title, goal, done, claimed}], level (tiers done), next (index or -1), progress 0..1 to the next}]
	var by := {}
	var order: Array = []
	for a in _achievements:
		var m := String(a["m"])
		if not by.has(m):
			by[m] = []
			order.append(m)
		by[m].append(a)
	var out: Array = []
	for m in order:
		var list: Array = by[m]
		list.sort_custom(func(x, y): return float(x["goal"]) < float(y["goal"]))
		var tiers: Array = []
		var level := 0
		var nxt := -1
		for i in range(list.size()):
			var a: Dictionary = list[i]
			var done := achieved.has(a["id"])
			tiers.append({"id": a["id"], "title": a["title"], "goal": float(a["goal"]), "done": done,
				"claimed": done and reward_for("ach:" + String(a["id"])).is_empty()})
			if done:
				level += 1
			elif nxt < 0:
				nxt = i
		var prog := 1.0
		if nxt >= 0:
			var lo := float(list[nxt - 1]["goal"]) if nxt > 0 else 0.0
			prog = clampf((metric(m) - lo) / maxf(1e-9, float(list[nxt]["goal"]) - lo), 0.0, 1.0)
		out.append({"metric": m, "title": String(Data.MEDALS.get(m, String(list[-1]["title"]))), "tiers": tiers,
			"level": level, "next": nxt, "progress": prog})
	return out


func _ensure_daily() -> void:
	_check_streak()
	if not daily.is_empty() and _today() <= int(daily.get("day", -1)) and not _daily_before_firm():
		_swap_stale_goals(daily, _daily_pool)
		return  # same day, or the clock went backwards
	var pool := _daily_pool()
	pool.shuffle()
	var tasks: Array = []
	for i in range(mini(3, pool.size())):
		tasks.append(_goal_task(pool[i]))
	daily = {"day": _today(), "tasks": tasks}


static func _goal_task(t: Dictionary) -> Dictionary:
	var txt := String(t["text"])
	if txt.contains("%d"):
		txt = txt % int(t["goal"])
	return {"id": t["id"], "text": txt, "goal": t["goal"], "progress": 0, "done": false, "money": t.get("money", false)}


const APP_GOALS := {"record": "camera", "edit": "editor", "upload": "tube"}


func _goal_stale(t: Dictionary) -> bool:
	## V5: an unfinished video goal whose app is gone (after a rebirth the
	## PC and its apps reset).
	if bool(t.get("done", false)):
		return false
	var id := String(t.get("id", ""))
	return APP_GOALS.has(id) and not app_installed(String(APP_GOALS[id]))


func _swap_stale_goals(book: Dictionary, pool_of: Callable) -> void:
	## Replaces stale goals with the first goal in the pool not already
	## there (no random numbers: nothing else in the game moves).
	## With nothing new to offer (a rebirth leaves no company yet), it goes.
	var tasks: Array = book.get("tasks", [])
	var pool: Array = []
	var i := 0
	while i < tasks.size():
		if not _goal_stale(tasks[i]):
			i += 1
			continue
		if pool.is_empty():
			pool = pool_of.call()
		var have := tasks.map(func(x): return String(x["id"]))
		var swap := {}
		for t in pool:
			if String(t["id"]) not in have:
				swap = _goal_task(t)
				break
		_mark()
		if swap.is_empty():
			tasks.remove_at(i)
		else:
			tasks[i] = swap
			i += 1


func _daily_pool() -> Array:
	# Only things you can do today are offered (1.3.x: twelve kinds).
	var pool := [
		{"id": "taps", "text": "Tap %d times", "goal": 200},
		{"id": "boost", "text": "Use the tap boost", "goal": 1},
	]
	if _can_invest():   # 1.7: in its old place, so the day's pick is as before
		pool.insert(1, {"id": "invest", "text": "Invest %d times", "goal": 3})
	if _units_left() >= 5:
		pool.append({"id": "units", "text": "Buy %d units", "goal": 5})
	if expansions_within(86400.0 - fposmod(_local_now(), 86400.0)) >= 1:   # r8: one that can finish today
		pool.append({"id": "expand", "text": "Finish %d expansion", "goal": 1})
	if not biz.is_empty():
		pool.append({"id": "sun", "text": "Catch a golden sun", "goal": 1})
		pool.append({"id": "deal", "text": "Take a deal", "goal": 1})
		var eg := _earn_goal(Data.EARN_GOAL_DAILY_H, Data.EARN_GOAL_DAILY_MIN)
		pool.append({"id": "earn", "text": "Earn %s" % money_short(eg), "goal": eg, "money": true})
	if _any_worn():
		pool.append({"id": "service", "text": "Service a company", "goal": 1})
	if _job_free() != "":
		pool.append({"id": "job", "text": "Start a contract or project", "goal": 1})
	if _item_in_reach():
		pool.append({"id": "item", "text": "Buy a collection item", "goal": 1})
	if level < Data.MAX_LEVEL and level_cost() <= cash + income_per_hour * 8.0:
		pool.append({"id": "level", "text": "Level up", "goal": 1})
	if wheel_ready():
		pool.append({"id": "wheel", "text": "Spin the daily wheel", "goal": 1})
	# 1.7: videos, once their app is installed (so a player without them
	# gets the same day's pick as before).
	if app_installed("camera"):
		pool.append({"id": "record", "text": "Record a video", "goal": 1})
	if app_installed("editor"):
		pool.append({"id": "edit", "text": "Edit a video", "goal": 1})
	if app_installed("tube"):
		pool.append({"id": "upload", "text": "Upload a video", "goal": 1})
	if biz.is_empty():
		pool = [{"id": "taps", "text": "Tap %d times", "goal": 400}]
	return pool


func _can_invest() -> bool:
	## 1.7: "Invest" goals only once there is a way to: Stocks or Coin Wallet
	## installed, or a property within reach (cash plus half a day of income).
	if trade_block_reason("share") == "" or trade_block_reason("coin") == "":
		return true
	var reach := cash + income_per_hour * 12.0
	for i in range(property_count()):
		if not prop_owned(i) and prop_price(i) <= reach:
			return true
	return false


func _daily_before_firm() -> bool:
	## p6 F6: today's goals were made with no company (only "Tap 400 times"),
	## and now there is one: make the day's goals again, once. A finished
	## goal is never taken away.
	if biz.is_empty() or daily.is_empty():
		return false
	var ts: Array = daily.get("tasks", [])
	return ts.size() == 1 and String(ts[0].get("id", "")) == "taps" and float(ts[0].get("goal", 0.0)) == 400.0 and not bool(ts[0].get("done", false))


func _any_worn() -> bool:
	## A company that a service would help (it has worn a little).
	for id in biz.keys():
		if condition(id) < 0.9:
			return true
	return false


func _job_free() -> String:
	## A company that takes contracts or projects and has none running ("" if none).
	for id in biz.keys():
		if Data.JOBS.has(id) and job(id).is_empty():
			return String(id)
	return ""


func _item_in_reach() -> bool:
	## An item you could buy today (cash plus about half a day of income).
	var reach := cash + income_per_hour * 12.0
	for c in collections():
		var its: Array = c["items"]
		for i in range(its.size()):
			if not item_owned(String(c["id"]), i) and float(its[i][1]) <= reach:
				return true
	return false


func daily_tasks() -> Array:
	_ensure_daily()
	_ensure_weekly()
	_ensure_monthly()
	return daily["tasks"]


func daily_reward() -> float:
	return maxf(Data.DAILY_REWARD_MIN, reward_income() * Data.DAILY_REWARD_H)


func _task_progress(id: String, n: float) -> void:
	if id in ["units", "expand", "invest", "item", "level"]:
		_last_buy_at = now()   # for the visit notes: time since the last buy
		_unlock_bought()
	if not unlock_open("goals"):
		return   # C1: goals count from the day they open
	_advance(daily, id, n, "daily")
	_advance(weekly, id, n, "weekly")
	_advance(monthly, id, n, "monthly")


func _task_undo(id: String) -> void:
	## Takes one back from unfinished goals of this kind (a finished goal stays).
	for book in [daily, weekly, monthly]:
		for t in (book as Dictionary).get("tasks", []):
			if t["id"] == id and not t["done"]:
				t["progress"] = maxf(0.0, float(t["progress"]) - 1.0)


func _advance(book: Dictionary, id: String, n: float, scope: String) -> void:
	if book.is_empty():
		return
	for t in book.get("tasks", []):
		if t["id"] == id and not t["done"]:
			t["progress"] = float(t["progress"]) + n
			if float(t["progress"]) >= float(t["goal"]):
				t["done"] = true
				var r := daily_reward() if scope == "daily" else (weekly_reward() if scope == "weekly" else monthly_reward())
				var period := int(book.get("day", book.get("week", book.get("month", 0))))
				t["key"] = "goal:%s:%d:%s" % [scope, period, String(t["id"])]
				t["amt"] = r   # fixed now: waiting to claim never pays more
				add_reward(String(t["key"]), "goal", String(t["text"]), r)   # waits for a tap
				if scope != "monthly":
					_bump("goals_done")
					season_add(Data.SEASON_PTS["daily"] if scope == "daily" else Data.SEASON_PTS["weekly"])
				goal_done.emit(scope, String(t["text"]), r)
				if scope == "daily":
					_advance(monthly, "goals", 1.0, "monthly")
				elif scope == "weekly":
					_advance(monthly, "weeklies", 1.0, "monthly")


func _units_left() -> int:
	## Units that could still be bought, counting future stages.
	var n := 0
	for id in biz.keys():
		n += Data.MAX_STAGE * Data.UNITS_PER_STAGE - int(biz[id]["units"])
	return n


func _can_still_expand() -> bool:
	for id in biz.keys():
		if int(biz[id]["stage"]) < Data.MAX_STAGE:
			return true
	return false


func _week() -> int:
	return _week_of(_local_now())


func _week_of(local_t: float) -> int:
	## Weeks start on Monday (1 Jan 1970 was a Thursday).
	return int(floor((local_t / 86400.0 + 3.0) / 7.0))


func _ensure_weekly() -> void:
	if not weekly.is_empty() and _week() <= int(weekly.get("week", -1)):
		_swap_stale_goals(weekly, _weekly_pool)
		return
	var pool := _weekly_pool()
	pool.shuffle()
	var tasks: Array = []
	for i in mini(3, pool.size()):
		var t: Dictionary = pool[i]
		tasks.append({"id": t["id"], "text": t["text"], "goal": t["goal"], "progress": 0.0, "done": false, "money": t.get("money", false)})
	weekly = {"week": _week(), "tasks": tasks}


func _weekly_pool() -> Array:
	var earn_goal := _earn_goal(Data.EARN_GOAL_WEEKLY_H, Data.EARN_GOAL_WEEKLY_MIN)
	var pool := [
		{"id": "taps", "text": "Tap %s times" % group(800), "goal": 800.0},
		{"id": "earn", "text": "Earn %s" % money_short(earn_goal), "goal": earn_goal, "money": true},
	]
	if _can_invest():   # 1.7: in its old place, so the week's pick is as before
		pool.insert(1, {"id": "invest", "text": "Invest 10 times", "goal": 10.0})
	if pool.size() < 3:
		pool.append({"id": "boost", "text": "Use the tap boost 3 times", "goal": 3.0})   # 1.7: in place of investing before the PC
	if _units_left() >= 30:
		pool.append({"id": "units", "text": "Buy 30 units", "goal": 30.0})
	if expansions_within(week_left()) >= 3:
		pool.append({"id": "expand", "text": "Finish 3 expansions", "goal": 3.0})
	if app_installed("tube"):
		pool.append({"id": "upload", "text": "Upload 5 videos", "goal": 5.0})
	return pool


func weekly_tasks() -> Array:
	_ensure_weekly()
	return weekly["tasks"]


func weekly_reward() -> float:
	return maxf(5000.0, reward_income() * 3.0)


func week_left() -> float:
	return float(_week() + 1) * 7.0 * 86400.0 - 3.0 * 86400.0 - _local_now()


# ---- monthly goals (1.3.x) --------------------------------------------------
# Three a calendar month, one always "Play on 12 days". Each pays
# MONTHLY_REWARD_H hours of income, fixed when finished. The month only ever
# moves forward (like the daily and weekly lists), so setting the clock back
# can't bring a month's goals round again.

func _month() -> int:
	var dt := Time.get_date_dict_from_unix_time(int(_local_now()))
	return int(dt["year"]) * 12 + int(dt["month"]) - 1


func _stages_left() -> int:
	var n := 0
	for id in biz.keys():
		n += Data.MAX_STAGE - int(biz[id]["stage"])
	return n


# The most of each a keen player does in a day, for a list made late in the month.
const MONTH_A_DAY := {"sun": 2, "deal": 3, "taps": 2000, "invest": 10, "units": 40}


func _ensure_monthly() -> void:
	var m := _month()
	if not monthly.is_empty() and m <= int(monthly.get("month", -1)):
		return
	var first: Array = []
	var pool: Array = []
	# r7: a list first made late in the month only asks for what still fits.
	var days := int(ceil(month_left() / 86400.0))
	for pk in Data.MONTHLY_POOL:
		if String(pk[0]) == "days" and int(pk[2]) > days:
			continue
		if String(pk[0]) == "goals" and int(pk[2]) > days * 3:
			continue
		if String(pk[0]) == "weeklies" and int(pk[2]) > (_week_of(_local_now() + month_left() - 1.0) - _week() + 1) * 3:
			continue
		# r8: suns, deals and taps too: no more than could still be done in the days left.
		if MONTH_A_DAY.has(String(pk[0])):
			pk = [pk[0], pk[1], mini(int(pk[2]), int(MONTH_A_DAY[String(pk[0])]) * maxi(1, days)), pk[3]]
		var need := String(pk[3])
		if need == "units" and _units_left() < int(pk[2]):
			continue
		if need == "expand" and expansions_within(month_left()) < int(pk[2]):
			continue
		if String(pk[0]) == "invest" and not _can_invest():
			continue   # 1.7: never ask to invest before there is a way to
		if String(pk[0]) == "days":
			first.append(pk)
		else:
			pool.append(pk)
	pool.shuffle()
	var tasks: Array = []
	for pk in first + pool.slice(0, 3 - first.size()):
		var txt := String(pk[1])
		txt = txt % (group(int(pk[2])) if txt.contains("%s") else int(pk[2]))
		tasks.append({"id": String(pk[0]), "text": txt, "goal": float(pk[2]), "progress": 0.0, "done": false})
	monthly = {"month": m, "tasks": tasks}
	_mark()


func monthly_reward() -> float:
	return maxf(Data.MONTHLY_REWARD_MIN, reward_income() * Data.MONTHLY_REWARD_H)


func monthly_goals() -> Array:
	## [{id, text, have, need, reward, done, claimed}]. reward is fixed once
	## done; until then it is what finishing now would pay.
	_ensure_monthly()
	var out: Array = []
	for t in monthly.get("tasks", []):
		var done := bool(t.get("done", false))
		var key := String(t.get("key", ""))
		out.append({"id": String(t["id"]), "text": String(t["text"]),
			"have": minf(float(t["progress"]), float(t["goal"])), "need": float(t["goal"]),
			"reward": float(t.get("amt", monthly_reward())) if done else monthly_reward(),
			"done": done, "claimed": done and reward_for(key).is_empty()})
	return out


func claim_monthly(i: int) -> float:
	## Pays monthly goal i if it is done and still waiting (0 otherwise).
	_ensure_monthly()
	var tasks: Array = monthly.get("tasks", [])
	if i < 0 or i >= tasks.size() or not bool(tasks[i].get("done", false)):
		return 0.0
	return claim(String(tasks[i].get("key", "")))


func month_left() -> float:
	## Seconds until the next month's goals (local midnight on the 1st).
	var dt := Time.get_date_dict_from_unix_time(int(_local_now()))
	var y := int(dt["year"])
	var mo := int(dt["month"]) + 1
	if mo > 12:
		mo = 1
		y += 1
	var nxt := Time.get_unix_time_from_datetime_dict({"year": y, "month": mo, "day": 1, "hour": 0, "minute": 0, "second": 0})
	return maxf(0.0, float(nxt) - _local_now())


# ---- rewards calendar (1.3.x) -----------------------------------------------
# Seven boxes. The first open of each new day fills the next one and puts its
# gift in the claim list (kind "streak", so it shows where the streak gift
# did). A missed day just waits: the next open fills the next box, never back
# to the start. A day is counted once (the same day, or a clock set back,
# fills nothing), so the calendar can never run ahead of the days you open it.

func calendar_money(box: int) -> float:
	## What box `box` (0..6) pays if it filled now (0 for the Rush box).
	var rw: Array = Data.CAL_REWARDS[clampi(box, 0, Data.CAL_REWARDS.size() - 1)]
	if String(rw[1]) != "cash":
		return 0.0
	return maxf(Data.CAL_MIN, reward_income() * float(rw[0]) / 60.0)


func _fill_calendar(today: int) -> void:
	if calendar.is_empty():
		calendar = {"box": 0, "day": -1, "week": 0}
	if today <= int(calendar.get("day", -1)):
		return
	var box := clampi(int(calendar.get("box", 0)), 0, Data.CAL_REWARDS.size() - 1)
	var wk := int(calendar.get("week", 0))
	var kind := String(Data.CAL_REWARDS[box][1])
	var key := "cal:%d:%d" % [wk, box]
	var amt := calendar_money(box)
	add_reward(key, "streak", "Day %d gift%s" % [box + 1, " · Rush" if kind == "rush" else ""], amt)   # waits for a tap
	if kind == "rush":
		var w := reward_for(key)
		if not w.is_empty():
			w["boost"] = "rush"
	calendar["day"] = today
	calendar["key"] = key
	box += 1
	if box >= Data.CAL_REWARDS.size():
		box = 0
		calendar["week"] = wk + 1
		_bump("cal_weeks")   # a full week of boxes (a Profile badge)
	calendar["box"] = box
	streak_unseen = [int(Data.CAL_REWARDS.size()) if box == 0 else box, amt]
	_mark()


func calendar_state() -> Dictionary:
	## {box: today's box 0..6 (the next one if today's isn't filled yet),
	##  today: filled today?, ready: a calendar gift waits to be claimed,
	##  rewards: [{label, money, kind, done, waiting}] for the seven boxes,
	##  week: full weeks done}. money is fixed once a box fills.
	if calendar.is_empty():
		calendar = {"box": 0, "day": -1, "week": 0}
	var nb := clampi(int(calendar.get("box", 0)), 0, Data.CAL_REWARDS.size() - 1)
	var wk := int(calendar.get("week", 0))
	var filled := int(calendar.get("day", -1)) >= _today()
	var box := nb
	var shown := wk
	if filled:
		box = nb - 1
		if box < 0:
			box = Data.CAL_REWARDS.size() - 1
			shown = wk - 1
	var out: Array = []
	for i in range(Data.CAL_REWARDS.size()):
		var kind := String(Data.CAL_REWARDS[i][1])
		var w := reward_for("cal:%d:%d" % [shown, i])
		var cp = calendar.get("paid", {})
		var paid_v = (cp as Dictionary).get("cal:%d:%d" % [shown, i], null) if typeof(cp) == TYPE_DICTIONARY else null
		var amt := float(w["amount"]) if not w.is_empty() else (float(paid_v) if paid_v is float or paid_v is int else calendar_money(i))
		out.append({"label": "Rush" if kind == "rush" else money_short(amt), "money": amt, "kind": kind,
			"done": i < box or (i == box and filled), "waiting": not w.is_empty()})
	# The box after today's. Past the last one it is next week's first: what it
	# would pay, not what this week's did (r11).
	var after := (box + 1) % out.size()
	var next := String(out[after]["label"])
	if after == 0 and String(Data.CAL_REWARDS[0][1]) == "cash":
		next = money_short(calendar_money(0))
	return {"box": box, "today": filled, "ready": _cal_waiting() > 0, "rewards": out, "week": wk, "next_box": after, "next": next}


func _cal_waiting() -> int:
	var n := 0
	for rw in rewards:
		if String(rw.get("key", "")).begins_with("cal:"):
			n += 1
	return n


func claim_calendar() -> float:
	## Claims every waiting calendar gift (a missed claim stays until now).
	var t := 0.0
	for rw in rewards.duplicate():
		if String(rw.get("key", "")).begins_with("cal:"):
			t += claim(String(rw["key"]))
	return t


# ---- weekly season track (1.2) --------------------------------------------
# Goals, golden suns and the day's first tap add points to one bar a week.
# Reaching a milestone puts a reward in the claim list at once, with its
# amount fixed then (hours of income at that moment), so waiting never pays
# more. Boost milestones (Rush, Frenzy) start when claimed.

func _ensure_season() -> void:
	var w := _week()
	if season.is_empty() or w > int(season.get("week", -1)):
		season = {"week": w, "pts": 0.0, "got": []}


static func _has_int(arr: Array, v: int) -> bool:
	## Saves load numbers back as floats ([1.0].has(1) is false): compare as ints.
	for x in arr:
		if int(x) == v:
			return true
	return false


func season_add(pts: float) -> void:
	if not unlock_open("goals"):
		return   # C1: the season lives in Goals, so it counts once Goals open
	_ensure_season()
	season["pts"] = float(season["pts"]) + pts
	var got: Array = season["got"]
	for i in range(Data.SEASON.size()):
		var m: Array = Data.SEASON[i]
		if _has_int(got, i) or float(season["pts"]) < float(m[0]):
			continue
		got.append(i)
		var key := "season:%d:%d" % [int(season["week"]), i]
		var kind := String(m[1])
		if kind == "cash":
			var amt := maxf(Data.SEASON_MIN_CASH, reward_income() * float(m[2]))
			add_reward(key, "season", "Season · %d pts" % int(m[0]), amt)
		else:
			add_reward(key, "season", "Season · %s" % ("Rush" if kind == "rush" else "Frenzy"), 0.0)
			var r := reward_for(key)
			if not r.is_empty():
				r["boost"] = kind
	_mark()


func season_pts() -> float:
	_ensure_season()
	return float(season["pts"])


func season_week_left_s() -> float:
	return maxf(0.0, week_left())


func season_milestones() -> Array:
	## [{pts, kind ("cash"/"rush"/"frenzy"), amount (cash: fixed once reached,
	## else what it would pay now), reached, claimed, key}]
	_ensure_season()
	var out: Array = []
	var got: Array = season["got"]
	for i in range(Data.SEASON.size()):
		var m: Array = Data.SEASON[i]
		var key := "season:%d:%d" % [int(season["week"]), i]
		var reached: bool = _has_int(got, i)
		var waiting := reward_for(key)
		var amt := 0.0
		if String(m[1]) == "cash":
			amt = float(waiting.get("amount", 0.0)) if not waiting.is_empty() else maxf(Data.SEASON_MIN_CASH, reward_income() * float(m[2]))
		out.append({"pts": float(m[0]), "kind": String(m[1]), "amount": amt, "reached": reached,
			"claimed": reached and waiting.is_empty(), "key": key})
	return out


# ---- rewards you claim with a tap -----------------------------------------

func add_reward(key: String, kind: String, title: String, amount: float) -> void:
	if not reward_for(key).is_empty():
		return
	rewards.append({"key": key, "kind": kind, "title": title, "amount": amount})
	_ns_cache = {}   # the next step's "Collect £X" reads the new total at once
	_mark()


func reward_for(key: String) -> Dictionary:
	for r in rewards:
		if String(r.get("key", "")) == key:
			return r
	return {}


func claim(key: String) -> float:
	## Pays a waiting reward. The amount was fixed when it was earned, so
	## waiting to claim never pays more.
	_save_soon = true   # a money action: save within a second (closing the app can't undo it)
	for i in range(rewards.size()):
		var r: Dictionary = rewards[i]
		if String(r.get("key", "")) == key:
			rewards.remove_at(i)
			_ns_cache = {}
			var v := float(r.get("amount", 0.0))
			match String(r.get("boost", "")):
				"rush":
					rush_until = maxf(rush_until, now()) + Data.RUSH_S
				"frenzy":
					frenzy_until = maxf(frenzy_until, now()) + Data.FRENZY_S
			if key.begins_with("cal:"):
				# r5: the box keeps showing what it paid (not today's price)
				var cp = calendar.get("paid", {})
				var paid: Dictionary = cp if typeof(cp) == TYPE_DICTIONARY else {}
				var wk_tag := key.get_slice(":", 1) + ":"
				for pk in paid.keys():
					if not String(pk).begins_with("cal:" + wk_tag):
						paid.erase(pk)   # only this week's boxes are kept
				paid[key] = v
				calendar["paid"] = paid
			if String(r.get("kind", "")) == "term":
				cash += v   # your own money back plus interest: not "earned"
				_mark()
			else:
				_pay(v)
			GameLog.info("game", "Claimed %s (%s)" % [key, reward_text(r)])
			return v
	return 0.0


static func reward_text(r: Dictionary) -> String:
	## What a reward pays, for the log: cash, or the boost it starts (a
	## season's Rush or Frenzy pays no cash, so never "£0.00").
	var b := String(r.get("boost", ""))
	if b == "rush" or b == "frenzy":
		var t := Data.RUSH_S if b == "rush" else Data.FRENZY_S
		return "%s, %s" % [b.capitalize(), ("%d s" % int(t)) if t < 120.0 else ("%d min" % int(t / 60.0))]
	return money(float(r.get("amount", 0.0)))


func claim_all(kind := "") -> float:
	_save_soon = true   # a money action: save within a second (closing the app can't undo it)
	var total := 0.0
	for r in rewards.duplicate():
		if kind == "" or String(r.get("kind", "")) == kind:
			total += claim(String(r["key"]))
	return total


func unclaimed(kind := "") -> int:
	var n := 0
	for r in rewards:
		if kind == "" or String(r.get("kind", "")) == kind:
			n += 1
	return n


# ==== time ===============================================================

const MONEY_MAX := 1.0e300   # 1.4: every money figure stays below this (far past any real run)


static func safe_money(v: float) -> float:
	## A money figure made safe: NaN becomes 0, anything past MONEY_MAX (inf
	## too) stops there, so sums of them never overflow.
	return clampf(v, -MONEY_MAX, MONEY_MAX) if not is_nan(v) else 0.0


func _earn(v: float, to_cash := false) -> void:
	## Every pound earned comes through here or _pay(). With Auto deposit on
	## it goes to the bank (_bank_in), else to cash.
	v = safe_money(v)
	cash = safe_money(cash + (_bank_in(v) if auto_deposit and not to_cash else v))
	total_earned = safe_money(total_earned + v)
	_day_add(v)
	if v > 0.0:
		counters["run_earned"] = safe_money(float(counters.get("run_earned", 0.0)) + v)   # the head start fades with it
	if v > 0.0 and unlock_open("goals"):   # goals count from the day they open (a "claim it in Goals" before Goals existed)
		_advance(daily, "earn", v, "daily")
		_advance(weekly, "earn", v, "weekly")
	_mark()


func _flow_note(v: float) -> void:
	## Stats (p1 M5): what companies and rent have paid in total, split by
	## their shares of income now (dividends, interest, mining and locks keep
	## their own totals).
	if not (v > 0.0):
		return
	var r := float(_income_parts.get("rent", 0.0))
	var b := float(_income_parts.get("biz", 0.0))
	var rent_v := v * r / (r + b) if r + b > 0.0 else 0.0
	counters["rent_earned"] = safe_money(float(counters.get("rent_earned", 0.0)) + rent_v)
	counters["biz_earned"] = safe_money(float(counters.get("biz_earned", 0.0)) + v - rent_v)


func _pay(v: float) -> void:
	## Rewards: count as earnings but not towards the "earn" goal.
	v = safe_money(v)
	cash = safe_money(cash + (_bank_in(v) if auto_deposit else v))
	total_earned = safe_money(total_earned + v)
	_day_add(v)
	_mark()


func _bump(name: String, by := 1.0) -> void:
	counters[name] = float(counters.get(name, 0.0)) + by


# ==== records (Profile > Records) =========================================
# All-time bests, kept through rebirths (they live in counters). Each also
# keeps when it was set, as "<key>_at".

func _record(key: String, v: float) -> void:
	if v > float(counters.get(key, 0.0)):
		counters[key] = v
		counters[key + "_at"] = now()


func _day_add(v: float) -> void:
	## Money earned today (the calendar day), for the best-day record.
	if v <= 0.0:
		return
	var d := float(_today())
	if float(counters.get("day_key", -1.0)) != d:
		counters["day_key"] = d
		counters["day_earned"] = 0.0
		counters["run_day_earned"] = 0.0
	counters["day_earned"] = float(counters.get("day_earned", 0.0)) + v
	_record("best_day", float(counters["day_earned"]))
	counters["run_day_earned"] = float(counters.get("run_day_earned", 0.0)) + v   # r7: its own count, so a rebirth's day starts at 0 for the new run
	_record("run_best_day", float(counters["run_day_earned"]))   # this run only (a rebirth sets it to 0)


func run_start() -> float:
	## When this run began: the last rebirth, or the game's start for run 1.
	return float(counters.get("run_started", started_at))


func _track_run(nw: float) -> void:
	## Records how long this run took to reach £1B and £10B net worth (once a
	## run), and the best time over every run (never cleared). A run that was
	## already past a mark before these records existed gets -1 ("not known"),
	## never its whole age as a time.
	var known := counters.has("run_tracked")
	counters["run_tracked"] = 1.0
	for pair in [[1.0e9, "1b"], [1.0e10, "10b"]]:
		var key := "run_%s_s" % pair[1]
		if nw >= float(pair[0]) and not counters.has(key) and not known:
			counters[key] = -1.0
		elif nw >= float(pair[0]) and not counters.has(key):
			var took := maxf(0.0, now() - run_start())
			counters[key] = took
			var best := "best_%s_s" % pair[1]
			if not counters.has(best) or took < float(counters[best]):
				counters[best] = took


func _record_company() -> void:
	## The best company's income (r7: kept as you play, not only when Records is open).
	var top_biz := 0.0
	for id in biz.keys():
		top_biz = maxf(top_biz, biz_income(id))
	_record("best_company", top_biz)


func records() -> Array:
	## [title, value, when (unix, 0 = unknown), kind] for the Records page.
	var c := counters
	_record_company()
	_record("best_worth", net_worth())
	return [
		["Top net worth", float(c.get("best_worth", 0.0)), float(c.get("best_worth_at", 0.0)), "money"],
		["Best income", float(c.get("best_income", 0.0)), float(c.get("best_income_at", 0.0)), "rate"],
		["Best day", float(c.get("best_day", 0.0)), float(c.get("best_day_at", 0.0)), "money"],
		["Best company", float(c.get("best_company", 0.0)), float(c.get("best_company_at", 0.0)), "rate"],
		["Biggest tap", float(c.get("best_tap", 0.0)), float(c.get("best_tap_at", 0.0)), "money"],
		["Biggest casino win", float(c.get("casino_best", 0.0)), float(c.get("casino_best_at", 0.0)), "money"],
		["Biggest jackpot", float(c.get("best_jackpot", 0.0)), float(c.get("best_jackpot_at", 0.0)), "money"],
		["Best trade", float(c.get("best_trade", 0.0)), float(c.get("best_trade_at", 0.0)), "money"],
		["Longest streak", float(c.get("best_streak", float(streak))), float(c.get("best_streak_at", 0.0)), "days"],
		["Rebirths", float(rebirth.get("count", 0)), _last_rebirth_at(), "count"],
		["Golden suns caught", float(c.get("suns", 0.0)), float(c.get("suns_at", 0.0)), "count"],
	]


func _last_rebirth_at() -> float:
	## When the latest rebirth was (the newest past run's "at"; 0 with none).
	var runs := past_runs()
	return float(runs.back()["at"]) if not runs.is_empty() else 0.0


func _mark() -> void:
	## Changes are batched and announced at most 10 times a second.
	_div_cache.clear()
	_sb_seen = {}
	_dirty = true
	_change_pending = true


func flush_changes() -> void:
	_change_pending = false
	_change_timer = 0.0
	changed.emit()


func advance(dt: float, earn_income := true) -> void:
	## Moves the game forward. Used each frame and by the simulator.
	if not (dt > 0.0):
		return  # clock went backwards (or NaN): never undo progress
	_div_cache.clear()
	_sb_seen = {}
	_goals_was = metric("goals")
	# Auto deposit: what this step earns waits in _bank_pot until the step's
	# interest is paid, so money earned now never earns for the time before.
	var held := _hold_bank
	_hold_bank = true
	_pay_out()
	_tick_jobs()
	_twist_clock()
	if earn_income:
		_wear(dt)
		_managers_work()
		var flow := income_per_hour - float(_income_parts.get("div", 0.0))   # dividends come on the hour
		if flow > 0.0:
			var fpay := flow * dt / 3600.0
			var lf_s := _lf_on(now() - dt, now())
			if _lf_e != 0.0 or lf_s > 0.0:
				# 1.11: Landfall's x2 pays for the seconds of this step it ran
				# (a long step past its end pays the rest at x1, even when a
				# recalc earlier in this step already took it off).
				fpay = ((flow - _lf_e) * dt + _lf_extra_h(true) * lf_s) / 3600.0
			_earn(fpay)
			_flow_note(fpay)
		_accrue(dt)
		_house_visitors(dt)   # after paying: a long step pays the visitors it started with, never more
	if not held:
		_bank_flush()
	_hold_bank = held
	_pay_dividends()
	_market_timer += dt
	var minutes := int(_market_timer / MARKET_TICK_S)
	_market_timer = fmod(_market_timer, MARKET_TICK_S)
	if minutes > 0:
		# Long gaps (time away) move in 15-minute steps, at most a week's worth.
		var recent := mini(minutes, 120)
		var quarters := mini((minutes - recent) / 15, HIST_H * 4)
		if quarters > 0:
			_catch_up(quarters, now() - float(recent) * 60.0, recent)
		var catching_up := recent > 2
		if catching_up:
			_quiet = true
		_save_soon = true   # prices moved: keep them, so a restart can't re-roll them
		_runner().run(recent, 1, true, now() if catching_up else -1.0)
		_tick_t = -1.0
		_quiet = false
		recalc()
	var built := _finish_expansions()
	mega_tick()        # C3: a megaproject stage built
	city_tick(built)   # 1.10 B4: a city event's goals
	week_tick(built)   # 1.12.x: days 5 to 7's events
	plan_tick()        # the run plan's steps
	_unlock_step(dt)   # C1: open what has been reached
	_hist_timer += dt
	if _hist_timer >= HISTORY_EVERY_S:
		_hist_timer = 0.0
		_record_history()
	if _lf_x != lf_mult():
		recalc()   # 1.11: Landfall's x2 ended (income per hour back to x1)


const WALL_PAY_MAX_S := 5.0   # A6: the longest frame gap paid by the wall clock


func _pull_buffs(back: float) -> void:
	## The clock was set back by `back` seconds: the short boosts and their
	## waits go back with it, so they can't run longer (in play, on a PC while
	## away, and r16 while Sol was shut: clamp_buffs()).
	var t := now()
	for k in ["frenzy_until", "rush_until", "boost_until", "ibost_until", "boost_ready_at", "ibost_ready_at"]:
		if float(get(k)) > t:
			set(k, float(get(k)) - back)
	if float(lf.get("b_until", 0.0)) > t:
		lf["b_until"] = float(lf["b_until"]) - back   # 1.11: Landfall's x2 too
	var lo: Dictionary = lf.get("open", {})
	if float(lo.get("at", 0.0)) > 0.0:
		lo["at"] = float(lo["at"]) - back   # r8: an open match keeps its age (a win paid nothing: "Too short to count")


func _process(delta: float) -> void:
	if sim_time >= 0.0:
		return
	if desktop and _desk_tick():
		# Away from the PC: nothing is paid live (coming back pays it like a
		# closed phone). Changes and saves still go through (a casino autospin).
		_change_timer += minf(delta, 1.0)
		if _change_pending and _change_timer >= CHANGE_EVERY_S:
			flush_changes()
		_save_tick(minf(delta, 1.0))
		return
	# A long frame (a freeze, or the first frame back from the background,
	# which apply_offline has already paid) counts as at most 1 s.
	delta = minf(delta, 1.0)
	_change_timer += delta
	if _change_pending and _change_timer >= CHANGE_EVERY_S:
		flush_changes()
	var was_boosting := ibost_active()
	var tnow := now()
	var wall_gap := tnow - _last_now if _last_now > 0.0 else 0.0   # A6: real time since the last frame
	if _last_now > 0.0 and tnow < _last_now - 1.0:
		_pull_buffs(_last_now - tnow)
	_last_now = tnow
	# A6: a slow frame pays the real time it took (the engine caps delta, so
	# at 5 fps income was 0.67x and a 4 s hitch paid 8%). Up to WALL_PAY_MAX_S;
	# a longer gap is time away (apply_offline) or a freeze and counts 1 s.
	var pay_dt := wall_gap if (wall_gap > delta and wall_gap <= WALL_PAY_MAX_S) else delta
	# The slow tick (D1): income, wear and the rest of advance() run about ten
	# times a second, with every frame's time added up first, so what is paid
	# over time is exactly the same as before.
	_slow_dt += pay_dt
	if _slow_dt >= SLOW_TICK_S:
		_slow_tick()
	# Play time: all open time on a phone; on a PC only while you're active.
	var play := _play_dt(delta)
	tick_deals(play)
	_boost_play_tick(play)
	tick_sun(play)
	auto_tick(delta if auto_idle_on() else play)   # Keep clicking while idle: every open second
	unlock_play(play)   # C1: the rescue rule and the New line count play time
	if was_boosting != ibost_active():
		recalc()
	_check_timer += delta
	if _check_timer >= 1.0:
		# Stats: time played and the best income seen (only while the app is open).
		counters["play_s"] = float(counters.get("play_s", 0.0)) + _check_timer
		_record("best_income", income_shown_h())   # r8: the income shown, videos and all
		if income_per_hour <= 0.0 and float(_ns_cache.get("cost", 0.0)) > 0.0 and cash >= float(_ns_cache["cost"]) and String(_ns_cache.get("kind", "")) != "ready":
			_ns_cache = {}   # r8: with no income nothing else redraws the Next line once you can pay
			_mark()
		_record_company()
		_record("best_worth", net_worth())
		_check_timer = 0.0
		_ensure_daily()
		_ensure_weekly()
		_check_achievements()
		_check_rivals()
	_save_tick(delta)


func _slow_tick() -> void:
	## Pays and ages everything the frames have added up in _slow_dt: one
	## advance() for the lot, then the rush bonus for the same span (at most
	## 1 s per frame went in, so a long first frame after a pause can't pay twice).
	var d := _slow_dt
	_slow_dt = 0.0
	advance(d)
	if rush_active():
		var rush_v := rush_per_hour() * d / 3600.0   # boosts add up (rush_per_hour)
		_earn(rush_v)
		_flow_note(rush_v)


func _save_tick(delta: float) -> void:
	# Full saves every 30 s (the save is ~100 KB, mostly price history), and
	# within a second after a money action or a market move, so closing the
	# app can never undo a trade or re-roll prices.
	_save_timer += delta
	if (_save_soon and _save_timer >= 1.0) or _save_timer >= SAVE_EVERY_S:
		_save_timer = 0.0
		if _dirty or _save_soon:
			_save_soon = false
			if _slow_dt > 0.0:
				_slow_tick()   # the save holds every frame's pay so far
			save_game()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST:
			if what == NOTIFICATION_APPLICATION_PAUSED:
				_app_paused = true   # before any save: a hand in play is written as left
			leaving.emit()   # E3: a take under way puts itself in the save first (pending_take)
			if desktop and desk_away():
				save_game()   # saved_at stays the moment you left (see to_dict)
				if what == NOTIFICATION_WM_CLOSE_REQUEST:
					auto_backup_now("quit")
				return
			_paused_at = now()
			if _slow_dt > 0.0 and sim_time < 0.0:
				_slow_tick()
			_end_visit()
			save_game()
			if what == NOTIFICATION_WM_CLOSE_REQUEST:
				auto_backup_now("quit")   # 1.8 PC: the backup file too
			if sim_time < 0.0 and not desktop:
				write_widget(true)   # the home screen shows the latest figure
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			if desktop:
				# Another window in front, or minimised: still open, but it
				# goes away after DESK_BLUR_S (see _desk_idle_due).
				_desk_focus = false
				_desk_blur_at = now()
				if sim_time < 0.0:
					save_game()
				return
			# Notification shade, a call, another app on top: save, and draw
			# only a few frames a second to spare the battery.
			if sim_time < 0.0:
				save_game()
				Engine.max_fps = 10   # A6: 5 made the game (and its pay) crawl
		NOTIFICATION_APPLICATION_FOCUS_IN:
			if desktop:
				# In front again (a click or key that did it comes back from
				# away; focus alone doesn't: a window closing elsewhere can
				# hand it back with nobody there).
				_desk_focus = true
				if _web_phone() and desk_away():
					_desk_input_at = now()   # A7: a phone's browser tab back in front is play, as a phone app resuming
					_desk_press_at = _desk_input_at
					desk_come_back()
				return
			Engine.max_fps = 60
		NOTIFICATION_APPLICATION_RESUMED:
			_back_to_hand()
			if _paused_at > 0.0:
				# Only time past the latest moment already seen counts, so
				# flicking the clock back and forward can't pay the same hours twice.
				apply_offline(now() - maxf(_paused_at, float(counters.get("clock_seen", 0.0))))
				_paused_at = 0.0
				flush_changes()
			_start_visit()


# ==== desktop: away while the PC is left open ===============================
# A phone closes the app when you put it down; a PC is often left open all
# day. So on the desktop build, being open is not the same as playing: after a
# while with no input (Data.DESK_*), the game goes away exactly like a closed
# phone. Nothing is paid live while away; coming back pays the time through
# apply_offline (the away cap, Away time steps, the away card), and deals,
# golden suns, the boost's play wait and the auto clicker only count active
# time. The phone (desktop false) never runs any of this.

func desk_away() -> bool:
	return _desk_away_at > 0.0


func note_input(event: InputEvent = null) -> void:
	## Any input on the PC. A click, key, wheel or touch is a press: it brings
	## you back from away. A mouse that only moves keeps you here for at most
	## DESK_MOVE_ONLY_S after the last press, and never brings you back.
	## Key repeat (echo) and releases don't count. No event = a press (tests,
	## the robot, the window coming to the front).
	if not desktop:
		return
	var press := true
	if event != null:
		if event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventJoypadButton:
			if not event.is_pressed() or event.is_echo():
				return
		elif event is InputEventMouseMotion or event is InputEventScreenDrag:
			press = false
		elif not (event is InputEventGesture):
			return   # joystick drift, MIDI and the like: nobody is there
	var t := now()
	if press:
		_desk_press_at = t
		_desk_focus = true   # a click or key reaches the window in front
	elif desk_away() or t - _desk_press_at > Data.DESK_MOVE_ONLY_S or t < _desk_press_at:
		return
	_desk_input_at = t
	if desk_away():
		desk_come_back()


func _input(event: InputEvent) -> void:
	## Runs before the screen handles the event, so coming back pays first.
	if desktop:
		note_input(event)


func last_press() -> float:
	## The last click, key, touch or tap (now() clock): 1.10.5, the browser
	## updates by itself only after a while with none (Updater).
	return maxf(_desk_press_at, last_tap_at)


func desk_active() -> bool:
	## Desktop: in front, with input in the last DESK_ACTIVE_S (play time counts).
	if not desktop:
		return true
	var t := now()
	return not desk_away() and _desk_focus and t - _desk_input_at <= Data.DESK_ACTIVE_S and t >= _desk_input_at \
		and t - _desk_press_at <= Data.DESK_MOVE_ONLY_S


func _play_dt(dt: float) -> float:
	## How much of a frame counts as play (deals, suns, the boost's wait, the
	## auto clicker): all of it on a phone, only active time on a PC.
	return dt if desk_active() else 0.0


func desk_play_in(idle_s: float) -> float:
	## Of idle_s seconds left open with no input after the last press, how many
	## count as play (the pacing robot uses this; a smoke check runs the real frames).
	if not desktop:
		return idle_s
	return clampf(minf(idle_s, Data.DESK_ACTIVE_S), 0.0, idle_s)


func _desk_idle_due() -> bool:
	var t := now()
	# First frame, or the clock went back: count from now.
	if _desk_input_at < 0.0 or t < _desk_input_at:
		_desk_input_at = t
	if _desk_press_at < 0.0 or t < _desk_press_at:
		_desk_press_at = t
	if t < _desk_blur_at:
		_desk_blur_at = t
	var lim := desk_idle_limits()
	if _web_phone():
		return not _desk_focus and t - _desk_blur_at >= lim[2]   # A7: a phone isn't idle while its tab is in front
	return t - _desk_input_at >= lim[0] or t - _desk_press_at >= lim[1] \
		or (not _desk_focus and t - _desk_blur_at >= lim[2])


func _note_live_idle() -> void:
	## Saved with the game (in counters, no new field): seconds of live pay
	## with nobody at the PC past the usual 5 minutes (only with Keep running
	## when idle on). The next load counts them towards the away cap.
	if desktop and desk_stay_on and not desk_away() and _desk_input_at > 0.0 and now() - _desk_input_at > Data.DESK_IDLE_S:
		counters["live_idle_s"] = minf(now() - _desk_input_at, offline_cap_h() * 3600.0)
	else:
		counters.erase("live_idle_s")


func desk_idle_limits() -> Array:
	## [no input, mouse only moving, in the background] in seconds before a
	## PC goes away. Keep running when idle (1.10.x, on by default): never,
	## while the window stays open, so a PC left on overnight earns live as
	## open play (1.5.x stopped at the away cap). The PC sleeping is still away.
	if desk_stay_on:
		return [INF, INF, INF]
	return [Data.DESK_IDLE_S, Data.DESK_MOVE_ONLY_S, Data.DESK_BLUR_S]


func _web_phone() -> bool:
	## A7: a phone or tablet in a browser (the web build with the phone design).
	## It has no mouse to wait for: it comes back from away as a phone does,
	## when the tab is in front again.
	return WebHost.on() and not WebHost.wide()


func _desk_tick() -> bool:
	## Each frame on a PC: true while away (the frame then does nothing).
	if not desktop:
		return false
	if desk_away():
		if sim_time < 0.0 and _web_phone() and _desk_focus and not WebHost.hidden():
			_desk_input_at = now()
			_desk_press_at = _desk_input_at
			desk_come_back()   # A7: no press needed on a phone's browser
			return false
		return true
	var t := now()
	if sim_time < 0.0 and _desk_focus and DisplayServer.get_name() != "headless" \
			and DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED:
		_desk_focus = false   # minimised but still marked in front
		_desk_blur_at = t
	var seen := _desk_seen_at
	_desk_seen_at = t
	if seen > 0.0 and t - seen > Data.DESK_GAP_S:
		desk_go_away(seen)   # the PC slept (or froze) with Sol open: that was time away
		return true
	if _desk_idle_due():
		desk_go_away()
		return true
	return false


func desk_go_away(at := -1.0) -> void:
	## Leave as a closed phone does: a visit note and a save. Nothing is paid
	## live until you come back.
	if not desktop or desk_away():
		return
	var seen0 := float(counters.get("clock_seen", 0.0))
	if at > 0.0 and sim_time < 0.0:
		# r14: after a sleep the clock is already past it: a tick now paid the
		# hour's dividends (and built megaprojects) for the whole sleep, past the
		# away cap. The last frames count as time away instead.
		at -= _slow_dt
		_slow_dt = 0.0
	elif _slow_dt > 0.0 and sim_time < 0.0:
		_slow_tick()   # the last frames' pay, before leaving (a save while away paid it late)
	_desk_away_at = at if at > 0.0 else now()
	# After a sleep that tick saw the clock after waking; the gap is time
	# away, paid on coming back from the moment it left, so the seen clock
	# stays at that moment (left at "now", the sleep paid nothing).
	if float(counters.get("clock_seen", 0.0)) > _desk_away_at:
		counters["clock_seen"] = maxf(seen0, _desk_away_at)
	# Time since you last touched it (or last clicked, when only the mouse
	# moved): already paid live, so it counts towards the away cap.
	var since := _desk_away_at - _desk_input_at
	if _desk_away_at - _desk_press_at >= Data.DESK_MOVE_ONLY_S:
		since = _desk_away_at - _desk_press_at
	if not _desk_focus and _desk_blur_at > 0.0:
		since = maxf(since, _desk_away_at - _desk_blur_at)   # in the background: not playing
	var most := maxf(Data.DESK_MOVE_ONLY_S, offline_cap_h() * 3600.0) if desk_stay_on else Data.DESK_MOVE_ONLY_S
	_desk_grace = clampf(since, 0.0, most) if _desk_input_at > 0.0 else 0.0
	_end_visit()
	save_game()   # saved_at = the moment you left, so closing now loses nothing
	if sim_time < 0.0:
		_desk_fps = Engine.max_fps
		Engine.max_fps = 10   # nothing moves while away
	GameLog.info("game", "Desktop: away (no input)")
	desk_away_changed.emit(true)


func desk_come_back() -> void:
	## Back at the PC: the time away is paid as on a phone (apply_offline,
	## capped), and the away card shows if it was long enough.
	if not desk_away():
		return
	var from := _desk_away_at
	_desk_away_at = 0.0
	var t := now()
	_desk_seen_at = t
	if sim_time < 0.0 and t < _last_now - 1.0:
		_pull_buffs(_last_now - t)   # r16: _process never sees a clock set back while away
	_last_now = t
	# Only time past the latest moment already seen counts (as on a phone).
	# The open minutes before going away (since the last input) were paid
	# live; they use up that much of the cap, as if closed at the last touch.
	apply_offline(t - maxf(from, float(counters.get("clock_seen", 0.0))), _desk_grace)
	flush_changes()
	_start_visit()
	if sim_time < 0.0:
		Engine.max_fps = _desk_fps
	desk_away_changed.emit(false)


func key_tap(event: InputEvent, combo_bonus := 1.0) -> float:
	## Desktop: a key that taps the tower goes through here. Only a fresh press
	## taps: key repeat (holding the key) and releases pay nothing and count as
	## nothing. The rest is tap() itself, shared with the mouse: at most 7 paid
	## taps a second, the boost, Frenzy and crits.
	if not key_tap_ok(event):
		return 0.0
	return tap(combo_bonus)


static func key_tap_ok(event: InputEvent) -> bool:
	## True for a key event that may tap (a fresh press, not a repeat). The
	## screen counts its combo only when this is true.
	return event is InputEventKey and event.is_pressed() and not event.is_echo()


func _away_rates(t0: float, t1: float, house_x: float) -> Array:
	## What an hour of [t0, t1] away pays as the companies are now, with no
	## x2 on: [companies and rent, companies as listed, Landfall's level bonus].
	recalc()
	var base := income_per_hour - dividends_per_hour()
	# 1.3: time-window twists (weekend, lunch, night) pay by when the time
	# away happened, not by the rate at the moment you come back.
	for id in biz.keys():
		var cur := twist_mult(id)
		if cur > 0.0:
			base += biz_income(id) * (twist_avg(id, t0, t1) / cur - 1.0)
	if biz.has(GAMING_ID):
		base += biz_income(GAMING_ID) * (house_x - 1.0)   # visitors move while away
	# 1.12.x: time away is paid at no demand (x1): the moment you come back
	# must not set the rate for every hour away.
	for id in demand().keys():
		var dmx := demand_mult(id)
		if dmx > 0.0 and biz.has(id):
			base += biz_income(id) * (1.0 / dmx - 1.0)
	return [base, business_per_hour(), _lf_b]


func _away_pay(t0: float, t1: float) -> float:
	## Companies and rent for the paid time away. Changes nothing itself.
	## (An expansion that finishes away pays its new stage from when you are
	## back: from the moment it finished, once-a-day play reached 90% 0.8 days
	## sooner. BALANCE.md, round 8.)
	if t1 <= t0:
		return 0.0
	var ib_to := ibost_until
	var lf_to := float(lf.get("b_until", 0.0))
	var lf_from := lf_to - Data.LF_BOOST_S
	# Work out income without the x2 boosts, then add the boosted time back.
	ibost_until = 0.0
	lf["b_until"] = 0.0
	var hp := house_pay(GAMING_ID)
	var house_x := house_avg(t0, t1 - t0) / hp if biz.has(GAMING_ID) and hp > 0.0 else 1.0
	var sum := 0.0
	var at := t0
	var earned0 = counters.get("run_earned", 0.0)
	while at < t1:
		var to := t1
		var r := _away_rates(at, to, house_x)
		var e := float(counters.get("run_earned", 0.0))
		if e < Data.EARLY_TO:
			# r8: the head start fades as the run earns, away too: a new
			# rate each time the run has earned AWAY_FADE more.
			var h := maxf(e, Data.EARLY_FROM) * Data.AWAY_FADE / maxf(1.0, r[0] + dividends_per_hour())
			to = minf(t1, at + maxf(60.0, h * 3600.0))
			if to < t1:
				r = _away_rates(at, to, house_x)
		var sum0 := sum
		sum += r[0] * (to - at)
		var ib_s := maxf(0.0, minf(ib_to, to) - at) if ib_to > 0.0 else 0.0
		sum += r[1] * ib_s
		var lf_s := maxf(0.0, minf(lf_to, to) - maxf(lf_from, at)) if lf_to > 0.0 else 0.0
		if lf_s > 0.0:
			# The x2 doubles companies and rent for the seconds it ran; with the
			# business x2 too, companies pay x2 + x2 = x4 (boosts add up). The
			# level bonus is never doubled.
			sum += (Data.LF_BOOST_MULT - 1.0) * (r[0] - r[2]) * lf_s
			sum += r[1] * maxf(0.0, minf(minf(ib_to, lf_to), to) - maxf(lf_from, at))
		counters["run_earned"] = e + (sum - sum0 + dividends_per_hour() * (to - at)) / 3600.0
		at = to
	counters["run_earned"] = earned0
	ibost_until = ib_to
	lf["b_until"] = lf_to
	recalc()   # r14: with the x2 back (dividends were halved for an x2 the income didn't have)
	return sum / 3600.0


func apply_offline(seconds: float, since_input := 0.0) -> void:
	## Income is capped at 8 hours; timers and markets run for real.
	## since_input (desktop only): seconds of this absence already paid live
	## before the game went away (from the last input). They count towards the
	## cap and the time shown, so a PC left open never earns more than a
	## phone closed at the last touch. 0 on a phone.
	var s := maxf(0.0, seconds)
	if s >= Data.EGG_AWAY_S:
		find_secret("away")   # a secret: back after a week away
	var pre := clampf(since_input, 0.0, offline_cap_h() * 3600.0) if is_finite(since_input) else 0.0
	# Roll today's goals first, so things that finish while away can't pay
	# out on yesterday's list.
	_ensure_daily()
	_ensure_weekly()
	_ensure_monthly()
	# Some of the time away counts towards the next deal (up to 2 h), so
	# short-session players still get them.
	# (Time away no longer brings a deal closer: deals come from play time.)
	var capped := minf(s, offline_cap_h() * 3600.0 - pre)
	counters["away_paid_h"] = float(counters.get("away_paid_h", 0.0)) + maxf(0.0, capped) / 3600.0   # the Hands off plan's steps
	var before := cash
	var t_left := now() - s
	var gained := _away_pay(t_left, t_left + capped)   # (dividends: paid by the hour)
	var exp0 := int(counters.get("expansions", 0))
	var mined0 := float(counters.get("mined_value", 0.0))
	var sold0 := float(counters.get("mined_sold", 0.0))
	var staked0 := float(counters.get("stake_earned", 0.0))
	var pay0 := payouts.size()
	var pay_amt0 := 0.0
	for po in payouts:
		pay_amt0 += float(po.get("amount", 0.0))
	var div0 := float(counters.get("dividends_earned", 0.0))
	var int0 := float(counters.get("interest_earned", 0.0))
	var tm0 := float(counters.get("term_matured", 0.0))
	var reinv0 := float(counters.get("div_reinvested", 0.0))
	var paid0 := float(counters.get("loan_paid", 0.0))
	var banked0 := float(counters.get("auto_deposited", 0.0))
	var vid0 := video_earned()
	# Auto deposit: pay earned while away goes to the bank only after the
	# away interest, so it never earns for the hours before it came in.
	var held := _hold_bank
	_hold_bank = true
	_in_offline = true
	_bot_park_at = now() - s + capped if s > capped + 60.0 else -1.0   # 1.8: past the away cap the Bot Trader waits in cash
	mega_hold(s - capped)   # 1.10: a megaproject builds for the paid time only
	_div_live = int(floorf(t_left / 3600.0) - floorf((t_left - pre) / 3600.0))   # r14: as companies' pay (since_input)
	advance(s, false)
	_div_live = 0
	_bot_park_at = -1.0
	_in_offline = false
	_wear(capped)   # 1.3: companies wear for the capped time only
	_house_visitors(capped)   # the casino's visitors move for the paid time only
	recalc()
	_earn(gained)
	_flow_note(gained)
	_accrue(capped)
	_hold_bank = held
	if not held:
		_bank_flush()
	# What came in, apart from loan payments taken while away (those are your
	# own debt, not a loss of earnings), so a loan never hides the Away card.
	# Pay that went to the bank (Auto deposit) counts too.
	var repaid := maxf(0.0, float(counters.get("loan_paid", 0.0)) - paid0)
	var banked := float(counters.get("auto_deposited", 0.0)) - banked0
	# a1 M6: managers start expansions during the time away, at the moment
	# the away pay would have covered each one, not only once you are back.
	var mgr: Array = _managers_away(now() - s, capped, before, maxf(0.0, cash - before + repaid))
	var started := int(mgr[0])
	var reinv := float(counters.get("div_reinvested", 0.0)) - reinv0   # A11: dividends bought into shares were earned too
	var seen0 := [away_earned, away_seconds]   # the card that still waits, if one does
	away_earned = maxf(0.0, cash - before + repaid + banked + float(mgr[1]) + reinv)
	away_seconds = s + pre
	var done := int(counters.get("expansions", 0)) - exp0
	var div_got := float(counters.get("dividends_earned", 0.0)) - div0
	var mined := float(counters.get("mined_value", 0.0)) - mined0
	var lock_got := float(counters.get("stake_earned", 0.0)) - staked0
	var vid_got := video_earned() - vid0
	var term_got := float(counters.get("term_matured", 0.0)) - tm0   # A11: a matured term waits in the claim list
	var pay_amt1 := 0.0
	for po in payouts:
		pay_amt1 += float(po.get("amount", 0.0))
	var parts := {"income": gained, "dividends": div_got, "mined": mined, "staking": lock_got,
		"interest": maxf(0.0, float(counters.get("interest_earned", 0.0)) - int0 - term_got), "terms_waiting": term_got, "deals": maxf(0.0, pay_amt0 - pay_amt1),
		"loan_repaid": repaid, "banked": banked, "expansions": done, "mined_sold": float(counters.get("mined_sold", 0.0)) - sold0, "away_h": (s + pre) / 3600.0, "cap_h": offline_cap_h(),
		"capped_h": maxf(0.0, (s + pre) / 3600.0 - offline_cap_h())}
	parts["deals_paid"] = maxi(0, pay0 - payouts.size())
	parts["managers_started"] = started
	parts["videos"] = vid_got   # 1.7: views pay, sponsors and merch (inside away_earned)
	if away_unseen:
		_away_add(parts, seen0)   # r7: the card is still waiting: it keeps what it says
	else:
		away_parts = parts
	away_notes = _away_notes_of(away_parts)
	away_unseen = away_unseen or (s + pre >= 600.0 and (away_earned >= 1.0 or not rewards.is_empty()))
	# a1 M11: the clock is behind the latest time the game has seen (set
	# back), so the time away since then isn't paid yet. Say so, once.
	var behind := clock_behind_s()
	away_parts["clock_behind_h"] = behind / 3600.0
	if behind >= 600.0 and absf(float(counters.get("clock_note", 0.0)) - float(counters.get("clock_seen", 0.0))) > 1.0:
		counters["clock_note"] = float(counters.get("clock_seen", 0.0))
		away_notes.append("Your clock is %s behind. Away pay waits for it" % _hours_text(behind / 3600.0))
		away_unseen = true
	if s > 60.0:
		GameLog.info("game", "Away for %s, earned %s (income %s/h)" % [clock(s), money(away_earned), money(income_per_hour)])
	if now() >= _last_now:
		_last_now = now()   # A6: the first frame back doesn't pay the gap again (a clock set back is left for _process to see)
	_ensure_daily()
	_ensure_weekly()
	_check_achievements()
	recalc()   # the head start fades with what was earned away: Earn shows the rate now, not the one before (a unit bought next no longer seems to cut income)


func _away_add(parts: Dictionary, was: Array) -> void:
	## Another time away before the card was read (a quick look at a message
	## once wiped a week's card): both are added up. The same dictionary is
	## kept, so its PC notes stay (PcNews).
	away_earned += float(was[0])
	away_seconds += float(was[1])
	for k in parts.keys():
		if k != "cap_h":
			away_parts[k] = away_parts.get(k, 0) + parts[k]
	# The hours paid, all told: what "Paid for" says when some weren't.
	var h := away_seconds / 3600.0
	away_parts["cap_h"] = h - float(away_parts["capped_h"]) if float(away_parts["capped_h"]) > 0.01 else maxf(float(parts["cap_h"]), h)


func _away_notes_of(p: Dictionary) -> Array:
	## The card's short lines, from its parts.
	var out: Array = []
	var done := int(p["expansions"])
	if done > 0:
		out.append("%d expansion%s done" % [done, "" if done == 1 else "s"])
	if int(p["deals_paid"]) > 0:
		out.append("Quick deals paid")
	if float(p["dividends"]) >= 0.01:
		out.append("Dividends paid %s" % money_short(float(p["dividends"])))
	if float(p["mined"]) >= 1.0:
		out.append("Mined %s of crypto" % money_short(float(p["mined"])))
	if float(p["staking"]) >= 1.0:
		out.append("Locked coins earned %s" % money_short(float(p["staking"])))
	if float(p["videos"]) >= 1.0:
		out.append("Videos earned %s" % money_short(float(p["videos"])))
	if float(p["capped_h"]) > 0.0:
		out.append("Capped at %s" % _hours_text(offline_cap_h()))
	if float(p["terms_waiting"]) >= 1.0:
		out.append("Fixed term ended: money waiting to claim")
	var started := int(p["managers_started"])
	if started > 0:
		out.append("Managers started %d expansion%s" % [started, "" if started == 1 else "s"])
	return out


# ==== bank =================================================================

func savings() -> float:
	return float(bank.get("saved", 0.0))


func savings_per_hour() -> float:
	## Interest an hour on savings, capped against base income. Nothing while
	## you owe the bank (1.4: borrow or save, never both, so a cheap loan can't
	## be parked in savings for profit).
	if savings_paused():
		return 0.0
	return minf(savings() * Data.BANK_RATE_H, _savings_cap_h())


func savings_earn_at(saved: float) -> float:
	## What this much in savings would really earn an hour now (savings_per_hour
	## asked with the amount for a moment, then put back).
	var keep := savings()
	bank["saved"] = maxf(0.0, saved)
	var v := savings_per_hour()
	bank["saved"] = keep
	return v


func savings_paused() -> bool:
	## True while a loan runs: savings then earn no interest.
	return not loan().is_empty()


func _savings_cap_h() -> float:
	return maxf(cap_income(), Data.BANK_CAP_FLOOR) * Data.BANK_CAP


func cap_income() -> float:
	## Income the 1.4 caps on savings interest and coin locks are measured
	## against: plain company income plus rent, without dividends, so they
	## can't ride the late dividend snowball (and without the x2 boost).
	return float(_income_parts.get("plain", 0.0)) + float(_income_parts.get("rent", 0.0))


func savings_rate_now() -> Dictionary:
	## {per_h: interest an hour now, full_rate_up_to: savings that still earn
	## the full BANK_RATE_H (above it interest stops growing), rate_h: that
	## rate, capped: true when savings are past it}.
	var up_to := _savings_cap_h() / Data.BANK_RATE_H
	return {"per_h": savings_per_hour(), "full_rate_up_to": up_to, "rate_h": Data.BANK_RATE_H, "capped": savings() > up_to,
		"paused": savings_paused()}


func deposit(amount: float) -> bool:
	if not unlock_open("bank"):
		return false   # C1
	amount = minf(amount, cash)
	if amount < 0.01:
		return false
	cash -= amount
	bank["saved"] = savings() + amount
	recalc()
	save_game()
	return true


func withdraw(amount: float) -> bool:
	amount = minf(amount, savings())
	if amount < 0.01:
		return false
	bank["saved"] = savings() - amount
	cash += amount
	recalc()
	save_game()
	return true


func loan() -> Dictionary:
	return bank.get("loan", {})


func loan_limit() -> float:
	return maxf(Data.LOAN_MIN, base_income() * Data.LOAN_MAX_H)


func minus_most() -> float:
	## pt4: the deepest minus a real game reaches: loan payments are the
	## only way below £0, about one loan's payments (income pays a minus off
	## first), with room for a loan taken in the minus and for an income that
	## has fallen since. Past this, the value is damaged.
	var l := loan()
	var biggest := maxf(2.0 * loan_limit(), float(l.get("amount", 0.0)) if _num(l.get("amount")) else 0.0)
	return biggest * (1.0 + loan_fee_most() * (1.0 + Data.LOAN_HEAT_X * Data.LOAN_HEAT_MAX))


# ---- loans (1.11.x: terms, interest by the hour, pay back any time) ---------
# bank["loan"] = {amount (borrowed), owed (still owed, before interest), rate_h
# (interest an hour on owed), acc (interest run up to `at`, unpaid), at,
# paid_int (interest paid so far), fee_min (the least interest in all), next
# (the next payment's time), left (payments left), payments, every_h, term_h}.
# Each payment is the interest so far plus owed / left; the last one also
# tops interest up to fee_min. Paying early pays the interest so far first,
# then what you owe, so later interest (and payments) drop at once. A loan
# from before 1.11.x was moved over (game_save) with rate_h 0 and fee_min 0:
# the same payments, the same total, as it was taken.

static func loan_fee_most() -> float:
	## The dearest term's interest held to the end (for limits on the minus).
	var most := 0.0
	for t in Data.LOAN_TERMS:
		most = maxf(most, float(t[1]))
	return most


static func loan_term(i: int) -> Dictionary:
	## Term i of Data.LOAN_TERMS: {i, hours, fee (interest held to the end),
	## payments, every_h, rate_h (interest an hour on what is owed)}.
	var t: Array = Data.LOAN_TERMS[clampi(i, 0, Data.LOAN_TERMS.size() - 1)]
	var n := int(t[2])
	var every := float(t[0]) / float(n)
	# Held to the end the balance falls by owed/n each payment, so interest
	# is rate * amount * every * (n + 1) / 2: that is the fee.
	var rate := float(t[1]) / (every * float(n + 1) / 2.0)
	return {"i": clampi(i, 0, Data.LOAN_TERMS.size() - 1), "hours": float(t[0]), "fee": float(t[1]), "payments": n, "every_h": every, "rate_h": rate}


func loan_heat() -> float:
	## Recent borrowing, in loans: each loan adds 1, and it falls by 1 every
	## Data.LOAN_HEAT_DAYS days (never under 0, never past LOAN_HEAT_MAX).
	var h := float(counters.get("loan_heat", 0.0))
	if h <= 0.0:
		return 0.0
	var gone := maxf(0.0, _loan_now() - float(counters.get("loan_heat_at", 0.0))) / (Data.LOAN_HEAT_DAYS * 86400.0)
	return clampf(h - gone, 0.0, Data.LOAN_HEAT_MAX)


func loan_heat_mult() -> float:
	## What a new loan's interest is multiplied by now (1 with no recent loan).
	return 1.0 + Data.LOAN_HEAT_X * loan_heat()


func loan_fee_now(term: int) -> float:
	## A term's interest held to the end for a loan taken now (its price x the
	## recent-borrowing multiplier).
	return float(loan_term(term)["fee"]) * loan_heat_mult()


static func loan_fee_of(l: Dictionary) -> float:
	## The interest a running loan pays if held to the end, as a share.
	return float(l.get("rate_h", 0.0)) * float(l.get("every_h", 0.0)) * float(int(l.get("payments", 0)) + 1) / 2.0


func _loan_new(amount: float, term: int, t: float) -> Dictionary:
	var lt := loan_term(term)
	return {"amount": amount, "owed": amount, "rate_h": float(lt["rate_h"]) * loan_heat_mult(), "acc": 0.0, "at": t, "paid_int": 0.0,
		"fee_min": amount * Data.LOAN_MIN_FEE, "next": t + float(lt["every_h"]) * 3600.0, "left": int(lt["payments"]),
		"payments": int(lt["payments"]), "every_h": float(lt["every_h"]), "term_h": float(lt["hours"]), "term": int(lt["i"])}


func _loan_now() -> float:
	## The loan's clock: never behind the latest time the game has seen, so
	## a clock set back stops neither interest nor payments.
	return maxf(now(), float(counters.get("clock_seen", 0.0)))


static func _loan_acc_at(l: Dictionary, t: float) -> float:
	## Unpaid interest at time t (never less than at `at`: a clock moved back
	## takes nothing off).
	return float(l["acc"]) + float(l["rate_h"]) * float(l["owed"]) * maxf(0.0, t - float(l["at"])) / 3600.0


static func _loan_topup(l: Dictionary, acc: float) -> float:
	## What closing the loan now adds so its interest reaches fee_min.
	return maxf(0.0, float(l.get("fee_min", 0.0)) - float(l.get("paid_int", 0.0)) - acc)


static func loan_schedule(l: Dictionary, t: float) -> Array:
	## Each payment still to come on loan `l` from time t if it runs to its
	## end, as _bank_tick takes them: [{t, amount}] (the last with its top-up
	## to fee_min). The PC's loan line draws these; they add up to
	## loan_left_total() (or a quote's total).
	var out: Array = []
	if l.is_empty():
		return out
	var at := maxf(t, float(l["at"]))
	var acc := _loan_acc_at(l, at)
	var b := float(l["owed"])
	var paid_int := float(l.get("paid_int", 0.0))
	var left := int(l["left"])
	var nx := float(l["next"])
	var tp := at
	for k in left:
		acc += float(l["rate_h"]) * b * maxf(0.0, nx - tp) / 3600.0
		var part := b / float(left - k)
		out.append({"t": nx, "amount": acc + part})
		paid_int += acc
		acc = 0.0
		b -= part
		tp = maxf(tp, nx)
		nx += float(l["every_h"]) * 3600.0
	if not out.is_empty():
		out.back()["amount"] = float(out.back()["amount"]) + maxf(0.0, float(l.get("fee_min", 0.0)) - paid_int)
	return out


static func _loan_outflow(l: Dictionary, t: float) -> float:
	## Everything still to pay from time t if the loan runs to its end.
	var total := 0.0
	for p in loan_schedule(l, t):
		total += float(p["amount"])
	return total


func loan_quote_schedule(amount: float, term: int, t: float) -> Array:
	## The payments a new loan of `amount` on this term would make from t.
	return loan_schedule(_loan_new(maxf(0.0, amount), term, t), t)


func loan_owed() -> float:
	## What paying the whole loan off now costs: what you owe, the interest so
	## far, and the top-up to the 2% least. (Net worth takes this off.)
	var l := loan()
	if l.is_empty():
		return 0.0
	var acc := _loan_acc_at(l, _loan_now())
	return float(l["owed"]) + acc + _loan_topup(l, acc)


func loan_left_total() -> float:
	## Everything still to pay if the loan runs to its end.
	return _loan_outflow(loan(), _loan_now())


func loan_next_payment() -> float:
	## The next payment's amount, as _bank_tick will take it.
	var l := loan()
	if l.is_empty():
		return 0.0
	var acc := _loan_acc_at(l, maxf(_loan_now(), float(l["next"])))
	var pay := acc + float(l["owed"]) / float(maxi(1, int(l["left"])))
	return pay + (_loan_topup(l, acc) if int(l["left"]) <= 1 else 0.0)


func loan_interest_rate() -> float:
	## The running loan's interest an hour on what you owe (0 for a loan from
	## before 1.11.x, which kept its flat fee).
	return float(loan().get("rate_h", 0.0))


func take_loan(amount: float, term := Data.LOAN_TERM_DEFAULT) -> bool:
	## One loan at a time, on one of Data.LOAN_TERMS; paid back in payments
	## every 8 h, or early with pay_loan().
	if not is_finite(amount) or loan_block_reason() != "" or amount < 1.0 or amount > loan_limit() + 0.01:
		return false
	if term < 0 or term >= Data.LOAN_TERMS.size():
		return false
	bank["loan"] = _loan_new(amount, term, _loan_now())   # its own terms: a rule change never alters a running loan
	counters["loan_heat"] = loan_heat() + 1.0   # the next loan costs more for a while
	counters["loan_heat_at"] = _loan_now()
	cash += amount
	_bump("loans")
	_guard_soft()   # a code from before it can't come back
	GameLog.info("bank", "Loan %s over %d h, %d payments" % [money(amount), int(loan_term(term)["hours"]), int(loan_term(term)["payments"])])
	recalc()
	save_game()
	return true


func pay_loan(amount: float) -> float:
	## Pays `amount` of the loan now (from cash): the interest so far first,
	## then what you owe, so later interest and payments drop at once. All
	## of it (loan_owed()) closes the loan. Returns what was paid (0: none).
	var l := loan()
	if l.is_empty() or not is_finite(amount) or not (cash > 0.0):
		return 0.0
	var t := maxf(_loan_now(), float(l["at"]))
	var acc := _loan_acc_at(l, t)
	var all := float(l["owed"]) + acc + _loan_topup(l, acc)
	amount = minf(amount, cash)
	if amount >= all - 0.005:
		if cash < all - 0.005:
			return 0.0
		cash -= all
		counters["loan_paid"] = float(counters.get("loan_paid", 0.0)) + all
		bank["loan"] = {}
		GameLog.info("bank", "Loan paid off early: %s" % money(all))
	else:
		# Short of all: what you owe stays above zero (the top-up comes with the last pound).
		amount = minf(amount, float(l["owed"]) + acc - 0.01)
		if amount < 0.01:
			return 0.0
		var int_part := minf(amount, acc)
		l["acc"] = acc - int_part
		l["at"] = t
		l["paid_int"] = float(l.get("paid_int", 0.0)) + int_part
		l["owed"] = float(l["owed"]) - (amount - int_part)
		cash -= amount
		counters["loan_paid"] = float(counters.get("loan_paid", 0.0)) + amount
		GameLog.info("bank", "Loan: paid %s early, %s owed" % [money(amount), money(float(l["owed"]))])
		all = amount
	_guard_soft()
	recalc()
	save_game()
	return all


func loan_pay_saves(amount: float) -> float:
	## Interest that paying `amount` now saves against running the loan to its
	## end (pay_loan's rules; 0 with no loan or nothing to pay).
	var l := loan()
	if l.is_empty() or not (amount > 0.0):
		return 0.0
	var t := maxf(_loan_now(), float(l["at"]))
	var before := _loan_outflow(l, t)
	var acc := _loan_acc_at(l, t)
	var all := float(l["owed"]) + acc + _loan_topup(l, acc)
	if amount >= all - 0.005:
		return maxf(0.0, before - all)
	amount = minf(amount, float(l["owed"]) + acc - 0.01)
	var after := l.duplicate()
	var int_part := minf(amount, acc)
	after["acc"] = acc - int_part
	after["at"] = t
	after["paid_int"] = float(l.get("paid_int", 0.0)) + int_part
	after["owed"] = float(l["owed"]) - (amount - int_part)
	return maxf(0.0, before - amount - _loan_outflow(after, t))


func loan_payments() -> int:
	## Payments in all for the running loan (or a new one on the usual term):
	## a loan taken before 1.4 keeps its 5 payments.
	var l := loan()
	return int(l.get("payments", 5)) if not l.is_empty() else int(loan_term(Data.LOAN_TERM_DEFAULT)["payments"])


func loan_every_h() -> float:
	## Hours between payments for the running loan (or a new one): a loan
	## taken before 1.4 keeps its 4 hours.
	var l := loan()
	return float(l.get("every_h", 4.0)) if not l.is_empty() else Data.LOAN_EVERY_H


func loan_length_h(term := Data.LOAN_TERM_DEFAULT) -> float:
	## Hours from taking a loan on this term to its last payment.
	return float(loan_term(term)["hours"])


func loan_total(amount: float, term := Data.LOAN_TERM_DEFAULT) -> float:
	## What a loan of `amount` on this term costs in all if held to the end.
	return float(loan_quote(amount, term)["total"])


func loan_block_reason() -> String:
	## "" when a loan can be taken now, else why not, in plain words.
	if not unlock_open("bank"):
		return unlock_block("bank")   # C1
	if not loan().is_empty():
		return "You have a loan"
	if not (bank.get("terms", []) as Array).is_empty():
		return "Not during a fixed term"   # borrow or save, never both
	if clock_behind_s() > 60.0:
		return "Clock is behind"   # as terms (short: it can sit on the phone's button)
	return ""


func best_buy_payback_h() -> float:
	## Hours the best company buy on offer (a unit, an expansion or an upgrade
	## step, at any price) takes to earn back its price from the income it
	## adds. INF when there is nothing to buy.
	var o := best_buy()
	return INF if o.is_empty() else float(o[0])


func best_buy() -> Array:
	## The best company buy on offer: [payback hours, kind, id, price], or []
	## when there is nothing to buy (best_buy_payback_h(), the loan hint).
	var best: Array = []
	for o in _smart_options(INF):
		if String(o[1]) != "office" and (best.is_empty() or float(o[0]) < float(best[0])):
			best = o
	return best


func buy_best() -> Array:
	## C6: the away briefing's Buy. Reads the best company buy again now and
	## makes it through the same buy Smart spend and the company pages use
	## (their own cash and capacity guards), only when cash covers it. Returns
	## [label, kind, id], or [] when nothing was bought.
	var o := best_buy()
	if o.is_empty() or cash < float(o[3]):
		return []
	var got := _smart_buy(o)
	if not got.is_empty():
		recalc()
		_save_soon = true
	return got


# ---- auto deposit (1.4.x) ---------------------------------------------------
# While the switch is on, every pound earned goes straight into savings when
# it is earned, never through cash: company income, rent, dividends (unless
# they are reinvested), taps, golden suns, deals, rewards, the daily wheel's
# cash and time away (_earn and _pay call _bank_in). Cash you already hold is
# never touched. Earnings go to cash instead while you owe the bank (borrow or
# save, never both), during a casino round, while cash is in the minus (they
# pay that off first) and past the full-rate line (money above it earns
# nothing); when only part fits, the rest goes to cash. Banking is free and
# pays nothing by itself: only time in savings earns, as a deposit by hand.

func auto_deposit_room() -> float:
	## How much more savings can take and still earn the full rate.
	return maxf(0.0, _savings_cap_h() / Data.BANK_RATE_H - savings() - _bank_pot)


func casino_round_live() -> bool:
	## True while a casino round is in play: a Tower climb or a Crash round
	## saved with its stake, or an open casino game that is spinning, dealing
	## or on autospin. (Looking for an open game walks the whole tree, so
	## that part is looked up at most four times a second.)
	if typeof(ui.get("tower_round")) == TYPE_DICTIONARY and not bool((ui["tower_round"] as Dictionary).get("over", false)):
		return true
	if ui.has("crash_round"):
		return true
	if not is_inside_tree():
		return false
	var ms := Time.get_ticks_msec()
	if ms - _casino_scan_ms < 250 and ms >= _casino_scan_ms:
		return _casino_scan
	_casino_scan_ms = ms
	_casino_scan = false
	for n in get_tree().root.find_children("*", "CasinoGame", true, false):
		if (n as Node).is_inside_tree() and ((n.has_method("is_busy") and n.is_busy()) or (n.has_method("is_auto") and n.is_auto())):
			_casino_scan = true
			break
	return _casino_scan


func auto_deposit_block() -> String:
	## "" when earnings can go to the bank now, else why not, in plain words.
	if not unlock_open("bank"):
		return unlock_block("bank")   # C1
	if not loan().is_empty():
		return "Paused: you owe the bank"
	if casino_round_live():
		return "Paused: casino round"
	return ""


func banking() -> bool:
	## True while earnings go to the bank (the switch is on and nothing
	## blocks it). The cash pill shows the bank icon then.
	return auto_deposit and cash >= 0.0 and auto_deposit_block() == ""


func auto_deposit_status() -> Dictionary:
	## For the Bank pages: {on, room, moved (all it has banked), why ("" or
	## the reason earnings go to cash now)}.
	var why := auto_deposit_block()
	if why == "" and cash < 0.0:
		why = "Paying off the minus first"
	return {"on": auto_deposit, "room": auto_deposit_room(),
		"moved": float(counters.get("auto_deposited", 0.0)), "why": why}


func set_auto_deposit(on: bool) -> void:
	if on and not unlock_open("bank"):
		return   # C1
	auto_deposit = on
	last_banked = 0.0
	GameLog.info("bank", "Auto deposit %s" % ("on" if on else "off"))
	_mark()
	save_game()


func _bank_in(v: float) -> float:
	## Auto deposit: puts what fits of an earning into savings and returns
	## the rest, which goes to cash. last_banked says what went in.
	last_banked = 0.0
	if not (v > 0.0) or not is_finite(v):
		return v
	var to_cash := 0.0
	if cash < 0.0:
		to_cash = minf(v, -cash)   # the minus is paid off first
		v -= to_cash
	if not (v > 0.0) or auto_deposit_block() != "":
		return to_cash + v
	# Every pound goes in, even past the full-rate line: money above it earns
	# no interest (savings_per_hour stops there), so it just waits in the
	# bank. (A cap here once sent taps to cash "sometimes".)
	var put := v
	last_banked = put
	counters["auto_deposited"] = safe_money(float(counters.get("auto_deposited", 0.0)) + put)
	if _hold_bank:
		_bank_pot += put
	else:
		bank["saved"] = safe_money(savings() + put)
	return to_cash + v - put


func _bank_flush() -> void:
	## Banked earnings held during a step go into savings (after its interest).
	if _bank_pot != 0.0:
		bank["saved"] = safe_money(savings() + _bank_pot)
		_bank_pot = 0.0


func loan_payback_days(amount: float, term := -1) -> float:
	## Days until what a loan of `amount` buys has earned back everything you
	## repay on this term (-1: the best term that pays, else the usual one),
	## interest included. What it buys: `amount` spent on companies, best
	## payback first (loan_spend_gain: units, steps and built expansions), at
	## the pace the run will be at halfway through the term (the pace curve
	## falls as a run earns). It was the best single
	## buy's payback for the whole loan, but each unit costs more than the
	## last, so a "worth it" loan could leave you worse off by its last
	## payment. INF when there is nothing to buy.
	if not (amount > 0.0):
		return INF
	if term < 0:
		term = loan_best_term(amount)
		if term < 0:
			term = Data.LOAN_TERM_DEFAULT
	var gain := loan_spend_gain(amount, loan_length_h(term))
	if not (gain > 0.0):
		return INF
	var e := float(counters.get("run_earned", 0.0))
	var m_now := early_mult()
	if m_now > 0.0:
		gain *= early_mult_at(e + (income_per_hour + gain) * loan_length_h(term) * 0.5) / m_now
	return loan_total(amount, term) / maxf(gain, 1e-12) / 24.0


var _lsg_key := []
var _lsg_val := 0.0


func loan_spend_gain(amount: float, hours := 24.0) -> float:
	## Income an hour that `amount` spent on companies adds, on average over
	## the next `hours`: units, steps and expansions (an expansion counts only
	## for the part of `hours` after it is built), quickest payback first as
	## Smart spend ranks them, until the money or the room runs out. Worked
	## out on copies; the game is not changed. Kept for a second.
	if not (amount > 0.0):
		return 0.0
	var key := [amount, hours, income_per_hour, biz.size(), int(now())]   # the game's clock (sim time in the robot), so robot runs repeat
	if key == _lsg_key:
		return _lsg_val
	var extra := {}   # id -> units added in the plan
	var inc := {}     # id -> its plain income with them (before planned steps)
	var mul := {}     # id -> planned steps' factor on that income
	var done := {}    # id -> [stepped, expanded]
	for id in biz.keys():
		extra[id] = 0
		inc[id] = biz_income(id)
		mul[id] = 1.0
		done[id] = [false, false]
	var left := amount
	var gain := 0.0
	var opened := false   # the next company, opened with what its first stage's units the money covers
	for _step in 400:
		var best: Array = []   # [payback, price, gain an hour, id, kind, new income]
		for id in biz.keys():
			var k: int = extra[id]
			var units := int(biz[id]["units"]) + k
			var m := model_of(id)
			if units < capacity(id):
				var p := unit_cost_at(id, units - 1)
				if p <= left:
					var v := _income_if(id, func(d: Dictionary):
						d["units"] = int(d["units"]) + k + 1
						if m == 0:
							d["mb"] = int(d.get("mb", 0)) + k + 1
						elif m == 2:
							d["mp"] = int(d.get("mp", 0)) + k + 1)
					var g := (v - float(inc[id])) * float(mul[id])
					if g > 0.0 and (best.is_empty() or p / g < float(best[0])):
						best = [p / g, p, g, id, "unit", v]
			elif not expanding(id) and not bool(done[id][1]) and int(biz[id]["stage"]) < Data.MAX_STAGE:
				var ec := expansion_cost(id)
				var built := maxf(0.0, 1.0 - expansion_seconds(id) / 3600.0 / maxf(hours, 1e-6))
				var eg := expand_gain(id, false) * float(mul[id]) * built
				if ec <= left and eg > 0.0 and (best.is_empty() or ec / eg < float(best[0])):
					best = [ec / eg, ec, eg, id, "expand", float(inc[id])]
			if not bool(done[id][0]) and not expanding(id):
				var nx := biz_up_next(id)
				if not nx.is_empty() and bool(nx["ready"]) and float(nx["cost"]) <= left:
					var sg := float(inc[id]) * float(mul[id]) * Data.BIZ_UP_STEP / (1.0 + Data.BIZ_UP_STEP * float(nx["index"]))
					if sg > 0.0 and (best.is_empty() or float(nx["cost"]) / sg < float(best[0])):
						best = [float(nx["cost"]) / sg, float(nx["cost"]), sg, id, "step", float(inc[id])]
		if not opened:
			var oo := _plan_open(left)
			if not oo.is_empty() and (best.is_empty() or float(oo[0]) < float(best[0])):
				best = oo
		if best.is_empty():
			break
		var id: String = best[3]
		left -= float(best[1])
		gain += float(best[2])
		match String(best[4]):
			"unit":
				inc[id] = float(best[5])
				extra[id] = int(extra[id]) + 1
			"expand":
				done[id][1] = true
			"open":
				opened = true
			"step":
				done[id][0] = true
				mul[id] = float(mul[id]) * (1.0 + Data.BIZ_UP_STEP * (float(biz_up_level(id)) + 1.0)) / (1.0 + Data.BIZ_UP_STEP * float(biz_up_level(id)))
	_lsg_key = key
	_lsg_val = gain
	return gain


func _plan_open(budget: float) -> Array:
	## loan_spend_gain's option to open the next company with as many of its
	## first stage's units as `budget` covers (as _smart_open_opt prices it):
	## [payback, price, gain an hour, id, "open", 0.0], or [].
	for b in businesses():
		var id := String(b["id"])
		if biz.has(id):
			continue
		var c := float(b["cost"])
		if c > budget:
			return []
		biz[id] = {"name": "", "stage": 1, "units": 1, "exp_until": 0.0, "invested": c, "cond": Data.SERVICE_AT}
		var n := 1
		var spent := c
		while n < capacity(id) and spent + unit_cost_at(id, n - 1) <= budget:
			spent += unit_cost_at(id, n - 1)
			n += 1
		biz[id]["units"] = n
		var inc := biz_income(id)
		biz.erase(id)
		return [spent / inc, spent, inc, id, "open", 0.0] if inc > 0.0 else []
	return []


func loan_best_term(amount: float) -> int:
	## The cheapest term (the shortest) on which a loan of `amount` spent on
	## the best company buy pays for itself before its last payment, or -1.
	if not (amount > 0.0):
		return -1
	for i in Data.LOAN_TERMS.size():
		if loan_payback_days(amount, i) * 24.0 <= loan_length_h(i):
			return i
	return -1


func loan_worth_it(amount: float, term := -1) -> bool:
	## True when a loan spent on the best company buy pays for itself before
	## the last payment is due: on this term, or (-1) on any term.
	if term < 0:
		return loan_best_term(amount) >= 0
	return loan_payback_days(amount, term) * 24.0 <= loan_length_h(term)


func worth_it() -> Dictionary:
	## Every way to use money side by side, as hours to earn back what you put
	## in (lower is better; INF = nothing on offer now). For the Bank and
	## Invest pages. Keys:
	##   best_buy_h: the best company buy; savings_h: savings at the full rate;
	##   term_h: {days: hours} for each fixed term; loan_h: a full loan spent on
	##   the best buy, earning back what you repay; share_h: the best share's
	##   dividends today (with bonuses); property_h: the best property you don't
	##   own yet (day-one rent); miner_h: the next miner; stake_h: the best lock
	##   now (after the cap). Also loan_worth_it (bool).
	var terms_h := {}
	for r in Data.TERMS:
		terms_h[int(r[0])] = float(r[0]) * 24.0 / float(r[1])
	var share_h := INF
	for st in Data.STOCKS:
		var y := dividend_rate_day(st[0])
		if y > 0.0:
			share_h = minf(share_h, 2400.0 / y)
	var prop_h := INF
	for i in range(property_count()):
		if not prop_owned(i):
			prop_h = minf(prop_h, prop_payback_h(i))
	var stake_h := INF
	if stake_room_left() > 0.0:
		for c in Data.COINS:
			if stake_rate(c[0]) > 0.0:
				stake_h = minf(stake_h, 1.0 / stake_rate(c[0]))
	var lim := loan_limit()
	return {"best_buy_h": best_buy_payback_h(), "savings_h": INF if savings_paused() else 1.0 / Data.BANK_RATE_H,
		"term_h": terms_h, "loan_h": loan_payback_days(lim) * 24.0, "loan_worth_it": loan_worth_it(lim),
		"share_h": share_h, "property_h": prop_h, "miner_h": miner_payback_h(), "stake_h": stake_h}


func savings_projection(start: float, hours: int) -> Array:
	## The savings balance each hour for `hours` hours from `start` (hours + 1
	## values, the first is `start`), at today's rate and cap, the same way
	## _bank_tick pays. Flat while you owe the bank.
	var out: Array = [maxf(0.0, start)]
	var b := maxf(0.0, start)
	var cap := _savings_cap_h()
	for i in clampi(hours, 0, 24 * 366):
		if not savings_paused():
			b += minf(b * Data.BANK_RATE_H, cap)
		out.append(b)
	return out


func loan_quote(amount: float, term := Data.LOAN_TERM_DEFAULT) -> Dictionary:
	## A new loan of `amount` on this term, held to the end: {payment: the
	## first payment (the biggest), count: payments, every_h: hours between
	## them, total: all you repay, interest: total - amount, hours: the term,
	## rate_h, fee: interest held to the end as a share, fee_min: the least
	## interest however soon it is paid}. The same sums take_loan and
	## _bank_tick use.
	var lt := loan_term(term)
	amount = maxf(0.0, amount)
	var l := _loan_new(amount, term, 0.0)
	var total := _loan_outflow(l, 0.0)
	return {"payment": amount * float(l["rate_h"]) * float(lt["every_h"]) + amount / float(lt["payments"]), "count": int(lt["payments"]),
		"every_h": float(lt["every_h"]), "total": total, "interest": total - amount, "hours": float(lt["hours"]),
		"rate_h": float(l["rate_h"]), "fee": loan_fee_now(term), "heat": loan_heat_mult(), "fee_min": amount * Data.LOAN_MIN_FEE}


func portfolio_bonus() -> float:
	## The sector bonus on all your dividends as it is really paid (after the
	## cap): 0.10 = +10%.
	var parts := _share_bonus_parts()
	return float(parts["sector"]) * float(parts["scale"])


func hold_bonus(sym: String) -> float:
	## This holding's days-kept bonus as it is really paid (after the cap).
	return share_hold_bonus(sym) * float(_share_bonus_parts()["scale"])


func props_value_growth() -> float:
	## £ an hour your properties' values are growing now (those still growing).
	var v := 0.0
	for k in props.keys():
		var i := int(k)
		if prop_held_days(i) < Data.PROP_GROW_DAYS:
			v += prop_value(i) / (1.0 + property_value_growth(i)) * Data.PROP_VALUE_GROW / 24.0
	return v


func prop_tenant_text(i: int) -> String:
	## One plain line on how a property's tenants have settled.
	var full := int(round(Data.PROP_RENT_GROW * Data.PROP_GROW_DAYS * 100.0))
	if not prop_owned(i):
		return "Rent +%d%% a day, up to +%d%%" % [int(round(Data.PROP_RENT_GROW * 100.0)), full]
	var d := prop_held_days(i)
	if d >= Data.PROP_GROW_DAYS - 0.001:
		return "Settled: rent +%d%%, value +%d%%" % [full, int(round(property_value_growth(i) * 100.0))]
	return "Day %d of %d: rent +%d%%" % [int(d) + 1, int(Data.PROP_GROW_DAYS), int(round(property_rent_growth(i) * 100.0))]


func repay_loan() -> bool:
	## Pay off everything left now (the interest only so far: pay_loan).
	var owed := loan_owed()
	if owed <= 0.0 or cash < owed:
		return false
	return pay_loan(owed) > 0.0


func _savings_tick(dt: float) -> void:
	if savings() > 0.0 and dt > 0.0:
		var got := savings_per_hour() * dt / 3600.0
		bank["saved"] = savings() + got
		counters["interest_earned"] = float(counters.get("interest_earned", 0.0)) + got


func _bank_tick(dt: float) -> void:
	## Interest into savings, and loan payments when they fall due (cash may
	## go into the minus; income then pays that off first).
	_tick_terms()
	_savings_tick(dt)
	var l := loan()
	var lnow := _loan_now()
	while not l.is_empty() and lnow >= float(l["next"]):
		# The interest up to the payment's time, plus an equal part of what is
		# owed; the last one also tops interest up to fee_min.
		var due := float(l["next"])
		var acc := _loan_acc_at(l, due)
		var part := float(l["owed"]) / float(maxi(1, int(l["left"])))
		var pay := acc + part
		if int(l["left"]) <= 1:
			pay += _loan_topup(l, acc)
		cash -= pay
		counters["loan_paid"] = float(counters.get("loan_paid", 0.0)) + pay
		l["paid_int"] = float(l.get("paid_int", 0.0)) + pay - part
		l["acc"] = 0.0
		l["at"] = maxf(float(l["at"]), due)
		l["owed"] = float(l["owed"]) - part
		l["left"] = int(l["left"]) - 1
		l["next"] = due + float(l["every_h"]) * 3600.0
		GameLog.info("bank", "Loan payment %s, %d left" % [money(pay), int(l["left"])])
		if int(l["left"]) <= 0:
			bank["loan"] = {}
			l = {}
			# Savings earn again from that payment on, away too (the whole
			# time away used to pay nothing).
			_savings_tick(minf(dt, lnow - due))
	if not l.is_empty() and lnow > float(l["at"]):
		# Interest runs up by the clock and is kept: a clock moved back later
		# never takes it off (at only moves forward, on the game's latest time).
		l["acc"] = _loan_acc_at(l, lnow)
		l["at"] = lnow


# ---- fixed-term savings (1.2) -----------------------------------------------
# bank["terms"]: [{amount, days, rate, start, ends}]. Terms run on the wall
# clock, like real deposits (not the 8 h away cap): the total locked is capped
# at a day of base income and the rate is fixed, so even a phone clock moved
# forward can win only a few hours of income. A clock moved back just delays
# them. When one ends, principal plus interest waits in the claim list.

func terms() -> Array:
	## [{index, amount, days, rate, payout, start, ends, left_s, progress}]
	var out: Array = []
	var t := now()
	var list: Array = bank.get("terms", [])
	for i in range(list.size()):
		var d: Dictionary = list[i]
		var span := maxf(1.0, float(d["ends"]) - float(d["start"]))
		out.append({"index": i, "id": int(d.get("id", i)), "amount": float(d["amount"]), "days": int(d["days"]), "rate": float(d["rate"]),
			"payout": float(d["amount"]) * (1.0 + float(d["rate"])), "start": float(d["start"]), "ends": float(d["ends"]),
			"left_s": maxf(0.0, float(d["ends"]) - t), "progress": clampf((t - float(d["start"])) / span, 0.0, 1.0)})
	return out


func term_rates() -> Array:
	## [{days, rate}] on offer.
	var out: Array = []
	for r in Data.TERMS:
		out.append({"days": int(r[0]), "rate": float(r[1])})
	return out


func terms_total() -> float:
	var v := 0.0
	for d in bank.get("terms", []):
		v += float(d["amount"])
	return v


func term_cap() -> float:
	return maxf(Data.TERM_CAP_MIN, base_income() * Data.TERM_CAP_H)


func term_cap_left() -> float:
	return maxf(0.0, term_cap() - terms_total())


func open_term(days: int, amount: float) -> bool:
	var rate := -1.0
	for r in Data.TERMS:
		if int(r[0]) == days:
			rate = float(r[1])
	amount = minf(amount, minf(cash, term_cap_left()))
	if rate < 0.0 or amount < 1.0 or not loan().is_empty() or not unlock_open("bank"):   # no borrowing to lock
		return false
	if clock_behind_s() > 60.0:
		return false   # the clock was set back: a term starts only once it catches up
	_save_soon = true
	cash -= amount
	if not bank.has("terms"):
		bank["terms"] = []
	# Start from the latest time the game has seen, so setting the clock back,
	# opening a term and putting it forward again can't skip the wait.
	var t := maxf(now(), float(counters.get("clock_seen", 0.0)))
	var tid := int(counters.get("term_ids", 0)) + 1
	counters["term_ids"] = float(tid)
	bank["terms"].append({"amount": amount, "days": days, "rate": rate, "start": t, "ends": t + float(days) * 86400.0, "id": tid})
	_bump("terms_opened")
	GameLog.info("bank", "Fixed term %s for %d days at %.1f%%" % [money(amount), days, rate * 100.0])
	recalc()
	return true


func break_term(i: int) -> float:
	## Ends a term early: what you locked back, minus a small fee; no interest.
	var list: Array = bank.get("terms", [])
	if i < 0 or i >= list.size():
		return 0.0
	_save_soon = true
	var d: Dictionary = list[i]
	list.remove_at(i)
	var back := float(d["amount"]) * (1.0 - Data.TERM_BREAK_FEE)
	cash += back
	GameLog.info("bank", "Fixed term broken early, %s back" % money(back))
	recalc()
	return back


func break_term_id(id: int) -> float:
	## A12: breaks the term with this id (term(i)["id"], as the claim key uses
	## it: an old term without one counts by its place) so a page that went
	## stale can't break the wrong one. 0 when there is no such term.
	_tick_terms()   # one that has just ended is paid in full (To claim), never broken
	var list: Array = bank.get("terms", [])
	for i in range(list.size()):
		if int((list[i] as Dictionary).get("id", i)) == id:
			return break_term(i)
	return 0.0


func _tick_terms() -> void:
	var list: Array = bank.get("terms", [])
	var t := now()
	_see_clock(t)
	for i in range(list.size() - 1, -1, -1):
		var d: Dictionary = list[i]
		if t >= float(d["ends"]):
			list.remove_at(i)
			var pay := float(d["amount"]) * (1.0 + float(d["rate"]))
			var gain := pay - float(d["amount"])
			counters["interest_earned"] = float(counters.get("interest_earned", 0.0)) + gain
			counters["term_matured"] = float(counters.get("term_matured", 0.0)) + gain
			add_reward("term:%d:%d" % [int(d["start"]), int(d.get("id", i))], "term", "%d-day term" % int(d["days"]), pay)


func _see_clock(t: float) -> void:
	## clock_seen: the latest time the game has seen (a clock set back can't
	## skip a wait). a2 M9: trusted at most CLOCK_TRUST_S ahead of the clock,
	## once per save, so a phone once set years ahead (or a typo) holds away
	## pay, goals and jobs back for a week, not for years. A week is the
	## longest term, so jumping further ahead never costs less than a week's
	## jump; only once, so a clock moved back and forth can't farm it.
	## While the clock is behind, no term can start (clock_behind_s), so
	## setting it back can't make a term end early.
	if not is_finite(t):
		return
	var cs := maxf(float(counters.get("clock_seen", 0.0)), t)
	# Pulled back at most once per CLOCK_PULL_DAYS days played: pulling it
	# back each time would let a clock set back and forward again pay the
	# away cap every time (p2 H1: it was once per save, so a second jump
	# stayed stuck for good).
	if cs > t + Data.CLOCK_TRUST_S and _clock_pull_ok():
		_use_pull()
		cs = t + Data.CLOCK_TRUST_S
		_days_to_today(t)
	elif cs > t + Data.CLOCK_TRUST_S:
		_wait_day(t)
	counters["clock_seen"] = cs


func _use_pull() -> void:
	## A pull-back is used: the next one waits CLOCK_PULL_DAYS.
	counters["clock_pulls"] = float(int(counters.get("clock_pulls", 0.0)) + 1)
	counters["clock_pull_day"] = float(counters.get("days_played", 0.0))
	counters.erase("clock_wait")
	counters.erase("clock_wait_day")


func _wait_day(t: float) -> void:
	## r10: days played can't rise while the last day played is in the future,
	## so the 30 days never passed and the game stayed stuck until that date.
	## Days spent waiting count too: each later date once, so a clock moved
	## back and forth adds nothing.
	var day := floorf((t + float(_tz_bias_min) * 60.0) / 86400.0)
	if day > float(counters.get("clock_wait_day", 0.0)):
		counters["clock_wait_day"] = day
		counters["clock_wait"] = float(counters.get("clock_wait", 0.0)) + 1.0


func _clock_pull_ok() -> bool:
	if int(counters.get("clock_pulls", 0.0)) < 1:
		return true
	return float(counters.get("days_played", 0.0)) - float(counters.get("clock_pull_day", 0.0)) + float(counters.get("clock_wait", 0.0)) >= Data.CLOCK_PULL_DAYS


func _days_to_today(t: float) -> void:
	## p2 H1: a clock that ran ahead left the day markers in the future, so
	## daily, weekly and monthly goals, the calendar, the streak and the suns
	## froze until that day came. On a pull-back they come back to today.
	var lt := t + float(_tz_bias_min) * 60.0
	var today := int(lt / 86400.0)
	var week := int(floor((lt / 86400.0 + 3.0) / 7.0))
	var dd := Time.get_date_dict_from_unix_time(int(lt))
	var month := int(dd["year"]) * 12 + int(dd["month"]) - 1
	streak_day = mini(streak_day, today)
	sun_day = mini(sun_day, today)
	_lf_days_to(today)   # 1.11
	if int(daily.get("day", -1)) > today:
		daily["day"] = today
	if int(weekly.get("week", -1)) > week:
		weekly["week"] = week
	if int(season.get("week", -1)) > week:
		season["week"] = week
	if int(casino.get("wheel_day", -1)) > today:
		casino["wheel_day"] = today   # today's spin stays used; tomorrow's comes on time
	if int(monthly.get("month", -1)) > month:
		monthly["month"] = month
	if int(calendar.get("day", -1)) > today:
		calendar["day"] = today
	if int(channel.get("tday", -1)) > today:   # 1.7: the day's trend (uploads count by paid time)
		channel["tday"] = today
	# r10: and nothing put away while the clock was ahead waits longer than its
	# own length from now (a 1-hour order waited weeks). Only here, never on
	# every load: there a clock set back a day would free a lock for nothing.
	for po in payouts:
		po["at"] = minf(float(po["at"]), t + ORDER_PAY_S)
	for sym in coins:
		if float(coins[sym].get("stake_until", 0.0)) > t:
			coins[sym]["stake_until"] = minf(float(coins[sym]["stake_until"]), t + Data.STAKE_LOCK_H * 3600.0)
	for d in bank.get("terms", []):
		d["ends"] = minf(float(d["ends"]), t + float(d["days"]) * 86400.0)
		d["start"] = minf(float(d["start"]), t)


func term_block_reason() -> String:
	## "" when a term can start; otherwise why not, in a few words.
	if not unlock_open("bank"):
		return unlock_block("bank")   # C1
	if not loan().is_empty():
		return "Pay off your loan first"
	if clock_behind_s() > 60.0:
		return "Your clock is behind. Terms open when it catches up"
	return ""


func clock_behind_s() -> float:
	## How far the clock is behind the latest time the game has seen (0 when
	## it isn't). Away pay waits until it catches up (M11: the away card says so).
	return maxf(0.0, float(counters.get("clock_seen", 0.0)) - now())


func in_minus() -> bool:
	return cash < 0.0


func _accrue(dt: float) -> void:
	if not (dt >= 0.0) or not is_finite(dt):
		return   # NaN, negative or endless time pays and ages nothing
	_bank_tick(dt)   # (also with 0: loan payments and terms fall due by the clock)
	# 1.4: shares and properties count the days you keep them. _accrue only
	# sees paid time (play, and time away up to the away cap), so moving the
	# clock forward can't age them.
	if dt > 0.0:
		var sh_max := Data.SHARE_HOLD_DAYS * 86400.0
		for sym in shares:
			_hold_on(shares[sym], sh_max, dt)
		var pr_max := Data.PROP_GROW_DAYS * 86400.0
		for k in props:
			_hold_on(props[k], pr_max, dt)
	## Dividends earned so far, staking rewards and mining (both paid in coins).
	for sym in ([mine_target] if mine_target != "" else []):
		var got := mine_per_hour(sym) * dt / 3600.0
		if got > 0.0:
			_mine_pay(sym, got)
	if dt > 0.0:
		_tick_installs(dt)   # 1.7: downloads move on paid time only
		_run_videos(dt)      # 1.7 step 2: edits, uploads, views and sponsors too
		_tick_halving(dt)    # 1.7 step 3: the Bitcoin halving counts paid time
	for sym in coins:
		var st := float(coins[sym].get("staked", 0.0))
		if st > 0.0:
			var gain := st * stake_rate(sym) * _stake_scale() * dt / 3600.0
			var free := free_coins(sym)
			coins[sym]["staked"] = st + gain
			coins[sym]["free"] = free + gain
			counters["stake_earned"] = float(counters.get("stake_earned", 0.0)) + gain * price(sym)
	_bot_tick(dt)   # 1.8: the Bot Trader's edge and trades run on paid time only


func _record_history() -> void:
	_heavy_cache.clear()
	# p2 S5: whole seconds and six figures (the chart can't show more), so
	# the save stays small.
	history.append([int(round(now())), sig6(net_worth()), sig6(income_shown_h())])   # income for the Stats chart (1.2)
	while history.size() > HISTORY_MAX:
		history.pop_front()


# ==== the Bot Trader (1.8) ==================================================
# A bot (1.9: shown in Pip, its own PC app; owner: "deposit money to a bot for it to trade for
# them"). One saved record, `bot` (REBIRTH_RESET; a rebirth pays its balance
# back first). Its book is its own, never `shares`: no dividends, hold days
# or sector bonus. It buys at the price and sells at the price less the usual
# spread, like any trade, and its balance counts what selling everything
# would pay now, so the balance shown is the balance paid out.
#   Average: ONE term, the edge (Data.BOTS edge + Research), a share a day of
#   what it has invested, paid on paid time only (_bot_tick from _accrue:
#   play, and time away up to the away cap) and only on money inside its
#   size limit. Without it the bot does no better than the market (a test).
#   Ups and downs: real prices, every market step, paid or not.
#   Safety net: checked after every market step (_bot_watch): a trading day
#   (24 h of paid time) that loses more than Data.BOT_NET of its start
#   (deposits and withdrawals counted) sells everything at the price then
#   and pauses until the next trading day. A real sale, never a clipped loss.
#   Its own random numbers (seeded by its record and step count), never the
#   shared ones, so a restart, a restore or the robot can't re-roll a pick.

static func bot_default() -> Dictionary:
	return {"tier": 0, "strat": 0, "ups": {}, "cash": 0.0, "hold": {}, "dep": 0.0, "wd": 0.0,
		"clock": 0.0, "day": 0, "day_v": 0.0, "paused": false, "next": 0.0, "steps": 0, "seed": 0,
		"hist": [], "trades": [], "days": [], "nets": 0, "edge_paid": 0.0}


static func bot_clean(v) -> Dictionary:
	## A saved bot record with every field of the right kind (a damaged or
	## missing one gets its default; holdings of unknown shares are dropped).
	var out := bot_default()
	if typeof(v) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = v
	for k in out.keys():
		if d.has(k) and _same_kind(d[k], out[k]):
			out[k] = d[k]
	for k in ["cash", "dep", "wd", "clock", "day_v", "next", "edge_paid"]:
		var f := float(out[k])
		out[k] = f if is_finite(f) and f >= 0.0 else 0.0
	out["tier"] = clampi(int(out["tier"]), 0, Data.BOTS.size())
	var ups := {}
	for k in Data.BOT_UP_ORDER:
		ups[k] = clampi(int((out["ups"] as Dictionary).get(k, 0)), 0, int(Data.BOT_UPS[k]["max"]))
	out["ups"] = ups
	out["strat"] = clampi(int(out["strat"]), 0, int(ups["strat"]))
	var hold := {}
	for sym in (out["hold"] as Dictionary).keys():
		var q := float(out["hold"][sym])
		var known := false
		for s in Data.STOCKS:
			known = known or s[0] == sym
		if known and is_finite(q) and q > 0.0:
			hold[String(sym)] = q
	out["hold"] = hold
	out["seed"] = int(out["seed"]) if is_finite(float(out["seed"])) else 0
	out["day"] = maxi(0, int(out["day"]))
	out["steps"] = maxi(0, int(out["steps"]))
	out["nets"] = maxi(0, int(out["nets"]))
	return out


func bot_owned() -> bool:
	return int(bot.get("tier", 0)) > 0


func bot_tier() -> int:
	return int(bot.get("tier", 0))


func bot_name(tier := -1) -> String:
	var t := bot_tier() if tier < 0 else tier
	return String(Data.BOTS[t - 1]["name"]) if t >= 1 and t <= Data.BOTS.size() else ""


func bot_block_reason() -> String:
	## "" when the bot can be bought or used now; it needs the Stocks app.
	return trade_block_reason("share")


func bot_price(tier := -1) -> float:
	## A bot's price (the next one by default; 0 past Quant): one set price
	## each (1.12.x), so better bots stay a later goal.
	var t := bot_tier() + 1 if tier < 0 else tier
	if t < 1 or t > Data.BOTS.size():
		return 0.0
	return float(Data.BOTS[t - 1]["price"])


func buy_bot() -> bool:
	## The next bot up. Its balance, upgrades and strategy carry over.
	var p := bot_price()
	if p <= 0.0 or bot_block_reason() != "" or cash < p:
		return false
	_save_soon = true
	cash -= p
	if not bot_owned():
		bot = bot_default()
		bot["seed"] = maxi(1, hash([started_at, now(), "bot"]) & 0x7fffffff)
		bot["next"] = 0.0
	bot["tier"] = bot_tier() + 1
	_guard_trade()
	GameLog.info("invest", "Bot Trader: %s bought (%s)" % [bot_name(), money(p)])
	recalc()
	return true


func bot_up_level(k: String) -> int:
	return int((bot.get("ups", {}) as Dictionary).get(k, 0))


func bot_up_max(k: String) -> int:
	return int(Data.BOT_UPS[k]["max"]) if Data.BOT_UPS.has(k) else 0


func bot_up_price(k: String) -> float:
	## The next level's price (0 at the top): dearer at each level.
	if not Data.BOT_UPS.has(k) or bot_up_level(k) >= bot_up_max(k):
		return 0.0
	return float(Data.BOT_UPS[k]["prices"][bot_up_level(k)])   # 1.12.x: a set price a level


func buy_bot_up(k: String) -> bool:
	var p := bot_up_price(k)
	if p <= 0.0 or not bot_owned() or bot_block_reason() != "" or cash < p:
		return false
	_save_soon = true
	cash -= p
	bot["ups"][k] = bot_up_level(k) + 1
	if k == "strat":
		bot["strat"] = bot_up_level(k)   # a new strategy is put to use (switch back any time)
	_guard_trade()
	GameLog.info("invest", "Bot Trader: %s to level %d (%s)" % [k, bot_up_level(k), money(p)])
	recalc()
	return true


func bot_strat() -> int:
	return int(bot.get("strat", 0))


func bot_set_strat(i: int) -> bool:
	## Careful, Balanced or Bold (those bought). It trades to the new mix at
	## its next trade, not at once.
	if not bot_owned() or i < 0 or i > bot_up_level("strat") or i == bot_strat():
		return false
	bot["strat"] = i
	_save_soon = true
	_mark()
	return true


func bot_value() -> float:
	## The balance: its cash plus what selling every share would pay now.
	return safe_money(float(bot.get("cash", 0.0)) + bot_invested())


func bot_invested() -> float:
	var v := 0.0
	var h: Dictionary = bot.get("hold", {})
	for sym in h.keys():
		v += float(h[sym]) * price(sym) * (1.0 - Data.SELL_SPREAD)
	return safe_money(v)


func bot_cap() -> float:
	## The most the bot manages (Size), tied to base income, so it can never
	## be a money printer: deposits stop here, and above it the rest waits as
	## cash, earning nothing.
	return maxf(Data.BOT_SIZE_MIN, Data.BOT_SIZE_H[clampi(bot_up_level("size"), 0, Data.BOT_SIZE_H.size() - 1)] * cap_income())


func bot_cap_at(level: int) -> float:
	return maxf(Data.BOT_SIZE_MIN, Data.BOT_SIZE_H[clampi(level, 0, Data.BOT_SIZE_H.size() - 1)] * cap_income())


func bot_room() -> float:
	## What can still be deposited.
	return maxf(0.0, bot_cap() - bot_value())


func bot_invest_share(strat := -1) -> float:
	return float(Data.BOT_STRATS[clampi(bot_strat() if strat < 0 else strat, 0, Data.BOT_STRATS.size() - 1)]["invest"])


func bot_edge_day(tier := -1, res := -1) -> float:
	## The bot's edge, a share a day of what it has invested (the one term
	## its average comes from; the market adds ups and downs).
	var t := clampi(bot_tier() if tier < 0 else tier, 1, Data.BOTS.size())
	var r := bot_up_level("res") if res < 0 else res
	return float(Data.BOTS[t - 1]["edge"]) + Data.BOT_RES_EDGE * float(r)


func bot_picks(tier := -1, strat := -1) -> int:
	## How many names it holds.
	var t := clampi(bot_tier() if tier < 0 else tier, 1, Data.BOTS.size())
	var s := clampi(bot_strat() if strat < 0 else strat, 0, Data.BOT_STRATS.size() - 1)
	return maxi(2, int(Data.BOTS[t - 1]["picks"]) + int(Data.BOT_STRATS[s]["picks"]))


func bot_avg_day(tier := -1, strat := -1, res := -1) -> float:
	## The average a day it aims for, as a share of its balance (shown as
	## "About 1.2% a day"): the edge and the market's drift on the part in
	## shares, less what its swaps cost in spread. A long-run test checks it.
	var t := clampi(bot_tier() if tier < 0 else tier, 1, Data.BOTS.size())
	var inv := bot_invest_share(strat)
	var swaps := 24.0 / float(Data.BOTS[t - 1]["every_h"])
	var cost := swaps * Data.SELL_SPREAD / float(bot_picks(t, strat))
	var mkt := float(Data.BOT_STRATS[clampi(bot_strat() if strat < 0 else strat, 0, Data.BOT_STRATS.size() - 1)]["mkt"])
	return inv * (bot_edge_day(t, res) + mkt - cost)


func bot_net_share(level := -1) -> float:
	return float(Data.BOT_NET[clampi(bot_up_level("net") if level < 0 else level, 0, Data.BOT_NET.size() - 1)])


func bot_profit() -> float:
	## Since you started: the balance plus all taken out, less all put in.
	return bot_value() + float(bot.get("wd", 0.0)) - float(bot.get("dep", 0.0))


func bot_day_change() -> float:
	## This trading day so far (deposits and withdrawals left out).
	return bot_value() - float(bot.get("day_v", 0.0))


func bot_day_pct() -> float:
	var d0 := float(bot.get("day_v", 0.0))
	return bot_day_change() / d0 * 100.0 if d0 > 0.01 else 0.0


func bot_paused() -> bool:
	return bool(bot.get("paused", false))


func bot_day_left_s() -> float:
	## Paid seconds left in this trading day (when a paused bot starts again).
	return Data.BOT_DAY_S - fmod(float(bot.get("clock", 0.0)), Data.BOT_DAY_S)


func bot_next_trade_s() -> float:
	return maxf(0.0, float(bot.get("next", 0.0)) - float(bot.get("clock", 0.0)))


func bot_deposit_reason(amount := 1.0) -> String:
	## "" when this much can go in now, else why not, in a few words.
	if not bot_owned():
		return "Buy a bot first"
	var why := bot_block_reason()
	if why != "":
		return why
	if not loan().is_empty():
		return "Pay off your loan first"   # borrow or save, never both
	if bot_room() < 0.01:
		return "At its size limit"
	if cash < minf(amount, 0.01) or cash < 0.01:
		return "No cash to deposit"
	return ""


func bot_deposit(amount: float) -> bool:
	## Cash into the bot, up to its size limit; it buys shares with it at once.
	if not is_finite(amount):
		return false
	amount = minf(minf(amount, cash), bot_room())
	if amount < 0.01 or bot_deposit_reason(amount) != "":
		return false
	_save_soon = true
	cash -= amount
	bot["cash"] = float(bot["cash"]) + amount
	bot["dep"] = float(bot["dep"]) + amount
	bot["day_v"] = float(bot["day_v"]) + amount
	if not bot_paused():
		_bot_fill()
	_guard_trade()
	GameLog.info("invest", "Bot Trader: deposited %s" % money(amount))
	recalc()
	return true


func bot_value_after(amount: float) -> float:
	## The balance a deposit would leave: it buys shares at once, and they
	## count at the price less the spread. The real buy, on a copy.
	var real := bot
	bot = real.duplicate(true)
	bot["cash"] = float(bot["cash"]) + amount
	if amount >= 0.01 and not bot_paused():
		_bot_fill()
	var v := bot_value()
	bot = real
	return v


func bot_withdraw(amount: float) -> float:
	## Cash out of the bot (any time, all or part): its cash first, then
	## shares sold across the board at the price less the spread. Returns what
	## came out, which is the amount asked (or the whole balance).
	if is_nan(amount) or not bot_owned():
		return 0.0   # INF means everything
	var bal := bot_value()
	amount = minf(amount, bal)
	if amount < 0.01:
		return 0.0
	_save_soon = true
	var got := 0.0
	if amount >= bal - 0.005:
		got = _bot_sell_all("Withdrew everything")
	else:
		var c := float(bot["cash"])
		var from_cash := minf(c, amount)
		bot["cash"] = c - from_cash
		got = from_cash
		var need := amount - from_cash
		var inv := bot_invested()
		if need > 0.0 and inv > 0.0:
			var f := clampf(need / inv, 0.0, 1.0)
			var h: Dictionary = bot["hold"]
			for sym in h.keys():
				_bot_sell(String(sym), float(h[sym]) * f, false)   # into its cash
			got += float(bot["cash"])   # the proceeds, counted once (1.8 play test: they were paid twice)
			bot["cash"] = 0.0
	cash = safe_money(cash + got)
	bot["wd"] = float(bot["wd"]) + got
	# The day's start shrinks by the same share as the balance, so taking money
	# out never changes today's percentage. Taking off the pounds made a small
	# loss look huge on what was left, and the safety net sold it.
	bot["day_v"] = float(bot["day_v"]) * clampf(1.0 - got / bal, 0.0, 1.0)
	_guard_trade()
	GameLog.info("invest", "Bot Trader: withdrew %s" % money(got))
	recalc()
	return got


func bot_trades() -> Array:
	return bot.get("trades", [])


func bot_hist() -> Array:
	return bot.get("hist", [])


func bot_status() -> String:
	## One line on what the bot is doing now.
	if not bot_owned():
		return ""
	if bot_paused():
		return "Safety net: paused until the next trading day, in %s" % _hours_text(bot_day_left_s() / 3600.0)
	if bot_value() < 0.01:
		return "Deposit cash and it starts trading"
	if bot_value() > bot_cap() * 1.001:
		return "At its size limit: the extra %s stays safe as cash" % money_short(bot_value() - bot_cap())
	return "Next trade in %s of play or paid time away" % _hours_text(bot_next_trade_s() / 3600.0)


# ---- inside the bot ----

func _bot_rng() -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([int(bot.get("seed", 0)), int(bot.get("steps", 0)), "bot"])
	return r


func _bot_tick(dt: float) -> void:
	## Paid time (from _accrue): the clock, a new trading day, the edge, and
	## the trades that are due.
	if not bot_owned() or not (dt > 0.0):
		return
	var c0 := float(bot["clock"])
	var c1 := c0 + dt
	bot["clock"] = c1
	# The edge, on what is invested inside the size limit (paused: all cash).
	var inv := bot_invested()
	if inv > 0.0 and not bot_paused():
		var lim := bot_cap() * bot_invest_share()
		var g := bot_edge_day() / 86400.0 * dt * minf(1.0, lim / inv)
		var h: Dictionary = bot["hold"]
		for sym in h.keys():
			h[sym] = float(h[sym]) * (1.0 + g)
		bot["edge_paid"] = float(bot["edge_paid"]) + inv * g
	elif _bot_parked > 0.0 and not bot_paused():
		# Parked past the away cap: the paid hours before it still earn
		# their edge, on what it held then.
		var gp := bot_edge_day() / 86400.0 * dt * minf(1.0, bot_cap() * bot_invest_share() / _bot_parked)
		bot["cash"] = float(bot["cash"]) + _bot_parked * gp
		bot["edge_paid"] = float(bot["edge_paid"]) + _bot_parked * gp
	_bot_parked = 0.0
	var day := int(floor(c1 / Data.BOT_DAY_S))
	if day > int(bot["day"]):
		_bot_new_day(day)
	if float(bot["next"]) <= c1:
		# Long paid time away (8 h or more) trades once at the end, at today's
		# prices: there is nothing to gain from more steps at one price.
		_bot_step()
		bot["next"] = c1 + float(Data.BOTS[bot_tier() - 1]["every_h"]) * 3600.0


func _bot_new_day(day: int) -> void:
	var v := bot_value()
	var d0 := float(bot["day_v"])
	if d0 > 0.01:
		var days: Array = bot["days"]
		days.append(snappedf(v / d0 - 1.0, 0.00001))
		while days.size() > 60:
			days.pop_front()
	bot["day"] = day
	bot["day_v"] = v
	if bot_paused():
		bot["paused"] = false
		bot["next"] = 0.0   # back to work at once


func _bot_step() -> void:
	## One trade round: drop names the strategy no longer holds, swap one
	## name for another (picked by its own random numbers, never by news),
	## then bring the part in shares to its target.
	if bot_paused() or bot_value() < 0.01:
		return
	var rng := _bot_rng()
	bot["steps"] = int(bot["steps"]) + 1
	var h: Dictionary = bot["hold"]
	var ok := _bot_names()
	for sym in h.keys():
		if not ok.has(sym):
			_bot_sell(String(sym), float(h[sym]), true)
	var n := bot_picks()
	var held: Array = h.keys()
	held.sort()
	while held.size() > n:
		var k: String = held[rng.randi() % held.size()]
		_bot_sell(k, float(h[k]), true)
		held.erase(k)
	if held.size() >= n and held.size() > 0:
		var k2: String = held[rng.randi() % held.size()]
		_bot_sell(k2, float(h[k2]), true)
	_bot_fill(rng)


func _bot_names() -> Array:
	## The shares the strategy may hold.
	var secs: Array = Data.BOT_STRATS[bot_strat()]["sectors"]
	var out: Array = []
	for s in Data.STOCKS:
		if secs.is_empty() or secs.has(s[4]):
			out.append(String(s[0]))
	return out


func _bot_fill(rng: RandomNumberGenerator = null) -> void:
	## Brings the part in shares to the strategy's share of the balance
	## (inside the size limit), an even amount in each name, new names picked
	## at random. A name far over or under its even share is traded back to
	## it (Data.BOT_SWAP_BAND), so small moves cost no spread.
	if rng == null:
		rng = _bot_rng()
		bot["steps"] = int(bot["steps"]) + 1
	var target := bot_invest_share() * minf(bot_value(), bot_cap())
	var h: Dictionary = bot["hold"]
	var n := bot_picks()
	var pool := _bot_names()
	pool.sort()
	for sym in h.keys():
		pool.erase(sym)
	while h.size() < n and not pool.is_empty():
		var pick: String = pool[rng.randi() % pool.size()]
		pool.erase(pick)
		h[pick] = 0.0
	var each := target / float(maxi(1, h.size()))
	var names: Array = h.keys()
	names.sort()
	for sym in names:
		var have := float(h[sym]) * price(sym) * (1.0 - Data.SELL_SPREAD)
		if have > each * (1.0 + Data.BOT_SWAP_BAND) and price(sym) > 0.0:
			_bot_sell(String(sym), (have - each) / (price(sym) * (1.0 - Data.SELL_SPREAD)), true)
	for sym in names:
		var have := float(h[sym]) * price(sym) * (1.0 - Data.SELL_SPREAD)
		var want := minf(each - have, float(bot["cash"]))
		if have < each * (1.0 - Data.BOT_SWAP_BAND * 0.8) and want > maxf(1.0, each * 0.05):
			_bot_buy(String(sym), want)
	for sym in h.keys():
		if float(h[sym]) <= 0.0:
			h.erase(sym)


func _bot_buy(sym: String, amt: float) -> void:
	var p := price(sym)
	if p <= 0.0 or amt <= 0.0:
		return
	amt = minf(amt, float(bot["cash"]))
	bot["cash"] = float(bot["cash"]) - amt
	var q := amt / p
	bot["hold"][sym] = float(bot["hold"].get(sym, 0.0)) + q
	_bot_note_trade(true, sym, q, amt)


func _bot_sell(sym: String, qty: float, note := true) -> float:
	## Sells at the price less the spread into the bot's cash; returns it.
	var h: Dictionary = bot["hold"]
	if not h.has(sym) or not (qty > 0.0):
		return 0.0
	qty = minf(qty, float(h[sym]))
	var got := qty * price(sym) * (1.0 - Data.SELL_SPREAD)
	var left := float(h[sym]) - qty
	if left <= (left + qty) * 1e-9:
		h.erase(sym)
	else:
		h[sym] = left
	bot["cash"] = float(bot["cash"]) + got
	if note:
		_bot_note_trade(false, sym, qty, got)
	return got


func _bot_sell_all(why: String) -> float:
	## Sells everything and takes all its cash out of the bot (returned).
	var h: Dictionary = bot["hold"]
	for sym in h.keys():
		_bot_sell(String(sym), float(h[sym]), false)
	var got := float(bot["cash"])
	bot["cash"] = 0.0
	if got > 0.0:
		_bot_note(why, got)
	return got


func _bot_note_trade(buy: bool, sym: String, qty: float, amt: float) -> void:
	if amt < 0.01:
		return
	var t: Array = bot["trades"]
	t.append({"t": now(), "buy": buy, "sym": sym, "qty": sig6(qty), "amt": sig6(amt)})
	while t.size() > Data.BOT_TRADES:
		t.pop_front()


func _bot_note(text: String, amt: float) -> void:
	var t: Array = bot["trades"]
	t.append({"t": now(), "text": text, "amt": sig6(amt)})
	while t.size() > Data.BOT_TRADES:
		t.pop_front()


var _bot_park_at := -1.0   # while time away is caught up: when the paid part (the away cap) ends
var _bot_parked := 0.0     # what it had in shares when it parked: the paid hours' edge is on that


func _bot_watch() -> void:
	## After every market step, paid or not (live, and each step while
	## catching up after time away): the safety net, and the chart's point
	## once an hour. A real sale at the price of that step. Time away past
	## the away cap isn't paid, so there the bot sells everything and waits
	## in cash (it buys again at its next trade, on paid time): the market's
	## own drift pays only the hours the game pays, like everything else.
	if not bot_owned():
		return
	var h: Dictionary = bot["hold"]
	if _bot_park_at > 0.0 and not h.is_empty() and (_tick_t if _tick_t >= 0.0 else now()) >= _bot_park_at:
		for sym in h.keys():
			_bot_parked += _bot_sell(String(sym), float(h[sym]), false)
		_bot_note("Waited in cash past your away time", float(bot["cash"]))
		bot["next"] = 0.0   # trades again at the first paid moment
	if not h.is_empty() and not bot_paused():
		var d0 := float(bot["day_v"])
		if d0 > 0.01 and bot_value() < d0 * (1.0 - bot_net_share()):
			for sym in h.keys():
				_bot_sell(String(sym), float(h[sym]), false)
			bot["paused"] = true
			bot["nets"] = int(bot["nets"]) + 1
			_bot_note("Safety net: sold everything", float(bot["cash"]))
			_guard_trade()
			_save_soon = true
	if int(counters.get("market_ticks", 0)) % 60 == 0:
		_bot_point()


func _bot_point() -> void:
	if bot_value() < 0.01 and bot_hist().is_empty():
		return
	var hh: Array = bot["hist"]
	hh.append(sig6(bot_value()))
	while hh.size() > Data.BOT_HIST:
		hh.pop_front()


func _bot_rebirth() -> void:
	## A rebirth pays the whole balance back to cash first (so it counts in
	## the run's net worth and RBP; the record itself is reset with the run).
	if bot_owned() and bot_value() > 0.0:
		var got := _bot_sell_all("Paid back for the rebirth")
		cash = safe_money(cash + got)
		bot["wd"] = float(bot["wd"]) + got
	recalc()


# ==== Pip (1.9 Part B) =======================================================
# The Bot Trader's face in its own PC app. One saved record, `pip` (v38,
# REBIRTH_KEEP): the bubbles setting, and what Pip last saw (the bot's profit,
# when, in which run, and its best profit so far) so it can say what happened
# while you were away. Looks only: nothing here pays or touches the bot.

static func pip_default() -> Dictionary:
	return {"quiet": false, "seen_t": 0.0, "seen_p": 0.0, "seen_r": -1, "best": 0.0, "best_d": -1}


static func pip_clean(v) -> Dictionary:
	var out := pip_default()
	if typeof(v) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = v
	for k in out.keys():
		if d.has(k) and _same_kind(d[k], out[k]):
			out[k] = d[k]
	for k in ["seen_t", "seen_p", "best"]:
		var f := float(out[k])
		out[k] = f if is_finite(f) else 0.0
	out["seen_r"] = int(out["seen_r"]) if is_finite(float(out["seen_r"])) else -1
	out["best_d"] = int(out["best_d"]) if is_finite(float(out["best_d"])) else -1
	return out


func pip_quiet() -> bool:
	## Settings > Pip's bubbles off: Pip still shows its mood, never speaks.
	return bool(pip.get("quiet", false))


func set_pip_quiet(on: bool) -> void:
	pip["quiet"] = on
	_save_soon = true
	_mark()


func pip_away() -> Dictionary:
	## What the bot made since Pip was last on screen, when that was at
	## least Data.PIP_AWAY_S ago in this run: {"secs", "profit"} (profit
	## leaves deposits and withdrawals out). Empty otherwise.
	if not bot_owned() or int(pip.get("seen_r", -1)) != rebirths() or float(pip.get("seen_t", 0.0)) <= 0.0:
		return {}
	var secs := now() - float(pip["seen_t"])
	if secs < Data.PIP_AWAY_S:
		return {}
	return {"secs": secs, "profit": bot_profit() - float(pip.get("seen_p", 0.0))}


func pip_new_best() -> bool:
	## The bot's profit is past its best so far in this run. Pip says so at
	## most once a trading day, and only for a clear step (half a per cent of
	## the balance past the old best), so the market's wobble never keeps
	## saying it. The best itself always follows the profit up.
	if not bot_owned() or int(pip.get("seen_r", -1)) != rebirths():
		return false
	var p := bot_profit()
	var b := float(pip.get("best", 0.0))
	if p <= b:
		return false
	pip["best"] = p
	var day := int(bot.get("day", 0))
	if p > 0.01 and p - b >= bot_value() * 0.005 and int(pip.get("best_d", -1)) != day:
		pip["best_d"] = day
		return true
	return false


func pip_seen() -> void:
	## Pip is on screen now (its app calls this as it refreshes).
	if int(pip.get("seen_r", -1)) != rebirths():
		pip["best"] = maxf(0.0, bot_profit())
	pip["seen_r"] = rebirths()
	pip["seen_t"] = now()
	pip["seen_p"] = bot_profit()


# ==== unlocks (C1, 1.9) ======================================================
# One thing at a time. The PC, the Bank, Property and Goals (with the
# calendar and the season) open as the run grows (Data.UNLOCKS); shares,
# Pip, crypto and mining already open with their PC apps, the Map from the
# start. One saved record, `unlocks` (v39, REBIRTH_KEEP: once open, always
# open): `open` and `seen` (id -> true), `idle` (play seconds since the last
# buy, for the rescue rule) and `new_s` (play seconds the New line has
# waited). A system already in use counts as open, so money never sits
# behind a lock, and saves from before v39 open everything (_migrate). The
# gates are in the Game calls (deposit, take_loan, open_term, auto deposit,
# buy_property, Smart spend, goals, the calendar, the season, buy_pc), so
# the buttons and the robot obey the same rules.

signal unlock_opened(id: String)
signal night_closed(text: String)   # a Casino night ended with nobody at it (Sol was closed): main says so

var unlocks := unlocks_default()
var _unlock_dt := 0.0   # advance() time since the last unlock_tick (not saved)


static func unlocks_default() -> Dictionary:
	return {"open": {}, "seen": {}, "idle": 0.0, "new_s": 0.0}


static func unlocks_clean(v) -> Dictionary:
	var out := unlocks_default()
	if typeof(v) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = v
	for k in ["open", "seen"]:
		var m = d.get(k)
		if typeof(m) != TYPE_DICTIONARY:
			continue
		for id in (m as Dictionary).keys():
			if typeof(id) == TYPE_STRING and typeof(m[id]) == TYPE_BOOL and bool(m[id]):
				out[k][id] = true
	for k in ["idle", "new_s"]:
		if _num(d.get(k)) and is_finite(float(d[k])) and float(d[k]) >= 0.0:
			out[k] = float(d[k])
	return out


static func unlocks_all() -> Dictionary:
	## Everything open and seen: saves from before v39 (and tests).
	var out := unlocks_default()
	for u in Data.UNLOCKS:
		out["open"][String(u["id"])] = true
		out["seen"][String(u["id"])] = true
	return out


func unlock_all() -> void:
	unlocks = unlocks_all()
	_ns_cache = {}
	_mark()


static func unlock_def(id: String) -> Dictionary:
	for u in Data.UNLOCKS:
		if String(u["id"]) == id:
			return u
	return {}


func unlock_open(id: String) -> bool:
	## Open now: opened before, or already in use, or enough companies.
	## Cheap (no net worth): the gates call it often. Net worth is checked
	## by unlock_tick() about once a second.
	if bool((unlocks["open"] as Dictionary).get(id, false)):
		return true
	var u := unlock_def(id)
	if u.is_empty():
		return true   # not a gated system
	if String(u["kind"]) == "firms" and float(biz.size()) >= float(u["need"]):
		return true
	return _unlock_in_use(id)


func _unlock_in_use(id: String) -> bool:
	## Something of it is already yours (an old or repaired save): open.
	match id:
		"pc":
			return pc_owned()
		"bank":
			return savings() > 0.0 or not loan().is_empty() or not (bank.get("terms", []) as Array).is_empty() or auto_deposit
		"property":
			return not props.is_empty()
		"goals":
			return int(calendar.get("box", 0)) > 0 or int(calendar.get("week", 0)) > 0
	return false


func unlock_progress(id: String, worth := -1.0) -> float:
	## How far along, 0 to 1 (1 once open).
	if unlock_open(id):
		return 1.0
	var u := unlock_def(id)
	if String(u["kind"]) == "firms":
		return clampf(float(biz.size()) / float(u["need"]), 0.0, 1.0)
	var w := worth if worth >= 0.0 else net_worth()
	return clampf(w / float(u["need"]), 0.0, 1.0) if w > 0.0 else 0.0


func unlock_need_text(id: String) -> String:
	## "£50K" or "3 companies": what opens it, from Data.UNLOCKS.
	var u := unlock_def(id)
	if u.is_empty():
		return ""
	if String(u["kind"]) == "firms":
		return "%d compan%s" % [int(u["need"]), "y" if int(u["need"]) == 1 else "ies"]
	return money_short(float(u["need"]))


func _unlock_pending(min_progress: float) -> String:
	## The shown unlock not yet open that is furthest along (first in the
	## table on a tie), when at least `min_progress` of the way; else "".
	var best := ""
	var bp := -1.0
	var w := -1.0
	for u in Data.UNLOCKS:
		var id := String(u["id"])
		if not bool(u["chip"]) or unlock_open(id):
			continue
		if w < 0.0 and String(u["kind"]) == "worth":
			w = maxf(0.0, net_worth())
		var p := unlock_progress(id, w)
		if p > bp:
			bp = p
			best = id
	return best if best != "" and bp >= min_progress else ""


func unlock_next() -> Dictionary:
	## Earn's Next unlock chip: {id, name, need (words), progress} for the
	## next system once about a third of the way there (Data.UNLOCK_PREVIEW);
	## {} when nothing is near or a New line waits (one goal in view).
	if unlock_new() != "":
		return {}
	var id := _unlock_pending(Data.UNLOCK_PREVIEW)
	if id == "":
		return {}
	return {"id": id, "name": String(unlock_def(id)["name"]), "need": unlock_need_text(id), "progress": unlock_progress(id)}


func unlock_new() -> String:
	## A system just opened and not looked at yet ("" when none): Earn's
	## Next row says its line once, and a dot marks where it lives.
	for u in Data.UNLOCKS:
		var id := String(u["id"])
		if bool(u["chip"]) and bool((unlocks["open"] as Dictionary).get(id, false)) and not bool((unlocks["seen"] as Dictionary).get(id, false)):
			return id
	return ""


func unlock_is_new(id: String) -> bool:
	return unlock_new() == id


func unlock_seen(id: String) -> void:
	## The player opened it (or the New line had its time).
	if bool((unlocks["seen"] as Dictionary).get(id, false)) or not unlock_open(id):
		return
	unlocks["seen"][id] = true
	unlocks["new_s"] = 0.0
	_save_soon = true
	_mark()


func _unlock_set(id: String, rescue := false) -> void:
	if bool((unlocks["open"] as Dictionary).get(id, false)):
		return
	unlocks["open"][id] = true
	unlocks["new_s"] = 0.0
	var u := unlock_def(id)
	# r8: day 1's gift box, filled a moment ago, isn't "in use": the PC never said Goals had opened.
	var just_filled := id == "goals" and int(calendar.get("box", 0)) <= 1 and int(calendar.get("week", 0)) <= 0
	if u.is_empty() or not bool(u["chip"]) or (_unlock_in_use(id) and not just_filled):
		unlocks["seen"][id] = true   # nothing new to say: the PC card, or it was already in use
	GameLog.info("unlock", "%s open%s" % [id, " (rescue)" if rescue else ""])
	_ns_cache = {}
	_save_soon = true
	unlock_opened.emit(id)
	_mark()


func unlock_tick() -> void:
	## Opens what has been reached (advance() calls it about once a second).
	night_tick()   # C5: the Casino night is offered at the first net worth
	var w := -1.0
	for u in Data.UNLOCKS:
		var id := String(u["id"])
		if bool((unlocks["open"] as Dictionary).get(id, false)):
			continue
		if unlock_open(id):
			_unlock_set(id)
			continue
		if String(u["kind"]) == "worth":
			if w < 0.0:
				w = net_worth()
			if w >= float(u["need"]):
				_unlock_set(id)


func _unlock_step(dt: float) -> void:
	_unlock_dt += dt
	if _unlock_dt >= 1.0:
		_unlock_dt = 0.0
		unlock_tick()


var unlock_line_ms := -100000   # not saved: when Earn last showed a New line (Time ticks)


func unlock_play(dt: float) -> void:
	## Play time (the phone's open time, a computer's active time; the
	## robot's visits). The rescue rule: no buy for Data.UNLOCK_RESCUE_S of
	## play and the next system opens anyway. A New line waits
	## Data.UNLOCK_NEW_S of play while it is on screen, then counts as seen.
	if not (dt > 0.0) or not is_finite(dt):
		return
	var nw := unlock_new()
	if nw != "" and Time.get_ticks_msec() - unlock_line_ms < 2000:   # only while Earn shows it
		unlocks["new_s"] = float(unlocks["new_s"]) + dt
		if float(unlocks["new_s"]) >= Data.UNLOCK_NEW_S:
			unlock_seen(nw)
	unlocks["idle"] = float(unlocks["idle"]) + dt
	if float(unlocks["idle"]) >= Data.UNLOCK_RESCUE_S:
		unlocks["idle"] = 0.0
		var id := _unlock_pending(0.0)
		if id != "":
			_unlock_set(id, true)


func _unlock_bought() -> void:
	## Any buy resets the rescue clock.
	unlocks["idle"] = 0.0


func _gifts_held() -> bool:
	## The calendar's day box waits for the guide, and for Goals to open.
	return _guide_holds_gifts() or not unlock_open("goals")


func unlock_block(id: String) -> String:
	## "" when open, else the words for why not: "Opens at £50K net worth".
	if unlock_open(id):
		return ""
	var u := unlock_def(id)
	return ("Opens at %s net worth" if String(u["kind"]) == "worth" else "Opens with %s") % unlock_need_text(id)


# ==== saving (game_save.gd) =================================================
# The save, backup code, save slots and backups live in game_save.gd, which
# extends this file and is the Game autoload (1.9, D2: game_state.gd keeps the
# rules). The rules call these; game_save.gd fills them in.

var _heavy_cache := {}   # key -> [fingerprint, json text]

var _guard := {}

static func _num(v) -> bool:
	return typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT

static func _same_kind(a, b) -> bool:
	## Numbers match numbers (JSON reloads ints as floats); else the exact type.
	var x := typeof(a)
	var y := typeof(b)
	return x == y or ((x == TYPE_INT or x == TYPE_FLOAT) and (y == TYPE_INT or y == TYPE_FLOAT))

var slot := 1

func to_dict() -> Dictionary:
	## Filled in by game_save.gd.
	return {}


func save_game() -> void:
	## Filled in by game_save.gd.
	pass


func keep_copy_now(_before_rebirth := false) -> void:
	## Filled in by game_save.gd.
	pass


func write_widget(ping_now := false) -> void:
	## Filled in by game_save.gd.
	pass


func _guard_load() -> void:
	## Filled in by game_save.gd.
	pass


func _guard_tick() -> float:
	## Filled in by game_save.gd.
	return 0.0


func _guard_strict() -> void:
	## Filled in by game_save.gd.
	pass


func _guard_trade() -> void:
	## Filled in by game_save.gd.
	pass


func _guard_soft() -> void:
	## Filled in by game_save.gd.
	pass


func _guard_write() -> void:
	## Filled in by game_save.gd.
	pass


func _reset_state() -> void:
	## Filled in by game_save.gd.
	pass


func _open_saved_slot() -> void:
	## Filled in by game_save.gd.
	pass


func auto_backup_now(why: String) -> bool:
	## Filled in by game_save.gd.
	return false


func load_held() -> void:
	## Filled in by game_save.gd.
	pass


# ==== casino ================================================================
# Opened by unlock nodes in the RBP tree (u_casino, u_tables). Chips are bought at the cage with cash and cashed out any time. Every
# round goes through casino_stake() then casino_pay(): limits are checked,
# the result is saved at once (before any animation), so closing the app
# mid-spin can't undo a loss. A bet may be all your chips (the owner's call);
# a single payout is at most CASINO_MAX_WIN_H hours of base income, so the
# casino can't skip weeks.

func chips() -> float:
	return float(casino.get("chips", 0.0))


func casino_full() -> bool:
	## Owned for good: the Sol Casino node in the RBP tree.
	return rb("u_casino") > 0.0


func casino_open() -> bool:
	## The casino's doors are open: the Sol Casino node, or a Casino night
	## in play (C5). The daily wheel, the Casino company and buying and
	## cashing chips need casino_full().
	return casino_full() or night_active()


func tables_open() -> bool:
	## Roulette and blackjack: the High tables node (and the casino itself).
	return casino_open() and rb("u_tables") > 0.0


func grant_node(id: String) -> void:
	## Tests and screenshots: own a tree node without paying.
	rebirth["nodes"][id] = true
	_rb_cache = {}
	recalc()


func path_cost(id: String) -> int:
	## RBP needed to reach and buy a node from what you own (cheapest path).
	if node_owned(id):
		return 0
	var best := {}
	var todo: Array = []
	for n in RebirthTree.nodes():
		if node_owned(String(n["id"])):
			best[n["id"]] = 0
			todo.append(String(n["id"]))
	while not todo.is_empty():
		todo.sort_custom(func(a, b): return int(best[a]) < int(best[b]))
		var cur: String = todo.pop_front()
		for l in RebirthTree.node(cur)["links"]:
			var c := int(best[cur]) + int(RebirthTree.node(String(l))["cost"])
			if not best.has(l) or c < int(best[l]):
				best[l] = c
				todo.append(String(l))
	return int(best.get(id, 0))


func wheel_hour() -> float:
	## One hour of income as the daily wheel counts it, with its floor
	## (WHEEL_MIN_H); the wheel sheet shows the same figure.
	return maxf(reward_income(), Data.WHEEL_MIN_H)


func reward_income() -> float:
	## What rewards are sized by (goals, medals, calendar, season, days
	## played, the wheel): plain company income plus rent, without dividends
	## (a1 L16: late dividends, up to company income again, doubled every
	## reward) and without short boosts.
	if not _income_parts.has("plain"):
		return base_income()
	return maxf(0.0, cap_income())


func base_income() -> float:
	## Hourly income without short boosts (the x2 income boost) or 1.3's
	## well-kept bonus and twists, so loan limits, caps, bets and rewards
	## don't move with them.
	var dr := float(_income_parts.get("div", 0.0)) + float(_income_parts.get("rent", 0.0))
	var full := float(_income_parts.get("biz", 0.0)) + dr
	if not _income_parts.has("plain") or full <= 0.0:
		return _ip_plain() / (2.0 if ibost_active() else 1.0)
	return _ip_plain() * (float(_income_parts["plain"]) + dr) / full


func casino_max_bet() -> float:
	## 1.11.x (the owner's call): no bet limit. Any bet up to the chips you
	## hold (never under the reference bet, so a ladder has room). What one
	## round pays stays capped (casino_max_win).
	return maxf(chips(), casino_ref_bet())


func casino_ref_bet() -> float:
	## The old max bet (6 minutes of income, x2 with High roller): chip sizes and the robot's gambler use it.
	return jackpot_full_bet() * (2.0 if rb("casino") > 0.0 else 1.0)


func jackpot_full_bet() -> float:
	## The bet that wins the whole pot: 6 minutes of income, High roller or
	## not (r8: the perk doubled it, so the same bet won half as much).
	return maxf(Data.CASINO_MIN_BET_CAP, base_income() * Data.CASINO_MAX_BET_H)


func casino_max_win() -> float:
	var m := maxf(Data.CASINO_MIN_WIN_CAP, base_income() * Data.CASINO_MAX_WIN_H)
	return m * (2.0 if rb("casino") > 0.0 else 1.0)


func casino_max_back(stake: float) -> float:
	## The most a round that cost `stake` can put back into chips.
	return casino_max_win() + maxf(stake, 0.0)


func buy_chips(amount: float) -> bool:
	amount = minf(amount, cash)
	if not casino_full() or amount < 0.01:
		return false   # a Casino night's chips are the house's: none to buy
	cash -= amount
	casino["chips"] = chips() + amount
	_bump("chips_in", amount)
	recalc()
	save_game()
	return true


func cash_out(amount: float) -> bool:
	amount = minf(amount, chips())
	if amount < 0.01 or not casino_full():   # a Casino night pays out once, when you leave (night_end)
		return false
	casino["chips"] = chips() - amount
	cash += amount
	_bump("chips_out", amount)
	recalc()
	save_game()
	return true


func wheel_ready() -> bool:
	## One free spin a day, once the casino is open.
	return casino_full() and int(casino.get("wheel_day", -1)) < _today()


func wheel_next_s() -> float:
	## Seconds until the next free spin (0 while one is ready): it comes at
	## local midnight, like every daily thing.
	if wheel_ready():
		return 0.0
	var days := maxi(1, int(casino.get("wheel_day", -1)) - _today() + 1)
	return maxf(0.0, float(days) * 86400.0 - fmod(_local_now(), 86400.0))


static func wait_words(s: float) -> String:
	## A wait in words, the Next row's style: "3 h 12 min" on a phone,
	## "3h 12m" on a computer.
	return _wait_text(s)


var wheel_unshown := {}   # {"chips", "cash", "savings"}: paid, but the wheel is still turning (not saved)


func shown_chips() -> float:
	## The chips to show: a wheel prize counts only once the wheel stops on it.
	return maxf(0.0, chips() - float(wheel_unshown.get("chips", 0.0)))


func shown_cash() -> float:
	## The cash to show (the same rule as shown_chips).
	return cash - float(wheel_unshown.get("cash", 0.0))


func shown_savings() -> float:
	return maxf(0.0, savings() - float(wheel_unshown.get("savings", 0.0)))


func wheel_reveal() -> void:
	## The wheel has stopped (or its sheet closed): show the prize.
	if wheel_unshown.is_empty():
		return
	wheel_unshown = {}
	_mark()
	flush_changes()


func spin_wheel(hide := false) -> Dictionary:
	## Spins the free wheel: {index, kind ("cash"/"chips"), amount, banked
	## (the part Auto deposit put in savings)}. Saved at once. hide keeps the
	## prize off the figures on screen until wheel_reveal().
	if not wheel_ready():
		return {}
	if sim_time < 0.0:
		_guard_soft()   # an older code can't come back to spin again; an older copy keeps today's spin used
	var total := 0
	for w in Data.WHEEL:
		total += int(w[2])
	var roll := randi() % total
	var idx := 0
	for i in range(Data.WHEEL.size()):
		roll -= int(Data.WHEEL[i][2])
		if roll < 0:
			idx = i
			break
	var seg: Array = Data.WHEEL[idx]
	var amount := wheel_hour() * float(seg[1]) / 60.0
	var banked := 0.0
	if String(seg[0]) == "chips":
		casino["chips"] = chips() + amount
	else:
		_pay(amount)   # a gift, like every reward (Auto deposit banks it)
		banked = last_banked if auto_deposit else 0.0
	if hide:
		var chip := String(seg[0]) == "chips"
		wheel_unshown = {"chips": amount if chip else 0.0, "cash": 0.0 if chip else amount - banked, "savings": banked}
	casino["wheel_day"] = _today()
	_bump("wheel_spins")
	_task_progress("wheel", 1)
	GameLog.info("casino", "Wheel: %s %s" % [seg[0], money(amount)])
	recalc()
	save_game()
	flush_changes()
	return {"index": idx, "kind": String(seg[0]), "amount": amount, "banked": banked}


# ---- Casino night (C5, 1.9) -------------------------------------------------
# At the first Data.NIGHT_NEED of net worth in a first run, with the casino not
# yet owned, one free visit: a pile of chips worth Data.NIGHT_MIN minutes of
# income. Saved in the casino record (v42): casino.night (0 not yet, 1 offered,
# 2 in play, 3 done for good) and casino.night_given (the pile). Both stay
# through a rebirth, so it comes once, ever. The chips are the house's: they
# can't be bought up or cashed by hand, and leaving pays out at most the pile
# (night_end), so the night is a gift of at most that and never a way to make
# more. The wheel, the Casino company and the tree's unlocks stay as they were.

var _night_gone := 0   # ticks in a row with a night in play and no casino screen up (not saved)


func night_state() -> int:
	return clampi(int(casino.get("night", 0)), 0, 3)


func night_offered() -> bool:
	return night_state() == 1 and rebirths() == 0 and not casino_full()


func night_active() -> bool:
	return night_state() == 2


func night_given() -> float:
	return maxf(0.0, float(casino.get("night_given", 0.0)))


func night_n() -> int:
	## Casino nights had so far (1.12.x: up to Data.NIGHT_NEEDS.size() in a first run).
	var v = casino.get("night_n", 0)
	return clampi(int(v), 0, Data.NIGHT_NEEDS.size()) if (typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT) and is_finite(float(v)) else 0


func night_need() -> float:
	## The net worth the next night is offered at (INF once they are all had).
	return float(Data.NIGHT_NEEDS[night_n()]) if night_n() < Data.NIGHT_NEEDS.size() else INF


func night_keep() -> float:
	## The most a night in play can pay back on leaving.
	return night_given() * Data.NIGHT_KEEP_X


func night_pile() -> float:
	## The pile a night would give now: Data.NIGHT_MIN minutes of income (the
	## wheel's hour, so boosts don't move it), in whole pounds.
	return floorf(wheel_hour() * Data.NIGHT_MIN / 60.0)


func night_tick() -> void:
	## Offers the night once (unlock_tick calls this about once a second), and
	## closes one that nobody is at (a game loaded mid-night, a screen lost).
	if night_state() == 0:
		if rebirths() == 0 and not casino_full() and net_worth() >= night_need():
			casino["night"] = 1
			GameLog.info("casino", "Casino night offered")
			_save_soon = true
			_mark()
	elif night_active() and is_inside_tree():
		_night_gone = _night_gone + 1 if get_tree().get_nodes_in_group(Lazy.CASINO_SCREENS).is_empty() else 0
		if _night_gone >= 3:
			var spins := waiting_spins()
			var back := night_end()
			night_closed.emit("Casino night ended while you were away: %s back%s" % [money_short(back), ", %d free spins gone" % spins if spins > 0 else ""])


func night_start() -> bool:
	## Takes the offer: the pile goes to chips and the doors open. Once.
	if not night_offered() or night_pile() < 1.0:
		return false
	casino["night"] = 2
	casino["night_given"] = night_pile()
	casino["chips"] = chips() + night_given()
	_night_gone = 0
	GameLog.info("casino", "Casino night: %s in chips" % money(night_given()))
	recalc()
	save_game()
	flush_changes()
	return true


func waiting_spins() -> int:
	## Free spins still to play on a slot you left.
	var f = ui.get("slots_free")
	return maxi(0, int((f as Dictionary).get("left", 0))) if typeof(f) == TYPE_DICTIONARY else 0


func night_leave_words() -> String:
	## What leaving a Casino night does, for its "Leave?" box.
	var n := waiting_spins()
	return "This visit ends%s. Up to %s of your chips becomes cash." % [", and your free spins (%d) with it" % n if n > 0 else "", money_short(night_keep())]


func night_end() -> float:
	## The visit is over (left, or the chips ran out): what is left of the pile
	## comes back as cash, never more than was given. Returns the cash.
	if not night_active():
		return 0.0
	# Leaving by a tab frees the lobby (which ends the night) before the game
	# over it: a Crash climb cashes out now, or its win lands after the payout.
	if is_inside_tree():
		get_tree().call_group(Lazy.CASINO_SCREENS, "_on_leave")
	settle_jackpot()
	var pay := clampf(chips(), 0.0, night_keep())
	casino["chips"] = 0.0
	casino["night_n"] = night_n() + 1
	casino["night"] = 0 if night_n() < Data.NIGHT_NEEDS.size() and rebirths() == 0 else 3   # 1.12.x: the next night waits for its net worth
	cash += pay
	for rk in ["tower_round", "crash_round", "slots_free", "paid"]:
		ui.erase(rk)   # a stake or free spins won on the house's chips: nothing carries on
	GameLog.info("casino", "Casino night over: %s back" % money(pay))
	recalc()
	save_game()
	flush_changes()
	return pay


func night_check() -> String:
	## The casino screens ask as they refresh: the words for a night that has
	## just ended because the chips ran out, else "".
	# Not while a bet is being taken (the lobby behind a computer's table hears
	# the stake before the win lands). Free spins waiting are a round to play.
	if night_active() and not _staking and chips() < 0.01 and jackpot_pending() <= 0.0 and int((ui.get("slots_free", {}) as Dictionary).get("left", 0)) <= 0 and not casino_round_live():
		night_end()
		return "Chips gone. Casino night is over."
	return ""


func casino_stake(amount: float, limit_mult := 1.0, jackpot := true, extra := false) -> bool:
	## Takes a bet from chips. limit_mult lets a bonus buy or a blackjack
	## double or split go past one normal bet. jackpot is false for the games
	## outside the jackpot (blackjack, video poker).
	if not casino_open() or not (amount > 0.0) or amount > chips() + 0.001:
		return false
	if amount > casino_max_bet() * limit_mult + 0.001:
		return false
	amount = minf(amount, chips())   # r8: a hair over all your chips is all of them (below zero, the save read as damaged)
	casino["chips"] = chips() - amount
	if not night_active():   # the house's chips stay out of your stats (r8)
		counters["casino_bet"] = float(counters.get("casino_bet", 0.0)) + amount
		counters["casino_rounds"] = int(counters.get("casino_rounds", 0)) + 1
		_cg_stake(amount, extra)
		_cas_day(amount, 0.0)
	_rake_add(amount, limit_mult > 1.0 and not extra)   # a bonus buy: a stake past one bet that isn't a double or split
	if jackpot and not night_active():
		_jackpot_bet(amount)   # (a Casino night's chips are outside the jackpot)
	_guard_strict()
	_casino_save()
	_staking = true
	flush_changes()
	_staking = false
	return true


func taking_bet() -> bool:
	return _staking


var _staking := false   # casino_stake is announcing a bet: its win isn't paid yet
var casino_capped := false   # the last casino_pay hit the round limit (not just the jackpot cut)


func _casino_save() -> void:
	## Every bet and every payout is on disk the moment it happens, so closing
	## the app can't undo a loss (the UI suites read the file straight after).
	if sim_time >= 0.0:
		return
	save_game()


func casino_lock_words(full := false) -> String:
	## Why the casino is shut, in one wording everywhere (Items, the lobby, the
	## toast): it opens in the Rebirth tree, with the points you have of what
	## it costs once the tree is open. The short form fits a 320 phone's row.
	if rebirths() <= 0:
		return "Opens in the Rebirth tree, after your first rebirth." if full else "In the Rebirth tree, after a rebirth"
	var tail := "You have %d of %d points" % [maxi(0, rbp_free()), path_cost("u_casino")]
	return "Opens in the Rebirth tree. " + tail + "." if full else "Rebirth tree · " + tail


func casino_pay(amount: float, jackpot := true, stake := 0.0) -> float:
	## Pays a win into chips, capped. Returns what was really paid. In a
	## jackpot game a win pays JP_TRIM less, which funds the jackpot.
	## The limit cuts only the winnings: `stake` is what the round cost, and it
	## always comes back on top, so a win never pays less than the bet.
	## casino_capped says whether the limit cut it (the jackpot cut doesn't count).
	# A Casino night's chips are outside the jackpot, so its wins aren't trimmed to fund it.
	var due := amount * ((1.0 - Data.JP_TRIM) if jackpot and not night_active() else 1.0)
	amount = clampf(due, 0.0, casino_max_back(stake))
	casino_capped = due > amount + 0.01
	if not (amount > 0.0):
		return 0.0
	_casino_book(amount, stake)
	_casino_save()
	flush_changes()
	return amount


var crash_lost := 0.0   # the stake settle_crash_round last closed as lost (0: none)


func crash_lost_words() -> String:
	return "Crash: Sol closed mid-climb, so the %s bet was lost" % money_short(crash_lost)


func settle_crash_round() -> float:
	## A Crash round the app closed on: its auto target if the climb reached
	## it, else lost. Returns what was paid now.
	crash_lost = 0.0
	if not ui.has("crash_round"):
		return 0.0
	var r = ui["crash_round"]
	ui.erase("crash_round")
	var got := 0.0
	if typeof(r) == TYPE_DICTIONARY and not bool(r.get("paid", false)):
		var target := float(r.get("target", 0.0))
		if target > 0.0 and float(r.get("crash", 0.0)) >= target:
			var was := casino_game
			casino_game = "crash"
			var st := float(r.get("stake", 0.0))
			got = casino_pay(st * target, true, st)
			casino_game = was
		else:
			crash_lost = float(r.get("stake", 0.0))
	GameLog.info("casino", "Crash round left open settled (%s)" % ("paid" if got > 0.0 else "closed"))
	save_game()
	return got


func _casino_book(amount: float, stake := 0.0) -> void:
	## A payout into chips and the casino's counts: no save, no signals. A bet
	## that only comes back (a push) is no win, and never the biggest one (r8).
	casino["chips"] = chips() + amount
	if night_active():
		return
	counters["casino_won"] = float(counters.get("casino_won", 0.0)) + amount
	var gain := stake <= 0.0 or amount > stake + 0.005
	_cg_win(amount, gain, stake > 0.0 and absf(amount - stake) <= 0.005)
	_cas_day(0.0, amount)
	if gain and amount > float(counters.get("casino_best", 0.0)):
		counters["casino_best"] = amount
		counters["casino_best_at"] = now()


# ---- a hand in play when the app goes to the background -----------------------
# A phone can kill a paused app, and a blackjack or video poker hand is saved
# nowhere. So while the app is paused the save on disk holds the hand as if you
# had left it; the game in memory isn't touched and plays on if you come back.

var _app_paused := false
var _left_saved := false   # the save on disk holds a hand's result that memory doesn't


func tab_hidden(on: bool) -> void:
	## A browser's hidden tab is a phone's paused app: it may never come back.
	if on:
		_app_paused = true
	else:
		_back_to_hand()


func _back_to_hand() -> void:
	_app_paused = false
	if _left_saved:
		_left_saved = false
		save_game()   # still alive: the hand plays on, so the file is the live game again


func _book_left_hands() -> Dictionary:
	## Books what leaving now would pay into copies of the casino record and
	## the counters. Returns what to put back after writing ({}: nothing to).
	var kept := {}
	if not _app_paused or not is_inside_tree():
		return kept
	for n in get_tree().get_nodes_in_group(Lazy.CASINO_SCREENS):
		if not n.has_method("left_payout"):
			continue   # the lobby under the table, and games that hold no hand
		var due := clampf(n.left_payout(), 0.0, casino_max_back(n.left_stake()))
		if due > 0.0:
			if kept.is_empty():
				kept = {"casino": casino, "counters": counters, "paid": _cg_paid}
				casino = casino.duplicate(true)
				counters = counters.duplicate(true)
			_casino_book(due, n.left_stake())
	return kept


func _unbook_left_hands(kept: Dictionary) -> void:
	if kept.is_empty():
		return
	casino = kept["casino"]
	counters = kept["counters"]
	_cg_paid = kept["paid"]


# ---- casino stats per game (counters["cg"][game id]) ----------------------
# casino_game is set by the lobby when a game opens (not saved). Each game
# keeps rounds, bet, won, rounds that paid, its biggest win and bet, and
# jackpots. Kept in counters, so they last through rebirths.
var casino_game := ""
var _cg_paid := false   # this round has already counted as a win


func _cg() -> Variant:
	## This game's stats (null outside a game). A new game's are empty, so
	## callers test for null, not is_empty().
	if casino_game == "":
		return null
	if typeof(counters.get("cg")) != TYPE_DICTIONARY:
		counters["cg"] = {}
	var all: Dictionary = counters["cg"]
	if typeof(all.get(casino_game)) != TYPE_DICTIONARY:
		all[casino_game] = {}
	return all[casino_game]


func _cg_stake(amount: float, extra: bool) -> void:
	var g = _cg()
	if g == null:
		return
	g["bet"] = float(g.get("bet", 0.0)) + amount
	if not extra:   # a double or split is part of the same hand
		g["rounds"] = float(g.get("rounds", 0.0)) + 1.0
		_cg_paid = false
	g["top_bet"] = maxf(float(g.get("top_bet", 0.0)), amount)
	g["last"] = now()


func _cg_win(amount: float, gain := true, push := false) -> void:
	var g = _cg()
	if g == null or amount <= 0.0:
		return
	g["won"] = float(g.get("won", 0.0)) + amount
	if not _cg_paid and not push:
		g["wins"] = float(g.get("wins", 0.0)) + 1.0
		_cg_paid = true
	if gain and amount > float(g.get("best", 0.0)):
		g["best"] = amount


# counters["cas_day"]: the casino's result day by day, [[day, bet, won], ...]
# oldest first, local days (_today()), at most CAS_DAYS kept (save v47).
const CAS_DAYS := 30


func _cas_day(bet: float, won: float) -> void:
	if typeof(counters.get("cas_day")) != TYPE_ARRAY:
		counters["cas_day"] = []
	var list: Array = counters["cas_day"]
	var day := _today()
	# The day's own row, also when the date went back and forward again (travel,
	# a clock put right): a second row for one day hid the first (r8).
	var at := -1
	for i in range(list.size() - 1, -1, -1):
		if typeof(list[i]) == TYPE_ARRAY and not (list[i] as Array).is_empty() and int(list[i][0]) == day:
			at = i
			break
	if at < 0:
		at = list.size()
		while at > 0 and typeof(list[at - 1]) == TYPE_ARRAY and not (list[at - 1] as Array).is_empty() and int(list[at - 1][0]) > day:
			at -= 1
		list.insert(at, [day, 0.0, 0.0])
		while list.size() > CAS_DAYS and at > 0:
			list.pop_front()
			at -= 1
	var e: Array = list[at]
	e[1] = float(e[1]) + bet
	e[2] = float(e[2]) + won


func casino_waiting_stake(id := "") -> float:
	## The stake of a Tower climb still waiting. It is booked as bet at the
	## start, so every result figure adds it back: nothing is lost yet.
	var r = ui.get("tower_round")
	if (id != "" and id != "tower") or night_active() or typeof(r) != TYPE_DICTIONARY or bool((r as Dictionary).get("over", false)):
		return 0.0
	return float((r as Dictionary).get("stake", 0.0))


func casino_days(n: int) -> Array:
	## The last n days, oldest first, each [day, bet, won] (zeros on a day
	## with no play), today last. Read by the Casino stats chart.
	var by := {}
	var raw = counters.get("cas_day", [])
	if typeof(raw) == TYPE_ARRAY:
		for e in raw:
			if typeof(e) == TYPE_ARRAY and (e as Array).size() >= 3:
				var was: Array = by.get(int(e[0]), [0, 0.0, 0.0])   # an older save can hold two rows for a day
				by[int(e[0])] = [int(e[0]), float(was[1]) + float(e[1]), float(was[2]) + float(e[2])]
	var today := _today()
	var out: Array = []
	for i in range(n - 1, -1, -1):
		var d := today - i
		out.append(by.get(d, [d, 0.0, 0.0]))
	# A climb still waiting comes off the day it was bet on (new rows: the
	# saved ones stay as they are).
	var waiting := casino_waiting_stake()
	var bet_day := today
	var last := float(casino_game_stats("tower").get("last", 0.0))   # its last stake is the climb's
	if last > 0.0:
		bet_day = today - int(_local_now() / 86400.0) + int((last + _local_now() - now()) / 86400.0)
	for i in range(out.size() - 1, -1, -1):
		if waiting > 0.0 and int(out[i][0]) == bet_day and float(out[i][1]) >= waiting - 0.01:
			out[i] = [out[i][0], maxf(0.0, float(out[i][1]) - waiting), out[i][2]]
			break
	return out


func casino_game_stats(id: String) -> Dictionary:
	var all = counters.get("cg", {})
	return all.get(id, {}) if typeof(all) == TYPE_DICTIONARY and typeof(all.get(id)) == TYPE_DICTIONARY else {}


# ---- jackpot ------------------------------------------------------------------
# casino["pot_h"]: the shared pot in hours of base income. counters["jp_n"]: bets so far (seeds each roll,
# so a reload or backup gives the same roll, never a new one). casino["jp_due"]
# a won jackpot waiting to be shown and paid when the round ends (win_fx), or
# when the game page closes / the lobby opens if the round was left.

func casino_net(amount: float, stake := 0.0) -> float:
	## What a jackpot game really pays for a win of this size on this stake (for labels).
	# A Casino night's wins aren't trimmed (casino_pay), so its labels aren't either.
	return minf(amount * (1.0 if night_active() else 1.0 - Data.JP_TRIM), casino_max_back(stake))


func jackpot_seed() -> float:
	return _jackpot_money(Data.JP_SEED_H)


func jackpot_cap() -> float:
	return _jackpot_money(Data.JP_CAP_H)


func _jackpot_money(hours: float) -> float:
	## Hours of base income in money, never under the smallest win cap.
	return maxf(Data.CASINO_MIN_WIN_CAP, base_income() * hours)


func jackpot_hours() -> float:
	## The pot in hours of base income: at least the seed, at most the cap.
	return clampf(float(casino.get("pot_h", Data.JP_SEED_H)), Data.JP_SEED_H, Data.JP_CAP_H)


func jackpot_pot() -> float:
	## What the pot is worth now. Kept in hours, so it grows with the empire.
	return _jackpot_money(jackpot_hours())


func jackpot_shown() -> float:
	## The pot as the games show it: a jackpot rolled but not yet revealed is
	## still in it, so the figure dropping doesn't give the win away.
	return jackpot_pot() + jackpot_pending()


func jackpot_win_for(stake: float) -> float:
	## A jackpot win for this bet: the pot x the bet's share of the max bet.
	return jackpot_pot() * _jackpot_frac(stake)


func _jackpot_frac(stake: float) -> float:
	return clampf(stake / maxf(jackpot_full_bet(), 0.01), 0.0, 1.0)


func _jackpot_bet(amount: float) -> void:
	# Counted against the max bet, not income: at the £500 floor a small
	# empire can't pump the pot, and a grown one adds the same hours.
	# (A bet over the reference bet feeds it no more than the reference bet.)
	var h := jackpot_hours() + _jackpot_frac(amount) * Data.CASINO_MAX_BET_H * Data.JP_SHARE
	casino["pot_h"] = minf(h, Data.JP_CAP_H)
	# Only a real bet rolls (at least JP_MIN_FRAC of the max bet): penny bets
	# can't walk the counter to a known winning roll and then bet big.
	if amount < jackpot_min_bet() - 0.001 and jp_force <= 0:
		return
	if int(casino.get("jp_salt", 0.0)) == 0 and sim_time < 0.0:
		casino["jp_salt"] = _new_salt()   # never 0: an unsalted roll could be worked out
	# The bet count lives in counters, so it carries on through a rebirth and a
	# new run never replays the same rolls.
	var n := int(counters.get("jp_n", 0)) + 1
	counters["jp_n"] = float(n)
	if _jackpot_roll(n) and float(casino.get("jp_due", 0.0)) <= 0.0:
		var win := jackpot_win_for(amount)
		casino["jp_due"] = win
		# A max bet empties the pot (back to the seed); a smaller one leaves the rest.
		casino["pot_h"] = jackpot_hours() * (1.0 - _jackpot_frac(amount))
		GameLog.info("casino", "Jackpot rolled: %s" % money(win))


func bonus_buy_pick() -> int:
	## Which of a machine's bought spin counts this buy gets (0 usual, 1 more,
	## 2 most: Data.BUY_SPIN_ODDS). Seeded by the game, a buy counter and the
	## jackpot's secret salt, and called once the price is taken (which saves),
	## so closing the app or restoring a backup can't roll it again.
	if int(casino.get("jp_salt", 0.0)) == 0 and sim_time < 0.0:
		casino["jp_salt"] = _new_salt()
	var n := int(counters.get("buy_n", 0)) + 1
	counters["buy_n"] = float(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("buy:%d:%d:%d" % [int(started_at), n, int(casino.get("jp_salt", 0.0))])
	var u := rng.randf()
	var run := 0.0
	for i in Data.BUY_SPIN_ODDS.size():
		run += float(Data.BUY_SPIN_ODDS[i])
		if u < run:
			return i
	return 0


func jackpot_min_bet() -> float:
	## The smallest bet that can win the jackpot (and counts towards its rolls).
	return jackpot_full_bet() * Data.JP_MIN_FRAC


static func _new_salt() -> float:
	## A fresh secret for the jackpot rolls, never 0. Its own random stream,
	## so the markets' seeded stream is left alone.
	var r := RandomNumberGenerator.new()
	r.randomize()
	return float(r.randi_range(1, 2147483646))


func _jackpot_roll(n: int) -> bool:
	## Seeded by the game and the bet count: the same bet always rolls the same.
	if jp_force > 0:
		jp_force -= 1
		return true
	var rng := RandomNumberGenerator.new()
	var salt := int(casino.get("jp_salt", 0.0))
	rng.seed = hash("jp:%d:%d" % [int(started_at), n]) if salt == 0 else hash("jp:%d:%d:%d" % [int(started_at), n, salt])
	return rng.randf() < Data.JP_CHANCE


var jp_force := 0   # tests: the next N bets hit the jackpot


func jackpot_pending() -> float:
	return float(casino.get("jp_due", 0.0))


func settle_jackpot() -> float:
	## Pays a waiting jackpot into chips (past the normal win cap) and returns
	## it, so the page can celebrate. 0 when nothing is waiting.
	var due := _jackpot_take()
	if due <= 0.0:
		return 0.0
	casino["chips"] = chips() + due
	save_game()
	flush_changes()
	return due


func _jackpot_take() -> float:
	## Takes a waiting jackpot off the casino and records it (stats, bests,
	## the log); the caller puts the money somewhere. 0 when none waits.
	var due := float(casino.get("jp_due", 0.0))
	if due <= 0.0:
		return 0.0
	casino["jp_due"] = 0.0
	counters["casino_won"] = float(counters.get("casino_won", 0.0)) + due
	# After a restart no game is open: the one with the last bet won it (r8).
	var was := casino_game
	if casino_game == "" and typeof(counters.get("cg")) == TYPE_DICTIONARY:
		var last := 0.0
		for id in counters["cg"]:
			if float(casino_game_stats(String(id)).get("last", 0.0)) > last:
				last = float(casino_game_stats(String(id))["last"])
				casino_game = String(id)
	_cg_win(due)
	_cas_day(0.0, due)
	var gj = _cg()
	if gj != null:
		gj["jackpots"] = float(gj.get("jackpots", 0.0)) + 1.0
	casino_game = was
	_bump("jackpots")
	_record("best_jackpot", due)
	if due > float(counters.get("casino_best", 0.0)):
		counters["casino_best"] = due
		counters["casino_best_at"] = now()
	GameLog.info("casino", "Jackpot paid: %s" % money(due))
	return due


# ---- rakeback (1.11.x) --------------------------------------------------------
# A share of the house edge on every bet comes back (Data.RAKE_*). Saved in the
# casino record (v48): casino.rk (this week's, still waiting), casino.rk_wk (the
# week it belongs to; weeks start on Monday, the weekly goals' calendar) and
# casino.rk_ready (from earlier weeks: paid in full). The week only moves
# forward, so setting the clock back never brings a free claim round again.
# Claim pays the ready part in full; Claim now adds this week's at RAKE_NOW. A claim, like a bet, keeps
# any older backup from coming back (_guard_strict), so a restore can't claim
# twice. A Casino night's chips earn none (they are the house's). A rebirth
# pays what is waiting into cash first, in full (like the Bot Trader).

func rake_edge(game: String, buy := false) -> float:
	## The house edge (a fraction) that this game's rakeback is a share of.
	if buy:
		return Data.RAKE_BUY_EDGE / 100.0
	return float(Data.RAKE_EDGE.get(game, Data.RAKE_MIN_EDGE)) / 100.0


func rake_for(stake: float, game: String, buy := false) -> float:
	## The rakeback one bet earns.
	return maxf(0.0, stake) * rake_edge(game, buy) * Data.RAKE_SHARE


func _rake_roll() -> void:
	## A new week: what was waiting is ready (paid in full).
	var w := _week()
	if not casino.has("rk_wk") or int(casino.get("rk_wk", -1)) < 0:
		casino["rk_wk"] = float(w)
		return
	if w > int(casino["rk_wk"]):
		casino["rk_ready"] = _rk("rk_ready") + _rk("rk")
		casino["rk"] = 0.0
		casino["rk_wk"] = float(w)


func _rk(k: String) -> float:
	var v := float(casino.get(k, 0.0))
	return v if is_finite(v) and v > 0.0 else 0.0


func _rake_add(stake: float, buy: bool) -> void:
	if not casino_full() or night_active():
		return   # a Casino night's chips are the house's: no rakeback
	_rake_roll()
	casino["rk"] = _rk("rk") + rake_for(stake, casino_game, buy)


func rake_total() -> float:
	## All the rakeback not yet claimed.
	_rake_roll()
	return _rk("rk") + _rk("rk_ready")


func rake_waiting() -> float:
	## The part earned this week: in full from next Monday, or RAKE_NOW now.
	_rake_roll()
	return _rk("rk")


func rake_ready() -> float:
	## The part from earlier weeks: Claim pays it in full.
	_rake_roll()
	return _rk("rk_ready")


func rake_claim_value(early := false) -> float:
	## What a claim pays now (the number on its button): the ready part in
	## full, plus with early this week's part at RAKE_NOW.
	_rake_roll()
	return _rk("rk_ready") + (_rk("rk") * Data.RAKE_NOW if early else 0.0)


func rake_full_in() -> float:
	## Seconds until this week's rakeback is paid in full (0 when none waits).
	if rake_waiting() <= 0.0:
		return 0.0
	return maxf(0.0, float(int(casino.get("rk_wk", _week())) + 1) * 7.0 * 86400.0 - 3.0 * 86400.0 - _local_now())


func rake_claim(early := false) -> float:
	## Pays rake_claim_value(early) into chips and returns it: the ready part
	## in full; with early, this week's part too, less its RAKE_NOW cut (gone).
	## 0 when there is nothing or the casino isn't yours.
	if not casino_full() or night_active():
		return 0.0
	var pay := rake_claim_value(early)
	if pay < 0.01:
		return 0.0
	if sim_time < 0.0:
		_guard_soft()   # an older code can't come back to claim again
	if early:
		var cut := _rk("rk") - _rk("rk") * Data.RAKE_NOW
		if cut > 0.0:
			_bump("rake_cut", cut)
		casino["rk"] = 0.0
	casino["rk_ready"] = 0.0
	casino["chips"] = chips() + pay
	_bump("rake_paid", pay)
	GameLog.info("casino", "Rakeback claimed: %s%s" % [money(pay), " (early)" if early else ""])
	recalc()
	save_game()
	flush_changes()
	return pay


func _rake_rebirth() -> void:
	## A rebirth: what is waiting comes to cash first, in full.
	var due := rake_total()
	casino["rk"] = 0.0
	casino["rk_ready"] = 0.0
	if due >= 0.01:
		cash += due
		_bump("rake_paid", due)
		GameLog.info("casino", "Rakeback paid for the rebirth: %s" % money(due))


# ==== rebirth and the RBP tree ===========================================

# What a rebirth clears. Everything else in the save is kept (market, stats,
# achievements, settings, goal and streak timers, the tree). A test checks
# every saved key is in exactly one of these lists.
const REBIRTH_RESET := ["away_card", "cash", "level", "boost_until", "boost_ready_at", "ibost_until", "ibost_ready_at", "frenzy_until", "rush_until",
	"biz", "mega", "shares", "coins", "props", "items", "mergers", "synergies", "miners", "mine_target", "pc", "bot", "recordings",
	"upgrades", "away_lv", "auto_level", "bank", "rewards", "home", "deal", "payouts", "history"]
const REBIRTH_KEEP := ["total_earned", "taps", "boosts_used", "prices", "price_hist", "hist_q", "hist_h", "hist_m", "market",
	"moods", "coin_shift", "trends", "fair_log", "news", "mine_eff", "achieved", "counters", "daily",
	"weekly", "season", "calendar", "monthly", "visits", "deal_wait", "div_hour", "ui", "streak", "streak_day", "sun_wait", "sun_day", "sun_count", "vibrate", "div_reinvest", "auto_deposit", "smart_spend",
	"reduce_motion", "started_at", "rebirth", "casino", "house_seed", "mine_autosell", "videos", "channel", "sol_version", "rbp_x", "pip", "unlocks", "lf"]   # casino: the unlock stays, chips are cleared


func rb(stat: String) -> float:
	## The tree's total for one stat (owned nodes only).
	if _rb_cache.is_empty():
		_rb_cache = {"_": 0.0}
		_tree_cache = []   # r18: another game with as many nodes kept the last one's cost
		for id in (rebirth.get("nodes", {}) as Dictionary).keys():
			var n := RebirthTree.node(String(id))
			for k in (n.get("fx", {}) as Dictionary).keys():
				_rb_cache[k] = float(_rb_cache.get(k, 0.0)) + float(n["fx"][k])
	return float(_rb_cache.get(stat, 0.0))


func rb_pays(k: String, fx := {}, sg := 1.0) -> float:
	## What the tree multiplies one stat by, with a few more nodes'
	## effects (fx) added, or taken away (sg -1): the game's own limits included.
	var b := rb(k) + sg * float(fx.get(k, 0.0))
	match k:
		"income", "rent", "div": return 1.0 + b + rb("all") + sg * float(fx.get("all", 0.0))
		"tap": return tap_tree_at(b)
		"rbp": return 1.0 + minf(0.5, b)
		"speed", "deals": return 1.0 - minf(0.5, b)   # a wait: less is better
	return 1.0 + b


func rb_real(fx: Dictionary, owned := false) -> Dictionary:
	## What nodes with these effects really add to what you have now (or, owned,
	## what they add today), for RebirthTree.describe: +222% of taps on the tree
	## pays +149%, and +6% beside a tree of +300% pays +1.5%.
	var out := {}
	var ks: Array = fx.keys()
	if fx.has("all"):
		for k in ["income", "rent", "div"]:
			if not ks.has(k):
				ks.append(k)
	for k in ks:
		if k in ["income", "rent", "div", "tap", "mine", "stake", "rbp", "speed", "deals"]:
			var with := rb_pays(k) if owned else rb_pays(k, fx)
			var without := rb_pays(k, fx, -1.0) if owned else rb_pays(k)
			if k == "rent":
				# The tree lifts the rent, never the leases beside it.
				var all_r := rent_per_hour()
				var lease := prop_lease() * float(props_owned())
				var own_r := maxf(0.0, all_r - lease) / rb_pays(k)
				if all_r > 0.0:
					# (the leases follow company income, which a node may lift too)
					var inc := rb_pays("income")
					with = own_r * with + lease * (1.0 if owned else rb_pays("income", fx) / inc)
					without = own_r * without + lease * (rb_pays("income", fx, -1.0) / inc if owned else 1.0)
			out[k] = 1.0 - with / without if k in ["speed", "deals"] else with / without - 1.0
			if k in ["div", "mine", "stake"]:
				var real := _rb_capped(k, with / without, fx, owned)
				if real < 0.0005 and float(out[k]) >= 0.0005:
					out[k + "_full"] = true   # at the game's limit: more adds nothing until companies earn more
				else:
					out[k] = real
	var have := 0.0 if owned else 1.0
	if fx.has("level"):
		out["level"] = start_level_at(rb("level") + have * float(fx["level"]))
	if fx.has("start"):
		out["start"] = RebirthTree.start_cash(rb("start") + have * float(fx["start"]))
	return out


func _rb_capped(k: String, f: float, fx: Dictionary, owned: bool) -> float:
	## r7: what lifting dividends, mining or locked coins x f really pays under
	## the game's limits on them (a node that crossed its limit said +80% and
	## paid +11%). The limits follow company income, which fx may lift too.
	var c := rb_pays("income") / rb_pays("income", fx, -1.0) if owned else rb_pays("income", fx) / rb_pays("income")
	var use := 0.0   # what they would pay with no limit, over the limit
	match k:
		"div": use = float(_share_bonus_parts().get("use", 0.0))
		"stake": use = _stake_raw() / (maxf(cap_income(), 200.0) * Data.STAKE_CAP)
		"mine":
			use = _mine_boosted() / _mine_cap_value()
			var cap := mine_cap()
			var more := Data.MINE_CAP_TREE * float(fx.get("mine", 0.0))
			c *= cap / maxf(0.001, cap - more) if owned else (cap + more) / cap
	if use <= 0.0 or f <= 0.0:
		return f - 1.0   # nothing owned to pay yet: the tree's own gain
	if owned:
		return minf(use, 1.0) / minf(use / f, 1.0 / c) - 1.0
	return minf(use * f, c) / minf(use, 1.0) - 1.0


func rbp_spent() -> int:
	return mastery_spent() + _tree_sums()[1]   # 1.10 B1


func _tree_sums() -> Array:
	## [nodes owned, what they cost, the whole tree owned (0 or 1)]: summed once
	## per change of the tree, not on every call (a page asks a dozen times).
	## Cleared with _rb_cache; the count catches a tree changed any other way.
	var nodes: Dictionary = rebirth.get("nodes", {})
	var c: Array = _tree_cache
	if _rb_cache.is_empty() or c.is_empty() or int(c[0]) != nodes.size():
		var cost := 0
		for id in nodes:
			cost += int(RebirthTree.node(String(id)).get("cost", 0))
		var all := 1
		for n in RebirthTree.nodes():
			if not node_owned(String(n["id"])):
				all = 0
				break
		c = [nodes.size(), cost, all]
		rb("_")   # filled now, so the next clear of _rb_cache clears this too
		_tree_cache = c
	return c


func rbp_free() -> int:
	return int(rebirth.get("earned", 0)) - rbp_spent()


func rebirths() -> int:
	return int(rebirth.get("count", 0))


func node_owned(id: String) -> bool:
	return id == "core" or (rebirth.get("nodes", {}) as Dictionary).has(id)


func node_open(id: String) -> bool:
	## Buyable now: not owned, and linked to something owned.
	if node_owned(id):
		return false
	for l in RebirthTree.node(id).get("links", []):
		if node_owned(String(l)):
			return true
	return false


func buy_node(id: String) -> bool:
	var n := RebirthTree.node(id)
	if n.is_empty() or not node_open(id) or rbp_free() < int(n["cost"]):
		return false
	rebirth["nodes"][id] = true
	_rb_cache = {}
	GameLog.info("rebirth", "Bought %s (%d RBP)" % [id, int(n["cost"])])
	recalc()
	save_game()
	return true


func buy_nodes(ids: Array) -> int:
	## 1.10 B2: Spend points. Buys the nodes in order with buy_node()'s rules
	## (open, affordable), one save at the end. Returns how many were bought.
	var got := 0
	for v in ids:
		var id := String(v)
		var n := RebirthTree.node(id)
		if n.is_empty() or not node_open(id) or rbp_free() < int(n["cost"]):
			continue
		rebirth["nodes"][id] = true
		got += 1
	if got > 0:
		_rb_cache = {}
		GameLog.info("rebirth", "Spend points: %d nodes" % got)
		recalc()
		save_game()
	return got


# ==== City events (1.10 B4) ================================================
# Kept in counters (numbers only, kept by a rebirth, no save version):
# ev_key = the month (year x 12 + month - 1) whose baselines are set,
# ev_b0..2 = each goal's metric at the event's start, ev_won_<month> = 1 for
# a badge won. Looks only: nothing here pays money.

func _date_now() -> Dictionary:
	return Time.get_date_dict_from_unix_time(int(_local_now()))


func city_event() -> Dictionary:
	## The event on now: {key, i, name, goals, left_s}, or {} outside its week.
	var dt := _date_now()
	var day := int(dt["day"])
	if day > Data.CITY_EVENT_DAYS:
		return {}
	var i := int(dt["month"]) - 1
	var ev: Array = Data.CITY_EVENTS[i]
	var left := float(Data.CITY_EVENT_DAYS - day + 1) * 86400.0 - fposmod(_local_now(), 86400.0)
	return {"key": int(dt["year"]) * 12 + i, "i": i, "name": String(ev[0]), "goals": _event_goals("ev", ev[1], EVENT_SWAPS_WEEK), "left_s": left}


# r8: an event goal that can't be done (expansions with every company at its
# last stages, a new rival after a rebirth, a property with none left) is
# swapped once, when the event starts, for the first of these the event doesn't
# already ask for. Which one is kept in counters: ev_s<goal> / w1_s<goal> =
# its place in the list + 1 (0: not swapped).
const EVENT_SWAPS_WEEK := [["boosts", 8, "Press Boost on Earn %s times"], ["goals", 10, "Finish %s goals (Goals tab)"], ["taps", 5000, "Tap %s times"], ["suns", 8, "Catch %s golden suns"]]
const EVENT_SWAPS_DAY := [["boosts", 2, "Press Boost on Earn %s times"], ["goals", 1, "Finish %s goal (Goals tab)"], ["taps", 300, "Tap %s times"], ["suns", 1, "Catch %s golden sun"]]


func _event_goals(pre: String, goals: Array, swaps: Array) -> Array:
	## The event's goals with today's swaps in place.
	var out := goals.duplicate()
	for g in out.size():
		var k := int(counters.get("%s_s%d" % [pre, g], 0.0))
		if k >= 1 and k <= swaps.size():
			out[g] = swaps[k - 1]
	return out


func _swap_event_goals(pre: String, goals: Array, swaps: Array, left_s: float) -> void:
	## Picks the swaps as an event starts (goals: as written in Data).
	var asked := goals.map(func(x): return String(x[0]))
	for g in goals.size():
		counters["%s_s%d" % [pre, g]] = 0.0
		if _event_goal_fits(goals[g], left_s):
			continue
		for k in swaps.size():
			if String(swaps[k][0]) not in asked:
				asked.append(String(swaps[k][0]))
				counters["%s_s%d" % [pre, g]] = float(k + 1)
				break


func _event_goal_fits(goal: Array, left_s: float) -> bool:
	match String(goal[0]):
		"expansions":
			return expansions_within(left_s) >= int(goal[1])
		"rivals":
			# A rival counts once ever: after a rebirth the next new one is a
			# whole run away.
			return int(rebirth.get("count", 0)) == 0 and rivals_beaten() + int(goal[1]) <= Data.RIVALS.size()
		"props":
			return unlock_open("property") and props.size() + int(goal[1]) <= Data.PROPERTIES.size()
	return true


func city_next() -> Dictionary:
	## The next event to come (outside an event week): {i, name, month name}.
	var dt := _date_now()
	var i := int(dt["month"]) % 12   # next month (0-based)
	return {"i": i, "name": String(Data.CITY_EVENTS[i][0]), "month": ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"][i]}


var badge_new := ""   # a city badge just won, for main.gd's toast (not saved)


func _city_win(key: int) -> void:
	counters["ev_won_%d" % key] = 1.0
	badge_new = String(Data.CITY_EVENTS[posmod(key, 12)][0])
	GameLog.info("event", "City event won: %s" % badge_new)


var _goals_was := 0.0   # goals finished before this step of advance()


func _late_done(pre: String, goals: Array, built: Array, ends: float) -> bool:
	## r17: an event that ended at `ends` was met by the expansions done in
	## time while Sol was shut. The first step after a build's end is the one
	## that finishes it, so nothing else has moved but today's goals (_goals_was).
	var late := built.filter(func(t): return float(t) >= ends).size()
	# r18: over when Sol was last open, it stays over: with the clock set back
	# to its last evening, one small build won it days later.
	if built.is_empty() or now() < ends or late == built.size() or _seen_was >= ends:
		return false
	for g in goals.size():
		var id := String(goals[g][0])
		var m := _goals_was if id == "goals" else metric(id) - (float(late) if id == "expansions" else 0.0)
		if m - float(counters.get("%s_b%d" % [pre, g], m)) < float(goals[g][1]):
			return false
	return goals.any(func(x): return String(x[0]) == "expansions")


func _early_built(built: Array, began: float) -> float:
	## Expansions done since an event began, before its counts were set.
	return float(built.filter(func(t): return float(t) >= began).size())


func _city_late(built: Array) -> void:
	## The last city event, met while Sol was shut (its badge was lost for a year).
	var key := int(counters.get("ev_key", -1))
	if built.is_empty() or key < 0 or city_won(key):
		return
	var ends := float(Time.get_unix_time_from_datetime_dict({"year": key / 12, "month": key % 12 + 1, "day": Data.CITY_EVENT_DAYS + 1,
		"hour": 0, "minute": 0, "second": 0})) - (_local_now() - now())
	if _late_done("ev", _event_goals("ev", Data.CITY_EVENTS[key % 12][1], EVENT_SWAPS_WEEK), built, ends):
		_city_win(key)


func city_tick(built: Array = []) -> void:
	## Sets the goals' starting counts when an event week begins, and wins
	## its badge once every goal is met. Cheap: one date read a call.
	## built: when each expansion this tick finished was done.
	_city_late(built)
	var ev := city_event()
	if ev.is_empty():
		return
	var key := int(ev["key"])
	if int(counters.get("ev_key", -1)) != key:
		counters["ev_key"] = float(key)
		_swap_event_goals("ev", Data.CITY_EVENTS[int(ev["i"])][1], EVENT_SWAPS_WEEK, float(ev["left_s"]))
		ev = city_event()
		# r17: expansions done since the event began, while Sol was shut, count.
		var early := _early_built(built, now() + float(ev["left_s"]) - float(Data.CITY_EVENT_DAYS) * 86400.0)
		for g in (ev["goals"] as Array).size():
			var id := String(ev["goals"][g][0])
			counters["ev_b%d" % g] = metric(id) - (early if id == "expansions" else 0.0)
	if city_won(key):
		return
	for g in (ev["goals"] as Array).size():
		if city_have(g) < float(ev["goals"][g][1]):
			return
	_city_win(key)


# ==== Week one (1.12.x fun pass) =========================================
# Days 5, 6 and 7 played: a one-day event each (Data.WEEK_ONE). Kept in
# counters (numbers only, kept by a rebirth, no save version): w1_day = the
# day played whose baselines are set, w1_b0..2 = each goal's metric then,
# w1_won_<i> = 1 once all three were met (its reward is then in the claims).
# From day 8 on, event days (Data.EVENT_DAYS) work the same way: evd_won = the
# last one won (its day played). A day without a visit isn't a day played, so
# nothing is missed by staying away.

func week_event() -> Dictionary:
	## The event on today: {key, name, goals, hours, left_s, won}, or {}.
	return _day_event(days_played())


func _day_event(dp: int) -> Dictionary:
	## The event of this day played.
	var left := 86400.0 - fposmod(_local_now(), 86400.0)
	for i in Data.WEEK_ONE.size():
		var ev: Dictionary = Data.WEEK_ONE[i]
		if int(ev["day"]) == dp:
			return {"key": "week1:%d" % i, "name": String(ev["name"]), "goals": _day_goals(ev["goals"], dp), "raw": ev["goals"], "hours": Data.WEEK_ONE_REWARD_H, "left_s": left,
				"won": float(counters.get("w1_won_%d" % i, 0.0)) >= 1.0}
	var k := event_day_index(dp)
	if k < 0:
		return {}
	var ed: Dictionary = Data.EVENT_DAYS[k]
	return {"key": "evday:%d" % dp, "name": String(ed["name"]), "goals": _day_goals(ed["goals"], dp), "raw": ed["goals"], "hours": Data.EVENT_DAY_REWARD_H, "left_s": left,
		"won": int(counters.get("evd_won", 0.0)) == dp}


func _day_goals(goals: Array, dp: int) -> Array:
	## Today's swaps, once the day has started (yesterday's never show).
	return _event_goals("w1", goals, EVENT_SWAPS_DAY) if int(counters.get("w1_day", -1)) == dp else goals


static func event_day_index(dp: int) -> int:
	## Which of Data.EVENT_DAYS falls on this day played, -1 for none.
	var n := dp - Data.EVENT_DAYS_FROM
	var slot := Data.EVENT_DAY_SLOTS.find(posmod(n, 7))
	if n < 0 or slot < 0:
		return -1
	return ((n / 7) * Data.EVENT_DAY_SLOTS.size() + slot) % Data.EVENT_DAYS.size()


func week_reward() -> float:
	## What finishing today's three pays (the number the card shows).
	return _event_pay(week_event())


func _event_pay(ev: Dictionary) -> float:
	return maxf(Data.DAILY_REWARD_MIN, reward_income() * float(ev.get("hours", Data.WEEK_ONE_REWARD_H)))


func _week_late(built: Array) -> void:
	## r17: the last event day, met while Sol was shut, as a city event is.
	## (w1_date: its local date; an older save has none until its next event.)
	var dp := int(counters.get("w1_day", -1))
	var date := int(counters.get("w1_date", -1))
	if built.is_empty() or date < 0 or date >= _today():
		return
	var ev := _day_event(dp)
	if ev.is_empty() or bool(ev["won"]):
		return
	if _late_done("w1", ev["goals"], built, float(date + 1) * 86400.0 - (_local_now() - now())):
		_week_win(ev, dp)


func _week_win(ev: Dictionary, dp: int) -> void:
	var key := String(ev["key"])
	if key.begins_with("week1:"):
		counters["w1_won_%s" % key.trim_prefix("week1:")] = 1.0
	else:
		counters["evd_won"] = float(dp)
	var r := _event_pay(ev)
	add_reward(key, "goal", "%s: all three done" % String(ev["name"]), r)
	GameLog.info("event", "Event day won: %s" % String(ev["name"]))
	goal_done.emit("week", String(ev["name"]), r)


func week_tick(built: Array = []) -> void:
	## Sets the day's starting counts, and pays once every goal is met.
	## built: as city_tick's.
	_week_late(built)
	var ev := week_event()
	if ev.is_empty():
		return
	if int(counters.get("w1_day", -1)) != days_played():
		counters["w1_day"] = float(days_played())
		counters["w1_date"] = float(_today())
		_swap_event_goals("w1", ev["raw"], EVENT_SWAPS_DAY, float(ev["left_s"]))
		ev = week_event()
		var early := _early_built(built, now() + float(ev["left_s"]) - 86400.0)
		for g in (ev["goals"] as Array).size():
			var id := String(ev["goals"][g][0])
			counters["w1_b%d" % g] = metric(id) - (early if id == "expansions" else 0.0)
	if bool(ev["won"]):
		return
	for g in (ev["goals"] as Array).size():
		if week_have(g) < float(ev["goals"][g][1]):
			return
	_week_win(ev, days_played())


func week_have(g: int) -> float:
	## Progress on goal g of today's week-one event (0 outside one).
	var ev := week_event()
	if ev.is_empty() or int(counters.get("w1_day", -1)) != days_played() or g >= (ev["goals"] as Array).size():
		return 0.0
	var m := metric(String(ev["goals"][g][0]))
	var b := float(counters.get("w1_b%d" % g, m))
	if m < b:
		counters["w1_b%d" % g] = m
		b = m
	return minf(m - b, float(ev["goals"][g][1]))


func city_have(g: int) -> float:
	## Progress on goal g of the event on now (0 outside an event).
	var ev := city_event()
	if ev.is_empty() or int(counters.get("ev_key", -1)) != int(ev["key"]) or g >= (ev["goals"] as Array).size():
		return 0.0
	var m := metric(String(ev["goals"][g][0]))
	var b := float(counters.get("ev_b%d" % g, m))
	if m < b:   # a count that went down (it shouldn't): start again from here
		counters["ev_b%d" % g] = m
		b = m
	return minf(m - b, float(ev["goals"][g][1]))


func city_won(key: int) -> bool:
	return float(counters.get("ev_won_%d" % key, 0.0)) >= 1.0


func city_badges() -> Array:
	## Badges won, oldest first: [{key, name, year}].
	var out: Array = []
	for k in counters.keys():
		var ks := String(k)
		if ks.begins_with("ev_won_") and float(counters[k]) >= 1.0 and ks.substr(7).is_valid_int():
			var key := int(ks.substr(7))
			out.append({"key": key, "name": String(Data.CITY_EVENTS[posmod(key, 12)][0]), "year": int(floor(float(key) / 12.0))})
	out.sort_custom(func(a, b): return int(a["key"]) < int(b["key"]))
	return out


# ==== Past runs (1.10) ====================================================
# One small record per rebirth in rebirth["runs"] (newest last, the last
# PAST_RUNS_MAX), kept with the tree. Read with a default and cleaned on read.
const PAST_RUNS_MAX := 50


func past_runs() -> Array:
	var out: Array = []
	var v = rebirth.get("runs", [])
	if typeof(v) != TYPE_ARRAY:
		return out
	for r in v:
		if typeof(r) != TYPE_DICTIONARY:
			continue
		var ok := true
		for k in ["n", "days", "gain", "pts", "tw", "at"]:
			var x = (r as Dictionary).get(k)
			ok = ok and (typeof(x) == TYPE_INT or typeof(x) == TYPE_FLOAT) and is_finite(float(x)) and float(x) >= 0.0
		if ok:
			out.append({"n": int(r["n"]), "days": float(r["days"]), "gain": float(r["gain"]), "pts": int(r["pts"]),
				"tw": clampi(int(r["tw"]), 0, Data.RUN_TWISTS.size() - 1), "at": float(r["at"])})
	return out


# ==== Mastery (1.10 B1) ===================================================
# Ranks live in rebirth["mastery"] ({track id: rank}), kept by a rebirth like
# the tree. An older save has none (read with a default, cleaned on read).

func mastery_rank(id: String) -> int:
	var m = rebirth.get("mastery", {})
	if typeof(m) != TYPE_DICTIONARY:
		return 0
	var v = (m as Dictionary).get(id, 0)
	return clampi(int(v), 0, 999) if (typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT) and is_finite(float(v)) else 0


func mastery_x(stat: String) -> float:
	## Mastery's own multiplier, after the tree's: a rank that says +2% pays
	## +2% (added into the tree's total it paid 0.2% beside the whole tree).
	## "Everything" multiplies companies, rent and dividends too.
	var x := 1.0
	for tr in Data.MASTERY:
		var k := String(tr[2])
		if k == stat or (k == "all" and stat in ["income", "rent", "div"]):
			x *= 1.0 + float(tr[3]) * mastery_rank(String(tr[0]))
	return x


func mastery_own_x(stat: String) -> float:
	## One stat's own track only, without Everything.
	var x := 1.0
	for tr in Data.MASTERY:
		if String(tr[2]) == stat:
			x *= 1.0 + float(tr[3]) * mastery_rank(String(tr[0]))
	return x


func mastery_cost(rank: int) -> int:
	## Points for the next rank, from `rank` ranks owned (held under 1e18, so a
	## huge rank can never wrap round to a free one; 1.10 play test).
	return int(minf(round(Data.MASTERY_BASE * pow(Data.MASTERY_GROW, float(rank))), 1.0e18))


func mastery_spent() -> int:
	var t := 0
	for tr in Data.MASTERY:
		for r in mastery_rank(String(tr[0])):
			t += mastery_cost(r)
	return t


func mastery_open() -> bool:
	return tree_complete()


func buy_mastery(id: String) -> bool:
	var ok := false
	for tr in Data.MASTERY:
		ok = ok or String(tr[0]) == id
	if not ok or not mastery_open():
		return false
	var r := mastery_rank(id)
	if rbp_free() < mastery_cost(r):
		return false
	if typeof(rebirth.get("mastery")) != TYPE_DICTIONARY:
		rebirth["mastery"] = {}
	rebirth["mastery"][id] = r + 1
	_rb_cache = {}
	GameLog.info("rebirth", "Mastery %s rank %d" % [id, r + 1])
	recalc()
	save_game()
	return true


func tree_owned_count() -> int:
	return (rebirth.get("nodes", {}) as Dictionary).size()


func tree_complete() -> bool:
	## Every node of the tree is owned, so RBP has nothing left to buy.
	return int(_tree_sums()[2]) == 1


func can_rebirth() -> bool:
	## A rebirth would give something: enough net worth. With the whole tree
	## owned it still opens (never a dead end): the points are kept as spare
	## points for any nodes added later.
	return rebirth_pending() > 0


func rebirth_pending() -> int:
	## RBP a rebirth would give now (rbp_for: 1.11.x, the square root, 100 at
	## £10B earned this run, 1,000 at £1T, then far more slowly, so waiting
	## months can't buy the whole tree in one go), with the first bonus.
	## Only what the run added counts: the tree's start cash is taken off, so a
	## run that starts above £10B can't be reborn again at once for free RBP.
	## Rewards waiting to be claimed count too: a rebirth claims them first
	## (p6 F11), so the points shown are the points given.
	var g := run_gain() + claims_waiting()
	return with_bonus(with_twist(rbp_for(g)), g)


func rebirth_bonus(pts: int, gain: float = NAN) -> int:
	## C2: the extra points this rebirth pays on top of pts (Data.REBIRTH_BONUS,
	## by the rebirth count: no saved field). 0 after the first rebirths.
	var n := rebirths()
	if pts <= 0 or n < 0 or n >= Data.REBIRTH_BONUS.size():
		return 0
	var b: Dictionary = Data.REBIRTH_BONUS[n]
	var extra := minf(floorf(float(pts) * (float(b["x"]) - 1.0) + 1e-6), float(b["cap"]))
	if is_nan(gain):
		gain = run_gain() + claims_waiting()
	return int(maxf(0.0, extra)) + int(b["add"])


func with_bonus(pts: int, gain: float = NAN) -> int:
	## Points with this rebirth's bonus at this run gain (now when NAN), clamped like rbp_for.
	return int(minf(float(pts + rebirth_bonus(pts, gain)), Data.RBP_MAX))


# ==== megaprojects (C3) =====================================================
# mega: project id -> {stage: stages built, perks: [stat per built stage],
# until: when the stage being built is done (0: none), next: its perk}.
# One build at a time, the projects in Data.MEGAPROJECTS order. Reset by a
# rebirth (REBIRTH_RESET). What was paid counts in net worth (mega_value).

var mega := {}


func mega_open() -> bool:
	## Megaprojects open once every company is owned.
	for b in Data.BUSINESSES:
		if not biz.has(String(b["id"])):
			return false
	return true


func mega_shown() -> bool:
	## The pages show it: open, or a paid stage still building (r8: selling a
	## company hid the stage and its time left).
	return mega_open() or mega_building()


func mega_stage(i: int) -> int:
	return int((mega.get(String(Data.MEGAPROJECTS[i]["id"]), {}) as Dictionary).get("stage", 0))


func mega_current() -> int:
	## The project being built now (index), -1 when all are finished.
	for i in Data.MEGAPROJECTS.size():
		if mega_stage(i) < Data.MEGA_STAGES:
			return i
	return -1


func mega_cost(i: int, st: int) -> float:
	return Data.MEGA_BASE * pow(Data.MEGA_GROW, float(i * Data.MEGA_STAGES + st))


func mega_build_s(st: int) -> float:
	return float(Data.MEGA_BUILD_H[clampi(st, 0, Data.MEGA_BUILD_H.size() - 1)]) * 3600.0


func mega_left() -> float:
	## Seconds until the stage being built is done; 0 when none is building.
	var i := mega_current()
	if i < 0:
		return 0.0
	var u := float((mega.get(String(Data.MEGAPROJECTS[i]["id"]), {}) as Dictionary).get("until", 0.0))
	return maxf(0.0, u - now()) if u > 0.0 else 0.0


func mega_building() -> bool:
	var i := mega_current()
	return i >= 0 and float((mega.get(String(Data.MEGAPROJECTS[i]["id"]), {}) as Dictionary).get("until", 0.0)) > 0.0


func mega_project_left() -> float:
	## Seconds of building left in the project being built, every stage still
	## to come included (paying for each as soon as it can start); 0 when none.
	var i := mega_current()
	if i < 0:
		return 0.0
	var st := mega_stage(i)
	var s := mega_left()
	for j in range(st + (1 if mega_building() else 0), Data.MEGA_STAGES):
		s += mega_build_s(j)
	return s


func mega_finishing() -> bool:
	## The last stage of a megaproject is being built: a rebirth now would
	## throw the whole project away.
	return mega_building() and mega_stage(mega_current()) == Data.MEGA_STAGES - 1


func mega_next() -> Dictionary:
	## The next stage you can buy: {i, stage, cost, hours, perks}, or {} when
	## none (not open, building, or all done).
	var i := mega_current()
	if i < 0 or not mega_open() or mega_building():
		return {}
	var st := mega_stage(i)
	return {"i": i, "stage": st, "cost": mega_cost(i, st), "hours": mega_build_s(st) / 3600.0, "perks": Data.MEGAPROJECTS[i]["perks"]}


func mega_buy(stat: String) -> bool:
	## Pays for the next stage and starts it, with the perk chosen (one of the
	## project's two), paid once the stage is built.
	var nx := mega_next()
	if nx.is_empty() or not stat in (nx["perks"] as Array) or cash < float(nx["cost"]):
		return false
	var id := String(Data.MEGAPROJECTS[int(nx["i"])]["id"])
	var m: Dictionary = mega.get(id, {"stage": 0, "perks": [], "until": 0.0})
	cash -= float(nx["cost"])
	m["until"] = now() + mega_build_s(int(nx["stage"]))
	m["next"] = stat
	m["paid"] = float(m.get("paid", 0.0)) + float(nx["cost"])
	mega[id] = m
	GameLog.info("mega", "Stage %d of %s started (%s)" % [int(nx["stage"]) + 1, id, stat])
	_unlock_bought()
	recalc()
	save_game()
	return true


func mega_hold(sec: float) -> void:
	## 1.10 (owner): time away past the away cap doesn't build a megaproject
	## stage, as it pays no income, so a clock set forward a week moves a
	## build on by the away cap only. Pushes the build's end back by `sec`.
	var i := mega_current()
	if i < 0 or not is_finite(sec) or sec <= 0.0:
		return
	var m: Dictionary = mega.get(String(Data.MEGAPROJECTS[i]["id"]), {})
	if float(m.get("until", 0.0)) > 0.0:
		m["until"] = float(m["until"]) + sec


func mega_tick() -> void:
	## A stage whose build time is over is done: its perk is paid from now on;
	## the last stage finishes the project (a medal).
	var i := mega_current()
	if i < 0:
		return
	var id := String(Data.MEGAPROJECTS[i]["id"])
	var m: Dictionary = mega.get(id, {})
	var u := float(m.get("until", 0.0))
	if u - now() > mega_build_s(int(m.get("stage", 0))):
		# r7: a clock set ahead and back left days of waiting (mega_hold's push):
		# never longer than the stage itself.
		u = now() + mega_build_s(int(m.get("stage", 0)))
		m["until"] = u
	if u <= 0.0 or now() < u:
		return
	m["until"] = 0.0
	m["stage"] = int(m.get("stage", 0)) + 1
	(m["perks"] as Array).append(String(m.get("next", "biz")))
	m.erase("next")
	if int(m["stage"]) >= Data.MEGA_STAGES:
		counters["megas_done"] = float(counters.get("megas_done", 0.0)) + 1.0
		GameLog.info("mega", "Finished %s" % id)
	recalc()
	save_game()


func mega_x(stat: String) -> float:
	## The built stages' perks for stat, added up: x(1 + sum).
	var v := 0.0
	for k in mega.keys():
		for p in (mega[k] as Dictionary).get("perks", []):
			if String(p) == stat:
				v += float(Data.MEGA_PERKS[stat][1])
	return 1.0 + v


func mega_value() -> float:
	## What was paid for megaprojects this run: it counts in net worth, as a
	## company's value does, so building never lowers net worth.
	var v := 0.0
	for k in mega.keys():
		v += float((mega[k] as Dictionary).get("paid", 0.0))
	return v


func megas_done() -> int:
	var n := 0
	for i in Data.MEGAPROJECTS.size():
		if mega_stage(i) >= Data.MEGA_STAGES:
			n += 1
	return n


static func mega_clean(v) -> Dictionary:
	## A saved megaprojects record, kept only where it makes sense.
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	for p in Data.MEGAPROJECTS:
		var id := String(p["id"])
		var m = (v as Dictionary).get(id)
		if typeof(m) != TYPE_DICTIONARY:
			continue
		var perks: Array = []
		for x in (m.get("perks", []) if typeof(m.get("perks")) == TYPE_ARRAY else []):
			if Data.MEGA_PERKS.has(str(x)) and perks.size() < Data.MEGA_STAGES:
				perks.append(str(x))
		var r := {"stage": perks.size(), "perks": perks,
			"until": float(m["until"]) if _num(m.get("until")) and is_finite(float(m["until"])) else 0.0,
			"paid": maxf(0.0, float(m["paid"])) if _num(m.get("paid")) and is_finite(float(m["paid"])) else 0.0}
		if float(r["until"]) > 0.0:
			r["next"] = str(m.get("next", "biz")) if Data.MEGA_PERKS.has(str(m.get("next", ""))) else "biz"
		out[id] = r
	return out


# ==== run twists (C4) =======================================================
# The run's twist is counters.run_twist, an index into Data.RUN_TWISTS (0,
# Calm, for run 1 and old saves: no saved field of its own).
# counters.twist_pick is 1 from a rebirth until the twist is chosen: a choice
# is only taken then, once, and early in the run (twist_picking).

func run_twist_i() -> int:
	## This run's twist, as an index into Data.RUN_TWISTS (0, Calm, if unknown).
	var i := int(counters.get("run_twist", 0.0)) if counters.get("run_twist", 0.0) is float else 0
	return i if i >= 0 and i < Data.RUN_TWISTS.size() else 0


func run_twist() -> Dictionary:
	return Data.RUN_TWISTS[run_twist_i()]


func run_twist_x(key: String) -> float:
	## This run's twist's multiplier for key (biz, rent or mine); 1 without one.
	return float(run_twist().get(key, 1.0))


func plan_missed() -> bool:
	## The plan choice closed by itself, so this run is Calm (a pick, Calm
	## too, clears counters.twist_pick).
	return float(counters.get("twist_pick", 0.0)) > 0.0 and not twist_picking() and run_twist_i() == 0


func plan_note(page: String) -> String:
	## This run's plan rule for a page it changes ("Landlord: Rent ×2.
	## Companies earn 15% less."), "" on every other page and on a Calm run.
	var t := run_twist()
	if not page in (Data.PLAN_PAGES.get(String(t["id"]), []) as Array):
		return ""
	return "%s: %s" % [String(t["name"]), String(t.get(page + "_line", t["line"]))]


func twist_pts_on() -> bool:
	## The twist's extra points still count: Sprint's only within its days.
	if float(run_twist().get("pts", 0.0)) <= 0.0:
		return false
	var d := twist_days(run_twist_i())
	if d > 0.0 and now() < run_start() - 3600.0:
		return false   # r7: a rebirth with the clock ahead, then set back, kept a Race at 0 days for ever
	return d <= 0.0 or run_age() <= d * 86400.0


func twist_days(i: int) -> float:
	## The days plan i gives you for its extra points (0: no limit). Race: a
	## little less than your last run took.
	var t: Dictionary = Data.RUN_TWISTS[i]
	if t.has("race"):
		var runs := past_runs()
		var last := float(runs.back()["days"]) if not runs.is_empty() else Data.RACE_MAX_D
		return clampf(last * float(t["race"]), Data.RACE_MIN_D, Data.RACE_MAX_D)
	return float(t.get("days", 0.0))


func plan_stage_x(stage: int) -> float:
	## The Specialist plan: deep companies pay more, shallow ones less.
	var t := run_twist()
	if not t.has("deep"):
		return 1.0
	return float(t["deep_hi"]) if stage >= int(t["deep"]) else float(t["deep_lo"])


func plan_new(i: int) -> bool:
	## This plan was never finished: it pays Data.PLAN_FIRST_PTS more. Kept in
	## rebirth["plans"] ({id: 1}); older saves read their past runs too.
	if float(Data.RUN_TWISTS[i]["pts"]) <= 0.0:
		return false
	var done = rebirth.get("plans", {})
	if typeof(done) == TYPE_DICTIONARY and (done as Dictionary).has(String(Data.RUN_TWISTS[i]["id"])):
		return false
	if Data.RUN_TWISTS[i].has("race"):
		return true   # r7: a Race that ran out of time paid nothing, so its first go is still to come
	for r in past_runs():
		if int(r["tw"]) == i:
			return false
	return true


func twist_pts(i: int) -> float:
	## Plan i's extra points as a share, the first-time bonus included.
	return float(Data.RUN_TWISTS[i]["pts"]) + (Data.PLAN_FIRST_PTS if plan_new(i) else 0.0)


# A plan's steps (Data.PLAN_STEPS), kept in counters like the city events
# (numbers only, no save version): plan_run = the run (and plan) counted,
# plan_b = the count when it began, plan_n = steps done.

func plan_count(m: String) -> float:
	match m:
		"rigs": return float(rigs_total())
		"hot": return float(counters.get("hot_exp", 0.0))
		"away": return float(counters.get("away_paid_h", 0.0))
		"deep":
			var n := 0
			for id in biz.keys():
				if int(biz[id]["stage"]) >= 5:
					n += 1
			return float(n)
	return metric(m)


func plan_step() -> Dictionary:
	## The step to do now: {n, text, have, need, pay}, or {} (Calm, or all done).
	var def: Array = Data.PLAN_STEPS.get(String(run_twist()["id"]), [])
	if def.is_empty() or int(counters.get("plan_run", -1.0)) != _plan_run():
		return {}
	var n := int(counters.get("plan_n", 0.0))
	if n < 0 or n >= (def[2] as Array).size():
		return {}
	var need := float(def[2][n])
	var have := maxf(0.0, plan_count(String(def[0])) - float(counters.get("plan_b", 0.0)))
	var num := money_short(need) if String(def[0]) == "worth" else group(int(need))
	return {"n": n, "text": String(def[1]) % num, "have": minf(have, need), "need": need, "money": String(def[0]) == "worth",
		"pay": maxf(Data.DAILY_REWARD_MIN, reward_income() * Data.PLAN_STEP_H)}


func _plan_run() -> int:
	return rebirths() * 100 + run_twist_i()


func plan_tick() -> void:
	## Starts a new run's count, and pays each step as it is met.
	var def: Array = Data.PLAN_STEPS.get(String(run_twist()["id"]), [])
	if def.is_empty():
		return
	if int(counters.get("plan_run", -1.0)) != _plan_run():
		counters["plan_run"] = float(_plan_run())
		counters["plan_n"] = 0.0
		counters["plan_b"] = plan_count(String(def[0])) if String(def[0]) in ["expansions", "hot", "away"] else 0.0
	var st := plan_step()
	if st.is_empty() or float(st["have"]) < float(st["need"]):
		return
	counters["plan_n"] = float(int(st["n"]) + 1)
	var title := "%s: step %d done" % [String(run_twist()["name"]), int(st["n"]) + 1]
	add_reward("plan:%d:%d" % [_plan_run(), int(st["n"])], "goal", title, float(st["pay"]))
	goal_done.emit("plan", title, float(st["pay"]))


func run_age() -> float:
	## Seconds since this run began, by the latest time the game has seen, so
	## a clock set back can't make a run young again (Sprint's days, the
	## twist's first hour; the 1.9 play test).
	return maxf(0.0, maxf(now(), float(counters.get("clock_seen", 0.0))) - run_start())


func with_twist(pts: int) -> int:
	## Points with this run's twist's extra (C4), clamped like rbp_for.
	if pts <= 0 or not twist_pts_on():
		return pts
	return int(minf(floorf(float(pts) * (1.0 + twist_pts(run_twist_i())) + 1e-6), Data.RBP_MAX))


func twist_offer() -> Array:
	## The three twists offered for the next run (indexes into Data.RUN_TWISTS):
	## Calm, then two by the rebirth count, so the choice can't be re-rolled.
	var pair: Array = Data.RUN_TWIST_OFFERS[maxi(0, rebirths() - 1) % Data.RUN_TWIST_OFFERS.size()]
	return [0, int(pair[0]), int(pair[1])]


func twist_picking() -> bool:
	## The choice is open straight after a rebirth: for the run's first
	## Data.RUN_TWIST_PICK_S and before a company past the gift is opened, so a
	## twist can't be picked once the run has grown.
	return float(counters.get("twist_pick", 0.0)) > 0.0 and run_age() < Data.RUN_TWIST_PICK_S \
		and biz.size() <= Data.REBIRTH_GIFT


func pick_twist(i: int) -> bool:
	## Sets this run's twist: only straight after a rebirth, once, and only one
	## of the three offered.
	if not twist_picking() or not i in twist_offer():
		return false
	counters["run_twist"] = float(i)
	counters.erase("twist_pick")
	GameLog.info("rebirth", "Twist: %s" % String(Data.RUN_TWISTS[i]["id"]))
	recalc()
	save_game()
	return true


func jobs_running_total() -> float:
	## A5: the fixed pay of shipping and construction jobs still running. A
	## rebirth pays them to cash first, so they count in its points.
	var v := 0.0
	for id in biz.keys():
		var j := job(id)
		if not j.is_empty():
			v += _job_done_pay(j)
	return safe_money(v)


func _job_done_pay(j: Dictionary) -> float:
	## The share of a running job's pay that its done time has earned (a job
	## started just before a rebirth must not pay in full: wave 4's exploit).
	var st := float(j.get("start", 0.0))
	var dur := maxf(1.0, float(j.get("ends", st)) - st)
	var t := maxf(now(), float(counters.get("clock_seen", 0.0)))
	return float(j.get("pay", 0.0)) * clampf((t - st) / dur, 0.0, 1.0)


func _jobs_pay_all() -> float:
	## A5: pays every running job the part of its pay its done time has earned (a rebirth would lose them).
	var v := 0.0
	for id in biz.keys():
		var j := job(id)
		if j.is_empty():
			continue
		v += _job_done_pay(j)
		biz[id].erase("job")
	if v > 0.0:
		_pay(v)
	return v


func claims_waiting() -> float:
	## Money waiting in the claim list that net worth doesn't count yet (ended
	## fixed terms are already in it), and running jobs' pay. A rebirth claims
	## it first, so it adds to the run's RBP (rebirth_pending).
	var v := 0.0
	for r in rewards:
		if String(r.get("kind", "")) != "term":
			v += float(r.get("amount", 0.0))
	# r8: rakeback and a jackpot still to be paid too (do_rebirth takes them first).
	return safe_money(v + jobs_running_total() + rake_total() + maxf(0.0, float(casino.get("jp_due", 0.0))))


func run_start_worth() -> float:
	## Net worth this run began with: the tree's start cash, kept in counters
	## at each rebirth (so a start node bought mid-run doesn't move it). Run 1
	## and old saves: worked out from the tree (0 with no start nodes).
	return maxf(0.0, float(counters.get("run_start_cash", RebirthTree.start_cash(rb("start")))))


func run_gain() -> float:
	## Net worth added this run, the amount RBP are paid on.
	return net_worth() - run_start_worth()


func rebirth_at() -> float:
	## The net worth where a rebirth opens this run (rebirth_min() on top of the start cash).
	return run_start_worth() + rebirth_min()


func rebirth_min() -> float:
	## What this run must add before a rebirth opens: REBIRTH_MIN for the
	## first run, then the target set at the last rebirth (counters.reb_min),
	## so an update can never move it during a run. A run begun before r7 has
	## none kept: it finishes on the old target.
	if rebirths() == 0:
		return Data.REBIRTH_MIN
	var kept = counters.get("reb_min", 0.0)
	if (kept is float or kept is int) and is_finite(float(kept)) and float(kept) > 0.0:
		return float(kept)
	return _reb_target(Data.REBIRTH_MIN_POW_V57, Data.REBIRTH_MIN_TOP_V57)


func rebirth_target() -> float:
	## The target a run starting now gets: REBIRTH_MIN_NEXT, growing with the
	## points earned in all.
	return _reb_target(Data.REBIRTH_MIN_POW, Data.REBIRTH_MIN_TOP)


func _reb_target(power: float, top: float) -> float:
	var x := maxf(1.0, float(rebirth.get("earned", 0)) / Data.REBIRTH_MIN_PTS)
	return minf(Data.REBIRTH_MIN_NEXT * pow(x, power), top)


func rbp_for(nw: float) -> int:
	## RBP a rebirth gives for this much net worth earned in a run (also used
	## for the "Wait to" preview). Owner 1.11.x: what the old curve gave at the
	## opening (rebirth_min()), times the square root of how far net worth has
	## climbed past it (rbp_growth), so waiting always pays, less and less per pound.
	if not (nw >= rebirth_min()):   # NaN too
		return 0
	var v := floorf(rbp_curve(nw) * (1.0 + minf(0.5, rb("rbp"))) + 1e-6)
	if is_nan(v):
		return 0
	return int(minf(v, Data.RBP_MAX))   # clamped before the cast: a huge net worth can't wrap below zero


func rbp_curve(nw: float) -> float:
	## The points curve before the tree's bonus (rbp_for): RBP_A x the square
	## root of nw / RBP_REF (owner 1.11.x: £10B 100, £40B 200, £1T 1,000),
	## then past RBP_SOFT_CAP much more slowly, so months can't buy the tree.
	var soft := Data.RBP_SOFT_CAP
	var base := Data.RBP_A * sqrt(maxf(0.0, nw) / Data.RBP_REF)
	if soft > 0.0 and base > soft:
		base = soft * pow(base / soft, 0.2)   # x2 net worth gives about x1.07 past the cap
	return base


static func _rbp_base(nw: float) -> float:
	## The points curve before scaling: 10 x the cube root of nw / RBP_REF,
	## then the 9th root past the soft cap. No threshold (rbp_for has it).
	var x := maxf(0.0, nw) / Data.RBP_REF
	var base := 10.0 * pow(x, 1.0 / 3.0)
	if base > Data.RBP_SOFT_CAP:
		base = Data.RBP_SOFT_CAP * pow(x / pow(Data.RBP_SOFT_CAP / 10.0, 3.0), 1.0 / 9.0)
	return base


# ==== rebirth forecast and Good time (C2) ===================================
# The Rebirth page says what a rebirth gives now, what waiting for a round
# net worth would give (from rbp_for, the number paid), and marks a Good time:
# for the first rebirths (they pay a bonus, Data.REBIRTH_BONUS) as soon as one opens, since each one starts the next
# run quicker; after that once waiting has stopped adding to this run's points
# per day (on its best net worth so far, against a day ago, so a dip from a big
# buy can't set it off). The robot (SIM_REBIRTH=rate) rebirths on the same call.

func rebirth_forecast() -> Dictionary:
	## {now, at, later, pct}: points now; the next step of net worth `at`
	## (owner 1.11.x "Wait to £20B": the first 1, 2, 3 or 5 x a power of ten
	## at least twice net worth now) and the points a rebirth there gives
	## (rbp_for and with_bonus, the numbers paid); pct, how many per cent more.
	## Rewards waiting to be claimed count as added, as in rebirth_pending().
	var gain := maxf(run_gain() + claims_waiting(), rebirth_min())
	var nw := run_start_worth() + gain
	var at := worth_step(nw * 2.0)
	var target := at - run_start_worth()
	var now_pts := rebirth_pending()
	var later_pts := rbp_for(target)
	# r7: a Race's extra points are not promised past its time, at today's income.
	var lim := twist_days(run_twist_i()) * 86400.0
	var wait_s := maxf(0.0, at - net_worth()) / maxf(income_per_hour, 1e-9) * 3600.0
	var later := with_bonus(later_pts if lim > 0.0 and run_age() + wait_s > lim else with_twist(later_pts), target)
	var pct := roundi(100.0 * float(later - now_pts) / float(now_pts)) if now_pts > 0 else 0
	return {"now": now_pts, "at": at, "later": later, "pct": pct}


static func worth_step(v: float) -> float:
	## The first 1, 2, 3 or 5 x a power of ten at or above v (£20B, £30B, £50B, £100B).
	if not (v > 0.0) or is_inf(v):
		return v
	var p := pow(10.0, floorf(log(v) / log(10.0)))
	for m in [1.0, 2.0, 3.0, 5.0, 10.0]:
		if m * p >= v * (1.0 - 1e-9):
			return m * p
	return 10.0 * p


func rebirth_rate_trend() -> float:
	## The run's marginal points per day (gained over the last paid day)
	## over its average points per day so far: at 1.0 or under, waiting no
	## longer raises points per day (the prestige optimum). On the run's best
	## net worth so far, from the net worth history. Days are
	## paid days: a gap between visits counts up to the away cap (what time
	## away pays), so a day off can't make waiting look worthless. INF while
	## the run has under two paid days or the history doesn't reach a day back.
	var t0 := run_start()
	var t_now := now()
	var cap := offline_cap_h() * 3600.0
	var start := run_start_worth()
	var pts: Array = []   # [paid seconds into the run, best gain so far]
	var paid := 0.0
	var prev := t0
	var best := 0.0
	for h in history:
		var ht := float(h[0])
		if ht < t0 or ht > t_now or ht < prev:
			continue
		paid += minf(ht - prev, cap)
		prev = ht
		best = maxf(best, float(h[1]) - start)
		pts.append([paid, best])
	paid += minf(t_now - prev, cap)
	best = maxf(best, run_gain())
	if paid < 2.0 * 86400.0:
		return INF
	var p_ago := 0.0
	var best_ago := -1.0
	for e in pts:
		if float(e[0]) <= paid - 86400.0:
			p_ago = float(e[0])
			best_ago = float(e[1])
	if best_ago <= 0.0 or p_ago <= 0.0:
		return INF
	# The prestige optimum: points gained over the last paid day (marginal)
	# against points per paid day of the whole run so far (average).
	var p_now := rbp_curve(best)
	var marginal := (p_now - rbp_curve(best_ago)) * 86400.0 / maxf(1.0, paid - p_ago)
	var average := p_now * 86400.0 / paid
	return marginal / average if average > 0.0 else INF


func rebirth_good_time() -> bool:
	## The Rebirth page's Good time: a rebirth is open and the tree is young,
	## or waiting has stopped adding to this run's points per day (and no
	## megaproject is on its last stage).
	if rebirth_pending() <= 0 or tree_complete():
		return false
	if rebirths() < Data.REBIRTH_BONUS.size():
		return true
	if mega_finishing():
		return false   # its last stage is hours away: finish it first
	return rebirth_rate_trend() <= 1.0


func start_level() -> int:
	## 1.12: the tree's first 4 levels as before, then the square root of the
	## rest (the full branch starts at level 9, not 22: a level-22 start with
	## the x6 taps made run 6 on reach £10B within hours).
	return start_level_at(rb("level"))


static func start_level_at(lv: float) -> int:
	return clampi(1 + int(lv if lv <= START_LEVEL_SOFT else START_LEVEL_SOFT + sqrt(lv - START_LEVEL_SOFT)), 1, Data.MAX_LEVEL)


const START_LEVEL_SOFT := 4.0


func do_rebirth() -> int:
	## Starts a new run: money and assets go, the tree and the rest stay.
	var got := rebirth_pending()
	if got <= 0:
		return 0
	night_end()   # C5: a Casino night in play ends first (what is left comes back as cash)
	got = rebirth_pending()
	if got <= 0:
		return 0
	if sim_time < 0.0:
		keep_copy_now(true)   # r7: the run as it stands is an older copy, so a rebirth tapped by mistake can be undone
	# Nothing owed is lost: order deals pay now and waiting rewards are
	# claimed, so they count in this run's net worth (rebirth_pending did).
	_pay_out(true)
	_jobs_pay_all()   # A5: a running shipping or construction job pays its fixed pay first
	_bot_rebirth()   # 1.8: the Bot Trader's balance comes back to cash first
	cash += _jackpot_take()   # 1.11.4 (review): a jackpot rolled but not yet paid comes to cash (and so to points), never dropped; no save mid-rebirth
	_rake_rebirth()   # 1.11.x: rakeback waiting comes to cash first, in full
	# r5: a waiting Rush or Frenzy would start now and be wiped by the reset:
	# its cash is paid here, and the boost itself waits in the new run.
	var boosts_kept: Array = []
	for i in range(rewards.size() - 1, -1, -1):
		var br: Dictionary = rewards[i]
		if String(br.get("boost", "")) in ["rush", "frenzy"]:
			_pay(float(br.get("amount", 0.0)))
			br["amount"] = 0.0
			boosts_kept.push_front(br)
			rewards.remove_at(i)
	if not rewards.is_empty():
		claim_all()
	recalc()
	got = maxi(got, rebirth_pending())
	var plan_met := twist_pts_on()
	unlock_tick()   # C1: what this run reached stays open
	# 1.10: Past runs (Records): this run, kept for good with the tree.
	var past := {"n": rebirths() + 1, "days": maxf(0.0, now() - run_start()) / 86400.0, "gain": run_gain(), "pts": got, "tw": run_twist_i(), "at": now()}
	var keep := {}
	var d := to_dict()
	for k in REBIRTH_KEEP:
		keep[k] = d[k]
	var keep_sci := sci
	# A climb, a crash round or waiting free spins can't carry into a new run.
	for rk in ["tower_round", "crash_round", "slots_free", "paid"]:
		(keep["ui"] as Dictionary).erase(rk)
	_reset_state()
	for br in boosts_kept:
		rewards.append(br)   # (a boost waiting to claim, kept above)
	_ns_cache = {}
	# Every kept field comes back by its own name (a field added to
	# REBIRTH_KEEP can't be forgotten here); only the casino is special.
	for k in REBIRTH_KEEP:
		if k != "casino":
			set(k, keep[k])
	for ck in counters.keys():
		if String(ck).begins_with("lift_"):
			counters.erase(ck)   # a new run starts with no share-sector lift
	smart_spend = smart_clean(smart_spend)   # a setting: it stays
	# Chips are money: they go (the tree keeps the unlock). The day's wheel spin
	# and the jackpot salt stay, so a rebirth never gives a second spin that day.
	var kc: Dictionary = keep["casino"]
	casino = {"open": false, "chips": 0.0}
	for ck in ["wheel_day", "jp_salt", "night", "night_given", "night_n"]:   # Casino nights come in the first run only
		if kc.has(ck):
			casino[ck] = kc[ck]
	casino["night"] = 3   # 1.12.x: nights not had yet never come after a rebirth
	sci = keep_sci
	_videos_rebirth()   # the channel keeps 20% of its subscribers and half its skill
	lf_abandon()   # 1.11: a match in play doesn't carry into the new run (the day's claims and the x2 do); A13: a paid one costs its rank points like a quit
	counters["loan_heat"] = 0.0   # the new run starts with no borrowing history (its loan was cleared too)
	rebirth["count"] = int(rebirth.get("count", 0)) + 1
	rebirth["earned"] = int(rebirth.get("earned", 0)) + got
	var runs := past_runs()
	runs.append(past)
	rebirth["runs"] = runs.slice(maxi(0, runs.size() - PAST_RUNS_MAX))
	if plan_met:   # (a Race that missed its time keeps its first-go points)
		var pl = rebirth.get("plans", {})
		var plans: Dictionary = pl if typeof(pl) == TYPE_DICTIONARY else {}
		plans[String(run_twist()["id"])] = 1
		rebirth["plans"] = plans
	rebirth["bp"] = _blueprints_save(d.get("biz", {}), rebirth.get("bp", {}))
	_rb_cache = {}
	counters["run_started"] = now()
	counters["reb_min"] = rebirth_target()   # r7: this run's own target, kept to its end
	counters["run_twist"] = 0.0     # C4: Calm until a twist is picked
	counters["twist_pick"] = 1.0
	counters.erase("run_1b_s")     # this run's times start again (the bests stay)
	counters.erase("egg_logo")     # 1.11.2: the logo's gift comes back each run
	counters.erase("run_10b_s")
	counters["run_tracked"] = 1.0
	counters["run_best_day"] = 0.0
	counters["run_day_earned"] = 0.0
	counters["run_best_day_at"] = 0.0
	counters["day_earned"] = 0.0   # r7: or the last run's money from today came back as this run's best day
	counters["run_earned"] = 0.0   # 1.8.1: the head start comes back
	cash = RebirthTree.start_cash(rb("start"))
	_rebirth_gift(d.get("biz", {}))   # C2: the first companies come open
	counters["run_start_cash"] = cash + business_value()   # RBP are paid only on what the new run adds to this (the gift included)
	level = start_level()
	streak_unseen = []
	away_unseen = false
	GameLog.info("rebirth", "Rebirth %d: +%d RBP" % [rebirths(), got])
	_init_market()
	recalc()
	_redo_earn_goals()
	_redo_rival_goal()
	_record_history()
	save_game()
	auto_backup_now("rebirth")   # 1.8 PC: a big moment, so the backup file too
	flush_changes()
	return got


func _rebirth_gift(old_biz: Dictionary) -> void:
	## C2: a new run starts with the first Data.REBIRTH_GIFT companies open
	## (one unit each, as if just bought, nothing paid), under the names they
	## had last run. No medal, goal or counter moves: they are a head start.
	var n := 0
	for b in Data.BUSINESSES:
		if n >= Data.REBIRTH_GIFT:
			break
		var id := String(b["id"])
		if b in Data.FRONTIER or id == GAMING_ID:
			continue
		n += 1
		var nm := String((old_biz.get(id, {}) as Dictionary).get("name", "")) if old_biz.get(id) is Dictionary else ""
		if nm == "":
			nm = String((b.get("names", [b["name"]]) as Array)[0])
		biz[id] = {"name": nm, "stage": 1, "units": 1, "exp_until": 0.0, "invested": float(b["cost"]), "cond": Data.SERVICE_AT}
	GameLog.info("rebirth", "Gift: %d companies open" % n)


func _redo_earn_goals() -> void:
	## After a rebirth income starts again near zero, so an "Earn £X" goal set
	## from the old income could never be met: set it again from today's income.
	for pair in [[daily, Data.EARN_GOAL_DAILY_H, Data.EARN_GOAL_DAILY_MIN], [weekly, Data.EARN_GOAL_WEEKLY_H, Data.EARN_GOAL_WEEKLY_MIN]]:
		var book: Dictionary = pair[0]
		for t in book.get("tasks", []):
			if String(t.get("id", "")) == "earn" and not bool(t.get("done", false)):
				var eg := _earn_goal(float(pair[1]), float(pair[2]))
				t["goal"] = eg
				t["progress"] = 0.0
				t["text"] = "Earn %s" % money_short(eg)


func _redo_rival_goal() -> void:
	## A rival counts once ever, so today's "Pass 1 rival" is a whole run away
	## after a rebirth: swapped, as on a day that starts after one. A goal
	## already met stays met.
	var ev := week_event()
	if ev.is_empty() or bool(ev["won"]) or int(counters.get("w1_day", -1)) != days_played():
		return
	var asked: Array = (ev["goals"] as Array).map(func(x): return String(x[0]))
	var g := asked.find("rivals")
	if g < 0 or week_have(g) >= float(ev["goals"][g][1]):
		return
	for k in EVENT_SWAPS_DAY.size():
		var id := String(EVENT_SWAPS_DAY[k][0])
		if not id in asked:
			counters["w1_s%d" % g] = float(k + 1)
			counters["w1_b%d" % g] = metric(id)
			return


func _earn_goal(hours: float, floor_v: float) -> float:
	return maxf(floor_v, _ip_plain() * hours)


# ==== Landfall (1.11) ========================================================
# A land-grab strategy match on the PC (scripts/pc/landfall/ is the game; the
# app calls these). Pay is minutes of reward income (Data.LF_*), the first
# LF_FULL_PER_DAY matches started each day in full, then LF_LATE_SHARE. The
# first win of the day on each difficulty pays a bonus once; the first win of
# the day on any difficulty earns x2 income for LF_BOOST_S, kept until used or
# the day ends. One saved record, `lf` (v45, REBIRTH_KEEP: a rebirth never
# reopens the day's rewards). The x2 lifts income per hour (companies and
# rent; dividends come on the hour as before), taps and auto clicker taps.
# Rewards, caps and loans never see it (base_income, reward_income, _ip_plain).

var lf := lf_default()
var _lf_x := 1.0   # the x2 recalc() last saw (1.0 when none)
var _lf_e := 0.0   # what it added to income_per_hour (an hour)
var _lf_b := 0.0   # 1.12: what the level bonus added (an hour); never in rewards, caps or loans


static func lf_default() -> Dictionary:
	return {"played": 0, "wins": {"easy": 0, "normal": 0, "hard": 0}, "tut": false,
		"day": -1, "plays": 0, "won": {"easy": -1, "normal": -1, "hard": -1},
		"b_day": -1, "b_used": false, "b_until": 0.0, "open": {},
		"send": Data.LF_SEND_DEFAULT, "map": "island", "mode": "ffa",
		"xp": 0, "rp": 0, "xw": -1, "ch": lf_ch_default(), "look": lf_look_default(), "tot": lf_tot_default(),
		"ph": 0.0, "ph_day": -1}


static func lf_send_clean(v: int) -> int:
	## The troop share to send, in percent: a step of Data.LF_SEND_STEP between min and 100.
	var st := Data.LF_SEND_STEP
	return clampi(int(round(float(v) / st)) * st, Data.LF_SEND_MIN, 100)


func lf_send() -> int:
	## The troop share Landfall's slider sits at (remembered between matches).
	return int(lf.get("send", Data.LF_SEND_DEFAULT))


func lf_set_send(v: int) -> void:
	lf["send"] = lf_send_clean(v)


func lf_size() -> String:
	## The old two-size view of the map: "small" (island, daily) or "large".
	var m := lf_map()
	return "small" if m == "island" or m == "daily" else "large"


func lf_set_size(s: String) -> void:
	## Old callers: "small" is the island, "large" the archipelago.
	if Data.LF_SIZES.has(s):
		lf_set_map("island" if s == "small" else "archipelago")


func lf_map() -> String:
	## The map picked on Landfall's home (a locked one reads as the island).
	var m := str(lf.get("map", "island"))
	return m if Data.LF_MAPS.has(m) and lf_unlocked(m) else "island"


func lf_set_map(kind: String) -> bool:
	## Refused for an unknown or locked map.
	if not Data.LF_MAPS.has(kind) or not lf_unlocked(kind):
		return false
	lf["map"] = kind
	return true


func lf_mode() -> String:
	## "ffa" (free for all) or "team" (once its level is reached).
	var m := str(lf.get("mode", "ffa"))
	return m if Data.LF_MODES.has(m) and (m == "ffa" or lf_unlocked("team")) else "ffa"


func lf_set_mode(m: String) -> bool:
	if not Data.LF_MODES.has(m) or (m == "team" and not lf_unlocked("team")):
		return false
	lf["mode"] = m
	return true


static func lf_clean(v) -> Dictionary:
	## A saved Landfall record, kept only where it makes sense.
	var out := lf_default()
	if typeof(v) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = v
	out["played"] = int(_fnum(d, "played"))
	out["plays"] = int(_fnum(d, "plays"))
	out["tut"] = bool(d.get("tut", false)) if typeof(d.get("tut")) == TYPE_BOOL else false
	out["b_used"] = bool(d.get("b_used", false)) if typeof(d.get("b_used")) == TYPE_BOOL else false
	out["b_until"] = _fnum(d, "b_until")
	if _num(d.get("send")) and is_finite(float(d["send"])):
		out["send"] = lf_send_clean(int(float(d["send"])))
	var sz := str(d.get("size", ""))
	if Data.LF_SIZES.has(sz):
		out["map"] = "island" if sz == "small" else "archipelago"   # an older record
	if Data.LF_MAPS.has(str(d.get("map", ""))):
		out["map"] = str(d["map"])
	if Data.LF_MODES.has(str(d.get("mode", ""))):
		out["mode"] = str(d["mode"])
	out["xp"] = mini(1000000000, int(_fnum(d, "xp")))
	out["rp"] = mini(1000000, int(_fnum(d, "rp")))
	out["xw"] = int(float(d["xw"])) if _num(d.get("xw")) and is_finite(float(d["xw"])) and float(d["xw"]) >= -1.0 else -1
	out["look"] = lf_look_clean(d.get("look"))
	out["tot"] = lf_tot_clean(d.get("tot"))
	out["ch"] = lf_ch_clean(d.get("ch"))
	for k in ["day", "b_day", "ph_day"]:
		out[k] = int(float(d[k])) if _num(d.get(k)) and is_finite(float(d[k])) and float(d[k]) >= -1.0 else -1
	out["ph"] = minf(Data.LF_DAY_CAP_H, _fnum(d, "ph"))   # 1.12.x: hours of pay taken today
	for k in ["wins", "won"]:
		var src: Dictionary = d[k] if typeof(d.get(k)) == TYPE_DICTIONARY else {}
		for df in Data.LF_DIFFS:
			if k == "wins":
				out[k][df] = int(_fnum(src, df))
			else:
				out[k][df] = int(float(src[df])) if _num(src.get(df)) and is_finite(float(src[df])) and float(src[df]) >= -1.0 else -1
	var o = d.get("open")
	if typeof(o) == TYPE_DICTIONARY and Data.LF_DIFFS.has(str(o.get("diff", ""))) and _num(o.get("seed")) and _num(o.get("at")) and is_finite(float(o["at"])):
		out["open"] = {"diff": str(o["diff"]), "seed": int(float(o["seed"])), "at": float(o["at"]), "full": bool(o.get("full", false)) if typeof(o.get("full")) == TYPE_BOOL else false, "late": bool(o.get("late", false)) if typeof(o.get("late")) == TYPE_BOOL else false}
	return out


func lf_mult() -> float:
	## Income's x2 now (1.0 when not running).
	return Data.LF_BOOST_MULT if lf_boost_active() else 1.0


func _ip_plain() -> float:
	## Income per hour without the Landfall x2 (what rewards, deals, suns and
	## taps' income share are sized by). The same number as before when off.
	if _lf_e == 0.0 and _lf_b == 0.0:
		return income_per_hour
	return safe_money(float(_income_parts.get("biz", 0.0)) + float(_income_parts.get("div", 0.0)) + float(_income_parts.get("rent", 0.0)))


func _lf_extra_h(running := false) -> float:
	## What the x2 adds an hour now: companies and rent once more. Never on
	## top of the business x2 (companies already doubled get nothing more).
	## running: as if it ran (advance() pays a step's boosted seconds).
	if not running and not lf_boost_active():
		return 0.0
	# Boosts add up (owner 1.11.x): with the business x2 on, companies pay
	# x2 + x2 = x4, so the x2 adds its whole x2 of their plain income.
	var ib: Array = [2.0] if ibost_active() else []
	var bb := float(_income_parts.get("biz", 0.0)) / (2.0 if ibost_active() else 1.0)
	return bb * (boost_sum(ib + [Data.LF_BOOST_MULT]) - boost_sum(ib)) + (Data.LF_BOOST_MULT - 1.0) * float(_income_parts.get("rent", 0.0))


static func boost_sum(ms: Array) -> float:
	## Boosts add up (owner 1.11.x): x3 and x5 on together pay x8. x1 with none.
	var sum := 0.0
	for m in ms:
		sum += float(m)
	return maxf(1.0, sum)


func rush_per_hour() -> float:
	## What a sun's Rush adds an hour: its x2 on companies and rent, added to
	## the business x2 and Landfall's x2 when they run (x2 + x2 + x2 = x6),
	## never dividends.
	var p := rush_parts()
	return safe_money(float(p[0]) + float(p[1]))


func rush_parts() -> Array:
	## rush_per_hour as [companies, rent].
	var ib: Array = [2.0] if ibost_active() else []
	var lfx: Array = [Data.LF_BOOST_MULT] if lf_boost_active() else []
	var bb := float(_income_parts.get("biz", 0.0)) / (2.0 if ibost_active() else 1.0)
	var r := float(_income_parts.get("rent", 0.0))
	return [bb * (boost_sum(ib + lfx + [2.0]) - boost_sum(ib + lfx)), r * (boost_sum(lfx + [2.0]) - boost_sum(lfx))]


func income_boosts() -> Array:
	## Every income boost on now, as [name, multiplier on companies].
	var out: Array = []
	if ibost_active():
		out.append(["Business", 2.0])
	if lf_boost_active():
		out.append(["Landfall", Data.LF_BOOST_MULT])
	if rush_active():
		out.append(["Rush", 2.0])
	return out


func _lf_on(t0: float, t1: float) -> float:
	## Seconds of [t0, t1] the x2 ran.
	var until := float(lf.get("b_until", 0.0))
	if until <= 0.0:
		return 0.0
	return clampf(minf(until, t1) - maxf(until - Data.LF_BOOST_S, t0), 0.0, maxf(0.0, t1 - t0))


func lf_income() -> float:
	## What a match's minutes are worth: reward income (no short boosts, so
	## the x2 never sizes its own pay), at least LF_MIN_INCOME_H an hour.
	return maxf(reward_income(), Data.LF_MIN_INCOME_H)


func _lf_plays_today() -> int:
	return int(lf.get("plays", 0)) if int(lf.get("day", -1)) >= _today() else 0


func lf_full_left() -> int:
	## Matches that can still start today at full pay.
	return maxi(0, Data.LF_FULL_PER_DAY - _lf_plays_today())


func lf_daily_done(diff: String) -> bool:
	## Today's first-win bonus on this difficulty is claimed.
	return int((lf.get("won", {}) as Dictionary).get(diff, -1)) >= _today()


func lf_quote(diff: String, place: int, out := false, allied := false) -> float:
	## What lf_finish would pay now for this place (labels use this). An open
	## match of this difficulty keeps the full or late pay it started with.
	## allied: a win shared with an ally (not a team game): on Hard they split 1st prize.
	if not Data.LF_PAY_MIN.has(diff) or out or place < 1:
		return 0.0
	var mins: Array = Data.LF_PAY_MIN[diff]
	var m := float(mins[mini(place - 1, mins.size() - 1)])
	if allied and place == 1 and diff == "hard":
		m *= Data.LF_ALLY_SHARE
	var o: Dictionary = lf.get("open", {})
	var share := lf_share_next()
	if String(o.get("diff", "")) == diff:
		share = 1.0 if bool(o.get("full", false)) else (Data.LF_LATE_SHARE if bool(o.get("late", false)) else 0.0)
	return minf(lf_income() * m / 60.0 * share, lf_cap_left())


func lf_cap_left() -> float:
	## What today's Landfall pay can still add, in money: Data.LF_DAY_CAP_H
	## hours of lf_income(), less what today's matches and bonuses took.
	var used := float(lf.get("ph", 0.0)) if int(lf.get("ph_day", -1)) >= _today() else 0.0   # r8: >=, as plays and bonuses: a clock set back over midnight never frees the cap
	return lf_income() * maxf(0.0, Data.LF_DAY_CAP_H - used)


func lf_share_next() -> float:
	## The share of full pay the next match started today pays: 1 for the
	## first LF_FULL_PER_DAY, LF_LATE_SHARE up to LF_PAID_PER_DAY, then 0.
	var n := _lf_plays_today()
	return 1.0 if n < Data.LF_FULL_PER_DAY else (Data.LF_LATE_SHARE if n < Data.LF_PAID_PER_DAY else 0.0)


func lf_bonus_quote(diff: String, allied := false) -> float:
	## The daily first-win bonus on this difficulty, after a win's own pay has
	## had its share of the day's cap; 0 once claimed today.
	if not Data.LF_BONUS_MIN.has(diff) or lf_daily_done(diff):
		return 0.0
	return minf(lf_income() * float(Data.LF_BONUS_MIN[diff]) / 60.0, maxf(0.0, lf_cap_left() - lf_quote(diff, 1, false, allied)))


func lf_start(diff: String) -> int:
	## Opens a match: counts a play (so quitting and starting again uses a
	## full-pay match) and returns its seed (0 if refused). The seed comes from
	## the game and the count, never the shared random numbers.
	if not Data.LF_DIFFS.has(diff) or not app_installed("landfall"):
		return 0
	var today := _today()
	if int(lf.get("day", -1)) < today:
		lf["day"] = today
		lf["plays"] = 0
	var full := int(lf["plays"]) < Data.LF_FULL_PER_DAY
	var late := not full and int(lf["plays"]) < Data.LF_PAID_PER_DAY
	lf["plays"] = int(lf["plays"]) + 1
	lf["played"] = int(lf.get("played", 0)) + 1
	var sd := hash("lf:%d:%d:%s" % [int(started_at), int(lf["played"]), diff]) & 0x7fffffff
	sd = maxi(1, sd)
	lf["open"] = {"diff": diff, "seed": sd, "at": now(), "full": full, "late": late}
	if sim_time < 0.0:
		_guard_soft()   # A14: an older code can't come back and re-roll this match (an older copy keeps today's Landfall)
	_save_soon = true
	GameLog.info("landfall", "Match %d started (%s%s)" % [int(lf["played"]), diff, "" if full else ", late pay"])
	_mark()
	return sd


func lf_open() -> Dictionary:
	## The open match {diff, seed, at, full} or {}.
	return (lf.get("open", {}) as Dictionary).duplicate()


func lf_long_enough() -> bool:
	## The open match has run LF_MIN_S. A clock put back since it began says
	## nothing about its length, so it counts (r8: a win paid nothing, a quit was free).
	var t := now() - float((lf.get("open", {}) as Dictionary).get("at", 0.0))
	return t >= Data.LF_MIN_S or t < -1.0


func lf_wait(s: float) -> void:
	## r12: time on "Leave match?" doesn't age the open match.
	var o: Dictionary = lf.get("open", {})
	if s > 0.0 and float(o.get("at", 0.0)) > 0.0:
		o["at"] = float(o["at"]) + s


func lf_quit_cost(diff: String) -> int:
	## The rank points a loss costs on the picked map, by quitting as much as
	## by coming last (the map can't change while a match is open).
	return int(round(float(Data.LF_RP_LOSS.get(diff, 0)) * float(Data.LF_RP_MAP.get(lf_map(), 1.0))))


func lf_abandon() -> void:
	## Closes the open match with no pay (quit, or the app closed). Leaving a
	## paid Normal or Hard match after LF_MIN_S costs the last place's rank
	## points (1.12 review: quitting a lost match must not dodge the loss).
	var o: Dictionary = lf.get("open", {})
	if not o.is_empty():
		var df := String(o.get("diff", ""))
		var paid_match := bool(o.get("full", false)) or bool(o.get("late", false))
		if paid_match and lf_long_enough():
			lf["rp"] = maxi(0, int(lf.get("rp", 0)) - lf_quit_cost(df))
		lf["open"] = {}
		if sim_time < 0.0:
			_guard_soft()   # A14
		_save_soon = true
		_mark()


func lf_finish(diff: String, place: int, out: bool, players: int, info := {}) -> Dictionary:
	## Pays a finished match: {"ok", "pay", "bonus", "boost" (x2 earned now)}
	## and, from 1.12, "xp", "parts", "level_from", "level_to", "unlocked"
	## (names), "rank_from", "rank_to", "rp" (points changed), "challenges"
	## (texts finished now). info (all optional): map, mode, taken, kos,
	## builds, rivals, won, allied (a win shared with an ally). Refused (ok false, nothing paid, no XP) without an
	## open match of that difficulty, or sooner than LF_MIN_S after its start
	## (the match stays open then).
	var none := {"ok": false, "pay": 0.0, "bonus": 0.0, "boost": false, "xp": 0, "parts": [],
		"level_from": lf_level(), "level_to": lf_level(), "unlocked": [], "rank_from": str(lf_rank()["name"]),
		"rank_to": str(lf_rank()["name"]), "rp": 0, "challenges": []}
	var o: Dictionary = lf.get("open", {})
	if o.is_empty() or String(o.get("diff", "")) != diff:
		return none
	if not lf_long_enough():
		return none
	place = clampi(place, 1, maxi(1, players))
	var allied := bool(info.get("allied", false))
	var pay := lf_quote(diff, place, out, allied)
	var win := place == 1 and not out
	var bonus := lf_bonus_quote(diff, allied) if win else 0.0
	var today := _today()
	var boost := win and int(lf.get("b_day", -1)) < today
	# 1.12: XP, rank and challenges, quoted before anything changes.
	var inf := _lf_info(diff, place, out, players, info)
	var xq := lf_xp_quote(diff, place, out, players, inf)
	var practice := _lf_practice(diff)
	var lvl0 := lf_level()
	var rank0 := lf_rank()
	var rp_d := 0 if practice else _lf_rp_delta(diff, place, out, players, inf)
	if sim_time < 0.0:
		_guard_soft()   # an older code can't come back to claim again
	lf["open"] = {}
	if win:
		lf["wins"][diff] = int(lf["wins"].get(diff, 0)) + 1
		lf["won"][diff] = maxi(int(lf["won"].get(diff, -1)), today)
	if boost:
		lf["b_day"] = today
		lf["b_used"] = false
	if pay + bonus > 0.0:
		var ph0 := float(lf.get("ph", 0.0)) if int(lf.get("ph_day", -1)) >= today else 0.0
		lf["ph"] = minf(Data.LF_DAY_CAP_H, ph0 + (pay + bonus) / lf_income())   # 1.12.x: the day's cap
		lf["ph_day"] = maxi(today, int(lf.get("ph_day", -1)))
		_pay(pay + bonus)   # a reward (Auto deposit banks it)
		_bump("lf_paid", pay + bonus)
	lf["xp"] = mini(1000000000, int(lf.get("xp", 0)) + int(xq["xp"]))
	if bool(inf["won"]) and not practice and int(lf.get("xw", -1)) < today:
		lf["xw"] = today
	lf["rp"] = maxi(0, int(lf.get("rp", 0)) + rp_d)
	var tot: Dictionary = lf["tot"]
	tot["kos"] = int(tot["kos"]) + int(inf["kos"])
	tot["taken"] = int(tot["taken"]) + int(inf["taken"])
	tot["builds"] = int(tot["builds"]) + int(inf["builds"])
	var mk := str(inf["map"])
	(tot["by_map"] as Dictionary)[mk] = int((tot["by_map"] as Dictionary).get(mk, 0)) + 1
	var bp: int = 0 if out else place
	var prev_best := int((tot["best"] as Dictionary).get(mk, 0))
	if bp > 0 and (prev_best == 0 or bp < prev_best):
		(tot["best"] as Dictionary)[mk] = bp
	var done := _lf_ch_progress(diff, place, out, inf)
	var ch_xp: int = done["xp"]
	if ch_xp > 0:
		lf["xp"] = mini(1000000000, int(lf["xp"]) + ch_xp)
	var lvl1 := lf_level()
	var un: Array[String] = []
	var pairs: Array = []
	for id in Data.LF_UNLOCKS.keys():
		var need := int(Data.LF_UNLOCKS[id])
		if need > lvl0 and need <= lvl1:
			pairs.append([need, str(Data.LF_UNLOCK_NAMES.get(id, id))])
	pairs.sort_custom(func(x, y): return int(x[0]) < int(y[0]))
	for pr in pairs:
		un.append(str(pr[1]))
	var texts: Array[String] = []
	for t in done["texts"]:
		texts.append(str(t))
	GameLog.info("landfall", "Match over (%s): place %d of %d%s, paid %s%s%s, %d XP%s" % [diff, place, players, ", out" if out else "",
		money(pay), (", bonus " + money(bonus)) if bonus > 0.0 else "", ", x2 earned" if boost else "", int(xq["xp"]), (", level %d" % lvl1) if lvl1 != lvl0 else ""])
	recalc()
	save_game()
	flush_changes()
	return {"ok": true, "pay": pay, "bonus": bonus, "boost": boost, "xp": int(xq["xp"]), "parts": xq["parts"],
		"level_from": lvl0, "level_to": lvl1, "unlocked": un, "rank_from": str(rank0["name"]),
		"rank_to": str(lf_rank()["name"]), "rp": rp_d, "challenges": texts, "challenge_xp": ch_xp}


func lf_boost_have() -> bool:
	## The x2 is earned today and not used yet (it goes when the day ends).
	return int(lf.get("b_day", -1)) == _today() and not bool(lf.get("b_used", false))


func lf_boost_active() -> bool:
	var left := float(lf.get("b_until", 0.0)) - now()
	return left > 0.0 and left <= Data.LF_BOOST_S + 1.0


func lf_boost_left() -> float:
	return clampf(float(lf.get("b_until", 0.0)) - now(), 0.0, Data.LF_BOOST_S) if lf_boost_active() else 0.0


func lf_boost_start() -> bool:
	## Starts the x2 for LF_BOOST_S. Never while one runs (it doesn't stack).
	if not lf_boost_have() or lf_boost_active():
		return false
	if sim_time < 0.0:
		_guard_soft()   # an older code can't bring the x2 back
	lf["b_used"] = true
	lf["b_until"] = now() + Data.LF_BOOST_S
	GameLog.info("landfall", "x2 income started")
	recalc()
	save_game()
	flush_changes()
	return true


func lf_tutorial_seen() -> bool:
	return bool(lf.get("tut", false))


func lf_set_tutorial_seen() -> void:
	if not lf_tutorial_seen():
		lf["tut"] = true
		_save_soon = true


func lf_half_seen() -> bool:
	## The tip about half full in the first Normal match: seen, or Normal won already.
	return float(counters.get("lf_half", 0.0)) > 0.0 or int((lf.get("wins", {}) as Dictionary).get("normal", 0)) > 0


func lf_set_half_seen() -> void:
	counters["lf_half"] = 1.0
	_save_soon = true


func lf_stats() -> Dictionary:
	var tot: Dictionary = lf.get("tot", lf_tot_default())
	return {"played": int(lf.get("played", 0)), "wins": (lf.get("wins", {}) as Dictionary).duplicate(),
		"kos": int(tot.get("kos", 0)), "taken": int(tot.get("taken", 0)), "builds": int(tot.get("builds", 0)),
		"best": (tot.get("best", {}) as Dictionary).duplicate(), "by_map": (tot.get("by_map", {}) as Dictionary).duplicate()}


# ---- Landfall 1.12: XP, levels, rank, challenges, looks -------------------------

static func lf_tot_default() -> Dictionary:
	return {"kos": 0, "taken": 0, "builds": 0, "by_map": {}, "best": {}}


static func lf_tot_clean(v) -> Dictionary:
	var out := lf_tot_default()
	if typeof(v) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = v
	for k in ["kos", "taken", "builds"]:
		out[k] = mini(1000000000, int(_fnum(d, k)))
	for k in ["by_map", "best"]:
		var src: Dictionary = d[k] if typeof(d.get(k)) == TYPE_DICTIONARY else {}
		for m in Data.LF_MAPS:
			if _num(src.get(m)) and is_finite(float(src[m])) and float(src[m]) >= 1.0:
				out[k][m] = mini(1000000000, int(float(src[m]))) if k == "by_map" else clampi(int(float(src[m])), 1, 13)
	return out


static func lf_look_default() -> Dictionary:
	var out := {}
	for slot in Data.LF_LOOK_SLOTS:
		out[slot] = str(Data.LF_LOOKS[slot][0]["id"])
	return out


static func lf_look_clean(v) -> Dictionary:
	## Known ids only (whether a level opens one is checked when it is read).
	var out := lf_look_default()
	if typeof(v) != TYPE_DICTIONARY:
		return out
	for slot in Data.LF_LOOK_SLOTS:
		var id := str((v as Dictionary).get(slot, ""))
		for e in Data.LF_LOOKS[slot]:
			if str(e["id"]) == id:
				out[slot] = id
	return out


static func lf_ch_default() -> Dictionary:
	return {"d": -1, "w": -1, "daily": [], "weekly": []}


static func _lf_ch_spec(id: String) -> Dictionary:
	for c in Data.LF_CHALLENGES:
		if str(c["id"]) == id:
			return c
	return {}


static func lf_ch_clean(v) -> Dictionary:
	## Saved challenge progress: each entry must name a pool challenge of its
	## period; anything else rolls again.
	var out := lf_ch_default()
	if typeof(v) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = v
	for pair in [["d", "daily", Data.LF_CH_DAILY], ["w", "weekly", Data.LF_CH_WEEKLY]]:
		var key := str(pair[0])
		var lst := str(pair[1])
		if not (_num(d.get(key)) and is_finite(float(d[key])) and float(d[key]) >= 0.0 and typeof(d.get(lst)) == TYPE_ARRAY):
			continue
		var items: Array = []
		var seen := {}
		for e in d[lst]:
			if typeof(e) != TYPE_DICTIONARY:
				continue
			var id := str(e.get("id", ""))
			var spec := _lf_ch_spec(id)
			if spec.is_empty() or str(spec["kind"]) != lst or seen.has(id):
				continue
			seen[id] = true
			items.append({"id": id, "have": mini(int(_fnum(e, "have")), int(spec["need"])), "done": bool(e.get("done", false)) if typeof(e.get("done")) == TYPE_BOOL else false})
		if items.size() == pair[2]:
			out[key] = int(float(d[key]))
			out[lst] = items
	return out


static func lf_xp_for(level: int) -> int:
	## Total XP to reach a level (level 1 is 0).
	if level <= 1:
		return 0
	return int(round(Data.LF_XP_A * pow(float(mini(level, Data.LF_MAX_LEVEL) - 1), Data.LF_XP_P)))


static func lf_level_for(xp: int) -> int:
	var lo := 1
	var hi := Data.LF_MAX_LEVEL
	while lo < hi:
		var mid := (lo + hi + 1) / 2
		if lf_xp_for(mid) <= xp:
			lo = mid
		else:
			hi = mid - 1
	return lo


func lf_xp() -> int:
	return maxi(0, int(lf.get("xp", 0)))


func lf_level() -> int:
	return lf_level_for(lf_xp())


func lf_level_progress() -> Dictionary:
	## {"level", "into" (XP past this level's start), "need" (XP this level takes, 0 at the top), "total"}.
	var xp := lf_xp()
	var lv := lf_level_for(xp)
	if lv >= Data.LF_MAX_LEVEL:
		return {"level": lv, "into": 0, "need": 0, "total": xp}
	var start := lf_xp_for(lv)
	return {"level": lv, "into": xp - start, "need": lf_xp_for(lv + 1) - start, "total": xp}


func lf_unlocked(id: String) -> bool:
	return lf_level() >= lf_unlock_level(id)


func lf_unlock_level(id: String) -> int:
	return int(Data.LF_UNLOCKS.get(id, 1))


func lf_perks(diff: String) -> Dictionary:
	## The head start a match begins with: troops +1% per 5 levels (10% at
	## most), gold +1% per 10 (5% at most); half of both on Hard.
	var lv := lf_level()
	var t := minf(Data.LF_PERK_TROOPS_MAX, 0.01 * float(lv / Data.LF_PERK_TROOPS_STEP))
	var g := minf(Data.LF_PERK_GOLD_MAX, 0.01 * float(lv / Data.LF_PERK_GOLD_STEP))
	var k := Data.LF_PERK_HARD if diff == "hard" else 1.0
	return {"troops": t * k, "gold": g * k}


func lf_income_bonus() -> float:
	## +1% on companies and rent per full 10 levels, at most 10% (folded into
	## income per hour by recalc(); rewards, caps and loans never see it).
	return minf(Data.LF_INCOME_MAX, Data.LF_INCOME_PER * float(lf_level() / Data.LF_INCOME_STEP))


func lf_look() -> Dictionary:
	## The four picks; one a level no longer reaches reads as the default.
	var out := lf_look_default()
	var saved: Dictionary = lf.get("look", {})
	var lv := lf_level()
	for slot in Data.LF_LOOK_SLOTS:
		for e in Data.LF_LOOKS[slot]:
			if str(e["id"]) == str(saved.get(slot, "")) and int(e["lvl"]) <= lv:
				out[slot] = str(e["id"])
	return out


func lf_set_look(slot: String, id: String) -> bool:
	if not Data.LF_LOOKS.has(slot):
		return false
	for e in Data.LF_LOOKS[slot]:
		if str(e["id"]) == id and int(e["lvl"]) <= lf_level():
			(lf["look"] as Dictionary)[slot] = id
			_save_soon = true
			return true
	return false


func lf_rank() -> Dictionary:
	var pts := maxi(0, int(lf.get("rp", 0)))
	var i := 0
	for k in Data.LF_RANK_PTS.size():
		if pts >= int(Data.LF_RANK_PTS[k]):
			i = k
	var nxt := int(Data.LF_RANK_PTS[i + 1]) if i + 1 < Data.LF_RANK_PTS.size() else -1
	return {"name": str(Data.LF_RANKS[i]), "i": i, "pts": pts, "floor": int(Data.LF_RANK_PTS[i]), "next": nxt}


func _lf_practice(diff: String) -> bool:
	## The match being finished pays no money (past LF_PAID_PER_DAY a day).
	var o: Dictionary = lf.get("open", {})
	if String(o.get("diff", "")) == diff:
		return not bool(o.get("full", false)) and not bool(o.get("late", false))
	return lf_share_next() <= 0.0


func _lf_info(diff: String, place: int, out: bool, players: int, info: Dictionary) -> Dictionary:
	## A match's facts, cleaned (every number a whole one inside its cap).
	var win := place == 1 and not out
	var rv := int(_fnum(info, "rivals", float(maxi(1, players - 1))))
	var mp := str(info.get("map", lf_map()))
	var md := str(info.get("mode", lf_mode()))
	return {"map": mp if Data.LF_MAPS.has(mp) else "island", "mode": md if Data.LF_MODES.has(md) else "ffa",
		"taken": mini(Data.LF_TAKEN_MAX, int(_fnum(info, "taken"))), "kos": mini(Data.LF_KOS_MAX, int(_fnum(info, "kos"))),
		"builds": mini(Data.LF_BUILDS_MAX, int(_fnum(info, "builds"))), "rivals": clampi(rv, 1, 12),
		"won": bool(info.get("won", win)) if typeof(info.get("won", win)) == TYPE_BOOL else win}


func lf_xp_quote(diff: String, place: int, out: bool, players: int, info := {}) -> Dictionary:
	## What lf_finish would add now: {"xp", "parts": [[label, XP], ...]} (the
	## parts add up to xp). A practice match (no money) gives a quarter; the
	## first win of the day adds a flat bonus; a match never gives over
	## LF_XP_CAP before those. Challenge XP comes on top, when one finishes.
	var parts: Array = []
	if not Data.LF_XP_DIFF.has(diff):
		return {"xp": 0, "parts": parts}
	place = clampi(place, 1, maxi(1, players))
	var inf := _lf_info(diff, place, out, players, info)
	var sub := 0
	var pl: int = Data.LF_XP_OUT if out else int(Data.LF_XP_PLACE[mini(place - 1, Data.LF_XP_PLACE.size() - 1)])
	parts.append(["Place", pl])
	var land := mini(Data.LF_XP_LAND_MAX, int(float(inf["taken"]) * Data.LF_XP_LAND_PER))
	parts.append(["Land taken", land])
	var kos := mini(Data.LF_XP_KO_MAX, int(inf["kos"]) * Data.LF_XP_KO)
	parts.append(["Knockouts", kos])
	var bld := mini(Data.LF_XP_BUILD_MAX, int(inf["builds"]) * Data.LF_XP_BUILD)
	parts.append(["Buildings", bld])
	var wn: int = Data.LF_XP_WIN if bool(inf["won"]) else 0
	parts.append(["Win", wn])
	sub = pl + land + kos + bld + wn
	var m := float(Data.LF_XP_DIFF[diff]) * float(Data.LF_XP_MAP.get(str(inf["map"]), 1.0))
	m *= clampf(1.0 + Data.LF_XP_RIVAL_STEP * float(int(inf["rivals"]) - 4), 0.9, 1.3)
	if str(inf["mode"]) == "team":
		m *= Data.LF_XP_TEAM
	var scaled := int(round(float(sub) * m))
	if scaled != sub:
		parts.append(["Difficulty and map", scaled - sub])
	var total := scaled
	if total > Data.LF_XP_CAP:
		parts.append(["Match limit", Data.LF_XP_CAP - total])
		total = Data.LF_XP_CAP
	var practice := _lf_practice(diff)
	if bool(inf["won"]) and not practice and int(lf.get("xw", -1)) < _today():
		parts.append(["First win today", Data.LF_XP_FIRST_WIN])
		total += Data.LF_XP_FIRST_WIN
	if practice:
		# A quarter, and nothing after LF_PRACTICE_XP_N practice matches a day (no farming).
		var late := int(lf.get("day", -1)) >= _today() and int(lf.get("plays", 0)) > Data.LF_PAID_PER_DAY + Data.LF_PRACTICE_XP_N
		var q := 0 if late else int(round(float(total) * Data.LF_XP_PRACTICE))
		parts.append(["Practice limit" if late else "Practice match", q - total])
		total = q
	return {"xp": total, "parts": parts}


func _lf_rp_delta(diff: String, place: int, out: bool, players: int, inf: Dictionary) -> int:
	## Rank points: a win earns most (more on Hard and bigger maps), second a
	## little, the last place or a knockout loses some on Normal and Hard.
	var mm := float(Data.LF_RP_MAP.get(str(inf["map"]), 1.0))
	if bool(inf["won"]) and not out:
		return int(round(float(Data.LF_RP_WIN[diff]) * mm))
	if out or (place == players and place > 2):
		return -int(round(float(Data.LF_RP_LOSS[diff]) * mm))
	if place == 2:
		return int(round(float(Data.LF_RP_SECOND[diff]) * mm))
	return 0


# Challenges: picked when a day (or week) starts, from the pool for that
# period, by a generator seeded with the day (or week) number, skipping ones
# whose map or mode the level hasn't opened.

static func _lf_week(day: int) -> int:
	return (day + 3) / 7   # weeks start on a Monday (day 0 was a Thursday)


func _lf_ch_open(spec: Dictionary) -> bool:
	var mp := str(spec.get("map", ""))
	if mp != "" and not lf_unlocked(mp):
		return false
	return not (str(spec.get("mode", "")) == "team" and not lf_unlocked("team"))


func _lf_ch_roll(kind: String, key: int) -> Array:
	var pool: Array = []
	for c in Data.LF_CHALLENGES:
		if str(c["kind"]) == kind and _lf_ch_open(c):
			pool.append(str(c["id"]))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("lfch:%s:%d" % [kind, key])
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	var n := Data.LF_CH_DAILY if kind == "daily" else Data.LF_CH_WEEKLY
	var out: Array = []
	for i in mini(n, pool.size()):
		out.append({"id": pool[i], "have": 0, "done": false})
	return out


func _lf_ch_ensure() -> void:
	var ch: Dictionary = lf["ch"]
	var today := _today()
	if int(ch.get("d", -1)) < today or (ch.get("daily", []) as Array).size() != Data.LF_CH_DAILY:
		ch["d"] = today
		ch["daily"] = _lf_ch_roll("daily", today)
		_save_soon = true
	var wk := _lf_week(today)
	if int(ch.get("w", -1)) < wk or (ch.get("weekly", []) as Array).size() != Data.LF_CH_WEEKLY:
		ch["w"] = wk
		ch["weekly"] = _lf_ch_roll("weekly", wk)
		_save_soon = true


func lf_challenges() -> Dictionary:
	## Today's 3 and this week's 3: [{"id", "text", "need", "have", "xp", "done"}].
	_lf_ch_ensure()
	var out := {"daily": [], "weekly": []}
	for lst in ["daily", "weekly"]:
		for e in (lf["ch"] as Dictionary)[lst]:
			var spec := _lf_ch_spec(str(e["id"]))
			out[lst].append({"id": str(e["id"]), "text": str(spec["text"]), "need": int(spec["need"]),
				"have": mini(int(e["have"]), int(spec["need"])), "xp": int(spec["xp"]), "done": bool(e["done"])})
	return out


func _lf_ch_progress(diff: String, place: int, out: bool, inf: Dictionary) -> Dictionary:
	## Counts a finished match towards the open challenges; returns the XP of
	## those that finish now (once each) and their texts.
	_lf_ch_ensure()
	var xp := 0
	var texts: Array = []
	for lst in ["daily", "weekly"]:
		for e in (lf["ch"] as Dictionary)[lst]:
			if bool(e["done"]):
				continue
			var spec := _lf_ch_spec(str(e["id"]))
			var dsp := str(spec.get("diff", ""))
			if dsp == "normal+" and diff == "easy":
				continue
			if dsp != "" and dsp != "normal+" and dsp != diff:
				continue
			if str(spec.get("map", "")) != "" and str(spec["map"]) != str(inf["map"]):
				continue
			if str(spec.get("mode", "")) != "" and str(spec["mode"]) != str(inf["mode"]):
				continue
			var add := 0
			match str(spec["stat"]):
				"played": add = 1
				"win": add = 1 if bool(inf["won"]) else 0
				"taken": add = int(inf["taken"])
				"kos": add = int(inf["kos"])
				"builds": add = int(inf["builds"])
				"top3": add = 1 if (not out and place <= 3) else 0
			if add <= 0:
				continue
			e["have"] = mini(int(e["have"]) + add, int(spec["need"]))
			if int(e["have"]) >= int(spec["need"]):
				e["done"] = true
				xp += int(spec["xp"])
				texts.append(str(spec["text"]))
	return {"xp": xp, "texts": texts}


func _lf_days_to(today: int) -> void:
	## A clock pulled back: today's markers stay used, tomorrow's come on time.
	for k in ["day", "b_day", "ph_day"]:   # ph_day: or a pull-back frees the day's pay cap
		if int(lf.get(k, -1)) > today:
			lf[k] = today
	for df in Data.LF_DIFFS:
		if int(lf["won"].get(df, -1)) > today:
			lf["won"][df] = today
	if int(lf.get("xw", -1)) > today:
		lf["xw"] = today   # 1.12: the first-win XP stays used
	var ch: Dictionary = lf.get("ch", {})
	if not ch.is_empty():
		if int(ch.get("d", -1)) > today:
			ch["d"] = today   # today's challenges stay as they are (done ones can't pay twice)
		if int(ch.get("w", -1)) > _lf_week(today):
			ch["w"] = _lf_week(today)


# ==== number formatting ===================================================

static func points_short(n: int, full_below := 1000) -> String:
	## Rebirth points for tight spots (1.8.2, points x10): in full under
	## full_below (999 by default), then three figures (8.5K, 123K).
	return group(n) if absi(n) < full_below else money_short(float(n)).substr(1)


static func group(n: int) -> String:
	if absi(n) >= 1000000000000000:
		return money_short(float(n)).substr(1)  # very big counts read as 1.2Qa, not 19 digits
	var s := str(absi(n))
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = "," + out
	return ("-" if n < 0 else "") + out


const BIG_UNITS := [[1e33, "Dc"], [1e30, "No"], [1e27, "Oc"], [1e24, "Sp"], [1e21, "Sx"], [1e18, "Qi"],
	[1e15, "Qa"], [1e12, "T"], [1e9, "B"], [1e6, "M"], [1e3, "K"]]


const CUR := "£"
static var sci := false   # number format setting: true shows 1.23e9 instead of 1.23B


static func money(v: float) -> String:
	## £12.50 under 1,000; £19,284 up to a billion; then £1.25B and £3.4T.
	v = _shown(safe_money(v), 0.005)
	var a := absf(v)
	var sign := "-" if v < 0.0 else ""
	if a < 1000.0:
		return sign + CUR + "%.2f" % a
	if a < 1e9:
		return sign + CUR + group(int(floor(a)))
	return money_short(v)


const CASH_WHOLE_FROM := 1e5   # cash_text drops the pence from here (1.10)


static func cash_text(v: float) -> String:
	## Cash to the penny while small (£1,385.62), whole pounds from £100K
	## (1.10: the pence only flickered there), and from ten million four
	## figures, like £177.9M.
	v = _shown(safe_money(v), 0.005)
	var a := absf(v)
	if a >= 1e7:
		return _short(v, 4)
	var whole := floorf(a)
	if a >= CASH_WHOLE_FROM:
		return ("-" if v < 0.0 else "") + CUR + group(int(whole))
	var pence := int(floor((a - whole) * 100.0 + 0.0001))
	return ("-" if v < 0.0 else "") + CUR + group(int(whole)) + ".%02d" % pence


static func _shown(v: float, least: float) -> float:
	## A figure that would show as zero is zero: never "-£0" or "-£0.00".
	return 0.0 if absf(v) < least else v


static func money_short(v: float) -> String:
	## Three figures, no trailing zeros: £32K, £1.2M, £12.27M, £383K.
	v = _shown(safe_money(v), 0.005)
	var a := absf(v)
	var sign := "-" if v < 0.0 else ""
	if a < 999.5:
		if a >= 100.0 or absf(a - roundf(a)) < 0.005:   # whole pounds: £40, £0 (never £40.00)
			return sign + CUR + "%d" % int(round(a))
		return sign + CUR + "%.2f" % a
	return _short(v, 3)


static func _short(v: float, figs: int) -> String:
	## NaN reads £0 and inf the largest figure; past the last suffix (1,000Dc)
	## the number is written like 1.2e40 whatever the setting (p2 M1).
	v = safe_money(v)
	var a := absf(v)
	var sign := "-" if v < 0.0 else ""
	if (sci and a >= 1e6) or a >= float(BIG_UNITS[0][0]) * 999.5:
		var e := int(floor(log(a) / log(10.0) + 1e-9))
		var m := a / pow(10.0, e)
		if m >= 9.995:
			m /= 10.0
			e += 1
		return sign + CUR + ("%.2f" % m).rstrip("0").rstrip(".") + "e%d" % e
	for u in BIG_UNITS:
		if a >= float(u[0]) * 0.9995:
			var x: float = a / float(u[0])
			var dec := figs - (3 if x >= 100.0 else (2 if x >= 10.0 else 1))
			var t := ("%." + str(maxi(0, dec)) + "f") % x
			if t.contains("."):
				t = t.rstrip("0").rstrip(".")
			return sign + CUR + t + String(u[1])
	return sign + CUR + "%.2f" % a


static func clock(seconds: float) -> String:
	## A countdown or time span: "2h 05m", "1:59" on phones (as always); the
	## one duration style on a computer (UI.dur: "2h 5m", "2m"), so every
	## page that reads it ("17:45 left", "2h 07m") matches the rest.
	if Kit.desktop:
		return UI.dur(seconds)
	var s := int(ceil(seconds))
	if s >= 86400:
		return "%dd %dh" % [s / 86400, (s % 86400) / 3600]
	if s >= 3600:
		return "%dh %02dm" % [s / 3600, (s % 3600) / 60]
	return "%d:%02d" % [s / 60, s % 60]
