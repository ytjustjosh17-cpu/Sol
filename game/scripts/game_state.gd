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
signal desk_away_changed(away: bool)   # desktop only: the player left the PC (true) or came back (false)
signal game_reset   # Settings > Reset (or a test) wiped the save: pages drop what they remember of the old game

# 1.8: the open game's files (slot 1: these; other slots: user://slots/<n>/, see _use_slot)
var SAVE_PATH := "user://save.json"
var SAVE_TMP := "user://save.json.tmp"
var SAVE_BAK := "user://save.json.bak"
var SAVE_CORRUPT := "user://save.corrupt.json"   # a save that failed to load, kept aside (never loaded)
var SAVE_PRE_RESET := "user://save.pre_reset.json"   # the game just before Settings > Reset
const SAVE_VERSION := 43   # 43: megaprojects (mega, C3); 42: the Casino night's state (casino.night, C5); 40: the posting streak's grace day (channel st_g); 39: unlocks, one thing at a time (C1; older saves open everything); 38: Pip, the bot's own PC app, given to saves with Stocks; 37: rebirth points x10 (rbp_x); 36: 20-upload starter boost, the head start (counters.run_earned); 35: the Bot Trader (bot); 34: which Sol wrote the save (sol_version); 33: the channel (Studio, brand deals, starter boost); 32: the town map (map); 31: uploads count by paid time, a take kept on quit; 25: the Casino company's seed (house_seed); 26: Smart spend settings; 27: 1.6 tidy; 28: the PC; 29: videos; 30: better crypto prices (see _migrate)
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
var mine_autosell := false   # 1.7 (v28): mined coins go straight to cash (a setting: kept by rebirth)
var upgrades := {}     # head office upgrades bought: id -> true (v11)
var away_lv := 0       # Away time steps bought (v22): +1 h on the away cap each
var auto_level := 0    # auto clicker level, 0 = none (v16)
var bank := {"saved": 0.0, "loan": {}}   # savings, and the loan if any (v17)
var _auto_acc := 0.0
var rewards: Array = []  # earned but not yet claimed: {key, kind, title, amount} (v12)
var rebirth := {"count": 0, "earned": 0, "nodes": {}}   # RBP earned in total, tree nodes owned (v13)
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
var map := map_default()   # 1.8 (v32): the town map's own seed and the player's choice. No location here, ever.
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
var _tap_tokens := 7.0
var _tap_heat := 0.0      # paid taps, cooling TAP_HEAT_COOL a second: long non-stop tapping tires
var _heat_ms := 0         # 0 until the first tap of this start (then the saved heat is read)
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
var _coin_neutral := false   # M2: mining read as if the coin paid normal speed (no news, no halving): parts' prices and "adds nothing"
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


var test_clock_s := 0.0   # tests only: the device clock moved by this many seconds (never saved)


func now() -> float:
	return sim_time if sim_time >= 0.0 else Time.get_unix_time_from_system() + test_clock_s


# ==== tapping and levels =================================================

func tap_value() -> float:
	return (Data.tap_base(level) + income_per_hour * Data.TAP_INCOME_SHARE) * (Data.UP_TAP_X if has_up("tap") else 1.0) * (1.0 + rb("tap")) * early_mult() * mega_x("tap")   # 1.8.1: the head start lifts taps too


static func combo_mult(combo: int) -> float:
	## Keep tapping without a pause and each tap pays more: from a 10 combo it
	## climbs to x2 at 100, and stops there (no endless scaling).
	if combo < Data.COMBO_START:
		return 1.0
	var t := clampf(float(combo - Data.COMBO_START) / float(Data.COMBO_FULL - Data.COMBO_START), 0.0, 1.0)
	return 1.0 + (Data.COMBO_MAX_MULT - 1.0) * t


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
	## only while active, see desk_active).
	return auto_level > 0 and now() - last_tap_at <= Data.AUTO_IDLE_S and (not desktop or desk_active())


func buy_auto() -> bool:
	var c := auto_cost()
	if c <= 0.0 or cash < c:
		return false
	cash -= c
	auto_level += 1
	GameLog.info("earn", "Auto clicker level %d" % auto_level)
	recalc()
	return true


func auto_tick(dt: float, _sim_tired := false) -> int:
	## Taps for you while you play. Each tap is half a normal tap (no big
	## taps, no Frenzy). It tires on its own (see auto_tired); the pacing
	## robot calls this same code each second (_sim_tired is no longer used).
	## Returns how many taps it made.
	if not auto_running() or dt <= 0.0:
		_auto_acc = 0.0
		return 0
	# a1 M7: its own heat (AUTO_HEAT a tap, cooling AUTO_COOL a second, by the
	# clock between runs too). Past TAP_HEAT_MAX it slows to AUTO_TIRED_RATE
	# taps a second at full pay, so a higher level never pays less than a
	# lower one, and it never tires your thumb.
	var t := now()
	if _auto_heat_at < 0.0:
		_auto_heat = _saved_heat("auto_heat", Data.AUTO_COOL)
	else:
		_auto_heat = maxf(0.0, _auto_heat - maxf(minf(dt, 1.0), t - _auto_heat_at) * Data.AUTO_COOL)
	_auto_heat_at = t
	var rate := auto_rate()
	if _auto_heat > Data.TAP_HEAT_MAX:
		rate = minf(rate, Data.AUTO_TIRED_RATE)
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
	return Data.OFFLINE_CAP_H + float(clampi(away_lv, 0, Data.AWAY_STEP_PRICES.size())) + rb("away")


func away_steps() -> Dictionary:
	## Away time in Head office: {level, max, hours_now, next_hours, next_price}.
	## next_price is 0 once every step is bought (next_hours then = hours_now).
	var mx := Data.AWAY_STEP_PRICES.size()
	var lv := clampi(away_lv, 0, mx)
	var hn := offline_cap_h()
	return {"level": lv, "max": mx, "hours_now": hn, "next_hours": hn + (1.0 if lv < mx else 0.0),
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


func tap_rest_s() -> float:
	## Seconds until tired taps pay in full again (0 when they already do).
	return maxf(0.0, (_hand_heat_now() - Data.TAP_HEAT_MAX) / Data.TAP_HEAT_COOL)


func tap_tired() -> bool:
	return _hand_heat_now() > Data.TAP_HEAT_MAX


func tap_heat_excess() -> float:
	## How far the thumb's heat is over the tired line (0 when not tired),
	## for the Earn page's rest bar (it read _tap_heat and _heat_ms itself).
	return maxf(0.0, _hand_heat_now() - Data.TAP_HEAT_MAX)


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
	return h > Data.TAP_HEAT_MAX


func _saved_heat(key: String, cool: float) -> float:
	## a1 H2: heat kept in counters (saved), cooled by the clock since. A
	## clock set back cools nothing, so a restart never rests tired hands.
	var h := float(counters.get(key, 0.0))
	if not is_finite(h) or h <= 0.0:
		return 0.0
	var gap := now() - float(counters.get(key + "_at", 0.0))
	if not is_finite(gap) or gap < 0.0:
		gap = 0.0
	return clampf(h - gap * cool, 0.0, Data.TAP_HEAT_MAX * 4.0)


func _hand_heat_now() -> float:
	## The thumb's heat now. The first look after a start reads the saved heat.
	if _heat_ms == 0:
		_tap_heat = _saved_heat("tap_heat", Data.TAP_HEAT_COOL)
		_heat_ms = maxi(1, Time.get_ticks_msec())
	return maxf(0.0, _tap_heat - float(Time.get_ticks_msec() - _heat_ms) / 1000.0 * Data.TAP_HEAT_COOL)


func tap(combo_bonus := 1.0) -> float:
	## At most 7 paid taps a second (faster than any thumb); extra taps still
	## light the tower but earn nothing. combo_bonus comes from the tower's
	## combo counter (real taps only; the auto clicker never gets it).
	var t := Time.get_ticks_msec()
	_tap_tokens = minf(7.0, _tap_tokens + float(t - _tap_ms) / 1000.0 * 7.0)
	_tap_ms = t
	if _tap_tokens < 1.0 and sim_time < 0.0 and tap_cap:
		return 0.0
	_tap_tokens -= 1.0
	var mult := 1.0
	if sim_time < 0.0:
		# Tired hands: tapping (or a tapping app) can go on for ever, but after
		# about 3 minutes non-stop at full speed (8 at 3 a second) taps pay a
		# tenth until you rest. a1 H2: the heat is saved (in counters), so a
		# restart doesn't rest the thumb, and it cools half a tap a second.
		_tap_heat = _hand_heat_now() + 1.0
		_heat_ms = maxi(1, t)
		counters["tap_heat"] = _tap_heat
		counters["tap_heat_at"] = now()
		if _tap_heat > Data.TAP_HEAT_MAX:
			mult *= Data.TAP_TIRED_MULT
	var tired := mult   # x1, or the tired x0.1
	if boost_active():
		mult = BOOST_MULT * tired
	if frenzy_active():
		mult = maxf(mult, Data.FRENZY_MULT * tired)   # the bigger one wins; they don't stack; tired stays tired
	last_tap_crit = _tap_rng.randf() < crit_chance()
	if last_tap_crit:
		mult *= crit_mult()
		_bump("crits")
	var v := tap_value() * mult * clampf(combo_bonus, 1.0, Data.COMBO_MAX_MULT)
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
		if synergies.has(sy[0]) and sy[4] == id:
			m *= float(sy[5])
	return m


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
	## Small permanent income bonus from achievements, capped.
	return minf(Data.ACH_BONUS_CAP, Data.ACH_BONUS * float(achieved.size()))


var _gm_live := -1.0   # global_mult worked out once while recalc() runs


func global_mult() -> float:
	if _gm_live >= 0.0:
		return _gm_live
	var m := 1.0 + ach_bonus()
	for c in collections():
		if collection_done(c["id"]):
			m += float(c["bonus"])
	m += Data.HOME_BONUS * float(home)
	if mergers.has("holding"):
		m *= 2.0
	return m


func early_mult() -> float:
	## The run's pace curve (1.8.1, Data.EARLY_X): a head start that falls, by
	## the log of what this run has earned, to a dip at EARLY_TO, then climbs
	## back to x1 at MID_TO (a rebirth starts it again).
	var e := float(counters.get("run_earned", 0.0))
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


func biz_income(id: String, extras := true) -> float:
	## extras false: the plain income (no condition bonus, twist or x2
	## boost), used for base income, service costs and job pay.
	if not biz.has(id):
		return 0.0
	var b := Data.business(id)
	var s: Dictionary = biz[id]
	var v := units_eff(id) * float(b["unit_income"]) * pow(float(b["stage_mult"]), int(s["stage"]) - 1)
	v *= 1.0 + Data.BIZ_UP_STEP * float(s.get("ups", 0))
	if extras:
		v *= cond_factor(id) * twist_mult(id) * house_pay(id)   # 1.3: well-kept bonus and the business's twist (1.0 when ignored); the casino's edge
	v *= Data.INCOME_SCALE * merger_mult(id) * global_mult() * milestone_mult(id) * synergy_mult(id) * (1.0 + rb("income") + rb("all")) * early_mult()
	v *= run_twist_x("biz") * mega_x("biz")   # C4: this run's twist; C3: megaproject perks
	if extras and ibost_active():
		v *= 2.0
	if s.get("manager", false) and not s.get("mgr_off", false) and int(s["stage"]) < Data.MAX_STAGE:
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
	if not biz.has(id) or expanding(id):
		return 0.0
	var v := sell_price(id)
	biz.erase(id)
	cash += v
	GameLog.info("biz", "Sold %s for %s" % [id, money(v)])
	recalc()
	return v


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
	return Data.unit_price(b, maxi(0, int(biz[id]["units"]) - 2)) * float(Data.MODELS[m][0]) * 0.95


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
	for id in biz.keys():
		var c := condition(id)
		biz[id]["cond"] = maxf(0.0, c - wear_per_day(id) * dt / 86400.0)
		sig += cond_factor(id)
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
	if not biz.has(id):
		return 0.0
	var at := float(biz[id].get("tw_at", 0.0))
	return maxf(0.0, at + Data.TWIST_LOCK_S - maxf(now(), float(counters.get("clock_seen", 0.0))))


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


func twist_avg(id: String, t0: float, t1: float) -> float:
	## The twist's average pay over a stretch of time (time away is priced
	## by when it happened, not by the moment you come back).
	if not (is_finite(t0) and is_finite(t1)) or t1 <= t0:
		return twist_mult(id)
	var n := clampi(int((t1 - t0) / 900.0), 1, 96)
	var sum := 0.0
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


var _twist_hour := -1


func _twist_clock() -> void:
	## Twists change with the local hour and day: recalc when the hour turns.
	_tz_refresh()
	var hw := int(floor(_local_now() / 3600.0))
	if hw != _twist_hour:
		_twist_hour = hw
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


func _tick_jobs() -> void:
	var t := now()
	var cs_old := float(counters.get("clock_seen", 0.0))
	_see_clock(t)
	# A job's clock runs like income: one absence (or a clock set forward)
	# counts for at most the away cap, and a clock set back never makes the
	# wait longer than the job itself. Time the game has already seen (a clock
	# set back, then forward again) never counts twice.
	var seen := float(counters.get("jobs_seen", t))
	var reseen := clampf(cs_old - seen, 0.0, maxf(0.0, t - seen))
	var fresh := maxf(0.0, t - maxf(seen, cs_old))
	var excess := reseen + maxf(0.0, fresh - offline_cap_h() * 3600.0)
	counters["jobs_seen"] = t
	for id in biz.keys():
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
	for id in biz.keys():
		if manager_on(id) and id == "shop" and twist_mode(id) == "gadgets" and restock_left(id) < 4.0 * 3600.0:
			restock(id)
	for id in biz.keys():
		if manager_on(id) and int(biz[id]["units"]) >= capacity(id) and can_expand(id):
			start_expansion(id)


func _managers_away(t0: float, span: float, cash0: float, earned: float) -> Array:
	## a1 M6: what managers did while you were away. Pay came in evenly over
	## the paid time (span seconds from t0), so each expansion starts when the
	## cash then (cash0 plus the pay so far) first covered it, in company
	## order, and runs from that moment; one that would be done by now is
	## finished. Returns [expansions started, cash spent].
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
		if start_expansion(id):
			biz[id]["exp_until"] = float(biz[id]["exp_until"]) - maxf(0.0, t_now - at)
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
	var out: Array = []
	for u in Data.UPGRADES:
		# Head office upgrades have no plain income, so only cheap ones (a
		# tenth of the budget) are bought, first.
		if not has_up(u[0]) and float(u[3]) <= limit * 0.1:
			out.append([0.0, "office", String(u[0]), float(u[3])])
	return out


func _smart_unit_opt(id: String, limit: float, now_inc := -1.0) -> Array:
	## The next unit of this company as a Smart spend option, or [] (full,
	## over the budget, or it adds nothing).
	if not biz.has(id) or int(biz[id]["units"]) >= capacity(id):
		return []
	var p := unit_price(id)
	if p > limit:
		return []
	var gain := unit_gain(id, 1, now_inc)
	return [p / gain, "unit", id, p] if gain > 0.0 else []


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


func spend_smart(frac: float, allow: Dictionary = {}) -> Array:
	## Spends up to frac (0..1) of cash, quickest payback first, on the kinds
	## `allow` switches on (empty: the saved settings). Returns what it bought:
	## [{"text", "spent", "kind", "id"}], grouped (e.g. "Taxi company: 6 units").
	## kind: "biz" (with the company id), "office", "shares", "crypto",
	## "savings", "term", "prop" or "imp" (a property improvement).
	# Smart spend only ever spends cash, never the bank (the owner's rule: to
	# spend savings, withdraw them first). Every other buy works the same way.
	smart_why = ""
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
				elif xk in ["shares", "crypto", "savings", "term"] and lim_o >= 1.0:
					fit.append([x[0], x[1], x[2], lim_o])   # shrinks to the cash left
			opts = fit
		if opts.is_empty():
			if since_full > 0:
				since_full = SMART_FULL   # nothing left from the last ranking: rank afresh once
				continue
			break
		var o: Array = opts[0]
		for x in opts:
			if float(x[0]) < float(o[0]):
				o = x
		var c0 := cash
		var bought := _smart_buy(o)
		if _gm_live < 0.0:
			_gm_live = global_mult()   # a buy's recalc() cleared it
		if bought.is_empty() or not (c0 - cash > 0.0):
			if since_full == 0:
				break   # freshly ranked and the best still failed: stop
			since_full = SMART_FULL
			continue
		buys += 1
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
				if xk in ["shares", "crypto", "savings", "term"] and float(x[3]) > lim2:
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
	_save_soon = true
	var out: Array = []
	for label in order:
		var n := int(got[label][0])
		# Units read "Food trucks: 15 units", "Car dealer: 1 unit" (never "15 Food trucks units").
		var txt := ("%s: %d unit%s" % [label, n, "" if n == 1 else "s"]) if bool(got[label][2]) else String(label)
		out.append({"text": txt, "spent": float(got[label][1]), "kind": String(got[label][3]), "id": String(got[label][4])})
	if not out.is_empty():
		_bump("spend_smart")
		GameLog.info("game", "Spend smart: %d buys" % out.size())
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


func _smart_name(o: Array) -> String:
	## What an option buys, in a word or two ("Laundry", "shares").
	var id := String(o[2])
	match String(o[1]):
		"unit", "expand", "step", "open":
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


func smart_spendable() -> float:
	## What Spend smart can use: cash only (savings must be withdrawn first).
	return maxf(cash, 0.0)


func spend_smart_now() -> Array:
	## The Spend smart button: the saved share of cash on the saved kinds.
	return spend_smart(float(smart_spend.get("frac", 0.5)), smart_spend)


static func smart_summary(got: Array, most := 4) -> String:
	## One short line for the toast, from what was really bought:
	## "Spent £4.2M: 3 companies, shares". At most `most` parts (the last
	## then reads "more"), so it fits a narrow phone.
	var total := 0.0
	var firms := {}
	var seen := {}
	for g in got:
		total += float(g["spent"])
		var k := String(g.get("kind", "biz"))
		if k == "biz":
			firms[String(g.get("id", ""))] = true
		seen[k] = int(seen.get(k, 0)) + 1
	var parts: Array = []
	if not firms.is_empty():
		parts.append("%d compan%s" % [firms.size(), "y" if firms.size() == 1 else "ies"])
	if seen.has("office"):
		parts.append("head office")
	for k in [["shares", "shares"], ["crypto", "crypto"], ["savings", "savings"], ["term", "a term"]]:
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
	return "Spent %s: %s" % [money_short(total), ", ".join(parts)]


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
		var c := float(b["cost"])
		biz[id] = {"name": "", "stage": 1, "units": 1, "exp_until": 0.0, "invested": c, "cond": Data.SERVICE_AT}
		var cap := capacity(id)
		var fill := 0.0
		for k in range(1, cap):
			fill += Data.unit_price(b, k - 1) * _model_price(id)
		biz[id]["units"] = cap
		var inc := biz_income(id)
		biz.erase(id)
		return [[(c + fill) / inc, "open", id, c]] if inc > 0.0 else []
	return []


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


const SMART_GROUP := {"prop": "prop", "imp": "prop", "savings": "bank", "term": "bank", "crypto": "crypto", "shares": "shares", "gpu": "pc", "cool": "pc"}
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
		var room := minf(limit, auto_deposit_room())
		if room >= 1.0:
			out.append([1.0 / Data.BANK_RATE_H, "savings", "", room])
		# Fixed terms pay at the end: hours = days x 24 / the rate. A term
		# blocks a loan, so none while a loan would pay for itself.
		var tl := minf(limit, term_cap_left())
		if tl >= 1.0 and clock_behind_s() <= 60.0 and not (loan_block_reason() == "" and loan_worth_it(loan_limit())):
			for r in Data.TERMS:
				out.append([float(r[0]) * 24.0 / float(r[1]), "term", str(int(r[0])), tl])
	if bool(ok.get("crypto", false)) and limit >= 1.0 and trade_block_reason("coin") == "":   # 1.7: only with Coin Wallet
		var room_h := stake_room_left()   # £ an hour more locks can still earn
		for c in Data.COINS:
			var sr := stake_rate(c[0])
			if sr > 0.0 and price(c[0]) > 0.0 and room_h > 0.0:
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
	for i in range(property_count()):
		out.append_array(_smart_prop_opts(i, limit))
	return out


func _smart_prop_opts(i: int, limit: float) -> Array:
	## One property: buying it, or its improvements once owned.
	var out: Array = []
	if not prop_owned(i):
		var r := rent_quote(i)
		if prop_price(i) <= limit and r > 0.0:
			out.append([prop_price(i) / r, "prop", str(i), prop_price(i)])
		return out
	var imps: Array = props[str(i)]["imps"]
	var base := prop_rent(i)
	for k in range(imps.size()):
		var c := prop_price(i) * float(Data.IMPROVEMENTS[k][1])
		if imps[k] or c > limit:
			continue
		imps[k] = true
		var gain := prop_rent(i) - base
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


func _smart_share(limit: float) -> Array:
	## The share that pays back fastest, with how much to buy: the most (up
	## to the budget) that still pays within 5% of a small buy's payback, so
	## a cap is never bought past.
	var now_d := dividends_per_hour()
	var best: Array = []
	# A small buy, well inside the dividend cap (an hour of the cap's pay).
	var top := maxf(Data.DIV_CAP_FLOOR, Data.DIV_CAP * float(_income_parts.get("biz", 0.0)))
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
		"shares":
			if buy_asset("share", id, amt):
				return ["Shares", "shares", ""]
		"crypto":
			var before := holding(coins, id)
			if buy_asset("coin", id, amt):
				var free := holding(coins, id)
				# Lock only what this press bought, never coins you already held.
				if free > 0.0 and stake(id, (free - before) / free):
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


# ==== deals ================================================================

func tick_deals(dt: float) -> void:
	## Only counts time with the app open, so deals never pile up while away.
	if not deal.is_empty() or biz.is_empty():
		return
	deal_wait -= dt
	if deal_wait <= 0.0:
		deal_wait = randf_range(Data.DEAL_EVERY_MIN[0], Data.DEAL_EVERY_MIN[1]) * 60.0 * (1.0 - Data.UP_DEALS if has_up("deals") else 1.0) * (1.0 - minf(0.5, rb("deals")))
		deal = roll_deal()
		if not deal.is_empty():
			deal_ready.emit(deal)


func roll_deal() -> Dictionary:
	var ids: Array = biz.keys()
	ids.shuffle()
	var id: String = ids[0]
	var name := String(biz[id]["name"])
	var inc := maxf(income_per_hour, 100.0)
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
				"title": "Supplier discount", "text": "%s · next expansion 25%% off" % name,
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
	if biz.has(id):
		match d["kind"]:
			"buyer":
				var lm := int(d.get("model", _leaving_model(id)))
				# Priced again now (units may have changed since the offer):
				# never more than offered.
				var price := minf(float(d["value"]), _deal_price(id, lm))
				var paid := Data.unit_price(Data.business(id), maxi(0, int(biz[id]["units"]) - 2)) * float(Data.MODELS[lm][0])
				if _drop_unit(id, lm):
					biz[id]["invested"] = maxf(0.0, float(biz[id]["invested"]) - paid)
					_pay(price)
					ok = true
			"supplier":
				biz[id]["discount"] = 0.75
				ok = true
			"order":
				if cash >= float(d["value"]):
					cash -= float(d["value"])
					payouts.append({"amount": float(d["value"]) * 1.3, "at": now() + 3600.0, "id": id})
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
	if sun_day != _today():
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
		_guard_strict()   # an older backup can't come back to catch it again
	_bump("suns")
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
	var v := maxf(100.0, income_per_hour * mins / 60.0)
	_pay(v)
	return v


func decline_deal() -> void:
	_save_soon = true   # a money action: save within a second (closing the app can't undo it)
	deal = {}


func _pay_out(all := false) -> void:
	## Pays the order deals that are due (all: every one now, before a rebirth).
	var t := now()
	for i in range(payouts.size() - 1, -1, -1):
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
	biz[id] = {"name": "", "stage": 1, "units": 1, "exp_until": 0.0, "invested": float(b["cost"]), "cond": Data.SERVICE_AT}
	var v := biz_income(id)
	biz.erase(id)
	return v


func unit_price(id: String) -> float:
	## The next unit of the company's chosen model (Budget x0.55, Premium x1.8).
	return Data.unit_price(Data.business(id), int(biz[id]["units"]) - 1) * _model_price(id) if biz.has(id) else 0.0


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
		var p := Data.unit_price(Data.business(id), int(biz[id]["units"]) - 1 + n) * _model_price(id)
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
		total += Data.unit_price(Data.business(id), int(biz[id]["units"]) - 1 + k) * _model_price(id)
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
	return Data.expansion_cost(Data.business(id), int(biz[id]["stage"])) * float(biz[id].get("discount", 1.0))


func twist_slows(id: String) -> bool:
	## a6 #6: an always-on twist (or the night shift) is on: expansions take
	## Data.TWIST_SLOW_EXP times as long.
	return biz.has(id) and (twist_mode(id) in Data.TWIST_STEADY or night_on(id))


func expansion_seconds(id: String) -> float:
	var k := (1.0 - Data.UP_FAST if has_up("fast1") else 1.0) * (1.0 - Data.UP_FAST if has_up("fast2") else 1.0) * (1.0 - minf(0.5, rb("speed")))
	if twist_slows(id):
		k *= Data.TWIST_SLOW_EXP
	return Data.expansion_minutes(Data.business(id), int(biz[id]["stage"])) * 60.0 * k if biz.has(id) else 0.0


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
	biz[id]["exp_until"] = now() + expansion_seconds(id)
	GameLog.info("biz", "Expansion started: %s to stage %d (%s)" % [id, int(biz[id]["stage"]) + 1, clock(expansion_seconds(id))])
	_mark()
	return true


func _finish_expansions() -> void:
	var t := now()
	for id in biz.keys():
		var s: Dictionary = biz[id]
		if float(s["exp_until"]) > 0.0 and t >= float(s["exp_until"]):
			s["exp_until"] = 0.0
			s["stage"] = int(s["stage"]) + 1
			GameLog.info("biz", "Expansion done: %s now stage %d" % [id, s["stage"]])
			_bump("expansions")
			if id == GAMING_ID:
				_bump("gaming_exp")   # tree content: not counted towards the expansion medals
			_task_progress("expand", 1)
			recalc()
			expansion_done.emit(id, int(s["stage"]))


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
	for s in Data.STOCKS:
		if s[0] == sym:
			return s
	return []


func _coin(sym: String) -> Array:
	for c in Data.COINS:
		if c[0] == sym:
			return c
	return []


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


func _stake_scale(extra_sym := "", extra_qty := 0.0) -> float:
	## Staking pays at most STAKE_CAP of hourly income across ALL coins together.
	## extra_qty: as if that many more extra_sym coins were locked (for previews).
	var raw := 0.0
	for c in coins.keys():
		raw += staked(c) * stake_rate(c) * price(c)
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
	return maxf(0.0, after - before)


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
	## Faster chips (the processor): priced from mining now, but never from
	## less than PART_CAP_SHARE of the most mining can pay (E6: bought first
	## with one card it was almost free). Cooling: from what companies make
	## (it raises mining's share of that). Each level dearer.
	var u: Dictionary = Data.MINER_UPS[kind]
	var k := miner_up_level(kind)
	if k >= int(u["max"]):
		return 0.0
	var base := _part_mine_base() if kind == "speed" else float(_income_parts.get("biz", 0.0))
	return maxf(float(u["min"]), base * float(u["hours"])) * pow(float(u["growth"]), k)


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
	return maxf(Data.MINE_CAP_FLOOR, mine_cap() * float(_income_parts.get("biz", 0.0)))


func _part_mine_base() -> float:
	## What the processor and power supply are priced from (E6): mining now,
	## but never less than at the coin's normal speed (M2: a switch to a coin
	## slowed by news, or to Bitcoin just after a halving, made them up to
	## half price). A coin sped up still prices them from its real speed, as
	## before, so nobody pays less than before.
	_coin_neutral = true
	var raw := _mine_raw_value()
	_coin_neutral = false
	return maxf(maxf(raw, _mine_raw_value()), Data.PART_CAP_SHARE * _mine_cap_value())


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
	return maxf(Data.PC_MIN, Data.PC_PRICE_H * reward_income())


func can_buy_pc() -> bool:
	return not pc_owned() and cash >= pc_price() and unlock_open("pc")   # C1: with the first company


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
	if float(a["price_h"]) <= 0.0 and float(a["min_price"]) <= 0.0:
		return 0.0
	return maxf(float(a["min_price"]), float(a["price_h"]) * reward_income())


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
	if cash < p:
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
	var l: Dictionary = Data.NET_LEVELS[n]
	return maxf(float(l["min"]), float(l["price_h"]) * reward_income())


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
	var p: Dictionary = Data.PC_PARTS[id]
	var base := _part_mine_base() if id == "psu" else reward_income()   # E6: the power supply like the processor
	return maxf(float(p["min"]), base * float(p["hours"])) * pow(float(p["growth"]), part_level(id))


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
		return "Edits %d%% faster" % int(round(Data.VID_EDIT_CPU * 100.0))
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
	## Mined coins go to the wallet, or straight to cash with Auto-sell (at
	## the same spread as a sale, booked as crypto profit like one).
	counters["mined_value"] = float(counters.get("mined_value", 0.0)) + got * price(sym)
	if mine_autosell:
		var v := safe_money(got * price(sym) * (1.0 - Data.SELL_SPREAD))
		cash = safe_money(cash + v)
		_bump("crypto_profit", v)
		_bump("mined_sold", v)   # the cash part of mining (the away card: already in what came in)
		_mark()
		return
	if not coins.has(sym):
		coins[sym] = {"qty": 0.0, "cost": 0.0}
	coins[sym]["qty"] = holding(coins, sym) + got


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
		var base := _mine_raw_value() if kind == "speed" else float(_income_parts.get("biz", 0.0))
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
		if c >= 32 and c != 127 and not (c >= 0x200B and c <= 0x200F) and not (c >= 0x2028 and c <= 0x202E) and c != 0xFEFF:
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
	"sb", "vc", "pr_t0", "pr_v", "pr_s", "pr_l", "pr_p", "pr_f", "pr_k", "pr_luck", "pv", "pr_n", "ed", "t_up", "pr_a0"]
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
			o[k] = _fnum(r, k, 1.0 if k in ["vx", "sb"] else 0.0)
		o["views"] = minf(float(o["views"]), float(o["pot"]))
		o["sb"] = clampf(float(o["sb"]), 1.0, float(Data.VID_START_BOOST[0]))
		o["pr_f"] = clampf(float(o["pr_f"]), 0.0, 1.0)
		o["pr_k"] = clampi(int(o["pr_k"]), 0, Data.VID_PROMO.size())
		o["vc"] = clampf(float(o["vc"]), 0.0, Data.VID_VIRAL_MAX)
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
	## After a recording, no backup saved before it may come back into this
	## game, so a score already given can't be taken again (like a trade).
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
		return "Storage full. Edit or upload first"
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
	var s := 1.0 + Data.VID_EDIT_CPU * float(part_level("cpu")) + Data.VID_EDIT_GPU * float(mini(part_level("gpu"), Data.VID_EDIT_GPU_MAX))
	return s * ((1.0 - Data.HOT_SLOW) if pc_hot() else 1.0)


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
			v[k] = 1.0 if k in ["vx", "sb"] else 0.0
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


func upload_preview(id: int, title_i: int, thumb_i: int) -> Dictionary:
	## What an upload with these choices would get, as upload_video fixes it:
	## {views (expected, without a viral hit, with the starter boost), rpm
	## (pay per 1,000 views, paid while the channel has VID_PAY_SUBS_MIN
	## subscribers), paid (it has them now), pay (in all when paid, else 0),
	## trend, soft (both soft limits together, 1 = full: upload_soft and
	## video_rate_soft), sponsor (a deal's pay), viral (the chance), boost
	## (the starter boost, 1 = none), fit (title x thumbnail x pair)}.
	var v := video_by_id(id)
	if v.is_empty():
		return {}
	var lv: Dictionary = Data.VID_LENGTHS[int(v["len"]) - 1]
	var qf := float(v["q"]) / 100.0
	var subs := float(channel.get("subs", 0.0))
	var trend := is_trending(String(v["topic"]))
	var pf := pick_fit(id, title_i, thumb_i)
	var fit := pf * (Data.VID_TREND_X if trend else 1.0)
	var soft := upload_soft()
	# 1.8.1: the starter boost lifts the base views only (not the subscribers'
	# share), so it is the whole boost on a new channel and next to none on a big one.
	var sub_v := maxf(0.0, subs * Data.VID_VIEWS_PER_SUB / (1.0 + subs / Data.VID_SUB_SAT))
	var boost := 1.0 + (starter_boost() - 1.0) * Data.VID_BASE_VIEWS / (Data.VID_BASE_VIEWS + sub_v)
	var views := (Data.VID_BASE_VIEWS + sub_v) * (0.3 + 0.7 * qf * qf) * float(lv["views"]) * fit * soft
	var all := safe_money(Data.VID_PAY_H * reward_income() * float(lv["pay"]) * qf * qf * fit * subs_factor() * soft * video_rate_soft())
	var rpm := all / maxf(1.0, views * boost) * 1000.0   # the boost adds views, not pay
	# An accepted deal it meets: its offer x how good the video is x both soft limits.
	var sp := _sponsor_for(v)
	var sp_pay := 0.0 if sp.is_empty() else safe_money(float(sp["pay"]) * sponsor_fit(int(v["len"]), int(v["q"])) * soft * video_rate_soft())
	return {"views": views * boost, "pay": all if monetised() else 0.0, "rpm": rpm, "paid": monetised(), "trend": trend, "soft": soft * video_rate_soft(),
		"sponsor": sp_pay, "viral": viral_chance(id, title_i, thumb_i), "boost": boost, "fit": pf}


func upload_video(id: int, title_i: int, thumb_i: int) -> bool:
	## Starts the upload (internet speed, one at a time). Views, pay per 1,000
	## views and the viral roll are fixed now (upload_preview shows them).
	## thumb_i is the style (Data.VID_THUMBS), whatever order it was shown in.
	if upload_block_reason(id) != "" or title_i < 0 or title_i > 2 or thumb_i < 0 or thumb_i > 2:
		return false
	var v := video_by_id(id)
	var pre := upload_preview(id, title_i, thumb_i)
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
	v["state"] = "uploading"
	v["title_i"] = title_i
	v["thumb_i"] = thumb_i
	v["title"] = String(title_options(id)[title_i])
	v["trend"] = bool(pre["trend"])
	v["rpm"] = float(pre["rpm"]) * (1.0 + (vx - 1.0) * Data.VID_VIRAL_PAY) / vx   # a viral hit's extra views pay less (Data.VID_VIRAL_PAY)
	v["vx"] = vx
	v["viral"] = vx > 1.0
	v["vc"] = float(pre["viral"])
	v["sb"] = boost
	v["pot"] = float(pre["views"]) * vx
	v["subs_pot"] = float(v["pot"]) * (float(Data.VID_SUB_RATE[0]) + float(Data.VID_SUB_RATE[1]) * qf * qf)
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
	if not monetised():
		return merch_per_hour() + _promo_pay_h()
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


func _tick_videos(dt: float) -> void:
	## Paid time only (called from _accrue).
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
		var paid_on := monetised()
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
			var p := 0.0
			if paid_on:
				p = dv * float(v["rpm"]) / 1000.0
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
	## views (Data.VID_PROMO_MIN), between the floor and h hours of income.
	## No video (id -1): the most it can cost.
	var si := clampi(size, 0, Data.VID_PROMO.size() - 1)
	var p: Dictionary = Data.VID_PROMO[si]
	# The floor grows with the size, so Small < Medium < Big on a small income too (pt3 F).
	var floor_p := Data.VID_PROMO_MIN * float(p["h"]) / float(Data.VID_PROMO[0]["h"])
	var top := maxf(floor_p, float(p["h"]) * reward_income())
	var v := video_by_id(id) if id >= 0 else {}
	if v.is_empty():
		return safe_money(top)
	var worth := float(p["views"]) * _promo_reach(v) * maxf(0.0, float(v.get("rpm", 0.0))) / 1000.0 if monetised() else 0.0
	return safe_money(clampf(worth, floor_p, top))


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
	var pay := safe_money(price * Data.VID_PROMO_PAY) if monetised() else 0.0   # never cut by the share limit (it is your price coming back)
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


func _editor_tick(dt: float) -> bool:
	## Paid time: the wage, then any work waiting. Can't pay: they leave.
	if editor_tier() < 0:
		return false
	var w := editor_wage_h() * dt / 3600.0
	if w > 0.0:
		if cash < w:
			_editor_drop_job(false)
			channel["ed"] = -1
			GameLog.info("video", "The editor left: no cash for the wage")
			return true
		cash -= w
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
	if not swap:
		if kind == "coin":
			_bump("crypto_profit", got - cost)  # losses count too
		_record("best_trade", got - cost)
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
	var got := sell_asset("coin", from, fraction, true)
	if got <= 0.0:
		return 0.0
	var basis := _sold_cost
	if buy_asset("coin", to, got) and coins.has(to):
		# The new coins carry what the old ones cost (mined coins cost
		# nothing), so profit is only booked on a real sale.
		coins[to]["cost"] = maxf(0.0, float(coins[to]["cost"]) - got + basis)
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
	var s := _stock(sym)
	if s.is_empty():
		return 0.0
	var on := minf(float(s[2]), price(sym)) if price(sym) > 0.0 else float(s[2])
	return on * Data.div_yield_day(float(s[3])) / 24.0 * global_mult() * (1.0 + rb("div") + rb("all"))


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
	_sb_live = _share_bonus_parts()
	var v := 0.0
	for sym in shares.keys():
		v += float(shares[sym]["qty"]) * dividend_rate(sym)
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

var _sb_live := {}   # _share_bonus_parts() worked out once while dividends_per_hour runs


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
	var sec := share_sector_bonus()
	var raw := 0.0
	var base := 0.0
	for sym in shares.keys():
		var bq := float(shares[sym]["qty"]) * _div_base(sym)
		base += bq
		raw += bq * (share_hold_bonus(sym) + sec)
	var biz_h := float(_income_parts.get("biz", 0.0))
	var cap := Data.DIV_BONUS_CAP * biz_h
	var scale := minf(1.0, cap / raw) if raw > 0.0 else 1.0
	# 1.4 taper: all dividends together pay at most DIV_CAP of company income
	# (never under DIV_CAP_FLOOR), so reinvesting can't snowball past it.
	var all_div := base + raw * scale
	var top := maxf(Data.DIV_CAP_FLOOR, Data.DIV_CAP * biz_h)
	var total := minf(1.0, top / all_div) if all_div > 0.0 else 1.0
	return {"sector": sec, "scale": scale, "total": total if is_finite(total) else 0.0}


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


func _pay_dividends() -> void:
	## Shares pay once an hour, on the hour, for the shares you hold then.
	## Time away pays the hours missed, up to the away cap.
	var h := int(floor(now() / 3600.0))
	if div_hour < 0 or h < div_hour:
		div_hour = h   # first run, or the clock went back: start counting from now
		return
	if h == div_hour:
		return
	var hours := mini(h - div_hour, int(ceil(offline_cap_h())))
	div_hour = h
	var v := dividends_per_hour() * float(hours)
	if v <= 0.0:
		return
	_earn(v, div_reinvest)   # reinvested: into cash, so it can buy the shares
	counters["dividends_earned"] = float(counters.get("dividends_earned", 0.0)) + v
	if div_reinvest:
		# Each share's dividend buys more of that share (at the usual price).
		for sym in shares.keys():
			var part := float(shares[sym]["qty"]) * dividend_rate(sym) * float(hours)
			if part > 0.0 and cash >= part:
				buy_asset("share", sym, part, false)   # automatic: not an "invest" goal
		_bump("div_reinvested", v)
	if not _in_offline:
		dividends_paid.emit(v)


func _market_tick(minutes := 1) -> void:
	## One market step of `minutes` (1 normally, 60 for fast-forward while away).
	var m := float(minutes)
	var ticks := float(counters.get("market_ticks", 0))
	# News effects fade slowly (half gone in about 20 days) and stay within limits,
	# so prices can't run away over months of play.
	var keep := pow(0.999976, m)
	for k in moods.keys():
		moods[k] = clampf(exp(log(maxf(float(moods[k]), 1e-6)) * keep), 0.2, 5.0)
	# Random moves go into the fair price itself (a random walk), and the
	# price follows it closely. So a dip isn't a promise of a bounce, and
	# buy-low/sell-high on the chart has no built-in edge.
	var follow := 1.0 - pow(0.5, m)
	var lifts := sector_lifts()   # once a tick, one pass (a year of catch-up stays quick)
	for s in Data.STOCKS:
		var sym: String = s[0]
		var vol: float = Data.SECTOR_VOL.get(s[4], 0.006)
		moods[sym] = clampf(float(moods.get(sym, 1.0)) * exp(randfn(0.0, vol * 0.45 * sqrt(m))), 0.2, 5.0)
		var fair := float(s[2]) * exp(Data.STOCK_GROWTH * ticks) * float(moods.get(sym, 1.0)) * float(moods.get(s[4], 1.0)) * float(lifts.get(s[4], 1.0))
		_step(sym, fair, follow, vol * 0.04 * sqrt(m))
	# 1.7 step 3: the crypto mood first (its own random numbers): it may end
	# now, with its sharp move the other way, and it sets this step's swing
	# and tilt. Then meme coins' own jumps.
	var mvol := 1.0
	var m_lift := 0.0   # this step's mood lift and its chance of ending (H1: each coin's tilt is set from them)
	var m_end := 0.0
	if not market_plain:
		var mr := RandomNumberGenerator.new()
		mr.seed = hash([house_seed, int(ticks), "mkt"])
		m_lift = float(Data.MOODS[coin_mood()]["lift"])
		m_end = mood_end_chance(coin_mood(), m)
		_mood_step(m, mr)
		mvol = float(Data.MOODS[coin_mood()]["vol"])
		_meme_jumps(m, mr)
	# Two passes: the shared random numbers are drawn in the same order as
	# ever (a coin's trend, its move, its price noise), then each coin's move
	# is mixed with Bitcoin's in the same minute (Data.COIN_BETA).
	var draws := {}
	for c in Data.COINS:
		var sym: String = c[0]
		# Coins wander in boom and bust phases that change every few hours.
		# 1.4: trends and news scale with the coin's own risk (COIN_RISK_MID is
		# a middling coin), so a low-risk coin really moves less than a wild one.
		if not trends.has(sym) or randf() < m / 180.0:
			trends[sym] = randfn(0.0, 0.0002 * float(c[3]) / Data.COIN_RISK_MID * (1.0 if market_plain else Data.MOOD_TREND))
		draws[sym] = [randfn(0.0, 1.0), randfn(0.0, 1.0)]
	var zb: float = draws["BTC"][0] if draws.has("BTC") else 0.0
	for c in Data.COINS:
		var sym: String = c[0]
		var z: float = draws[sym][0]
		var sd := float(c[3]) * 0.2 * sqrt(m)
		var f_log := float(fair_log.get(sym, log(float(c[2])))) + float(trends[sym]) * m
		if not market_plain:
			var b := coin_beta(sym)
			z = b * zb + sqrt(maxf(0.0, 1.0 - b * b)) * z
			sd *= Data.MOOD_NOISE * mvol * (Data.MEME_CALM if sym in Data.MEME_COINS else 1.0)
			# H1 (1.7): every move is fair in money, not only in log terms.
			# A walk with no drift in log grows in money (by half its
			# variance), and a spread of coins rebalanced every day harvested
			# that at about 3.6% a day. So the walk gives back half its
			# variance, and the mood's tilt is set so that the tilt and the
			# end move cancel in money (the tilt is a little smaller in a Bull
			# run, a little bigger in a Crash). A coin's price is then a fair
			# bet from any moment: its expected value stays flat, its typical
			# path drifts slowly down (as real coins do), and holding or
			# rebalancing coins has no edge beyond luck (market_test).
			f_log += mood_tilt(m_lift, m_end, sym) - 0.5 * sd * sd
		f_log += sd * z
		# No pull back home (1.1): any pull made dips bounce, which the market
		# test caught. Coins wander freely within wide limits (x20 either way).
		# 1.7 H1: no real floor under a coin now: a fair coin drifts down
		# slowly, and a floor would turn into a one-way bet (it can rise, not
		# fall). The only one is far below any save (Data.COIN_FLOOR_LOG), so
		# the numbers stay finite.
		var anchor := log(float(c[2])) + float(coin_shift.get(sym, 0.0))
		fair_log[sym] = clampf(f_log, anchor - 3.0, anchor + 3.0) if market_plain else clampf(f_log, anchor - Data.COIN_FLOOR_LOG, anchor + 3.0)
		coin_shift[sym] = float(coin_shift.get(sym, 0.0)) * pow(0.99995, m)
		var fair := exp(float(fair_log[sym]))
		var p := price(sym)
		if p <= 0.0:
			p = fair
		# 1.7: a coin's price meets its fair price at once. Following it half
		# way each minute left half of every move for the next minute, and
		# buying after a rising minute paid about 0.3% a trade (4% a day).
		# The old market (the robot's SIM_MKT_PLAIN) keeps its follow.
		var cf := follow if market_plain else 1.0
		p *= exp((log(fair) - log(p)) * cf + float(c[3]) * 0.03 * sqrt(m) * float(draws[sym][1]))
		prices[sym] = p
	for k in mine_eff.keys():
		# Mining news wears off over about two days.
		mine_eff[k] = 1.0 + (float(mine_eff[k]) - 1.0) * pow(0.9995, m)
	if randf() < m / Data.NEWS_EVERY_MIN:
		_news_event()
	_market_after()   # 1.7 step 3: all-time highs and price alerts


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


func _step(sym: String, fair: float, pull: float, noise: float) -> void:
	var p := price(sym)
	if p <= 0.0:
		p = fair
	p *= exp((log(fair) - log(p)) * pull + randfn(0.0, noise))
	prices[sym] = p


func _record_prices(minutes: int) -> void:
	## Adds a point to each history. 15-minute steps (catching up) feed the
	## day and week charts directly.
	_heavy_cache.clear()
	var t := int(counters.get("market_ticks", 0))
	for sym in prices.keys():
		_push(price_hist, sym, MARKET_HIST)
		if minutes >= 15 or t % 15 == 0:
			_push(hist_q, sym, HIST_Q)
		if t % 60 == 0:
			_push(hist_h, sym, HIST_H)
		if t % 360 == 0:
			_push(hist_m, sym, HIST_M)
	_bot_watch()   # 1.8: the Bot Trader's safety net after every market step, live or catching up


func _catch_up(quarters: int, end_t: float) -> void:
	## Fast-forwards the market in 15-minute steps without news pop-ups.
	_quiet = true
	for i in quarters:
		# Stay on 15-minute marks so the hourly chart gets every 4th step.
		counters["market_ticks"] = floorf(float(counters.get("market_ticks", 0)) / 15.0) * 15.0 + 15.0
		_tick_t = end_t - float(quarters - 1 - i) * 900.0
		_market_tick(15)
		_record_prices(15)
	_tick_t = -1.0
	_quiet = false


func _push(store: Dictionary, sym: String, cap: int) -> void:
	var h: Array = store.get(sym, [])
	h.append(_sig(prices[sym]))
	while h.size() > cap:
		h.pop_front()
	store[sym] = h


static func sig6(v: float) -> float:
	## Six significant figures, as a number whose JSON text is short.
	if v == 0.0 or not is_finite(v):
		return v
	var d := 5 - int(floor(log(absf(v)) / log(10.0)))
	if d >= 0:
		return String.num(v, mini(d, 15)).to_float()
	var p := pow(10.0, float(-d))
	return roundf(v / p) * p


static func _sig(v: float) -> float:
	## Keeps 5 significant figures so the save file stays small.
	if v <= 0.0:
		return v
	var step := pow(10.0, floor(log(v) / log(10.0)) - 4.0)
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
		_catch_up(HIST_H * 4, now() - 7200.0)
		_quiet = true
		for i in 120:
			_bump("market_ticks")
			_market_tick()
			_record_prices(1)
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


func _mood_step(m: float, rng: RandomNumberGenerator) -> float:
	## One market step of the mood: it may end now, and if it does the coins
	## give the lift back at once. Returns the old tilt for a middling coin
	## (lift x the chance of ending); the market now tilts each coin by
	## mood_tilt() (H1), so on average the tilt and the end cancel in money,
	## whatever the mood shows.
	var id := coin_mood()
	var p_end := mood_end_chance(id, m)
	var lift := float(Data.MOODS[id]["lift"])
	var tilt := lift * p_end
	if rng.randf() >= p_end:
		return tilt
	# It ends: the sharp move the other way, then the next mood.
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
	return tilt


func _meme_jumps(m: float, rng: RandomNumberGenerator) -> void:
	## Meme coins jump on their own now and then, up or down alike (the same
	## size in log terms, so a jump is no tip either way).
	var p := 1.0 - exp(-m * Data.MEME_JUMP_H / 60.0)
	for sym in Data.MEME_COINS:
		if rng.randf() >= p or Data.coin(sym).is_empty():
			continue
		var a := rng.randf_range(Data.MEME_JUMP[0], Data.MEME_JUMP[1])
		var j := a * (1.0 if rng.randf() < 0.5 else -1.0) + log(fair_move(exp(a)))   # H1: fair in money
		fair_log[sym] = float(fair_log.get(sym, log(float(Data.coin(sym)[2])))) + j
		prices[sym] = price(sym) * exp(j)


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
	var d := maxi(0, 2 - int(floor(log(v) / log(10.0))))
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
	return snappedf(v, pow(10.0, floor(log(v) / log(10.0)) - 2.0))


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
	return prop_price(i) * Data.rent_rate(i) * global_mult() * (1.0 + rb("rent") + rb("all")) * run_twist_x("rent") * mega_x("rent")


func prop_rent(i: int) -> float:
	if not prop_owned(i):
		return 0.0
	var extra := 0.0
	var imps: Array = props[str(i)]["imps"]
	for k in range(imps.size()):
		if imps[k]:
			extra += float(Data.IMPROVEMENTS[k][2])
	return prop_price(i) * Data.rent_rate(i) * (1.0 + extra) * (1.0 + property_rent_growth(i)) * global_mult() * (1.0 + rb("rent") + rb("all")) * run_twist_x("rent") * mega_x("rent")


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
	if not prop_owned(i):
		return rent_quote(i) * (1.0 + Data.PROP_RENT_GROW * Data.PROP_GROW_DAYS)
	return prop_rent(i) / (1.0 + property_rent_growth(i)) * (1.0 + Data.PROP_RENT_GROW * Data.PROP_GROW_DAYS)


func prop_payback_h(i: int) -> float:
	## Hours a property's rent takes to earn back its price: today's rent if
	## you own it, else what it would pay the day you buy it.
	var r := prop_rent(i) if prop_owned(i) else rent_quote(i)
	return prop_price(i) / r if r > 0.0 else INF


func prop_value(i: int) -> float:
	if not prop_owned(i):
		return 0.0
	var v := prop_price(i)
	var imps: Array = props[str(i)]["imps"]
	for k in range(imps.size()):
		if imps[k]:
			v += prop_price(i) * float(Data.IMPROVEMENTS[k][1])
	return v * (1.0 + property_value_growth(i))


func buy_property(i: int) -> bool:
	_save_soon = true   # a money action: save within a second (closing the app can't undo it)
	if i < 0 or i >= property_count() or prop_owned(i) or cash < prop_price(i) or not unlock_open("property"):
		return false
	cash -= prop_price(i)
	props[str(i)] = {"imps": [false, false, false, false, false], "held": 0.0}
	GameLog.info("invest", "Bought property %d (%s)" % [i, Data.property(i)[0]])
	_task_progress("invest", 1)
	_guard_trade()
	recalc()
	return true


func improve_property(i: int, k: int) -> bool:
	_save_soon = true   # a money action: save within a second (closing the app can't undo it)
	if not prop_owned(i):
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
	_guard_trade()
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
	var v := 0.0
	for k in props.keys():
		v += prop_rent(int(k))
	return v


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
	for i in range(collection(col)["items"].size()):
		if item_owned(col, i):
			n += 1
	return n


func collection_done(col: String) -> bool:
	return collection_count(col) == collection(col)["items"].size()


func buy_item(col: String, i: int) -> bool:
	if col == "relics" and rb("u_relics") <= 0.0:
		return false
	var p: float = collection(col)["items"][i][1]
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
	recalc()
	return got


# ==== bulk actions ===========================================================

func fill_all() -> int:
	## Buys outlets across all companies, cheapest first, until the money or
	## the space runs out. Returns how many were bought.
	var n := 0
	while n < 1000:
		var best := ""
		var best_p := INF
		for id in biz.keys():
			if int(biz[id]["units"]) < capacity(id) and unit_price(id) < best_p:
				best = id
				best_p = unit_price(id)
		if best == "" or not buy_unit(best, false):
			break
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


func expand_all() -> int:
	var n := 0
	var ids := expandable()
	ids.sort_custom(func(a, b): return expansion_cost(a) < expansion_cost(b))
	for id in ids:
		if start_expansion(id):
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
	## before your hand tires; otherwise it's the wait from income alone.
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


func tap_fresh_s() -> float:
	## How long tapping at that pace lasts before taps tire.
	return Data.TAP_HEAT_MAX / maxf(0.01, Data.TAP_PACE - Data.TAP_HEAT_COOL)


func tapping_beats_income() -> bool:
	## Companies earn less in an hour than TAP_BEATS_S seconds of steady tapping.
	return income_per_hour < tap_pace_per_s() * Data.TAP_BEATS_S


func afford_plan(cost: float) -> Dictionary:
	## {s: seconds until cash covers cost (0 now, INF never), tap: true when that
	## time is tapping at a steady pace (income keeps coming in meanwhile)}.
	var need := cost - cash
	if need <= 0.0:
		return {"s": 0.0, "tap": false}
	if tapping_beats_income():
		var ts := need / (tap_pace_per_s() + maxf(0.0, income_per_hour) / 3600.0)
		if ts <= tap_fresh_s():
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
				target = "achievements"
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
	var best: Array = []
	for o in cand:
		if best.is_empty() or float(o[3]) < float(best[3]):
			best = o
	var wait_s := _afford_s(float(best[3])) if not best.is_empty() else INF
	if not best.is_empty() and float(best[3]) <= cash:
		var tg := "office" if String(best[1]) == "away" else ("business" if String(best[1]) == "open" else String(best[2]))
		return _ns_make("%s · %s" % [_buy_text(best), money_short(float(best[3]))], "ready", tg, float(best[3]))
	# 4. Stuck: the next buy is far off. Offer a cheaper useful step.
	if wait_s > stuck_after_s():
		var h := _hint()
		if not h.is_empty():
			return h
	if not best.is_empty() and wait_s < INF:
		var tg2 := "office" if String(best[1]) == "away" else ("business" if String(best[1]) == "open" else String(best[2]))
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
			open = String(tk["text"])
	if open == "":
		return {}
	return _ns_make("Daily goals %d of %d · %s" % [done, tasks.size(), open], "goal", "goals")


func _hint() -> Dictionary:
	## The cheapest useful step while the next buy is far off ({} if none).
	# Service the biggest worn company you can pay for.
	var sid := ""
	for id in biz.keys():
		var c := service_cost(id)
		if condition(id) < 0.9 and c > 0.0 and c <= cash and (sid == "" or biz_income(id) > biz_income(sid)):
			sid = id
	if sid != "":
		return _ns_make("Service %s: +%d%% · %s" % [String(biz[sid]["name"]), int(round(Data.WELL_KEPT * 100.0)), money_short(service_cost(sid))], "hint", sid, service_cost(sid))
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
	return safe_money(cash + (minf(chips(), night_given()) if night_active() else chips()) + savings() + terms_total() + terms_waiting() + payouts_total() - loan_owed() + business_value() + book_value(shares) + book_value(coins) + bot_value() + props_value() + items_value() + home_value() + mega_value())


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


func income_shown_h() -> float:
	## V2: the income an hour Earn and Stats show: companies, dividends and
	## rent, plus what videos pay an hour now (views and merch; sponsors are
	## one-off). Display only: rewards, caps and loans still use income_per_hour.
	return safe_money(income_per_hour + video_pay_per_hour())


func recalc() -> void:
	# Every company, share and property uses the same global bonus: work it
	# out once here instead of ~60 times (it scans every collection).
	_gm_live = -1.0
	_gm_live = global_mult()
	var b := 0.0
	var plain := 0.0
	for id in biz.keys():
		b += biz_income(id)
		plain += biz_income(id, false)
	_income_parts["biz"] = b   # the share bonus cap reads this company income
	var d := dividends_per_hour()
	var r := rent_per_hour()
	b = safe_money(b)
	d = safe_money(d)
	r = safe_money(r)
	_income_parts = {"biz": b, "div": d, "rent": r, "plain": safe_money(plain)}
	_div_cache.clear()
	income_per_hour = safe_money(b + d + r)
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
		"upgrades": return float(upgrades.size())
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
			var reward := maxf(maxf(500.0, reward_income() * 1.0), medal_floor(a))
			add_reward("ach:" + String(a["id"]), "ach", String(a["title"]), reward)   # waits for a tap
	_nw_check = -1.0
	if got:
		recalc()  # each achievement adds a little to all income


# ==== daily tasks =========================================================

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
	if _can_still_expand():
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
	## Weeks start on Monday (1 Jan 1970 was a Thursday).
	return int(floor((_local_now() / 86400.0 + 3.0) / 7.0))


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
	if _can_still_expand():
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


func _ensure_monthly() -> void:
	var m := _month()
	if not monthly.is_empty() and m <= int(monthly.get("month", -1)):
		return
	var first: Array = []
	var pool: Array = []
	for pk in Data.MONTHLY_POOL:
		var need := String(pk[3])
		if need == "units" and _units_left() < int(pk[2]):
			continue
		if need == "expand" and _stages_left() < int(pk[2]):
			continue
		if String(pk[0]) == "invest" and not _can_invest():
			continue   # 1.7: never ask to invest before there is a way to
		if String(pk[0]) == "days":
			first.append(pk)
		else:
			pool.append(pk)
	pool.shuffle()
	var tasks: Array = []
	for pk in first + pool.slice(0, 2):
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
		var amt := float(w["amount"]) if not w.is_empty() else calendar_money(i)
		out.append({"label": "Rush" if kind == "rush" else money_short(amt), "money": amt, "kind": kind,
			"done": i < box or (i == box and filled), "waiting": not w.is_empty()})
	return {"box": box, "today": filled, "ready": _cal_waiting() > 0, "rewards": out, "week": wk}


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
			if String(r.get("kind", "")) == "ach":
				_earn(v)
			elif String(r.get("kind", "")) == "term":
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
	if v > 0.0:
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
	counters["day_earned"] = float(counters.get("day_earned", 0.0)) + v
	_record("best_day", float(counters["day_earned"]))
	_record("run_best_day", float(counters["day_earned"]))   # this run only (a rebirth sets it to 0)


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


func records() -> Array:
	## [title, value, when (unix, 0 = unknown), kind] for the Records page.
	var c := counters
	var top_biz := 0.0
	for id in biz.keys():
		top_biz = maxf(top_biz, biz_income(id))
	_record("best_company", top_biz)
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
		["Rebirths", float(rebirth.get("count", 0)), 0.0, "count"],
		["Golden suns caught", float(c.get("suns", 0.0)), 0.0, "count"],
	]


func _mark() -> void:
	## Changes are batched and announced at most 10 times a second.
	_div_cache.clear()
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
			_earn(flow * dt / 3600.0)
			_flow_note(flow * dt / 3600.0)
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
			_catch_up(quarters, now() - float(recent) * 60.0)
		var catching_up := recent > 2
		if catching_up:
			_quiet = true
		_save_soon = true   # prices moved: keep them, so a restart can't re-roll them
		for i in recent:
			_bump("market_ticks")
			if catching_up:
				_tick_t = now() - float(recent - 1 - i) * 60.0
			_market_tick()
			_record_prices(1)
		_tick_t = -1.0
		_quiet = false
		recalc()
	_finish_expansions()
	mega_tick()        # C3: a megaproject stage built
	_unlock_step(dt)   # C1: open what has been reached
	_hist_timer += dt
	if _hist_timer >= HISTORY_EVERY_S:
		_hist_timer = 0.0
		_record_history()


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
	if _last_now > 0.0 and tnow < _last_now - 1.0:
		# Clock set back: pull short buffs back too, so they can't run longer.
		var back := _last_now - tnow
		for k in ["frenzy_until", "rush_until", "boost_until", "ibost_until"]:
			if float(get(k)) > tnow:
				set(k, float(get(k)) - back)
	_last_now = tnow
	# The slow tick (D1): income, wear and the rest of advance() run about ten
	# times a second, with every frame's time added up first, so what is paid
	# over time is exactly the same as before.
	_slow_dt += delta
	if _slow_dt >= SLOW_TICK_S:
		_slow_tick()
	# Play time: all open time on a phone; on a PC only while you're active.
	var play := _play_dt(delta)
	tick_deals(play)
	_boost_play_tick(play)
	tick_sun(play)
	auto_tick(play)
	unlock_play(play)   # C1: the rescue rule and the New line count play time
	if was_boosting != ibost_active():
		recalc()
	_check_timer += delta
	if _check_timer >= 1.0:
		# Stats: time played and the best income seen (only while the app is open).
		counters["play_s"] = float(counters.get("play_s", 0.0)) + _check_timer
		_record("best_income", income_per_hour)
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
		var rush_v := (income_per_hour - float(_income_parts.get("div", 0.0))) * d / 3600.0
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
				Engine.max_fps = 5
		NOTIFICATION_APPLICATION_FOCUS_IN:
			if desktop:
				# In front again (a click or key that did it comes back from
				# away; focus alone doesn't: a window closing elsewhere can
				# hand it back with nobody there).
				_desk_focus = true
				return
			Engine.max_fps = 60
		NOTIFICATION_APPLICATION_RESUMED:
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
	## PC goes away. Keep running when idle: the away cap for all three (the
	## live minutes then use up the cap, so the pay is the same).
	if desk_stay_on:
		var cap := offline_cap_h() * 3600.0
		return [cap, cap, cap]
	return [Data.DESK_IDLE_S, Data.DESK_MOVE_ONLY_S, Data.DESK_BLUR_S]


func _desk_tick() -> bool:
	## Each frame on a PC: true while away (the frame then does nothing).
	if not desktop:
		return false
	if desk_away():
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
	_desk_away_at = at if at > 0.0 else now()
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
	## taps a second, tired hands, the boost, Frenzy and crits.
	if not key_tap_ok(event):
		return 0.0
	return tap(combo_bonus)


static func key_tap_ok(event: InputEvent) -> bool:
	## True for a key event that may tap (a fresh press, not a repeat). The
	## screen counts its combo only when this is true.
	return event is InputEventKey and event.is_pressed() and not event.is_echo()


func apply_offline(seconds: float, since_input := 0.0) -> void:
	## Income is capped at 8 hours; timers and markets run for real.
	## since_input (desktop only): seconds of this absence already paid live
	## before the game went away (from the last input). They count towards the
	## cap and the time shown, so a PC left open never earns more than a
	## phone closed at the last touch. 0 on a phone.
	var s := maxf(0.0, seconds)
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
	var before := cash
	var ib_part := 0.0
	if ibost_until > 0.0:
		var start := now() - s
		ib_part = clampf(ibost_until - start, 0.0, capped)
	# Work out income without the x2 boost, then add the boosted hours back.
	var keep_ib := ibost_until
	ibost_until = 0.0
	recalc()
	var base := income_per_hour
	var biz_base := business_per_hour()
	# 1.3: time-window twists (weekend, lunch, night) pay by when the time
	# away happened, not by the rate at the moment you come back.
	var t_left := now() - s
	for id in biz.keys():
		var cur := twist_mult(id)
		if cur > 0.0:
			base += biz_income(id) * (twist_avg(id, t_left, t_left + capped) / cur - 1.0)
	var hp := house_pay(GAMING_ID)
	if biz.has(GAMING_ID) and hp > 0.0:
		base += biz_income(GAMING_ID) * (house_avg(t_left, capped) / hp - 1.0)   # visitors move while away
	ibost_until = keep_ib
	var gained := (base - dividends_per_hour()) * capped / 3600.0 + biz_base * ib_part / 3600.0   # dividends: paid by the hour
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
	var owed0 := loan_owed()
	var banked0 := float(counters.get("auto_deposited", 0.0))
	var vid0 := video_earned()
	# Auto deposit: pay earned while away goes to the bank only after the
	# away interest, so it never earns for the hours before it came in.
	var held := _hold_bank
	_hold_bank = true
	_in_offline = true
	_bot_park_at = now() - s + capped if s > capped + 60.0 else -1.0   # 1.8: past the away cap the Bot Trader waits in cash
	advance(s, false)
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
	var repaid := maxf(0.0, owed0 - loan_owed())
	var banked := float(counters.get("auto_deposited", 0.0)) - banked0
	# a1 M6: managers start expansions during the time away, at the moment
	# the away pay would have covered each one, not only once you are back.
	var mgr: Array = _managers_away(now() - s, capped, before, maxf(0.0, cash - before + repaid))
	var started := int(mgr[0])
	away_earned = maxf(0.0, cash - before + repaid + banked + float(mgr[1]))
	away_seconds = s + pre
	away_notes = []
	var done := int(counters.get("expansions", 0)) - exp0
	if done > 0:
		away_notes.append("%d expansion%s done" % [done, "" if done == 1 else "s"])
	if pay0 > payouts.size():
		away_notes.append("Quick deals paid")
	var div_got := float(counters.get("dividends_earned", 0.0)) - div0
	if div_got >= 0.01:
		away_notes.append("Dividends paid %s" % money_short(div_got))
	var mined := float(counters.get("mined_value", 0.0)) - mined0
	if mined >= 1.0:
		away_notes.append("Mined %s of crypto" % money_short(mined))
	var lock_got := float(counters.get("stake_earned", 0.0)) - staked0
	if lock_got >= 1.0:
		away_notes.append("Locked coins earned %s" % money_short(lock_got))
	var vid_got := video_earned() - vid0
	if vid_got >= 1.0:
		away_notes.append("Videos earned %s" % money_short(vid_got))
	if s + pre > offline_cap_h() * 3600.0:
		away_notes.append("Capped at %s" % _hours_text(offline_cap_h()))
	var pay_amt1 := 0.0
	for po in payouts:
		pay_amt1 += float(po.get("amount", 0.0))
	away_parts = {"income": gained, "dividends": div_got, "mined": mined, "staking": lock_got,
		"interest": float(counters.get("interest_earned", 0.0)) - int0, "deals": maxf(0.0, pay_amt0 - pay_amt1),
		"loan_repaid": repaid, "banked": banked, "expansions": done, "mined_sold": float(counters.get("mined_sold", 0.0)) - sold0, "away_h": (s + pre) / 3600.0, "cap_h": offline_cap_h(),
		"capped_h": maxf(0.0, (s + pre) / 3600.0 - offline_cap_h())}
	if started > 0:
		away_notes.append("Managers started %d expansion%s" % [started, "" if started == 1 else "s"])
	away_parts["managers_started"] = started
	away_parts["videos"] = vid_got   # 1.7: views pay, sponsors and merch (inside away_earned)
	away_unseen = s + pre >= 600.0 and (away_earned >= 1.0 or not rewards.is_empty())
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
	_ensure_daily()
	_ensure_weekly()
	_check_achievements()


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
	return biggest * (1.0 + Data.LOAN_FEE)


func loan_owed() -> float:
	var l := loan()
	return 0.0 if l.is_empty() else float(l["payment"]) * float(l["left"])


func take_loan(amount: float) -> bool:
	## One loan at a time; paid back in set payments, the first after 8 h
	## (Data.LOAN_EVERY_H; a loan taken before 1.4 keeps its 4 h).
	if not is_finite(amount) or loan_block_reason() != "" or amount < 1.0 or amount > loan_limit() + 0.01:
		return false
	var total := amount * (1.0 + Data.LOAN_FEE)
	bank["loan"] = {"amount": amount, "payment": total / float(Data.LOAN_PAYMENTS),
		"left": Data.LOAN_PAYMENTS, "next": now() + Data.LOAN_EVERY_H * 3600.0,
		"payments": Data.LOAN_PAYMENTS, "every_h": Data.LOAN_EVERY_H}   # 1.4: kept, so a rule change never alters a running loan
	cash += amount
	_bump("loans")
	GameLog.info("bank", "Loan %s, %d payments of %s" % [money(amount), Data.LOAN_PAYMENTS, money(total / float(Data.LOAN_PAYMENTS))])
	recalc()
	save_game()
	return true


func loan_payments() -> int:
	## Payments in all for the running loan (or a new one): a loan taken before
	## 1.4 keeps its 5 payments.
	var l := loan()
	return int(l.get("payments", 5)) if not l.is_empty() else Data.LOAN_PAYMENTS


func loan_every_h() -> float:
	## Hours between payments for the running loan (or a new one): a loan
	## taken before 1.4 keeps its 4 hours.
	var l := loan()
	return float(l.get("every_h", 4.0)) if not l.is_empty() else Data.LOAN_EVERY_H


func loan_length_h() -> float:
	## Hours from taking a loan to its last payment.
	return Data.LOAN_PAYMENTS * Data.LOAN_EVERY_H


func loan_total(amount: float) -> float:
	## What a loan of `amount` costs in all (the fee included).
	return maxf(0.0, amount) * (1.0 + Data.LOAN_FEE)


func loan_block_reason() -> String:
	## "" when a loan can be taken now, else why not, in plain words.
	if not unlock_open("bank"):
		return unlock_block("bank")   # C1
	if not loan().is_empty():
		return "You have a loan"
	if not (bank.get("terms", []) as Array).is_empty():
		return "Not during a fixed term"   # borrow or save, never both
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


func loan_payback_days(amount: float) -> float:
	## Days until what a loan of `amount` buys (at the best company buy's
	## payback) has earned back everything you repay, fee included. INF when
	## there is nothing to buy.
	if not (amount > 0.0):
		return INF
	return best_buy_payback_h() * (1.0 + Data.LOAN_FEE) / 24.0


func loan_worth_it(amount: float) -> bool:
	## True when a loan spent on the best company buy pays for itself before
	## the last payment is due.
	return loan_payback_days(amount) * 24.0 <= loan_length_h()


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


func loan_quote(amount: float) -> Dictionary:
	## A new loan of `amount`: {payment: each payment, count: payments,
	## every_h: hours between them, total: all you repay}.
	var total := loan_total(amount)
	return {"payment": total / float(Data.LOAN_PAYMENTS), "count": Data.LOAN_PAYMENTS,
		"every_h": Data.LOAN_EVERY_H, "total": total}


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
	## Pay off everything left now (no discount).
	var owed := loan_owed()
	if owed <= 0.0 or cash < owed:
		return false
	cash -= owed
	bank["loan"] = {}
	recalc()
	save_game()
	return true


func _bank_tick(dt: float) -> void:
	## Interest into savings, and loan payments when they fall due (cash may
	## go into the minus; income then pays that off first).
	_tick_terms()
	if savings() > 0.0 and dt > 0.0:
		var got := savings_per_hour() * dt / 3600.0
		bank["saved"] = savings() + got
		counters["interest_earned"] = float(counters.get("interest_earned", 0.0)) + got
	var l := loan()
	while not l.is_empty() and now() >= float(l["next"]):
		cash -= float(l["payment"])
		l["left"] = int(l["left"]) - 1
		l["next"] = float(l["next"]) + loan_every_h() * 3600.0
		GameLog.info("bank", "Loan payment %s, %d left" % [money(float(l["payment"])), int(l["left"])])
		if int(l["left"]) <= 0:
			bank["loan"] = {}
			l = {}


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
		out.append({"index": i, "amount": float(d["amount"]), "days": int(d["days"]), "rate": float(d["rate"]),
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
		counters["clock_pulls"] = float(int(counters.get("clock_pulls", 0.0)) + 1)
		counters["clock_pull_day"] = float(counters.get("days_played", 0.0))
		cs = t + Data.CLOCK_TRUST_S
		_days_to_today(t)
	counters["clock_seen"] = cs


func _clock_pull_ok() -> bool:
	if int(counters.get("clock_pulls", 0.0)) < 1:
		return true
	return float(counters.get("days_played", 0.0)) - float(counters.get("clock_pull_day", 0.0)) >= Data.CLOCK_PULL_DAYS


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
		for sym in shares.keys():
			shares[sym]["held"] = minf(sh_max, _held_s(shares[sym], Data.SHARE_HOLD_DAYS) + dt)
		var pr_max := Data.PROP_GROW_DAYS * 86400.0
		for k in props.keys():
			props[k]["held"] = minf(pr_max, _held_s(props[k], Data.PROP_GROW_DAYS) + dt)
	## Dividends earned so far, staking rewards and mining (both paid in coins).
	for sym in ([mine_target] if mine_target != "" else []):
		var got := mine_per_hour(sym) * dt / 3600.0
		if got > 0.0:
			_mine_pay(sym, got)
	if dt > 0.0:
		_tick_installs(dt)   # 1.7: downloads move on paid time only
		_tick_videos(dt)     # 1.7 step 2: edits, uploads, views and sponsors too
		_tick_halving(dt)    # 1.7 step 3: the Bitcoin halving counts paid time
	for sym in coins.keys():
		var st := staked(sym)
		if st > 0.0:
			var gain := st * stake_rate(sym) * _stake_scale() * dt / 3600.0
			coins[sym]["staked"] = st + gain
			counters["stake_earned"] = float(counters.get("stake_earned", 0.0)) + gain * price(sym)
	_bot_tick(dt)   # 1.8: the Bot Trader's edge and trades run on paid time only


func _record_history() -> void:
	_heavy_cache.clear()
	# p2 S5: whole seconds and six figures (the chart can't show more), so
	# the save stays small.
	history.append([int(round(now())), sig6(net_worth()), sig6(income_per_hour)])   # income for the Stats chart (1.2)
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
	## A bot's price (the next one by default; 0 past Quant): hours of base
	## income, never under its floor, so better bots stay a later goal.
	var t := bot_tier() + 1 if tier < 0 else tier
	if t < 1 or t > Data.BOTS.size():
		return 0.0
	var b: Dictionary = Data.BOTS[t - 1]
	return maxf(float(b["min"]), float(b["price_h"]) * reward_income())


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
	var u: Dictionary = Data.BOT_UPS[k]
	return maxf(float(u["min"]), float(u["price_h"]) * reward_income()) * pow(float(u["growth"]), bot_up_level(k))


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
	bot["day_v"] = maxf(0.0, float(bot["day_v"]) - got)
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
	if u.is_empty() or not bool(u["chip"]) or _unlock_in_use(id):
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


# ==== the town map (1.8) ===================================================
# The map is a way to look at the companies, never a source of money: pins
# are read from the same numbers Choose a company and the company page use,
# and buying from a pin calls open_business, buy_unit or start_expansion
# directly. Game keeps only the map's own seed (where pins sit and how the
# made-up town looks), the player's choice and which made-up town. The area
# itself lives in MapStore's own file, never in the save or a backup code.

const MAP_MODES := ["", "real", "made"]   # not chosen yet, the player's area, the made-up town
const MAP_FILTERS := ["all", "owned", "buyable", "locked"]


static func map_default() -> Dictionary:
	## seed: places pins and draws the made-up town (never money); mode: one
	## of MAP_MODES; town: which made-up town (New made-up town adds 1).
	return {"seed": 0, "mode": "", "town": 0}


static func map_new_seed() -> int:
	## A fresh seed for a new game or a reset. Its own generator: the shared
	## random numbers (markets, taps, news) are never touched, so the pacing
	## robot plays exactly as before.
	var r := RandomNumberGenerator.new()
	r.randomize()
	return maxi(1, r.randi() & 0x7fffffff)


static func _map_seed_for(hs: int) -> int:
	## The seed an older save gets from its Casino seed: the same save
	## (or backup code) always gets the same town.
	return maxi(1, hash("map:%d" % hs) & 0x7fffffff)


static func _map_seed_from(d: Dictionary) -> int:
	## _map_seed_for a saved dictionary's house_seed (or the one its start
	## time gives, as load_game works it out).
	var hs := int(d["house_seed"]) if _num(d.get("house_seed")) and is_finite(float(d["house_seed"])) else 0
	if hs <= 0:
		var st = d.get("started_at", 0.0)
		hs = _house_seed_for(float(st) if _num(st) and is_finite(float(st)) else 0.0)
	return _map_seed_for(hs)


static func map_clean(v, hs: int) -> Dictionary:
	## The saved map, rebuilt from its three keys only (anything else, such
	## as a place someone typed in, is dropped): whole numbers, a known mode.
	var m: Dictionary = v if typeof(v) == TYPE_DICTIONARY else {}
	var out := map_default()
	var sd = m.get("seed")
	out["seed"] = int(sd) if _num(sd) and is_finite(float(sd)) and float(sd) >= 1.0 and float(sd) <= 2147483647.0 else _map_seed_for(hs)
	var md = m.get("mode")
	out["mode"] = String(md) if typeof(md) == TYPE_STRING and String(md) in MAP_MODES else ""
	var tw = m.get("town")
	out["town"] = clampi(int(tw), 0, 1000000) if _num(tw) and is_finite(float(tw)) else 0
	return out


func map_mode() -> String:
	return String(map.get("mode", ""))


func map_seed() -> int:
	return int(map.get("seed", 0))


func map_town() -> int:
	return int(map.get("town", 0))


func map_set_mode(m: String) -> void:
	## "real" (the player's area), "made" (the made-up town) or "" (Forget).
	if not m in MAP_MODES or m == map_mode():
		return
	map["mode"] = m
	_mark()


func map_new_town() -> void:
	## New made-up town: another look, the same companies and prices.
	map["town"] = mini(map_town() + 1, 1000000)
	_mark()


func map_pins() -> Array:
	## One pin per company in businesses() (17, plus the Casino and the
	## Frontier companies when open), in that order. Never depends on the
	## area, the mode or the town: {id, kind, name, state, cost, units, stage, per_h}.
	var out: Array = []
	for b in businesses():
		out.append(map_pin(String(b["id"])))
	return out


func map_pin(id: String) -> Dictionary:
	## state: "owned", "buyable" (cash covers the Data cost, the test Choose a
	## company uses) or "locked". name: the company's own when owned, else the
	## first name Choose a company offers (what open_business is given). cost:
	## the Data cost to open, or the next step's price (BusinessPage.next_buy,
	## the one source the company page uses). per_h: what it pays, or what
	## its first unit would pay.
	var b := Data.business(id)
	if b.is_empty():
		return {}
	var owned := owns(id)
	var s: Dictionary = biz.get(id, {})
	var cost := float(BusinessPage.next_buy(id)["cost"]) if owned else float(b["cost"])
	return {
		"id": id, "kind": String(b["kind"]),
		"name": String(s.get("name", "")) if owned else String((b["names"] as Array)[0]),
		"state": "owned" if owned else ("buyable" if cash >= float(b["cost"]) else "locked"),
		"cost": cost,
		"units": int(s.get("units", 0)), "stage": int(s.get("stage", 0)),
		"per_h": biz_income(id) if owned else open_income_preview(id),
	}


func map_pin_matches(id: String, f: String) -> bool:
	## The chips: "all", "owned", "buyable" or "locked" (as map_pin's state).
	if f == "all":
		return true
	if not f in MAP_FILTERS:
		return false
	var b := Data.business(id)
	if b.is_empty():
		return false
	if owns(id):
		return f == "owned"
	return f == ("buyable" if cash >= float(b["cost"]) else "locked")


func map_count(f: String) -> int:
	var n := 0
	for b in businesses():
		if map_pin_matches(String(b["id"]), f):
			n += 1
	return n


# ==== saving ==============================================================

func to_dict() -> Dictionary:
	_note_live_idle()
	var at := _desk_away_at if _desk_away_at > 0.0 else now()
	if sim_time < 0.0:
		_dict_at = maxf(_dict_at, at)
	return {
		"version": SAVE_VERSION, "saved_at": at,
		"cash": cash, "total_earned": total_earned, "level": level, "taps": taps,
		"boost_until": boost_until, "boost_ready_at": boost_ready_at, "boosts_used": boosts_used,
		"ibost_until": ibost_until, "ibost_ready_at": ibost_ready_at,
		"biz": biz, "shares": shares, "coins": coins, "prices": prices, "price_hist": price_hist,
		"hist_q": hist_q, "hist_h": hist_h, "hist_m": hist_m, "market": market, "moods": moods, "coin_shift": coin_shift, "trends": trends, "fair_log": fair_log, "news": news,
		"props": props, "items": items, "mergers": mergers, "synergies": synergies, "miners": miners, "mine_target": mine_target, "upgrades": upgrades, "away_lv": away_lv, "auto_level": auto_level, "bank": bank, "rewards": rewards, "rebirth": rebirth, "casino": casino, "mine_eff": mine_eff, "achieved": achieved, "home": home,
		"counters": counters, "daily": daily, "weekly": weekly, "season": season, "history": history,
		"calendar": calendar, "monthly": monthly, "visits": visits,
		"deal_wait": deal_wait, "div_hour": div_hour, "payouts": payouts, "deal": deal,
		"ui": ui, "streak": streak, "streak_day": streak_day,
		"sun_wait": sun_wait, "sun_day": sun_day, "sun_count": sun_count,
		"vibrate": vibrate, "reduce_motion": reduce_motion, "started_at": started_at,
		"div_reinvest": div_reinvest, "auto_deposit": auto_deposit, "house_seed": house_seed, "smart_spend": smart_spend,
		"pc": _pc_saved(), "mine_autosell": mine_autosell,
		"bot": bot, "pip": pip.duplicate(), "unlocks": unlocks.duplicate(true), "mega": mega.duplicate(true),
		"recordings": recordings, "videos": _vids_saved(), "channel": channel, "map": map.duplicate(),
		"sol_version": _app_version(), "rbp_x": rbp_x,
	}


# The five big keys (price and net-worth history, news) are most of the save
# (about 210 of 225 KB late on) and of the time to write it (about 13 of 15 ms):
# their JSON is kept and reused until they change, so a save after a casino
# bet costs about a millisecond instead of a frame and a half. A key's text
# is rebuilt when it is marked stale (each place that changes it clears the
# cache) or when its cheap fingerprint (sizes and newest entries) changes.
const HEAVY_KEYS := ["price_hist", "hist_q", "hist_h", "hist_m", "history", "news"]
var _heavy_cache := {}   # key -> [fingerprint, json text]


func _heavy_sig(v) -> int:
	var parts: Array = []
	if typeof(v) == TYPE_DICTIONARY:
		parts.append(v.size())
		for k in v.keys():
			var a = v[k]
			if typeof(a) == TYPE_ARRAY:
				parts.append([k, a.size(), a.back() if not a.is_empty() else null, a.front() if not a.is_empty() else null])
			else:
				parts.append([k, a])
	elif typeof(v) == TYPE_ARRAY:
		parts = [v.size(), v.back() if not v.is_empty() else null, v.front() if not v.is_empty() else null]
	return hash(parts)


func save_json() -> String:
	## The whole save as JSON text: the light fields fresh, the big ones from
	## the cache. Parses to exactly what to_dict() holds.
	var d := to_dict()
	var tail := ""
	for k in HEAVY_KEYS:
		var v = d[k]
		d.erase(k)
		var sig := _heavy_sig(v)
		var c: Array = _heavy_cache.get(k, [])
		if c.is_empty() or int(c[0]) != sig:
			c = [sig, _json_finite(v)]
			_heavy_cache[k] = c
		tail += ",\"%s\":%s" % [k, String(c[1])]
	var light := _json_finite(d)
	return light.substr(0, light.length() - 1) + tail + "}"


static var _bad_num := RegEx.create_from_string("[:\\[,]-?(inf|nan)[,\\]}]")


static func _json_finite(v) -> String:
	## JSON text with no inf or NaN in it (they aren't JSON, and a file with
	## them fails to load). The cheap text check almost always passes; only
	## then is the data copied and cleaned.
	var t := JSON.stringify(v)
	if _bad_num.search(t) != null:
		t = JSON.stringify(_finite(v))
	return t


static func _finite(v):
	## Saves never hold inf or NaN (they aren't JSON, and a file with them
	## fails to load): NaN becomes 0, inf the largest money figure (1.4).
	match typeof(v):
		TYPE_FLOAT:
			return safe_money(v)
		TYPE_DICTIONARY:
			var o := {}
			for k in v.keys():
				o[k] = _finite(v[k])
			return o
		TYPE_ARRAY:
			var a: Array = []
			for x in v:
				a.append(_finite(x))
			return a
	return v


# Save safety: what went wrong is said once, in a few words, never as a
# pop-up during play (main.gd shows it as a toast).
signal save_trouble(text: String)
var load_notice := ""        # set by load_game when the save had a problem; main shows it once
var save_blocked := false    # the save on disk was made by a newer Sol (or didn't load whole): never overwrite it
var save_held := ""          # 1.8: why saves are blocked: "newer" (a newer Sol's save) or "damaged" (it didn't load whole)
var save_newer := ""         # 1.8: the newer Sol's version ("1.9.0") when its save says, else ""
var sol_version := ""        # 1.8: the Sol that wrote the loaded save (saved as sol_version)
var _load_whole := false     # 1.8: load_game read every field (S2); false when it stopped part-way
var save_failing := false    # the last write failed (full disk); cleared by the next good one
var _main_good := false      # the main file loaded well or was written this session
var _last_sig := 0
var _last_save_ms := -100000


func save_game() -> void:
	if sim_time >= 0.0 or save_blocked or not _load_whole:
		return   # 1.8: never over a newer save, or a game that didn't load whole
	counters["worth_saved"] = net_worth()   # pt4: the Saves page reads it (history can be hours old)
	var text := save_json()
	# Going to the background sends two notices (focus out, then paused) and
	# a quit is heard twice: the same save a moment later is skipped.
	var sig := _save_sig(text)
	var ms := Time.get_ticks_msec()
	if not (sig == _last_sig and ms - _last_save_ms < 1000 and not save_failing and FileAccess.file_exists(SAVE_PATH)):
		if not _write_save(text):
			return
		_last_sig = sig
		_last_save_ms = ms
	_dirty = false
	_guard_note()
	write_widget()
	_ring_daily()          # 1.8: a game left running for days keeps a copy a day
	_auto_backup_tick()    # 1.8 PC: the backup file, every AUTO_BK_EVERY_S


static func _save_sig(text: String) -> int:
	## The save's fingerprint without its time stamp.
	var i := text.find("\"saved_at\":")
	var j := text.find(",", i)
	return hash(text.substr(0, i) + text.substr(j)) if i >= 0 and j > i else hash(text)


func _write_save(text: String) -> bool:
	## The one way a save reaches the disk (autosaves and backup restores).
	## The text goes to .tmp and is read back; only then does the old main
	## become .bak (never a main that failed to load: .bak keeps the last good
	## one) and .tmp the main. If any step fails, main and .bak stay as they
	## were, the game stays unsaved (so it tries again) and the player is told.
	var why := _write_tmp(text)
	if why == "":
		why = _swap_in()
	if why != "":
		GameLog.error("save", "Save failed: %s" % why)
		_dirty = true
		if not save_failing:
			save_failing = true
			save_trouble.emit("Can't save. Free some space.")
		return false
	if save_failing:
		GameLog.info("save", "Saving works again")
	save_failing = false
	_main_good = true
	return true


func _write_tmp(text: String) -> String:
	# A save is one JSON object holding the version and cash. Text of any
	# other shape (a broken build's half-made save) never reaches the disk.
	var t := text.strip_edges()
	if not t.begins_with("{") or not t.ends_with("}") or not t.contains("\"version\":") or not t.contains("\"cash\":"):
		return "the save text is damaged"
	var f := FileAccess.open(SAVE_TMP, FileAccess.WRITE)
	if f == null:
		return "can't open the file (error %d)" % FileAccess.get_open_error()
	var ok := f.store_string(text)
	f.flush()
	var err := f.get_error()
	f.close()
	if not ok or err != OK:
		return "write error %d" % err
	var back := FileAccess.get_file_as_string(SAVE_TMP)
	if back != text:
		# Same data in other bytes (odd text in a name) is fine; a short or
		# broken file is not.
		var d = JSON.parse_string(back)
		if typeof(d) != TYPE_DICTIONARY or not d.has("version") or not d.has("cash"):
			return "the file read back is damaged"
	return ""


func _swap_in() -> String:
	var tmp := ProjectSettings.globalize_path(SAVE_TMP)
	var main := ProjectSettings.globalize_path(SAVE_PATH)
	var bak := ProjectSettings.globalize_path(SAVE_BAK)
	var moved := false
	if FileAccess.file_exists(SAVE_PATH):
		if _main_good:
			if FileAccess.file_exists(SAVE_BAK):
				DirAccess.remove_absolute(bak)
			if DirAccess.rename_absolute(main, bak) != OK:
				return "can't keep the old save as .bak"
			moved = true
		else:
			# A main that never loaded this session (damaged, or a fresh game
			# after a lost save): .bak keeps the last good save, and the bad
			# one was copied aside by load_game.
			DirAccess.remove_absolute(main)
	if DirAccess.rename_absolute(tmp, main) != OK or not FileAccess.file_exists(SAVE_PATH):
		if moved and not FileAccess.file_exists(SAVE_PATH):
			DirAccess.rename_absolute(bak, main)
		return "can't move the new save in"
	return ""


# ---- home screen widget ------------------------------------------------------
# The Android widget (game/android_src/) can't run the game, so each save leaves
# it a tiny file of ready-made text: income an hour, short and full. Not a save
# field: nothing loads it back, and a missing file just shows "Open Sol".

const WIDGET_PATH := "user://widget.json"
var _widget_ping_s := -1.0e9


func away_rate() -> float:
	## What an hour away pays now (apply_offline): income without the short
	## x2 boost, with the companies' condition and twists.
	return maxf(0.0, income_per_hour - (business_per_hour() * 0.5 if ibost_active() else 0.0))


func widget_data() -> Dictionary:
	var inc := away_rate()
	var short := CUR + "%d" % int(round(inc)) if inc < 999.5 else _short(inc, 2)
	return {"rate": money_short(inc), "rate_short": short, "at": int(now())}


func write_widget(ping_now := false) -> void:
	var f := FileAccess.open(WIDGET_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(widget_data()))
	f.close()
	# Ask the widget to redraw (Android only), at most once a minute or when
	# the app goes to the background.
	var t := Time.get_ticks_msec() / 1000.0
	if ping_now or t - _widget_ping_s >= 60.0:
		_widget_ping_s = t
		_ping_widget()


func _ping_widget() -> void:
	if not OS.has_feature("android"):
		return
	var cls = JavaClassWrapper.wrap("com.redsunholdings.game.widget.SolWidget")
	if cls == null:
		GameLog.info("widget", "Widget class not found")
		return
	cls.refresh()


func _guard_load() -> void:
	if _guard.is_empty() and FileAccess.file_exists(GUARD_PATH):
		var g = JSON.parse_string(FileAccess.get_file_as_string(GUARD_PATH))
		_guard = g if typeof(g) == TYPE_DICTIONARY else {}


func _guard_tick() -> float:
	## pt3 D, G: this game's time for the restore guard on this device. It
	## never goes back, so a clock set back can't make a bet look older than
	## a backup made before it, and each mark or code is a little later
	## than the one before (a code made after a bet always counts as after,
	## even while the clock is behind). The largest of the clock, the latest
	## time the game has seen and the guard's own last mark (never behind the
	## newest save time noted); kept as "<id>@".
	_guard_load()
	var gk := str(int(started_at))
	var t := maxf(_guard_clock(), float(_guard.get(gk + "@", 0.0)) + GUARD_STEP_S)
	if sim_time < 0.0:
		_guard[gk + "@"] = t   # (a simulated clock never moves the device's)
	return t


func _guard_clock() -> float:
	## The guard's time now: the largest of the clock, the last save time,
	## the latest time the game has seen and its last mark, and (pt3 G)
	## while the clock is behind, still running on with real time played
	## (so the 10-minute "older than this game" rule keeps working then).
	var gk := str(int(started_at))
	var t := maxf(maxf(now(), _dict_at), maxf(float(counters.get("clock_seen", 0.0)), float(_guard.get(gk + "@", 0.0))))
	if sim_time >= 0.0:
		return t
	var up := Time.get_ticks_msec() / 1000.0
	if _gc_up > -1.0e11:
		t = maxf(t, _gc_at + (up - _gc_up))
	_gc_up = up
	_gc_at = t
	return t


const GUARD_STEP_S := 0.01
var _dict_at := 0.0   # pt3 D: the latest save time this game has had (to_dict, or the file loaded); not saved
var _gc_up := -1.0e12   # pt3 G: when _guard_clock() last ran (seconds since start), and what it gave; not saved
var _gc_at := 0.0


func _guard_clock_rec() -> bool:
	## pt3 C: this game's clock record on this device ("<id>c"). True when it changed.
	var key := str(int(started_at)) + "c"
	var rec := [float(counters.get("clock_seen", 0.0)), float(counters.get("clock_pulls", 0.0)), float(counters.get("clock_pull_day", 0.0))]
	var old = _guard.get(key)
	if typeof(old) == TYPE_ARRAY and (old as Array).size() >= 3 and _num(old[0]) and _num(old[1]) and absf(float(old[0]) - rec[0]) <= 30.0 and float(old[1]) == rec[1]:
		return false
	_guard[key] = rec
	return true


func _guard_strict() -> void:
	## Marks this game: nothing saved before now may be restored into it.
	_guard_load()
	_guard[str(int(started_at)) + "!"] = _guard_tick()
	_guard_write()


func _guard_trade() -> void:
	## Marks this game after a trade: no backup saved before now may come back
	## (else: back up, buy, restore if the price fell). Like _guard_strict, with
	## its own message.
	if sim_time >= 0.0:
		return
	_guard_load()
	_guard[str(int(started_at)) + "t"] = _guard_tick()
	_guard_write()


func _guard_note() -> void:
	## Remembers how far each game on this phone has got (newest save time,
	## on the guard's own clock), and (pt3 C) the game's clock record on this
	## device as "<id>c": [clock_seen, clock_pulls, clock_pull_day]. A code
	## carries no clock record, so restoring one into another slot (or after
	## a reset) takes it from here instead of starting a fresh one.
	_guard_load()
	var key := str(int(started_at))
	var t := _guard_clock()
	var dirty := false
	if float(_guard.get(key, 0.0)) < t - 30.0:
		_guard[key] = t
		_guard[key + "@"] = maxf(t, float(_guard.get(key + "@", 0.0)))   # the guard's clock is never behind the note
		dirty = true
	if _guard_clock_rec():
		dirty = true
	if dirty:
		_guard_write()


static func _guard_game(k: String) -> String:
	## The game a guard key belongs to ("123", "123!" bet, "123t" trade,
	## "123v" recording, "123@" the guard's clock, "123c" the clock record).
	var i := k.length()
	while i > 0 and not k[i - 1].is_valid_int():
		i -= 1
	return k.substr(0, i)


func _guard_write() -> void:
	## Keeps the records of the 50 newest games (it grew by one per new game,
	## for ever). This game's records are always kept.
	var games := {}
	for k in _guard.keys():
		games[_guard_game(String(k))] = true
	if games.size() > 50:
		var ids: Array = games.keys()
		ids.sort_custom(func(a, b): return float(a) > float(b))
		var keep := {str(int(started_at)): true}
		for i in 50:
			keep[ids[i]] = true
		for k in _guard.keys():
			if not keep.has(_guard_game(String(k))):
				_guard.erase(k)
	var f := FileAccess.open(GUARD_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_guard))
		f.close()


# ==== backup code ===========================================================
# The whole save as one short text code, so progress survives a reinstall.
# Price charts and news are left out; they rebuild on restore.

const BACKUP_PREFIX := "SOL1:"
# Restore guard: a backup can't rewind the game it came from (that would be a
# free "undo" on trades and golden suns). It works on a new phone, after a
# reinstall, or for a different game. Kept in its own file so a reset keeps it.
const GUARD_PATH := "user://restore_guard.json"
var restore_guard := true    # tests switch this off to restore freely
var restore_error := ""
var _guard := {}


func backup_code() -> String:
	var d := to_dict()
	# pt3 D, G: the code's time is the guard's (never back, later than any
	# mark before it), so a bet after it always refuses it and a code made
	# after a bet (or after a visit with the clock ahead) never is. A restore
	# sets saved_at to now() anyway; nothing else reads a code's.
	d["saved_at"] = _guard_tick()
	_guard_clock_rec()   # pt3 C: a code made before any save still leaves this game's clock record
	if sim_time < 0.0:
		_guard_write()
	for k in ["price_hist", "hist_q", "hist_h", "hist_m", "news"]:
		d.erase(k)
	# Secrets stay on the phone: a casino round in play (its outcome is fixed
	# when it starts) and the jackpot salt. A restore re-rolls the salt and
	# keeps the live rounds anyway. Copies, so the live game keeps them.
	var dui: Dictionary = (d["ui"] as Dictionary).duplicate(true)
	dui.erase("tower_round")
	dui.erase("crash_round")
	d["ui"] = dui
	var dc: Dictionary = (d["casino"] as Dictionary).duplicate(true)
	dc.erase("jp_salt")
	d["casino"] = dc
	d["history"] = _thin(history, CODE_HISTORY_MAX)   # the Stats chart, at a coarser step: the code stays short
	# p2 M5: the clock guard belongs to this device, not to the game: a code
	# never carries it (a restore keeps the device's own).
	var dcn: Dictionary = (d["counters"] as Dictionary).duplicate()
	for ck in CLOCK_KEYS:
		dcn.erase(ck)
	d["counters"] = dcn
	# M1: a take under way stays on this device too: the live Camera records
	# it once, so a code carries none (restored mid-take, it was a copy).
	d["channel"] = _no_take(d.get("channel"))
	var raw := JSON.stringify(d).to_utf8_buffer()
	var packed := raw.compress(FileAccess.COMPRESSION_GZIP)
	return BACKUP_PREFIX + str(raw.size()) + ":" + Marshalls.raw_to_base64(packed)


static func _no_take(ch):
	## A copy of a saved channel record without its take under way.
	if typeof(ch) != TYPE_DICTIONARY:
		return ch
	var out: Dictionary = (ch as Dictionary).duplicate()
	out.erase("take")
	return out


const CODE_HISTORY_MAX := 300
const CLOCK_KEYS := ["clock_seen", "clock_pulls", "clock_pull_day", "clock_note"]


static func _thin(list: Array, most: int) -> Array:
	## At most `most` points, evenly spread, always keeping the newest.
	if list.size() <= most:
		return list
	var out: Array = []
	var step := float(list.size() - 1) / float(most - 1)
	for i in most:
		out.append(list[int(round(i * step))])
	return out


func restore_code(text: String) -> bool:
	## Checks the code fully before touching the current save.
	restore_error = ""
	text = text.strip_edges().replace("\n", "").replace(" ", "")
	if not text.begins_with(BACKUP_PREFIX):
		return false
	var parts := text.substr(BACKUP_PREFIX.length()).split(":", false, 1)
	if parts.size() != 2 or not parts[0].is_valid_int():
		return false
	var n := int(parts[0])
	if n <= 0 or n > 5000000:
		return false
	var packed := Marshalls.base64_to_raw(parts[1])
	if packed.is_empty():
		return false
	var raw := packed.decompress(n, FileAccess.COMPRESSION_GZIP)
	if raw.size() != n:
		return false
	var d = JSON.parse_string(raw.get_string_from_utf8())
	if typeof(d) != TYPE_DICTIONARY or not d.has("version") or not d.has("cash"):
		return false
	if _num(d["version"]) and float(d["version"]) > float(SAVE_VERSION) and float(d["version"]) < 1.0e6:
		restore_error = "Made by a newer Sol. Update first."
		GameLog.info("save", "Restore refused: made by a newer version (v%d)" % int(d["version"]))
		return false
	var bad_why := save_problem(d)
	if bad_why != "":
		restore_error = "Code damaged. Game kept."
		GameLog.warn("save", "Restore refused: %s" % bad_why)
		return false
	# 1.8: one game lives in one slot: a copy in a second slot would be an
	# undo (play one, switch back to the other).
	var twin := game_in_other_slot(float(d["started_at"])) if restore_guard and sim_time < 0.0 and _num(d.get("started_at")) else 0
	if twin != 0:
		restore_error = "This game is already in %s." % slot_name(twin) if twin > 0 else "This game is in the deleted %s. Bring it back in Saves." % slot_name(-twin)
		GameLog.info("save", "Restore refused: the same game is in another slot")
		return false
	if restore_guard and sim_time < 0.0:
		_guard_load()
		var gk := str(int(float(d.get("started_at", 0.0))))
		# pt3 D: the latest time the copy knew (a save file holds its clock
		# record too; a code's saved_at is already on the guard's clock).
		var at := float(d["saved_at"]) if _num(d.get("saved_at")) else 0.0
		if typeof(d.get("counters")) == TYPE_DICTIONARY and _num(d["counters"].get("clock_seen")):
			at = maxf(at, float(d["counters"]["clock_seen"]))
		# After a casino bet, no older backup of this game may come back, with
		# no 10-minute allowance (else: back up, gamble, restore if down).
		if _guard.has(gk + "!") and at <= float(_guard[gk + "!"]):
			restore_error = "Older than a bet, spin or sun. Use it on a new device."
			GameLog.info("save", "Restore refused: older than a casino bet")
			return false
		if _guard.has(gk + "t") and at <= float(_guard[gk + "t"]):
			restore_error = "Older than your last trade. Use a newer code."
			GameLog.info("save", "Restore refused: older than a trade")
			return false
		if _guard.has(gk + "v") and at <= float(_guard[gk + "v"]):
			restore_error = "Older than your last recording. Use a newer code."
			GameLog.info("save", "Restore refused: older than a recording")
			return false
		if _guard.has(gk) and at < float(_guard[gk]) - 600.0:
			restore_error = "Older than this game. Use it on a new device."
			GameLog.info("save", "Restore refused: older backup of this same game")
			return false
	# The game as it was just before the restore, kept apart from the normal
	# save rotation, so a restore can always be undone by hand.
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.copy_absolute(ProjectSettings.globalize_path(SAVE_PATH), ProjectSettings.globalize_path(SAVE_PRE_RESTORE))
	d = _migrate(d, prices)   # old codes: convert coins from their saved prices to today's
	d["saved_at"] = now()  # no time passes on restore, so it can't re-roll the market
	# Keep today's market and deal, so a restore can't rewind prices or re-roll a deal.
	var live := to_dict()
	for k in ["prices", "price_hist", "hist_q", "hist_h", "hist_m", "market", "moods", "coin_shift", "trends", "fair_log", "news", "deal", "deal_wait", "mine_eff"]:
		d[k] = live[k]
	# This device's clock guard stays (a code carries none; an old one's is dropped).
	if typeof(d.get("counters")) == TYPE_DICTIONARY:
		var dcn: Dictionary = d["counters"]
		for ck in CLOCK_KEYS:
			dcn.erase(ck)
			if (live["counters"] as Dictionary).has(ck):
				dcn[ck] = live["counters"][ck]
		# pt3 C: but never older than this game's own record on this device:
		# moving a game to a fresh slot (or restoring it after a reset) must
		# not hand it a fresh clock, or the away cap pays again each time.
		var rec = _guard.get(str(int(float(d["started_at"]))) + "c") if restore_guard and sim_time < 0.0 and _num(d.get("started_at")) else null
		if typeof(rec) == TYPE_ARRAY and (rec as Array).size() >= 3 and _num(rec[0]) and _num(rec[1]) and _num(rec[2]):
			dcn["clock_seen"] = maxf(float(dcn.get("clock_seen", 0.0)), float(rec[0]))
			if float(rec[1]) >= float(dcn.get("clock_pulls", 0.0)):
				dcn["clock_pulls"] = float(rec[1])
				dcn["clock_pull_day"] = float(rec[2])
		# The market's own clock stays too: mood ends and meme jumps are drawn
		# from it, so a code's older count replayed the same jumps (a backup,
		# 9 minutes of watching, a restore and a buy, again and again).
		dcn["market_ticks"] = live["counters"].get("market_ticks", 0)
	# Casino rounds in play stay as they are now: a backup made mid-round can't
	# bring back a round whose outcome is already known.
	var dui: Dictionary = d.get("ui", {})
	for rk in ["tower_round", "crash_round"]:
		if live["ui"].has(rk):
			dui[rk] = live["ui"][rk]
		else:
			dui.erase(rk)
	d["ui"] = dui
	# M1: never a take from a code (an older Sol's code may carry one): the
	# live Camera, if a take runs, records it once itself.
	d["channel"] = _no_take(d.get("channel"))
	# Fresh jackpot luck: a restored backup can't replay a known run of rolls.
	if typeof(d.get("casino")) == TYPE_DICTIONARY:
		d["casino"]["jp_salt"] = _new_salt()
	# A restore is the player's choice: it may replace a save made by a newer
	# Sol (that one is kept in save.pre_restore.json).
	if not _write_save(_json_finite(d)):
		restore_error = "Can't save. Game kept."
		return false
	load_held()
	recalc()
	GameLog.info("save", "Restored from backup code (%s)" % GameLog.bytes(n))
	changed.emit()
	return true


var SAVE_PRE_RESTORE := "user://save.pre_restore.json"


static func _num(v) -> bool:
	return typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT


static func _same_kind(a, b) -> bool:
	## Numbers match numbers (JSON reloads ints as floats); else the exact type.
	if _num(a) or _num(b):
		return _num(a) and _num(b)
	return typeof(a) == typeof(b)


static func _all_finite(v, depth := 0) -> bool:
	if depth > 12:
		return false   # nested far deeper than any real save
	match typeof(v):
		TYPE_FLOAT:
			return is_finite(v)
		TYPE_DICTIONARY:
			for k in v.keys():
				if not _all_finite(v[k], depth + 1):
					return false
		TYPE_ARRAY:
			for x in v:
				if not _all_finite(x, depth + 1):
					return false
	return true


func save_problem(d: Dictionary) -> String:
	## Why a backup code's data can't be used ("" when it's fine): every field
	## this version knows must have the type it saves, and no number may be
	## inf or NaN. Checked before anything is written.
	var ref := to_dict()
	for k in d.keys():
		if ref.has(k) and not _same_kind(d[k], ref[k]):
			return "field %s has the wrong type" % k
	if not _num(d.get("version")) or not _num(d.get("cash")):
		return "no version or cash"
	if not _all_finite(d):
		return "a number is not finite"
	if _too_big(d):
		return "a number is far too big"
	var ver := float(d.get("version"))
	if ver < 1.0 or ver > float(SAVE_VERSION):
		return "unknown save version"
	var lv := float(d.get("level", 1))
	if lv < 1.0 or lv > 1000.0:
		return "level out of range"
	for k in ["biz", "shares", "coins", "props"]:
		for id in (d.get(k, {}) as Dictionary).keys():
			if typeof(d[k][id]) != TYPE_DICTIONARY:
				return "%s entry %s is not a record" % [k, id]
	for r in d.get("rewards", []):
		if typeof(r) != TYPE_DICTIONARY:
			return "a reward is not a record"
		if typeof(r.get("key")) != TYPE_STRING or not _num(r.get("amount", 0.0)):
			return "a reward has no key or amount"
	# Each record must have the shape the game reads, so a bad code can't
	# load and then fail (or wipe cash) on the next recalc.
	for id in (d.get("biz", {}) as Dictionary).keys():
		var b: Dictionary = d["biz"][id]
		if not _num(b.get("stage")) or float(b["stage"]) < 1.0 or float(b["stage"]) > float(Data.MAX_STAGE):
			return "company %s has a bad stage" % id
		if not _num(b.get("units")) or float(b["units"]) < 0.0 or float(b["units"]) > 1.0e6:
			return "company %s has a bad unit count" % id
		if b.has("job") and typeof(b["job"]) != TYPE_DICTIONARY:
			return "company %s has a bad job" % id
		if typeof(b.get("job")) == TYPE_DICTIONARY and not (b["job"] as Dictionary).is_empty():
			for f in ["start", "ends", "pay"]:
				if not _num(b["job"].get(f)):
					return "company %s has a bad job" % id
	for k in ["shares", "coins"]:
		for sym in (d.get(k, {}) as Dictionary).keys():
			var h: Dictionary = d[k][sym]
			if not _num(h.get("qty")) or float(h["qty"]) < 0.0 or not _num(h.get("cost", 0.0)):
				return "%s %s has a bad amount" % [k, sym]
	if typeof(d.get("bank", {})) == TYPE_DICTIONARY and (d.get("bank", {}) as Dictionary).has("loan") and typeof(d["bank"]["loan"]) != TYPE_DICTIONARY:
		return "the loan is not a record"
	if typeof(d.get("rebirth", {})) == TYPE_DICTIONARY and (d.get("rebirth", {}) as Dictionary).has("nodes") and typeof(d["rebirth"]["nodes"]) != TYPE_DICTIONARY:
		return "the rebirth tree is not a record"
	for po in d.get("payouts", []):
		if typeof(po) != TYPE_DICTIONARY or not _num(po.get("amount")) or not _num(po.get("at")):
			return "a payout is not a record"
	# 1.3.x: calendar, monthly goals, visit notes and the Away time steps.
	var al = d.get("away_lv", 0)
	if not _num(al) or float(al) < 0.0 or float(al) > float(Data.AWAY_STEP_PRICES.size()):
		return "the away time steps are out of range"
	var cal = d.get("calendar", {})
	if typeof(cal) == TYPE_DICTIONARY:
		for f in ["box", "day", "week"]:
			if cal.has(f) and not _num(cal[f]):
				return "the calendar is damaged"
		if cal.has("box") and (float(cal["box"]) < 0.0 or float(cal["box"]) > 6.0):
			return "the calendar is damaged"
	var mo = d.get("monthly", {})
	if typeof(mo) == TYPE_DICTIONARY and mo.has("tasks"):
		if typeof(mo["tasks"]) != TYPE_ARRAY:
			return "the monthly goals are damaged"
		for t in mo["tasks"]:
			if typeof(t) != TYPE_DICTIONARY or typeof(t.get("id")) != TYPE_STRING or not _num(t.get("goal")) or not _num(t.get("progress")):
				return "the monthly goals are damaged"
	for vn in d.get("visits", []):
		if typeof(vn) != TYPE_DICTIONARY or not _num(vn.get("start")) or not _num(vn.get("len")):
			return "a visit note is damaged"
	# 1.4: a loan's own payment count and spacing, and days kept on shares and
	# properties (read clamped, but must be numbers).
	var ln = (d.get("bank", {}) as Dictionary).get("loan", {}) if typeof(d.get("bank", {})) == TYPE_DICTIONARY else {}
	if typeof(ln) == TYPE_DICTIONARY:
		if not (ln as Dictionary).is_empty():
			for f in ["amount", "payment", "left", "next"]:
				if not _num(ln.get(f)):
					return "the loan is damaged"
		for f in ["payments", "every_h"]:
			if (ln as Dictionary).has(f) and (not _num(ln[f]) or float(ln[f]) < 1.0 or float(ln[f]) > 100.0):
				return "the loan has a bad %s" % f
	for k in ["shares", "props"]:
		for id in (d.get(k, {}) as Dictionary).keys():
			if (d[k][id] as Dictionary).has("held") and not _num(d[k][id]["held"]):
				return "%s entry %s has bad days kept" % [k, id]
	return ""


static func _too_big(v, depth := 0) -> bool:
	## True when any number is beyond what a real game reaches (1e60).
	if depth > 12:
		return true
	match typeof(v):
		TYPE_FLOAT, TYPE_INT:
			return absf(float(v)) > 1.0e60
		TYPE_DICTIONARY:
			for k in v.keys():
				if _too_big(v[k], depth + 1):
					return true
		TYPE_ARRAY:
			for x in v:
				if _too_big(x, depth + 1):
					return true
	return false


static func _field(d: Dictionary, k: String, def):
	## A saved field, or its default when it is missing or of the wrong type
	## (a damaged file loads what it can instead of stopping part-way).
	var v = d.get(k, def)
	return v if _same_kind(v, def) else def


func _read_save(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	# 1.4: a number too big for a float (1e999 in the text) reads as inf; repair it.
	return _finite(parsed) if typeof(parsed) == TYPE_DICTIONARY else {}


func _migrate(d: Dictionary, live_prices: Dictionary = {}) -> Dictionary:
	## Upgrades older saves step by step so updates never lose progress.
	## A damaged version number never re-runs every step over a new save
	## (save_version_of reads the save's fields instead).
	var v := save_version_of(d)
	if v < 2:
		# v1 only had tapping; everything else starts empty.
		v = 2
	if v < 3:
		# v3 adds day and week price history; rebuild it from the current prices.
		d["price_hist"] = {}
		v = 3
	if v < 4:
		# v4 adds homes; everyone starts in the rented room.
		d["home"] = int(d.get("home", 0))
		v = 4
	if v < 5:
		# v5 adds goals for the week, deals, managers and rivals. Rivals already
		# passed count as beaten without a pop-up (set after loading).
		v = 5
	if v < 6:
		# v6 adds the daily streak and remembered screen choices (defaults are fine).
		v = 6
	if v < 7:
		# v7 adds the golden sun and lasting coin news (defaults are fine).
		v = 7
	if v < 8:
		# v8 (1.1) adds synergy upgrades; milestones and achievement bonuses
		# are worked out from what you already own, so old saves get them at once.
		d["synergies"] = d.get("synergies", {})
		v = 8
	if v < 9:
		# v9 (1.1) adds crypto mining. New coins get their price on load
		# (_init_market fills any coin the save doesn't have).
		d["rigs"] = d.get("rigs", {})
		d["mine_eff"] = d.get("mine_eff", {})
		v = 9
	if v < 10:
		_migrate_v10(d, live_prices)
		v = 10
	if v < 11:
		# v11 adds head office upgrades (none bought yet).
		d["upgrades"] = d.get("upgrades", {})
		v = 11
	if v < 12:
		# v12: rewards wait to be claimed. Older ones were already paid.
		d["rewards"] = d.get("rewards", [])
		v = 12
	if v < 13:
		# v13: rebirth. Nobody has reborn yet, so the tree starts empty.
		d["rebirth"] = d.get("rebirth", {"count": 0, "earned": 0, "nodes": {}})
		v = 13
	if v < 14:
		# v14: the casino (locked, no chips).
		d["casino"] = d.get("casino", {"open": false, "chips": 0.0})
		v = 14
	if v < 15:
		# v15: dividends pay on the hour. Older saves earned them all along,
		# so counting starts from the save time (nothing paid twice).
		d["div_hour"] = int(floor(float(d.get("saved_at", 0.0)) / 3600.0)) if float(d.get("saved_at", 0.0)) > 0.0 else -1
		v = 15
	if v < 16:
		# v16: the auto clicker (none yet).
		d["auto_level"] = int(d.get("auto_level", 0))
		v = 16
	if v < 17:
		# v17: the bank (nothing saved, no loan).
		d["bank"] = d.get("bank", {"saved": 0.0, "loan": {}})
		v = 17
	if v < 18:
		# v18: 30 rivals with uneven fortunes instead of 13 round ones. "Passed"
		# was a count of the old list; turn it into the same fortune passed on
		# the new list (the richest old rival you had passed).
		var old := [5e4, 5e5, 5e6, 5e7, 5e8, 5e9, 5e10, 5e11, 5e12, 5e13, 5e14, 5e15, 1.5e16]
		var cs: Dictionary = d.get("counters", {})
		var n := mini(int(cs.get("rivals", 0)), old.size())
		if n > 0:
			var passed := 0
			for r in Data.RIVALS:
				if float(r[2]) <= float(old[n - 1]):
					passed += 1
			cs["rivals"] = float(passed)
			d["counters"] = cs
		v = 18
	if v < 19:
		# v19: the weekly season bar starts empty. (Company upgrade paths, term
		# savings and days played live inside biz, bank and counters with
		# defaults, so they need nothing here.)
		d["season"] = d.get("season", {})
		v = 19
	if v < 20:
		# v20 (1.3): every unit you own becomes a Standard model, brand new
		# (100%), with every twist on Auto: exactly 1.2's pay, plus the new
		# well-kept bonus until it wears off.
		var bz = d.get("biz", {})
		if typeof(bz) == TYPE_DICTIONARY:
			for id in bz.keys():
				if typeof(bz[id]) == TYPE_DICTIONARY:
					bz[id]["mb"] = 0
					bz[id]["mp"] = 0
					bz[id]["model"] = 1
					bz[id]["cond"] = 1.0
					bz[id]["svc"] = false   # the welcome bonus fades; never flagged unless they service
					bz[id]["tw"] = "auto"
					bz[id]["night"] = false
		v = 20
	if v < 21:
		# v21 (1.3): the dividend reinvest switch starts off (cash, as before).
		d["div_reinvest"] = bool(d.get("div_reinvest", false))
		v = 21
	if v < 22:
		# v22 (1.3.x): the rewards calendar takes the streak gift's place. It
		# starts at box 1, marked as filled on the save's streak day (today's
		# streak gift was already given, so the same day can't pay twice); the
		# streak number stays as a record. Monthly goals and visit notes start
		# empty. Gifts already waiting in the claim list stay there.
		d["calendar"] = {"box": 0, "day": int(float(d.get("streak_day", -1))), "week": 0}
		# The Away time ladder replaces Overnight crew (+2 h) and Weekend staff
		# (+2 more): the same hours, as steps, and the old ids go.
		var ups = d.get("upgrades", {})
		var lv := 0
		if typeof(ups) == TYPE_DICTIONARY:
			if ups.has("away1"):
				lv = 2
			if ups.has("away2"):
				lv = 4
			ups.erase("away1")
			ups.erase("away2")
		d["away_lv"] = lv
		d["monthly"] = {}
		d["visits"] = []
		v = 22
	if v < 23:
		# v23 (1.4): shares and properties count the days you keep them
		# ("held", seconds). What you already own starts at 0 days, so nothing
		# is worth less than before and nothing jumps up on load.
		for k in ["shares", "props"]:
			var book = d.get(k, {})
			if typeof(book) == TYPE_DICTIONARY:
				for id in (book as Dictionary).keys():
					if typeof(book[id]) == TYPE_DICTIONARY:
						book[id]["held"] = 0.0
		# A loan running across the update keeps its own terms (5 payments,
		# one every 4 hours, 25% fee already in each payment).
		var bk = d.get("bank", {})
		if typeof(bk) == TYPE_DICTIONARY and typeof(bk.get("loan")) == TYPE_DICTIONARY and not (bk["loan"] as Dictionary).is_empty():
			bk["loan"]["payments"] = int(float(bk["loan"].get("payments", 5)))
			bk["loan"]["every_h"] = float(bk["loan"].get("every_h", 4.0))
		v = 23
	if v < 24:
		# v24 (1.4.x): the auto deposit switch starts off (nothing moves by itself).
		d["auto_deposit"] = bool(d.get("auto_deposit", false))
		v = 24
	if v < 25:
		# v25: the Casino company's seed comes from the game's start time, so
		# the same old save or backup always gets the same sweet spot.
		var st = d.get("started_at", 0.0)
		d["house_seed"] = _house_seed_for(float(st) if typeof(st) in [TYPE_FLOAT, TYPE_INT] else 0.0)
		v = 25
	if v < 26:
		# v26: Smart spend settings, not set up yet (the first press asks what
		# it may buy and how much).
		d["smart_spend"] = smart_clean(d.get("smart_spend", {}))
		v = 26
	if v < 27:
		_migrate_v27(d)
		v = 27
	if v < 28:
		_migrate_v28(d)
		v = 28
	if v < 29:
		_migrate_v29(d)
		v = 29
	if v < 30:
		_migrate_v30(d)
		v = 30
	if v < 31:
		_migrate_v31(d, _today())
		v = 31
	if v < 32:
		# v32 (1.8): the town map, not chosen yet, with a seed of its own taken
		# from the Casino seed, so the same old save always gets the same town.
		d["map"] = {"seed": _map_seed_from(d), "mode": "", "town": 0}
		v = 32
	if v < 33:
		_migrate_v33(d)
		v = 33
	if v < 34:
		# v34 (1.8): the save says which Sol wrote it (sol_version), so an
		# older Sol can name the newer one. Older saves don't know: "".
		d["sol_version"] = String(d.get("sol_version", "")) if typeof(d.get("sol_version", "")) == TYPE_STRING else ""
		v = 34
	if v < 35:
		# v35 (1.8): the Bot Trader, not bought yet.
		d["bot"] = bot_default()
		v = 35
	if v < 36:
		_migrate_v36(d)
		v = 36
	if v < 37:
		# v37 (1.8.2): rebirth points x10, as the tree's prices (Data.RBP_SCALE).
		if typeof(d.get("rebirth")) == TYPE_DICTIONARY and _num((d["rebirth"] as Dictionary).get("earned")):
			d["rebirth"]["earned"] = int(d["rebirth"]["earned"]) * Data.RBP_SCALE
		d["rbp_x"] = Data.RBP_SCALE
		v = 37
	if v < 38:
		_migrate_v38(d)
		v = 38
	if v < 39:
		# v39 (1.9, C1): systems open one at a time; a save from before has
		# had them all, so everything stays open (and nothing says New).
		d["unlocks"] = unlocks_all()
		v = 39
	if v < 40:
		# v40 (1.9, C6): the posting streak's grace day, unused.
		if typeof(d.get("channel")) == TYPE_DICTIONARY:
			(d["channel"] as Dictionary)["st_g"] = -1
		v = 40
	if v < 42:
		# v42 (1.9, C5): the Casino night is not offered yet. A save already
		# past the first £1B in its first run is offered it once, the same
		# small gift (the next tick); a later run never is.
		if typeof(d.get("casino")) == TYPE_DICTIONARY:
			var dc42: Dictionary = d["casino"]
			if not dc42.has("night"):
				dc42["night"] = 0
				dc42["night_given"] = 0.0
		v = 42
	if v < 43:
		# v43 (1.9, C3): megaprojects, none started.
		d["mega"] = {}
		v = 43
	d["version"] = v
	return d


const OLD_COUNTERS := ["auto_bought", "nodes_bought", "rigs_bought", "companies_sold"]


static func _migrate_v27(d: Dictionary) -> void:
	## 1.6: the monthly goal "Catch 12 golden suns" had the id "suns", which
	## catching a sun never moved: it becomes "sun" (its progress stays; a
	## sun caught since counted nowhere, so it starts where it was). Five
	## counters nothing read are dropped. The Stats history is rounded to
	## whole seconds and six figures (p2 S5). Order deals, the new Stats
	## totals and the clock's pull day take their defaults.
	var mo = d.get("monthly", {})
	if typeof(mo) == TYPE_DICTIONARY and typeof(mo.get("tasks")) == TYPE_ARRAY:
		for t in mo["tasks"]:
			if typeof(t) == TYPE_DICTIONARY and String(t.get("id", "")) == "suns":
				t["id"] = "sun"
	var cn = d.get("counters", {})
	if typeof(cn) == TYPE_DICTIONARY:
		for k in OLD_COUNTERS:
			cn.erase(k)
	var hi = d.get("history", [])
	if typeof(hi) == TYPE_ARRAY:
		for i in range((hi as Array).size()):
			var pt = hi[i]
			if typeof(pt) == TYPE_ARRAY and (pt as Array).size() >= 2:
				var q: Array = []
				for j in range((pt as Array).size()):
					var x = pt[j]
					if typeof(x) == TYPE_FLOAT or typeof(x) == TYPE_INT:
						q.append(float(round(float(x))) if j == 0 else sig6(float(x)))
					else:
						q.append(x)
				hi[i] = q


func _migrate_v10(d: Dictionary, live_prices: Dictionary = {}) -> void:
	## 1.1: made-up coins became real ones, and miners moved to one pool that
	## mines one coin. Holdings keep their value in £ at the saved price.
	var ren: Dictionary = Data.COIN_RENAME
	var old_prices: Dictionary = d.get("prices", {})
	var new_coins := {}
	for old in (d.get("coins", {}) as Dictionary).keys():
		var c: Dictionary = d["coins"][old]
		var nsym: String = ren.get(old, old)
		var nc := Data.coin(nsym)
		var po := float(old_prices.get(old, 0.0))
		# Convert at the price the coin will actually have: the live market on a
		# restore (else an old code would gain whatever the coin has risen since),
		# or the new coin's starting price on a plain load.
		var pn := float(live_prices.get(nsym, nc[2] if not nc.is_empty() else 0.0))
		var f := po / pn if po > 0.0 and pn > 0.0 else 0.0
		var out := c.duplicate()
		out["qty"] = float(c.get("qty", 0.0)) * f
		if c.has("staked"):
			out["staked"] = float(c.get("staked", 0.0)) * f
		new_coins[nsym] = out
	d["coins"] = new_coins
	# Coin prices and charts start fresh at the new coins' prices.
	for key in ["prices", "price_hist", "hist_q", "hist_h", "fair_log", "trends", "coin_shift", "moods"]:
		var store: Dictionary = d.get(key, {})
		for old in ren.keys():
			store.erase(old)
		d[key] = store
	var eff := {}
	for old in (d.get("mine_eff", {}) as Dictionary).keys():
		eff[ren.get(old, old)] = d["mine_eff"][old]
	d["mine_eff"] = eff
	# Old per-coin rigs become one pool; it mines the coin that had the most.
	var n := 0
	var h := 0.0
	var best := ""
	var best_h := -1.0
	for old in (d.get("rigs", {}) as Dictionary).keys():
		var r: Dictionary = d["rigs"][old]
		n += int(r.get("n", 0))
		h += float(r.get("hash", 0.0))
		if float(r.get("hash", 0.0)) > best_h:
			best_h = float(r.get("hash", 0.0))
			best = ren.get(old, old)
	d["miners"] = {"n": n, "hash": h}
	d["mine_target"] = best
	d.erase("rigs")
	# Old headlines named the old coins; start the news afresh.
	d["news"] = []


func _reset_state() -> void:
	_heavy_cache.clear()
	_dict_at = 0.0   # pt3 D: a new (or newly loaded) game's own save times only
	_gc_up = -1.0e12
	auto_deposit = false
	div_reinvest = false   # a game choice, like auto deposit (vibrate and motion are the phone's)
	smart_spend = smart_defaults()
	last_banked = 0.0
	_bank_pot = 0.0
	_hold_bank = false
	sci = false
	away_unseen = false
	away_earned = 0.0
	frenzy_until = 0.0
	rush_until = 0.0
	home = 0
	cash = 0.0
	total_earned = 0.0
	level = 1
	taps = 0
	boost_until = 0.0
	boost_ready_at = 0.0
	boosts_used = 0
	ibost_until = 0.0
	ibost_ready_at = 0.0
	biz = {}
	shares = {}
	coins = {}
	prices = {}
	price_hist = {}
	hist_q = {}
	hist_h = {}
	hist_m = {}
	market = market_default()
	moods = {}
	coin_shift = {}
	trends = {}
	fair_log = {}
	news = []
	props = {}
	items = {}
	mergers = {}
	synergies = {}
	miners = {"n": 0, "hash": 0.0}
	mine_target = ""
	pc = pc_default()
	mine_autosell = false
	bot = bot_default()
	pip = pip_default()
	unlocks = unlocks_default()
	mega = {}
	recordings = []
	videos = []
	channel = channel_default()
	upgrades = {}
	away_lv = 0
	auto_level = 0
	bank = {"saved": 0.0, "loan": {}}
	rewards = []
	rebirth = {"count": 0, "earned": 0, "nodes": {}}
	_rb_cache = {}
	casino = {"open": false, "chips": 0.0}
	mine_eff = {}
	achieved = {}
	counters = {}
	daily = {}
	weekly = {}
	season = {}
	calendar = {}
	monthly = {}
	visits = []
	_ns_cache = {}
	_ns_at = -1.0e18
	deal = {}
	ui = {}
	streak = 0
	streak_day = -1
	sun_wait = 900.0
	sun_day = -1
	sun_count = 0
	deal_wait = 1500.0
	div_hour = -1
	payouts = []
	history = []
	away_earned = 0.0
	started_at = now()
	house_seed = _house_seed_for(started_at)
	map = map_default()
	map["seed"] = map_new_seed()


func _pick_save() -> Dictionary:
	## The save to load: the main file if it reads and passes the same checks
	## as a backup code, else .bak. If both read but fail a check, the main
	## loads anyway (repaired), never a new game. A damaged main is copied to
	## save.corrupt.json first. Sets load_notice, save_blocked and _main_good.
	var lenient := {}
	var damaged := false
	var seen := false
	for path in [SAVE_PATH, SAVE_BAK]:
		if not FileAccess.file_exists(path):
			continue
		seen = true
		var r := _read_save(path)
		var why := "it can't be read" if r.is_empty() else ""
		if why == "" and save_version_of(r) > SAVE_VERSION:
			# An older Sol (an old Sol.exe in Downloads) must not load and
			# re-save it: that would drop what the newer one added. 1.8: a
			# page says so instead of a game (SaveBlockedPage), and nothing
			# runs that could save.
			GameLog.warn("save", "Save made by a newer version (v%d): not loaded, not overwritten" % save_version_of(r))
			save_blocked = true
			save_held = "newer"
			var sv = r.get("sol_version", "")
			save_newer = String(sv) if typeof(sv) == TYPE_STRING and Updater.valid_tag("v" + String(sv)) else ""
			load_notice = "Made by a newer Sol. Update first."
			return {}
		if why == "":
			var fixed := 0 if save_version_sound(r) else 1
			var ver := save_version_of(r)
			GameLog.note_load(path.get_file(), ver)
			if ver < SAVE_VERSION:
				_keep_old_save(path, ver)   # S3: the file as it was, once, before the upgrade
			r = _migrate(r)
			fixed += tidy_save(r)
			why = save_problem(r)
			if why == "" and fixed > 0:
				why = "%d damaged values put right" % fixed
		if why == "":
			_main_good = path == SAVE_PATH
			if damaged:
				load_notice = "Save damaged. Loaded the last good copy."
			elif _main_good:
				_ring_keep(SAVE_PATH)   # 1.8: a file that just loaded clean joins the older copies
			return r
		GameLog.warn("save", "%s: %s" % [path.get_file(), why])
		if not damaged:
			damaged = true   # the first damaged file is kept aside (the main, or a lone .bak)
			DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(SAVE_CORRUPT))
		if not r.is_empty() and lenient.is_empty():
			lenient = r
			_main_good = path == SAVE_PATH
	if lenient.is_empty() and seen:
		# 1.8: main and .bak can't be used: the older copies, newest first,
		# before ever a new game; then (pt4) the copies kept before an update.
		for f in ring_files() + pre_update_files(slot_dir):
			var r := _read_save(String(f["path"]))
			if r.is_empty() or save_version_of(r) > SAVE_VERSION:
				continue
			r = _migrate(r)
			if tidy_save(r) == 0 and save_problem(r) == "":
				_main_good = false
				var at := float(r["saved_at"]) if _num(r.get("saved_at")) and float(r["saved_at"]) > 0.0 else float(f["at"])
				load_notice = "Save damaged. Loaded the copy from %s." % Time.get_datetime_string_from_unix_time(int(at), true).substr(0, 16)
				GameLog.warn("save", "Loaded an older copy (%s)" % String(f["path"]).get_file())
				return r
	if not lenient.is_empty():
		GameLog.warn("save", "Loading the save as far as it goes")
		load_notice = "Save damaged. Loaded what it could; a copy is kept."   # 1.8: never silent
		return lenient
	if seen and _switching:
		# pt4: a game opened from Saves that can't be read at all is held,
		# like a newer Sol's: nothing is started or saved over it, and the
		# device's records (the restore guard) stay for the other games.
		GameLog.warn("save", "No usable save in game %d: not opened, kept as it is" % slot)
		save_blocked = true
		save_held = "damaged"
		load_notice = "That game can't be read. It was kept as it is."
		return {}
	if seen:
		# Files were there but none could be used: the player's own backup
		# code must work now, so this phone's records of old games go.
		GameLog.warn("save", "No usable save: new game, damaged file kept")
		load_notice = "Save damaged. Kept a copy. Restore from a backup code?"
		_guard = {}
		DirAccess.remove_absolute(ProjectSettings.globalize_path(GUARD_PATH))
	return {}


func _drop_unknown(d: Dictionary) -> void:
	## Ids this version doesn't know (a removed company, property, item or
	## tree node) and records of the wrong shape are dropped on load, so
	## nothing reads them every frame. A dropped tree node's RBP come back.
	var bz = d.get("biz")
	if typeof(bz) == TYPE_DICTIONARY:
		for id in bz.keys():
			var b = bz[id]
			var info := Data.business(String(id))
			if info.is_empty() or typeof(b) != TYPE_DICTIONARY or not _num(b.get("stage")) or not _num(b.get("units")):
				bz.erase(id)
				continue
			b["stage"] = clampi(int(b["stage"]), 1, Data.MAX_STAGE)
			b["units"] = clampi(int(b["units"]), 0, 1000000)
			if typeof(b.get("name")) != TYPE_STRING:
				b["name"] = String(info.get("name", ""))
			if not _num(b.get("exp_until")):
				b["exp_until"] = 0.0
			if not _num(b.get("invested")):
				b["invested"] = float(info.get("cost", 0.0))
			var jb = b.get("job", {})
			if typeof(jb) != TYPE_DICTIONARY or (not (jb as Dictionary).is_empty() and not (_num(jb.get("start")) and _num(jb.get("ends")) and _num(jb.get("pay")))):
				b.erase("job")
	for k in ["shares", "coins"]:
		var book = d.get(k)
		if typeof(book) != TYPE_DICTIONARY:
			continue
		for sym in book.keys():
			# (Unknown symbols stay: old saves hold shares that left the market.)
			if typeof(book[sym]) != TYPE_DICTIONARY or not _num(book[sym].get("qty")):
				book.erase(sym)
	var pr = d.get("props")
	if typeof(pr) == TYPE_DICTIONARY:
		var n_props := Data.PROPERTIES.size() + Data.ISLES.size()
		for id in pr.keys():
			var ok := String(id).is_valid_int() and int(id) >= 0 and int(id) < n_props and typeof(pr[id]) == TYPE_DICTIONARY
			if ok and typeof(pr[id].get("imps")) != TYPE_ARRAY:
				pr[id]["imps"] = [false, false, false, false, false]
			if not ok:
				pr.erase(id)
	var it = d.get("items")
	if typeof(it) == TYPE_DICTIONARY:
		for id in it.keys():
			var parts := String(id).split(":")
			var col := collection(parts[0]) if parts.size() == 2 else {}
			if col.is_empty() or not parts[1].is_valid_int() or int(parts[1]) < 0 or int(parts[1]) >= (col["items"] as Array).size():
				it.erase(id)
	var rbd = d.get("rebirth")
	if typeof(rbd) == TYPE_DICTIONARY and typeof(rbd.get("nodes")) == TYPE_DICTIONARY:
		for id in rbd["nodes"].keys():
			if RebirthTree.node(String(id)).is_empty():
				rbd["nodes"].erase(id)
	elif typeof(rbd) == TYPE_DICTIONARY:
		rbd["nodes"] = {}
	var bk = d.get("bank")
	if typeof(bk) == TYPE_DICTIONARY:
		var ln = bk.get("loan", {})
		if typeof(ln) != TYPE_DICTIONARY or (not (ln as Dictionary).is_empty() and not (_num(ln.get("amount")) and _num(ln.get("payment")) and _num(ln.get("left")) and _num(ln.get("next")))):
			bk["loan"] = {}
	for k in ["rewards", "payouts"]:
		var list = d.get(k)
		if typeof(list) == TYPE_ARRAY:
			d[k] = (list as Array).filter(func(r): return typeof(r) == TYPE_DICTIONARY and (typeof(r.get("key")) == TYPE_STRING if k == "rewards" else _num(r.get("amount")) and _num(r.get("at"))))


# ---- 1.8 save safety (S2): one bad value never half-loads a game ------------
# A save is put right value by value before any of it is read: a value of
# the wrong kind (nothing, a list where a number goes, ...) is set back or
# dropped. Before 1.8 one such value could stop load_game part-way and leave
# the rest of the game at new-game values, which the next autosave wrote
# over the real game. A save that needed any of this counts as damaged: the
# last good copy (.bak) is tried first, and the damaged file is kept aside.
# The maps in a save and what each entry must be: "n" a number, "nb" a
# number or yes/no, "D" a record, "A" a list of numbers.
const SAVE_MAPS := {
	"prices": "n", "fair_log": "n", "coin_shift": "n", "trends": "n", "moods": "n", "mine_eff": "n", "counters": "n",
	"market.ath": "n", "rebirth.nodes": "nb", "achieved": "nb", "unlocks.open": "nb", "unlocks.seen": "nb", "upgrades": "nb", "synergies": "nb", "items": "nb", "mergers": "nb",
	"biz": "D", "props": "D", "coins": "D", "shares": "D",
	"price_hist": "A", "hist_q": "A", "hist_h": "A", "hist_m": "A",
}
# Fields that always have one kind (so even a lone record is checked), with
# the value a damaged one takes (what the game reads when it is missing).
const SAVE_FIELDS := {
	"biz": {"stage": 1, "units": 1, "cond": 1.0, "invested": 0.0, "exp_until": 0.0, "mb": 0, "mp": 0, "model": 1, "acc_p": 0.0, "acc_t": 0.0},
	"props": {"held": 0.0},
	"coins": {"qty": 0.0, "cost": 0.0, "staked": 0.0, "stake_until": 0.0},
	"shares": {"qty": 0.0, "cost": 0.0, "held": 0.0},
	"calendar": {"box": 0, "day": -1, "week": 0},
	"bank": {"saved": 0.0},
	"casino": {"chips": 0.0},
	"miners": {"n": 0, "hash": 0.0},
	"rebirth": {"count": 0, "earned": 0},
	"daily": {"day": -1, "tasks": []},
	"weekly": {"week": -1, "tasks": []},
	"monthly": {"month": -1, "tasks": []},
}
# Fields each save version brought in (the newest one present says the save
# is at least that version), for a save whose version number is damaged.
const SAVE_MARKS := [[43, "mega"], [39, "unlocks"], [38, "pip"], [37, "rbp_x"], [35, "bot"], [34, "sol_version"], [32, "map"], [30, "market"], [29, "videos"], [28, "pc"], [26, "smart_spend"], [25, "house_seed"],
	[24, "auto_deposit"], [22, "calendar"], [21, "div_reinvest"], [19, "season"], [17, "bank"], [16, "auto_level"],
	[14, "casino"], [13, "rebirth"], [12, "rewards"], [11, "upgrades"], [8, "synergies"], [4, "home"]]
const SAVE_KEEP_OLD := 2   # S3: copies of a save from before an update kept (save.v<N>.json)


static func save_version_of(d: Dictionary) -> int:
	## The save's version: its number when that is a whole number from 1 up;
	## when it is damaged ("x", -1, nothing, 2.5), the newest version whose
	## fields the save holds, so a new game is never upgraded again from the
	## start (which would wipe what it has).
	if save_version_sound(d):
		return int(float(d.get("version", 1)))
	var v = d.get("version")
	if typeof(v) == TYPE_STRING and (v as String).is_valid_int() and int(v) >= 1 and int(v) <= 100000:
		return int(v)
	return _version_floor(d)


static func save_version_sound(d: Dictionary) -> bool:
	## False when the saved number had to be put right (save_version_of).
	## pt4: a save with no number at all goes by its fields too (read as v1,
	## every step ran again and wiped the channel, videos and PC apps).
	if not d.has("version"):
		return false
	var v = d.get("version")
	return _num(v) and is_finite(float(v)) and float(v) >= 1.0 and float(v) <= 100000.0 and float(v) == floor(float(v))


static func _version_floor(d: Dictionary) -> int:
	var best := 1
	for mk in SAVE_MARKS:
		if d.has(mk[1]):
			best = maxi(best, int(mk[0]))
	if best >= 30 and typeof(d.get("channel")) == TYPE_DICTIONARY and (d["channel"] as Dictionary).has("up_pday"):
		best = maxi(best, 31)
	if best >= 32 and typeof(d.get("channel")) == TYPE_DICTIONARY and (d["channel"] as Dictionary).has("boost_n"):
		best = maxi(best, 33)   # the channel's starter boost: v33 never runs twice (it moves live videos' ages)
	if best >= 33 and d.has("sol_version"):
		best = maxi(best, 34)
	if best >= 38 and typeof(d.get("channel")) == TYPE_DICTIONARY and (d["channel"] as Dictionary).has("st_g"):
		best = maxi(best, 40)   # the grace day (C6)
	if best >= 35 and typeof(d.get("counters")) == TYPE_DICTIONARY and (d["counters"] as Dictionary).has("run_earned"):
		best = maxi(best, 36)
	if best >= 14 and typeof(d.get("casino")) == TYPE_DICTIONARY and (d["casino"] as Dictionary).has("night"):
		best = maxi(best, 42)   # the Casino night's record (C5): its step never runs again over a finished night
	return best


static func _kind_of(v) -> String:
	if _num(v):
		return "n"
	match typeof(v):
		TYPE_BOOL:
			return "b"
		TYPE_STRING, TYPE_STRING_NAME:
			return "s"
		TYPE_DICTIONARY:
			return "D"
		TYPE_ARRAY:
			return "A"
		TYPE_NIL:
			return ""
	return "?"


static func _fits(v, want: String) -> bool:
	match want:
		"nb":
			return _num(v) or typeof(v) == TYPE_BOOL
		"n":
			return _num(v) and is_finite(float(v))
	return _kind_of(v) == want


func tidy_save(d: Dictionary) -> int:
	## Puts right every value of the wrong kind before a save is read (S2).
	## Returns how many it changed: 0 for a sound save. The new game's own
	## fields (load_game resets the state first) say what kind each is.
	var ref := to_dict()
	var n := 0
	for k in d.keys():
		if ref.has(k) and not _same_kind(d[k], ref[k]):
			d[k] = _copy_of(ref[k])
			n += 1
			GameLog.warn("save", "Field %s was damaged: set back" % k)
			continue
		if typeof(d[k]) == TYPE_NIL:
			d.erase(k)
			n += 1
			continue
		n += _tidy_in(d, k, ref.get(k), String(k), 1)
	return n


static func _copy_of(v):
	return v.duplicate(true) if typeof(v) in [TYPE_DICTIONARY, TYPE_ARRAY] else v


func _tidy_in(parent, key, ref, path: String, depth: int) -> int:
	var v = parent[key]
	if depth > 12:
		return 0
	if typeof(v) == TYPE_DICTIONARY:
		if SAVE_MAPS.has(path):
			return _tidy_map(v, String(SAVE_MAPS[path]), path, depth)
		return _tidy_dict(v, ref if typeof(ref) == TYPE_DICTIONARY else {}, path, depth)
	if typeof(v) == TYPE_ARRAY:
		return _tidy_list(v, ref if typeof(ref) == TYPE_ARRAY else [], path, depth, false)
	return 0


func _tidy_dict(v: Dictionary, ref: Dictionary, path: String, depth: int) -> int:
	## A record: a field the new game has keeps its kind (else it takes the
	## new game's value); a field with nothing in it goes.
	var n := 0
	var nums: Dictionary = SAVE_FIELDS.get(path, {})
	for k in v.keys():
		var r = ref.get(k)
		if nums.has(k) and not _fits(v[k], _kind_of(nums[k])):
			v[k] = _copy_of(nums[k])
			n += 1
			continue
		if typeof(r) != TYPE_NIL and not _same_kind(v[k], r):
			v[k] = _copy_of(r)
			n += 1
			continue
		if typeof(v[k]) == TYPE_NIL:
			v.erase(k)
			n += 1
			continue
		n += _tidy_in(v, k, r, path + "." + String(k), depth + 1)
	return n


static func _most_kinds(records: Array) -> Dictionary:
	## field -> the kind most records give it (only when at least two agree
	## and they are more than half of those that have it).
	var votes := {}
	for rec in records:
		if typeof(rec) != TYPE_DICTIONARY:
			continue
		for f in rec.keys():
			var t := _kind_of(rec[f])
			if t == "":
				continue
			if not votes.has(f):
				votes[f] = {}
			votes[f][t] = int(votes[f].get(t, 0)) + 1
	var out := {}
	for f in votes.keys():
		var total := 0
		var best := ""
		for t in votes[f].keys():
			total += int(votes[f][t])
			if best == "" or int(votes[f][t]) > int(votes[f][best]):
				best = t
		if int(votes[f][best]) >= 2 and int(votes[f][best]) * 2 > total:
			out[f] = best
	return out


func _tidy_records(records: Array, nums: Dictionary, path: String, depth: int) -> int:
	## Records side by side (companies, holdings, goals): a field must be a
	## number where it always is one, and else the kind most of them give it.
	## A wrong one takes its default, or the value another record has.
	var n := 0
	var most := _most_kinds(records)
	for rec in records:
		for f in (rec as Dictionary).keys():
			var y = rec[f]
			var want: String = _kind_of(nums[f]) if nums.has(f) else String(most.get(f, ""))
			if typeof(y) == TYPE_NIL or (want != "" and not _fits(y, want)):
				if nums.has(f):
					rec[f] = _copy_of(nums[f])
				else:
					var like = null
					for other in records:
						if (other as Dictionary).has(f) and want != "" and _fits(other[f], want):
							like = _copy_of(other[f])
							break
					if typeof(like) == TYPE_NIL:
						rec.erase(f)
					else:
						rec[f] = like
				n += 1
				continue
			n += _tidy_in(rec, f, null, path + ".*." + String(f), depth + 2)
	return n


func _tidy_map(v: Dictionary, kind: String, path: String, depth: int) -> int:
	## A map of ids (prices, companies, holdings, price lists): an entry of
	## the wrong kind goes (the game fills a missing price from its fair
	## price or its start).
	var n := 0
	for id in v.keys():
		if not _fits(v[id], kind):
			v.erase(id)
			n += 1
	if kind == "D":
		n += _tidy_records(v.values(), SAVE_FIELDS.get(path, {}), path, depth)
	elif kind == "A":
		for id in v.keys():
			n += _tidy_list(v[id], [0.0], path + ".*", depth + 1, true)
	return n


func _tidy_list(a: Array, ref: Array, path: String, depth: int, strict: bool) -> int:
	## A list: its items have the kind of the new game's first item, or the
	## kind most of them have. A record or list of the wrong kind goes; a
	## plain value that is missing (or a record where a number goes) takes
	## its neighbour's value, so lists of prices and flags keep their length.
	if a.is_empty():
		return 0
	var want := ""
	if not ref.is_empty():
		want = _kind_of(ref[0])
	else:
		var counts := {}
		for x in a:
			var t := _kind_of(x)
			if t != "":
				counts[t] = int(counts.get(t, 0)) + 1
		for t in counts.keys():
			if int(counts[t]) * 2 > a.size():
				want = t
	if want == "" or want == "?":
		return 0
	var n := 0
	if want == "D" or want == "A":
		var i := a.size() - 1
		while i >= 0:
			if _kind_of(a[i]) != want:
				a.remove_at(i)
				n += 1
			i -= 1
		if want == "D":
			n += _tidy_records(a, {}, path, depth)
		else:
			for x in a:
				n += _tidy_list(x, [], path + "[]", depth + 1, false)
		return n
	var bad: Array = []
	for i in a.size():
		var t := _kind_of(a[i])
		if t == "" or t == "D" or t == "A" or (strict and not _fits(a[i], want)):
			bad.append(i)
	if bad.size() == a.size():
		a.clear()
		return 1
	for i in bad:
		var j: int = i
		while j >= 0 and bad.has(j):
			j -= 1
		if j < 0:
			j = i
			while bad.has(j):
				j += 1
		a[i] = a[j]
		n += 1
	return n


func _keep_old_save(path: String, ver: int) -> void:
	## S3: before an update upgrades a save, the file as it was is kept once
	## as save.v<old>.json. Only the newest SAVE_KEEP_OLD of these stay.
	if ver >= SAVE_VERSION or sim_time >= 0.0:
		return
	var keep := slot_dir + "save.v%d.json" % ver
	if not FileAccess.file_exists(keep):
		if DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(keep)) == OK:
			GameLog.info("save", "Kept the v%d save before upgrading it (%s)" % [ver, keep.get_file()])
	var found: Array = []
	for f in DirAccess.get_files_at(ProjectSettings.globalize_path(slot_dir)):
		var m := _OLD_SAVE.search(f)
		if m != null:
			found.append(int(m.get_string(1)))
	found.sort()
	while found.size() > SAVE_KEEP_OLD:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(slot_dir + "save.v%d.json" % int(found.pop_front())))


static var _OLD_SAVE := RegEx.create_from_string("^save\\.v(\\d+)\\.json$")


static func pre_update_files(dir: String) -> Array:
	## pt4: the copies kept before an update (save.v<N>.json) in a game's
	## folder, newest version first: [{path, at, ver}] (at: the file's time).
	var out: Array = []
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(dir)):
		return out
	for f in DirAccess.get_files_at(ProjectSettings.globalize_path(dir)):
		var m := _OLD_SAVE.search(f)
		if m != null:
			out.append({"path": dir + f, "at": float(FileAccess.get_modified_time(dir + f)), "ver": int(m.get_string(1))})
	out.sort_custom(func(a, b): return int(a["ver"]) > int(b["ver"]))
	return out


static func _app_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", ""))


func _load_kept(d: Dictionary) -> bool:
	## S2: the game now holds what the file held where it matters most
	## (cash, companies, properties, holdings, the bank, rebirths).
	if _num(d.get("cash")) and not is_equal_approx(cash, float(d["cash"])):
		return false
	for k in ["biz", "props", "coins", "shares"]:
		var have: Dictionary = get(k)
		if typeof(d.get(k)) == TYPE_DICTIONARY and have.size() != (d[k] as Dictionary).size():
			return false
	if typeof(d.get("bank")) == TYPE_DICTIONARY and _num(d["bank"].get("saved")) and not is_equal_approx(float(bank.get("saved", 0.0)), float(d["bank"]["saved"])):
		return false
	if typeof(d.get("rebirth")) == TYPE_DICTIONARY and _num(d["rebirth"].get("count")) and int(rebirth.get("count", 0)) != int(d["rebirth"]["count"]):
		return false
	return true


func _hold_damaged() -> void:
	## S2: a save that didn't load whole is never saved over: the file is
	## kept aside too, and a page says so (SaveBlockedPage).
	GameLog.error("save", "The save didn't load whole: not saved over, kept as %s" % SAVE_CORRUPT.get_file())
	save_blocked = true
	save_held = "damaged"
	load_notice = "Save not read in full. Nothing was changed."
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.copy_absolute(ProjectSettings.globalize_path(SAVE_PATH), ProjectSettings.globalize_path(SAVE_CORRUPT))


# ==== 1.8 save slots ========================================================
# Up to SLOT_MAX games on one device, each a whole game in its own files.
# Game 1 is the save.json every Sol has had (nothing moves, so no risk to an
# existing save); the others live in user://slots/<n>/, each with its own
# .bak, copies, backups and auto-backup file. Which game is open and their
# names belong to the device (user://slots.json), as do the display and
# sound settings (they follow you from game to game) and the restore guard
# (one file for the device: a game can't be copied into a second slot and
# used as an undo).
const SLOT_MAX := 3
const SLOTS_FILE := "user://slots.json"
const SLOT_NAME_MAX := 20
var slot := 1
var slot_dir := "user://"


static func slot_dir_of(n: int) -> String:
	return "user://" if n <= 1 else "user://slots/%d/" % n


func _use_slot(n: int) -> void:
	slot = clampi(n, 1, SLOT_MAX)
	slot_dir = slot_dir_of(slot)
	if slot > 1:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(slot_dir))
	SAVE_PATH = slot_dir + "save.json"
	SAVE_TMP = slot_dir + "save.json.tmp"
	SAVE_BAK = slot_dir + "save.json.bak"
	SAVE_CORRUPT = slot_dir + "save.corrupt.json"
	SAVE_PRE_RESET = slot_dir + "save.pre_reset.json"
	SAVE_PRE_RESTORE = slot_dir + "save.pre_restore.json"


func _slots_read() -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string(SLOTS_FILE)) if FileAccess.file_exists(SLOTS_FILE) else null
	if typeof(d) != TYPE_DICTIONARY:
		d = {}
	if not _num(d.get("current")):
		d["current"] = 1
	if typeof(d.get("names")) != TYPE_DICTIONARY:
		d["names"] = {}
	return d


func _slots_write(d: Dictionary) -> void:
	var f := FileAccess.open(SLOTS_FILE, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(d))
		f.close()


func _open_saved_slot() -> void:
	## At start: the game that was open last time.
	if sim_time >= 0.0:
		return
	_use_slot(int(_slots_read()["current"]))


func slot_name(n: int) -> String:
	var nm = _slots_read()["names"].get(str(n), "")
	return String(nm) if typeof(nm) == TYPE_STRING and String(nm) != "" else "Game %d" % n


func rename_slot(n: int, name: String) -> String:
	## A game's own name (letters and spaces, at most SLOT_NAME_MAX). Returns
	## the name kept.
	var clean := ""
	for ch in name.strip_edges():
		if ch.unicode_at(0) >= 32 and ch.unicode_at(0) != 127:
			clean += ch
	clean = clean.substr(0, SLOT_NAME_MAX).strip_edges()
	var d := _slots_read()
	if clean == "" or clean == "Game %d" % n:
		d["names"].erase(str(n))
	else:
		d["names"][str(n)] = clean
	_slots_write(d)
	changed.emit()
	return slot_name(n)


func _slot_file(n: int) -> Dictionary:
	## A slot's saved game (main, else .bak, else its newest older copy),
	## read: {} when it has none that reads.
	return _dir_game(slot_dir_of(n))


static func _bin_dir(n: int) -> String:
	return "user://slots/deleted-%d/" % n


static func _dir_game(dir: String) -> Dictionary:
	## The game in a folder, as switching to it would find it (main, .bak,
	## the older copies, the copies kept before an update): {} when none reads.
	var paths: Array = [dir + "save.json", dir + "save.json.bak"]
	var ring := ProjectSettings.globalize_path(dir + "backups/")
	if DirAccess.dir_exists_absolute(ring):
		var names: Array = []
		for f in DirAccess.get_files_at(ring):
			if _RING_NAME.search(f) != null:
				names.append(f)
		names.sort()
		names.reverse()
		for f in names:
			paths.append(dir + "backups/" + f)
	for f in pre_update_files(dir):
		paths.append(String(f["path"]))
	for p in paths:
		if FileAccess.file_exists(p) and GameLog.file_size(p) <= 50 * 1024 * 1024:
			var d = JSON.parse_string(FileAccess.get_file_as_string(p))
			if typeof(d) == TYPE_DICTIONARY:
				return d
	return {}


func slot_used(n: int) -> bool:
	return n == slot or FileAccess.file_exists(slot_dir_of(n) + "save.json") or FileAccess.file_exists(slot_dir_of(n) + "save.json.bak")


func slot_summary(n: int) -> Dictionary:
	## For the Saves page: name, whether it holds a game, its cash, net
	## worth and when it was last played (the open game: live figures).
	var out := {"n": n, "name": slot_name(n), "used": slot_used(n), "open": n == slot, "cash": 0.0, "worth": 0.0, "played": 0.0, "newer": false, "damaged": false}
	if n == slot:
		out["cash"] = cash
		out["worth"] = net_worth()
		out["played"] = now()
		return out
	var d := _slot_file(n)
	if d.is_empty():
		out["damaged"] = bool(out["used"])   # pt4: files there, none reads (not "Cash £0 · never")
		return out
	out["cash"] = float(d["cash"]) if _num(d.get("cash")) else 0.0
	out["worth"] = saved_worth(d)
	out["played"] = float(d["saved_at"]) if _num(d.get("saved_at")) else 0.0
	out["newer"] = save_version_of(d) > SAVE_VERSION
	return out


static func saved_worth(d: Dictionary) -> float:
	## A saved game's net worth: as it was saved (pt4), else (a save from
	## before) the newest point of its Stats chart.
	var cn = d.get("counters")
	if typeof(cn) == TYPE_DICTIONARY and _num(cn.get("worth_saved")):
		return float(cn["worth_saved"])
	var h = d.get("history", [])
	if typeof(h) == TYPE_ARRAY and not (h as Array).is_empty() and typeof(h.back()) == TYPE_ARRAY and (h.back() as Array).size() > 1 and _num(h.back()[1]):
		return float(h.back()[1])
	return 0.0


func switch_slot(n: int) -> String:
	## Saves this game, then opens game n (a new game when it has none).
	## Returns "" when it worked, else why not (nothing changed then). Like
	## a restore, the pages keep running and redraw from game_reset.
	if n < 1 or n > SLOT_MAX or n == slot or sim_time >= 0.0:
		return "That game is already open." if n == slot else "No such game."
	var keep_ui := {}
	for k in SETTINGS_UI:
		if ui.has(k):
			keep_ui[k] = ui[k]
	var keep_dev := {"vibrate": vibrate, "reduce_motion": reduce_motion, "sci": sci}
	if save_held == "":
		leaving.emit()
		_end_visit()
		save_game()
		auto_backup_now("switch")
	var old := slot
	var fresh := not slot_used(n)   # a new game: never anyone's twin
	_use_slot(n)
	_reset_memory()
	_switching = true
	load_held()
	_switching = false
	var why := ""
	if save_held != "":
		why = "That game is from a newer Sol." if save_held == "newer" else "That game couldn't be read in full. It was kept as it is."
	elif not fresh:
		# pt3 B: one game in one slot (a twin made some other way is never
		# opened: playing one and opening the other would be an undo).
		var twin := _slot_with_game(started_at, slot)
		if twin > 0:
			why = "That game is also in %s. Delete one of them first." % slot_name(twin)
	if why != "":
		GameLog.info("save", "Game %d not opened (%s)" % [n, save_held if save_held != "" else "twin"])
		_use_slot(old)
		_reset_memory()
		load_held()
		return why
	for k in keep_ui.keys():
		ui[k] = keep_ui[k]
	vibrate = bool(keep_dev["vibrate"])
	reduce_motion = bool(keep_dev["reduce_motion"])
	sci = bool(keep_dev["sci"])
	ui["sci"] = sci
	var d := _slots_read()
	d["current"] = slot
	_slots_write(d)
	GameLog.info("save", "Opened game %d" % slot)
	recalc()
	save_game()   # a new game in an empty slot is on disk at once
	game_reset.emit()
	changed.emit()
	return ""


var _switching := false   # pt4: load_game runs for switch_slot (a game that can't be read is held, not started over)


func _reset_memory() -> void:
	## What a game keeps in memory besides its fields (load_game resets those).
	_guard = {}
	_last_sig = 0
	_last_save_ms = -100000
	save_failing = false
	_heavy_cache.clear()
	_rb_cache = {}
	_auto_bk_at = -1.0e12


func delete_slot(n: int) -> bool:
	## Deletes a game that isn't open: its files move to
	## user://slots/deleted-<n>/ (the last deleted game of each slot can come
	## back once with undelete_slot).
	if n == slot or n < 1 or n > SLOT_MAX or not slot_used(n):
		return false
	var bin := _bin_dir(n)
	_wipe_dir(bin)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(bin))
	_move_game(slot_dir_of(n), bin)
	var d := _slots_read()
	d["names"].erase(str(n))
	_slots_write(d)
	_auto_cfg_drop(n)
	GameLog.info("save", "Deleted game %d (kept to undo once)" % n)
	changed.emit()
	return true


func undelete_slot(n: int) -> bool:
	var bin := _bin_dir(n)
	if n == slot or slot_used(n) or not FileAccess.file_exists(bin + "save.json"):
		return false
	# pt3 B: never a second copy of a game that is in a slot now (its code
	# restored after the delete): the deleted one would be an undo.
	var d := _dir_game(bin)
	if _num(d.get("started_at")) and _slot_with_game(float(d["started_at"]), n) > 0:
		GameLog.info("save", "Game %d not brought back: the same game is in another slot" % n)
		return false
	if n > 1:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(slot_dir_of(n)))
	_move_game(bin, slot_dir_of(n))
	_wipe_dir(bin)
	changed.emit()
	return true




static func _game_files(dir: String) -> Array:
	## A game's own files in its folder (never another slot's folder).
	var out: Array = []
	for f in DirAccess.get_files_at(dir):
		if f.begins_with("save."):
			out.append(f)
	return out


func _move_game(from: String, to: String) -> void:
	for f in _game_files(from):
		DirAccess.rename_absolute(ProjectSettings.globalize_path(from + f), ProjectSettings.globalize_path(to + f))
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(from + "backups")):
		DirAccess.rename_absolute(ProjectSettings.globalize_path(from + "backups"), ProjectSettings.globalize_path(to + "backups"))


static func _wipe_dir(dir: String) -> void:
	var abs := ProjectSettings.globalize_path(dir)
	if not DirAccess.dir_exists_absolute(abs):
		return
	for sub in DirAccess.get_directories_at(abs):
		_wipe_dir(dir + sub + "/")
	for f in DirAccess.get_files_at(abs):
		DirAccess.remove_absolute(abs.path_join(f))
	DirAccess.remove_absolute(abs)


func game_in_other_slot(started: float) -> int:
	## The other slot holding the game that started at `started` (0: none),
	## or minus the slot whose deleted game it is (pt3 B: a deleted game that
	## can still come back counts; one whose slot holds a game again can't).
	var n := _slot_with_game(started, slot)
	if n > 0:
		return n
	for b in range(1, SLOT_MAX + 1):
		if not can_undelete(b):
			continue
		var d := _dir_game(_bin_dir(b))
		if _num(d.get("started_at")) and _same_start(float(d["started_at"]), started):
			return -b
	return 0


static func _same_start(a: float, b: float) -> bool:
	## The same game: its start time (saved to a hundredth of a second or
	## better). Two games started a second apart are two games.
	return absf(a - b) < 0.01


func can_undelete(n: int) -> bool:
	return n != slot and not slot_used(n) and FileAccess.file_exists(_bin_dir(n) + "save.json")


func _slot_with_game(started: float, skip: int) -> int:
	## The slot (not `skip`) holding the game that started at `started`: the
	## open game from memory, the others from their files (0: none).
	for n in range(1, SLOT_MAX + 1):
		if n == skip:
			continue
		var st := started_at if n == slot else -1.0
		if n != slot:
			var d := _slot_file(n)
			st = float(d["started_at"]) if _num(d.get("started_at")) else -1.0
		if st >= 0.0 and _same_start(st, started):
			return n
	return 0


# ==== 1.8 rolling backups ===================================================
# Besides .bak, each game keeps a few older good copies in <slot>/backups/:
# the save as it was at the start of each of the last RING_SESSIONS visits,
# plus the newest one of each of the last RING_DAYS days. A copy is only ever
# a file that has just loaded clean (or was just written and read back), so
# every copy is a good one. Load falls back through them, newest first, when
# the main file and .bak can't be used, before it ever starts a new game.
const RING_SESSIONS := 3
const RING_DAYS := 3
const RING_DAY_S := 86400.0
var _ring_day_at := 0.0


func ring_dir() -> String:
	return slot_dir + "backups/"


func ring_files() -> Array:
	## The copies, newest first: [{path, at}].
	var out: Array = []
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(ring_dir())):
		return out   # pt4: none yet (reading a missing folder logs an engine error)
	for f in DirAccess.get_files_at(ProjectSettings.globalize_path(ring_dir())):
		var m := _RING_NAME.search(f)
		if m != null:
			out.append({"path": ring_dir() + f, "at": float(m.get_string(1))})
	out.sort_custom(func(a, b): return float(a["at"]) > float(b["at"]))
	return out


static var _RING_NAME := RegEx.create_from_string("^save-(\\d+)\\.json$")


func _ring_keep(from: String) -> void:
	## Copies a good save file into the ring, then keeps only what the ring
	## holds (the newest RING_SESSIONS, and the newest of each of the last
	## RING_DAYS days).
	if sim_time >= 0.0 or not FileAccess.file_exists(from):
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ring_dir()))
	var t := int(Time.get_unix_time_from_system())
	var dest := ring_dir() + "save-%d.json" % t
	if FileAccess.file_exists(dest):
		return
	if DirAccess.copy_absolute(ProjectSettings.globalize_path(from), ProjectSettings.globalize_path(dest)) != OK:
		return
	_ring_day_at = float(t)
	_ring_prune()


func _ring_prune() -> void:
	var files := ring_files()
	var keep := {}
	for i in mini(RING_SESSIONS, files.size()):
		keep[files[i]["path"]] = true
	var days := {}
	for f in files:
		var day := int(floor(float(f["at"]) / RING_DAY_S))
		if not days.has(day) and days.size() < RING_DAYS:
			days[day] = true
			keep[f["path"]] = true
	for f in files:
		if not keep.has(f["path"]):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(String(f["path"])))


func _ring_daily() -> void:
	## A game left running for days still gets its day's copy: the main
	## file was just written and read back (_write_tmp), so it is good.
	if sim_time < 0.0 and Time.get_unix_time_from_system() - _ring_day_at >= RING_DAY_S:
		_ring_keep(SAVE_PATH)


func older_copies() -> Array:
	## Settings > Restore an older copy: the ring and .bak, newest first,
	## each with its time and cash: [{path, at, cash, worth}].
	var out: Array = []
	var list := ring_files()
	if FileAccess.file_exists(SAVE_BAK):
		list.append({"path": SAVE_BAK, "at": float(FileAccess.get_modified_time(SAVE_BAK))})
	list.append_array(pre_update_files(slot_dir))   # pt4: the copies kept before an update too
	for f in list:
		var j := JSON.new()
		if j.parse(FileAccess.get_file_as_string(String(f["path"]))) != OK:
			continue
		var d = j.data
		if typeof(d) != TYPE_DICTIONARY or not _num(d.get("cash")):
			continue
		var at := float(d["saved_at"]) if _num(d.get("saved_at")) else float(f["at"])
		out.append({"path": f["path"], "at": at, "cash": float(d["cash"]), "worth": saved_worth(d)})
	out.sort_custom(func(a, b): return float(a["at"]) > float(b["at"]))
	# pt4: rows show the minute, so one copy per minute (the newest): two
	# rows saying the same time read as a mistake.
	var seen := {}
	var kept: Array = []
	for c in out:
		var m := int(floor(float(c["at"]) / 60.0))
		if not seen.has(m):
			seen[m] = true
			kept.append(c)
	return kept


func restore_copy(path: String) -> bool:
	## Puts an older copy back, through the same checks as a backup code (the
	## restore guard too: an older copy can't undo a bet or a trade).
	restore_error = ""
	if not FileAccess.file_exists(path) or GameLog.file_size(path) > 50 * 1024 * 1024:
		restore_error = "That copy is gone."
		return false
	var raw := FileAccess.get_file_as_string(path).to_utf8_buffer()
	var code := BACKUP_PREFIX + str(raw.size()) + ":" + Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_GZIP))
	return restore_code(code)


# ==== 1.8 PC: keep a backup file up to date ===================================
# Once a backup file has been saved or loaded on a computer, Sol can write
# that same file again: every AUTO_BK_EVERY_S of play, on quit, on a switch
# of game and after a rebirth. To a .tmp beside it first, read back, then
# renamed over it, so a crash never leaves it half written. The file's path
# lives only in user://autobackup.cfg on this computer (one per game): never
# in the save, a backup code, the log or a problem report. A folder that is
# gone or can't be written turns it off, with a short line in Settings.
const AUTO_BK_CFG := "user://autobackup.cfg"
const AUTO_BK_EVERY_S := 600.0
var _auto_bk_at := -1.0e12   # unix time of the last write this session


func _auto_cfg() -> ConfigFile:
	var c := ConfigFile.new()
	c.load(AUTO_BK_CFG)
	return c


func auto_backup() -> Dictionary:
	## This game's setting: {path, on, at (unix, 0 never), note}.
	var c := _auto_cfg()
	var sec := "slot%d" % slot
	return {"path": String(c.get_value(sec, "path", "")), "on": bool(c.get_value(sec, "on", false)),
		"at": float(c.get_value(sec, "at", 0.0)), "note": String(c.get_value(sec, "note", ""))}


func set_auto_backup_file(path: String) -> void:
	## A backup file was just saved to or loaded from `path`: it becomes the
	## file kept up to date, on by default.
	if not desktop or path == "":
		return
	var c := _auto_cfg()
	var sec := "slot%d" % slot
	var same := String(c.get_value(sec, "path", "")) == path
	c.set_value(sec, "path", path)
	if not same:
		c.set_value(sec, "on", true)
	c.set_value(sec, "note", "")
	c.save(AUTO_BK_CFG)
	GameLog.info("save", "Backup file kept up to date: %s" % path.get_file())


func set_auto_backup_on(on: bool) -> void:
	var c := _auto_cfg()
	var sec := "slot%d" % slot
	c.set_value(sec, "on", on)
	if on:
		c.set_value(sec, "note", "")
	c.save(AUTO_BK_CFG)
	if on:
		auto_backup_now("on")


func _auto_cfg_drop(n: int) -> void:
	var c := _auto_cfg()
	if c.has_section("slot%d" % n):
		c.erase_section("slot%d" % n)
		c.save(AUTO_BK_CFG)


func _auto_backup_tick() -> void:
	if sim_time < 0.0 and Time.get_unix_time_from_system() - _auto_bk_at >= AUTO_BK_EVERY_S:
		auto_backup_now("timer")


func auto_backup_now(why: String) -> bool:
	## Writes the backup file now if it is on (PC). False when it didn't.
	if not desktop or sim_time >= 0.0 or save_held != "" or not _load_whole:
		return false
	var a := auto_backup()
	if not bool(a["on"]) or String(a["path"]) == "":
		return false
	_auto_bk_at = Time.get_unix_time_from_system()
	var path := String(a["path"])
	var dir := path.get_base_dir()
	var err := ""
	if not DirAccess.dir_exists_absolute(dir):
		err = "The backup file's folder is gone. Kept up to date: off."
	else:
		var text := backup_code() + "\n"
		var tmp := path + ".tmp"
		var f := FileAccess.open(tmp, FileAccess.WRITE)
		if f == null:
			err = "Sol can't write the backup file there. Kept up to date: off."
		else:
			f.store_string(text)
			f.close()
			if FileAccess.get_file_as_string(tmp) != text:
				err = "The backup file didn't write in full. Kept up to date: off."
			elif DirAccess.rename_absolute(tmp, path) != OK:
				DirAccess.remove_absolute(path)
				if DirAccess.rename_absolute(tmp, path) != OK:
					err = "Sol can't replace the backup file. Kept up to date: off."
		if err != "":
			DirAccess.remove_absolute(tmp)
	var c := _auto_cfg()
	var sec := "slot%d" % slot
	if err != "":
		c.set_value(sec, "on", false)
		c.set_value(sec, "note", err)
		c.save(AUTO_BK_CFG)
		GameLog.warn("save", "Backup file not kept up to date (%s)" % why)
		return false
	c.set_value(sec, "at", _auto_bk_at)
	c.save(AUTO_BK_CFG)
	GameLog.info("save", "Backup file written (%s)" % why)
	return true


func load_held() -> void:
	## load_game, then (S2) a load that stopped part-way, before it could
	## check itself, is held too: nothing is saved over the file.
	load_game()
	if not _load_whole and save_held == "":
		_hold_damaged()


func load_game() -> void:
	_reset_state()
	load_notice = ""
	save_blocked = false
	save_held = ""
	save_newer = ""
	_main_good = false
	_load_whole = false
	var d := _pick_save()
	if d.is_empty():
		if not save_blocked and load_notice == "":
			GameLog.info("save", "No save found, new game")
		_load_whole = true
		_init_market()
		recalc()
		_record_history()
		_start_visit()
		return
	_drop_unknown(d)
	GameLog.info("save", "Loaded save v%d (%s)" % [int(_field(d, "version", 1)), GameLog.bytes(GameLog.file_size(SAVE_PATH))])
	cash = float(_field(d, "cash", 0.0))
	total_earned = float(_field(d, "total_earned", 0.0))
	level = clampi(int(_field(d, "level", 1)), 1, Data.MAX_LEVEL)
	taps = int(_field(d, "taps", 0))
	boost_until = float(_field(d, "boost_until", 0.0))
	boost_ready_at = float(_field(d, "boost_ready_at", 0.0))
	boosts_used = int(_field(d, "boosts_used", 0))
	ibost_until = float(_field(d, "ibost_until", 0.0))
	ibost_ready_at = float(_field(d, "ibost_ready_at", 0.0))
	biz = _field(d, "biz", {})
	shares = _field(d, "shares", {})
	coins = _field(d, "coins", {})
	prices = _field(d, "prices", {})
	price_hist = _field(d, "price_hist", {})
	hist_q = _field(d, "hist_q", {})
	hist_h = _field(d, "hist_h", {})
	hist_m = _field(d, "hist_m", {})
	market = _market_clean(d.get("market"))
	moods = _field(d, "moods", {})
	coin_shift = _field(d, "coin_shift", {})
	trends = _field(d, "trends", {})
	fair_log = _field(d, "fair_log", {})
	# A coin far below its start can save at under 1e-17, which JSON reads
	# back as 0: rebuild it from its fair price (kept in log), never £0.
	# 1.8: also a price that was damaged (tidy_save dropped it).
	for fk in fair_log.keys():
		if _num(fair_log[fk]) and not (_num(prices.get(fk)) and float(prices[fk]) > 0.0) and Data.coin(String(fk)).size() > 0:
			prices[fk] = exp(float(fair_log[fk]))
	news = _field(d, "news", [])
	props = _field(d, "props", {})
	items = _field(d, "items", {})
	home = clampi(int(_field(d, "home", 0)), 0, Data.HOMES.size() - 1)
	mergers = _field(d, "mergers", {})
	synergies = _field(d, "synergies", {})
	miners = _field(d, "miners", {"n": 0, "hash": 0.0})
	mine_target = String(_field(d, "mine_target", ""))
	upgrades = _field(d, "upgrades", {})
	away_lv = clampi(int(_field(d, "away_lv", 0)), 0, Data.AWAY_STEP_PRICES.size())
	rewards = _field(d, "rewards", [])
	auto_level = clampi(int(_field(d, "auto_level", 0)), 0, Data.AUTO_LEVELS.size())
	bank = _field(d, "bank", {"saved": 0.0, "loan": {}})
	rebirth = _field(d, "rebirth", {"count": 0, "earned": 0, "nodes": {}})
	_rb_cache = {}
	casino = _field(d, "casino", {"open": false, "chips": 0.0})
	casino["night"] = night_state()   # C5: a damaged record reads as not offered
	casino["night_given"] = night_given() if is_finite(night_given()) else 0.0
	_night_gone = 0
	if not mine_target.is_empty() and _coin(mine_target).is_empty():
		mine_target = ""
	mine_eff = _field(d, "mine_eff", {})
	achieved = _field(d, "achieved", {})
	counters = _field(d, "counters", {})
	daily = _field(d, "daily", {})
	weekly = _field(d, "weekly", {})
	season = _field(d, "season", {})
	calendar = _field(d, "calendar", {})
	monthly = _field(d, "monthly", {})
	visits = _field(d, "visits", [])
	deal_wait = float(_field(d, "deal_wait", 1500.0))
	div_hour = int(_field(d, "div_hour", -1))
	deal = _field(d, "deal", {})
	ui = _field(d, "ui", {})
	streak = int(_field(d, "streak", 0))
	streak_day = int(_field(d, "streak_day", -1))
	sun_wait = float(_field(d, "sun_wait", 900.0))
	sun_day = int(_field(d, "sun_day", -1))
	sun_count = int(_field(d, "sun_count", 0))
	payouts = _field(d, "payouts", [])
	history = _field(d, "history", [])
	vibrate = bool(_field(d, "vibrate", true))
	div_reinvest = bool(_field(d, "div_reinvest", false))
	auto_deposit = bool(_field(d, "auto_deposit", false))
	smart_spend = smart_clean(_field(d, "smart_spend", {}))
	pc = _pc_clean(_field(d, "pc", {}))
	mine_autosell = bool(_field(d, "mine_autosell", false))
	bot = bot_clean(_field(d, "bot", {}))
	pip = pip_clean(_field(d, "pip", {}))
	mega = mega_clean(_field(d, "mega", {}))
	unlocks = unlocks_clean(_field(d, "unlocks", {}))
	recordings = _recs_clean(_field(d, "recordings", []))
	videos = _vids_clean(_field(d, "videos", []))
	channel = _chan_clean(_field(d, "channel", {}))
	_vid_fix_ids()
	reduce_motion = bool(_field(d, "reduce_motion", false))
	sci = bool(ui.get("sci", false))
	started_at = float(_field(d, "started_at", now()))
	house_seed = int(_field(d, "house_seed", 0.0))
	if house_seed <= 0:
		house_seed = _house_seed_for(started_at)
	map = map_clean(_field(d, "map", {}), house_seed)
	var sv = d.get("sol_version", "")
	sol_version = String(sv) if typeof(sv) == TYPE_STRING and sv.length() <= 20 else ""
	rbp_x = int(d.get("rbp_x", Data.RBP_SCALE)) if _num(d.get("rbp_x")) else Data.RBP_SCALE   # v37: _migrate brought older points up to this scale
	_init_market()
	recalc()
	# S2: every field was read and the core of the game is what the file
	# holds. If not (a step stopped part-way), nothing is saved over it.
	_load_whole = _load_kept(d)
	if not _load_whole:
		_hold_damaged()
	elif cash < -minus_most():
		# pt4: only loan payments take cash into the minus, and never past
		# about one loan; a deeper minus is a damaged value (a real one stays).
		GameLog.warn("save", "Cash %s is past any loan's minus: put right to 0" % money(cash))
		cash = 0.0
		if load_notice == "":
			load_notice = "Save damaged. Cash put right."
		recalc()
	_keep_pending_take()   # E3: after the game's id and income are in (the backup guard, a goal's reward)
	# Keep running when idle (PC): hours already paid live with nobody there
	# use up the away cap, as when coming back (so closing Sol then can't
	# start a fresh cap on top).
	var live_idle := float(counters.get("live_idle_s", 0.0))
	counters.erase("live_idle_s")
	var seen = counters.get("clock_seen", 0.0)
	_dict_at = maxf(float(_field(d, "saved_at", 0.0)), float(seen) if _num(seen) else 0.0) if sim_time < 0.0 else 0.0   # pt3 D
	apply_offline(now() - maxf(float(_field(d, "saved_at", now())), float(seen) if _num(seen) else 0.0), live_idle if is_finite(live_idle) else 0.0)
	_pc_refund_now()   # 1.7: old miners come back as cash, once (v28 migration marks it)
	if history.is_empty():
		_record_history()
	_start_visit()
	if not counters.has("rivals"):
		counters["rivals"] = float(rivals_beaten())


# The ui keys that are settings (Settings page, casino mute, backup reminder).
const SETTINGS_UI := ["tap_buzz", "sci", "news_quiet", "keep_awake", "rotate", "vol", "vol_fx", "vol_ui", "text_size", "cas_mute", "backup_at"]


func reset_game(fresh_market := false) -> void:
	GameLog.info("game", "Progress reset")
	# The game as it was, kept apart from the save rotation, so a reset can
	# be undone by hand.
	if sim_time < 0.0 and FileAccess.file_exists(SAVE_PATH):
		DirAccess.copy_absolute(ProjectSettings.globalize_path(SAVE_PATH), ProjectSettings.globalize_path(SAVE_PRE_RESET))
	if fresh_market:
		# Tests and the robot: a brand new market, so seeds repeat exactly.
		_reset_state()
		counters["run_tracked"] = 1.0   # a new game: its run times are known from the start
		counters["run_earned"] = 0.0   # 1.8.1: a new game gets the head start (an old save is past it: _migrate_v36)
		_init_market()
		recalc()
		_record_history()
		save_game()
		flush_changes()
		game_reset.emit()
		return
	# The market is the world, not your save: it carries on through a reset,
	# so resetting and then restoring a backup can't re-roll prices.
	var keep := {}
	for k in ["prices", "price_hist", "hist_q", "hist_h", "hist_m", "market", "moods", "coin_shift", "trends", "fair_log", "news"]:
		keep[k] = to_dict()[k]
	var ticks := float(counters.get("market_ticks", 0))
	# p6 F5: settings are the player's, not the game's: a reset keeps them
	# (the guide's progress goes, so it starts again).
	var keep_ui := {}
	for k in SETTINGS_UI:
		if ui.has(k):
			keep_ui[k] = ui[k]
	var keep_sci := sci
	var keep_map := {"mode": map_mode(), "town": map_town()}   # 1.8: the map choice is a setting; the seed is new
	_reset_state()
	ui = keep_ui
	sci = keep_sci
	map["mode"] = keep_map["mode"]
	map["town"] = keep_map["town"]
	prices = keep["prices"]
	price_hist = keep["price_hist"]
	hist_q = keep["hist_q"]
	hist_h = keep["hist_h"]
	hist_m = keep["hist_m"]
	market = keep["market"]
	moods = keep["moods"]
	coin_shift = keep["coin_shift"]
	trends = keep["trends"]
	fair_log = keep["fair_log"]
	news = keep["news"]
	counters["market_ticks"] = ticks
	counters["run_tracked"] = 1.0
	_init_market()
	recalc()
	_record_history()
	save_game()
	flush_changes()
	game_reset.emit()


# ==== casino ================================================================
# Opened by unlock nodes in the RBP tree (u_casino, u_tables). Chips are bought at the cage with cash and cashed out any time. Every
# round goes through casino_stake() then casino_pay(): limits are checked,
# the result is saved at once (before any animation), so closing the app
# mid-spin can't undo a loss. Limits follow base income, so the casino can't
# skip weeks: a bet is at most CASINO_MAX_BET_H hours of income, a single
# payout at most CASINO_MAX_WIN_H hours.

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
		return income_per_hour / (2.0 if ibost_active() else 1.0)
	return income_per_hour * (float(_income_parts["plain"]) + dr) / full


func casino_max_bet() -> float:
	var m := maxf(Data.CASINO_MIN_BET_CAP, base_income() * Data.CASINO_MAX_BET_H)
	return m * (2.0 if rb("casino") > 0.0 else 1.0)


func casino_max_win() -> float:
	var m := maxf(Data.CASINO_MIN_WIN_CAP, base_income() * Data.CASINO_MAX_WIN_H)
	return m * (2.0 if rb("casino") > 0.0 else 1.0)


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


func spin_wheel() -> Dictionary:
	## Spins the free wheel: {index, kind ("cash"/"chips"), amount}. Saved at once.
	if not wheel_ready():
		return {}
	if sim_time < 0.0:
		_guard_strict()   # an older backup can't come back to spin again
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
	if String(seg[0]) == "chips":
		casino["chips"] = chips() + amount
	else:
		_pay(amount)   # a gift, like every reward (Auto deposit banks it)
	casino["wheel_day"] = _today()
	_bump("wheel_spins")
	_task_progress("wheel", 1)
	GameLog.info("casino", "Wheel: %s %s" % [seg[0], money(amount)])
	recalc()
	save_game()
	flush_changes()
	return {"index": idx, "kind": String(seg[0]), "amount": amount}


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


func night_pile() -> float:
	## The pile a night would give now: Data.NIGHT_MIN minutes of income (the
	## wheel's hour, so boosts don't move it), in whole pounds.
	return floorf(wheel_hour() * Data.NIGHT_MIN / 60.0)


func night_tick() -> void:
	## Offers the night once (unlock_tick calls this about once a second), and
	## closes one that nobody is at (a game loaded mid-night, a screen lost).
	if night_state() == 0:
		if rebirths() == 0 and not casino_full() and net_worth() >= Data.NIGHT_NEED:
			casino["night"] = 1
			GameLog.info("casino", "Casino night offered")
			_save_soon = true
			_mark()
	elif night_active() and is_inside_tree():
		_night_gone = _night_gone + 1 if get_tree().get_nodes_in_group(CasinoGame.SCREEN_GROUP).is_empty() else 0
		if _night_gone >= 3:
			night_end()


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


func night_end() -> float:
	## The visit is over (left, or the chips ran out): what is left of the pile
	## comes back as cash, never more than was given. Returns the cash.
	if not night_active():
		return 0.0
	settle_jackpot()
	var pay := clampf(chips(), 0.0, night_given())
	casino["chips"] = 0.0
	casino["night"] = 3
	cash += pay
	for rk in ["tower_round", "crash_round", "slots_free"]:
		ui.erase(rk)   # a stake or free spins won on the house's chips: nothing carries on
	GameLog.info("casino", "Casino night over: %s back" % money(pay))
	recalc()
	save_game()
	flush_changes()
	return pay


func night_check() -> String:
	## The casino screens ask as they refresh: the words for a night that has
	## just ended because the chips ran out, else "".
	if night_active() and chips() < 0.01 and jackpot_pending() <= 0.0 and not casino_round_live():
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
	casino["chips"] = chips() - amount
	counters["casino_bet"] = float(counters.get("casino_bet", 0.0)) + amount
	counters["casino_rounds"] = int(counters.get("casino_rounds", 0)) + 1
	_cg_stake(amount, extra)
	if jackpot and not night_active():
		_jackpot_bet(amount)   # (a Casino night's chips are outside the jackpot)
	_guard_strict()
	_casino_save()
	flush_changes()
	return true


var casino_capped := false   # the last casino_pay hit the round limit (not just the jackpot cut)


func _casino_save() -> void:
	## Every bet and every payout is on disk the moment it happens, so closing
	## the app can't undo a loss (the UI suites read the file straight after).
	if sim_time >= 0.0:
		return
	save_game()


func casino_pay(amount: float, jackpot := true) -> float:
	## Pays a win into chips, capped. Returns what was really paid. In a
	## jackpot game a win pays JP_TRIM less, which funds the jackpot.
	## casino_capped says whether the limit cut it (the jackpot cut doesn't count).
	var due := amount * ((1.0 - Data.JP_TRIM) if jackpot else 1.0)
	amount = clampf(due, 0.0, casino_max_win())
	casino_capped = due > amount + 0.01
	if not (amount > 0.0):
		return 0.0
	casino["chips"] = chips() + amount
	counters["casino_won"] = float(counters.get("casino_won", 0.0)) + amount
	_cg_win(amount)
	if amount > float(counters.get("casino_best", 0.0)):
		counters["casino_best"] = amount
		counters["casino_best_at"] = now()
	_casino_save()
	flush_changes()
	return amount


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


func _cg_win(amount: float) -> void:
	var g = _cg()
	if g == null or amount <= 0.0:
		return
	g["won"] = float(g.get("won", 0.0)) + amount
	if not _cg_paid:
		g["wins"] = float(g.get("wins", 0.0)) + 1.0
		_cg_paid = true
	if amount > float(g.get("best", 0.0)):
		g["best"] = amount


func casino_game_stats(id: String) -> Dictionary:
	var all = counters.get("cg", {})
	return all.get(id, {}) if typeof(all) == TYPE_DICTIONARY and typeof(all.get(id)) == TYPE_DICTIONARY else {}


# ---- jackpot ------------------------------------------------------------------
# casino["pot_h"]: the shared pot in hours of base income. counters["jp_n"]: bets so far (seeds each roll,
# so a reload or backup gives the same roll, never a new one). casino["jp_due"]
# a won jackpot waiting to be shown and paid when the round ends (win_fx), or
# when the game page closes / the lobby opens if the round was left.

func casino_net(amount: float) -> float:
	## What a jackpot game really pays for a win of this size (for labels).
	return minf(amount * (1.0 - Data.JP_TRIM), casino_max_win())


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


func jackpot_win_for(stake: float) -> float:
	## A jackpot win for this bet: the pot x the bet's share of the max bet.
	return jackpot_pot() * _jackpot_frac(stake)


func _jackpot_frac(stake: float) -> float:
	return clampf(stake / maxf(casino_max_bet(), 0.01), 0.0, 1.0)


func _jackpot_bet(amount: float) -> void:
	# Counted against the max bet, not income: at the £500 floor a small
	# empire can't pump the pot, and a grown one adds the same hours.
	var h := jackpot_hours() + amount / maxf(casino_max_bet(), 0.01) * Data.CASINO_MAX_BET_H * Data.JP_SHARE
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


func jackpot_min_bet() -> float:
	## The smallest bet that can win the jackpot (and counts towards its rolls).
	return casino_max_bet() * Data.JP_MIN_FRAC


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
	var due := float(casino.get("jp_due", 0.0))
	if due <= 0.0:
		return 0.0
	casino["jp_due"] = 0.0
	casino["chips"] = chips() + due
	counters["casino_won"] = float(counters.get("casino_won", 0.0)) + due
	_cg_win(due)
	var gj = _cg()
	if gj != null:
		gj["jackpots"] = float(gj.get("jackpots", 0.0)) + 1.0
	_bump("jackpots")
	_record("best_jackpot", due)
	if due > float(counters.get("casino_best", 0.0)):
		counters["casino_best"] = due
		counters["casino_best_at"] = now()
	GameLog.info("casino", "Jackpot paid: %s" % money(due))
	save_game()
	flush_changes()
	return due


# ==== rebirth and the RBP tree ===========================================

# What a rebirth clears. Everything else in the save is kept (market, stats,
# achievements, settings, goal and streak timers, the tree). A test checks
# every saved key is in exactly one of these lists.
const REBIRTH_RESET := ["cash", "level", "boost_until", "boost_ready_at", "ibost_until", "ibost_ready_at",
	"biz", "mega", "shares", "coins", "props", "items", "mergers", "synergies", "miners", "mine_target", "pc", "bot", "recordings",
	"upgrades", "away_lv", "auto_level", "bank", "rewards", "home", "deal", "payouts", "history"]
const REBIRTH_KEEP := ["total_earned", "taps", "boosts_used", "prices", "price_hist", "hist_q", "hist_h", "hist_m", "market",
	"moods", "coin_shift", "trends", "fair_log", "news", "mine_eff", "achieved", "counters", "daily",
	"weekly", "season", "calendar", "monthly", "visits", "deal_wait", "div_hour", "ui", "streak", "streak_day", "sun_wait", "sun_day", "sun_count", "vibrate", "div_reinvest", "auto_deposit", "smart_spend",
	"reduce_motion", "started_at", "rebirth", "casino", "house_seed", "mine_autosell", "videos", "channel", "map", "sol_version", "rbp_x", "pip", "unlocks"]   # casino: the unlock stays, chips are cleared


func rb(stat: String) -> float:
	## The tree's total for one stat (owned nodes only).
	if _rb_cache.is_empty():
		_rb_cache = {"_": 0.0}
		for id in (rebirth.get("nodes", {}) as Dictionary).keys():
			var n := RebirthTree.node(String(id))
			for k in (n.get("fx", {}) as Dictionary).keys():
				_rb_cache[k] = float(_rb_cache.get(k, 0.0)) + float(n["fx"][k])
	return float(_rb_cache.get(stat, 0.0))


func rbp_spent() -> int:
	var t := 0
	for id in (rebirth.get("nodes", {}) as Dictionary).keys():
		t += int(RebirthTree.node(String(id)).get("cost", 0))
	return t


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


func tree_owned_count() -> int:
	return (rebirth.get("nodes", {}) as Dictionary).size()


func tree_complete() -> bool:
	## Every node of the tree is owned, so RBP has nothing left to buy.
	for n in RebirthTree.nodes():
		if not node_owned(String(n["id"])):
			return false
	return true


func can_rebirth() -> bool:
	## A rebirth would give something: enough net worth. With the whole tree
	## owned it still opens (never a dead end): the points are kept as spare
	## points for any nodes added later.
	return rebirth_pending() > 0


func rebirth_pending() -> int:
	## RBP a rebirth would give now: 10 at £10B earned this run, then the cube
	## root (100 at £10T, 1,000 at £10Q). Past 1,000 it grows far more slowly, so
	## waiting months can't buy the whole tree in one go (1.5.x: it costs 12,301 over 669 nodes;
	## 1.8.2: every point x10 and a rebirth pays a tenth more, so 110 at £10B and the tree 123,010).
	## Only what the run added counts: the tree's start cash is taken off, so a
	## run that starts above £10B can't be reborn again at once for free RBP.
	## Rewards waiting to be claimed count too: a rebirth claims them first
	## (p6 F11), so the points shown are the points given.
	return with_bonus(with_twist(rbp_for(run_gain() + claims_waiting())))


func rebirth_bonus(pts: int) -> int:
	## C2: the extra points this rebirth pays on top of pts (Data.REBIRTH_BONUS,
	## by the rebirth count: no saved field). 0 after the first rebirths.
	var n := rebirths()
	if pts <= 0 or n < 0 or n >= Data.REBIRTH_BONUS.size():
		return 0
	var b: Dictionary = Data.REBIRTH_BONUS[n]
	var extra := minf(floorf(float(pts) * (float(b["x"]) - 1.0) + 1e-6), float(b["cap"]))
	return int(maxf(0.0, extra)) + int(b["add"])


func with_bonus(pts: int) -> int:
	## Points with this rebirth's bonus, clamped like rbp_for.
	return int(minf(float(pts + rebirth_bonus(pts)), Data.RBP_MAX))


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


func mega_tick() -> void:
	## A stage whose build time is over is done: its perk is paid from now on;
	## the last stage finishes the project (a medal).
	var i := mega_current()
	if i < 0:
		return
	var id := String(Data.MEGAPROJECTS[i]["id"])
	var m: Dictionary = mega.get(id, {})
	var u := float(m.get("until", 0.0))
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


func twist_pts_on() -> bool:
	## The twist's extra points still count: Sprint's only within its days.
	var t := run_twist()
	if float(t.get("pts", 0.0)) <= 0.0:
		return false
	return not t.has("days") or run_age() <= float(t["days"]) * 86400.0


func run_age() -> float:
	## Seconds since this run began, by the latest time the game has seen, so
	## a clock set back can't make a run young again (Sprint's days, the
	## twist's first hour; the 1.9 play test).
	return maxf(0.0, maxf(now(), float(counters.get("clock_seen", 0.0))) - run_start())


func with_twist(pts: int) -> int:
	## Points with this run's twist's extra (C4), clamped like rbp_for.
	if pts <= 0 or not twist_pts_on():
		return pts
	return int(minf(floorf(float(pts) * (1.0 + float(run_twist()["pts"])) + 1e-6), Data.RBP_MAX))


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


func claims_waiting() -> float:
	## Money waiting in the claim list that net worth doesn't count yet (ended
	## fixed terms are already in it). A rebirth claims it first, so it adds
	## to the run's RBP (rebirth_pending).
	var v := 0.0
	for r in rewards:
		if String(r.get("kind", "")) != "term":
			v += float(r.get("amount", 0.0))
	return safe_money(v)


func run_start_worth() -> float:
	## Net worth this run began with: the tree's start cash, kept in counters
	## at each rebirth (so a start node bought mid-run doesn't move it). Run 1
	## and old saves: worked out from the tree (0 with no start nodes).
	return maxf(0.0, float(counters.get("run_start_cash", RebirthTree.start_cash(rb("start")))))


func run_gain() -> float:
	## Net worth added this run, the amount RBP are paid on.
	return net_worth() - run_start_worth()


func rebirth_at() -> float:
	## The net worth where a rebirth opens this run (Data.REBIRTH_MIN on top of the start cash).
	return run_start_worth() + Data.REBIRTH_MIN


func rbp_for(nw: float) -> int:
	## RBP a rebirth gives for this much net worth earned in a run (also used
	## for the "later" preview). C2: opens at REBIRTH_MIN, but the curve is
	## anchored at RBP_REF as before, so the same money gives the same points.
	if not (nw >= Data.REBIRTH_MIN):   # NaN too
		return 0
	var v := floorf(_rbp_base(nw) * float(Data.RBP_SCALE) * Data.RBP_PAY * (1.0 + minf(0.5, rb("rbp"))) + 1e-6)   # 1.8.2: x10, then a tenth more
	if is_nan(v):
		return 0
	return int(minf(v, Data.RBP_MAX))   # clamped before the cast: a huge net worth can't wrap below zero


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
	## {now, at, later, pct}: points now; the net worth `at` (the power of ten
	## nearest a hundred times what this run added, plus the start cash) and
	## the points a rebirth there gives; pct, how many per cent more that is.
	## Rewards waiting to be claimed count as added, as in rebirth_pending().
	var gain := maxf(run_gain() + claims_waiting(), Data.REBIRTH_MIN)
	var target := pow(10.0, roundf(log(gain * 100.0) / log(10.0)))
	var now_pts := rebirth_pending()
	var later := with_bonus(with_twist(rbp_for(target)))
	var pct := roundi(100.0 * float(later - now_pts) / float(now_pts)) if now_pts > 0 else 0
	return {"now": now_pts, "at": run_start_worth() + target, "later": later, "pct": pct}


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
	var p_now := _rbp_base(best)
	var marginal := (p_now - _rbp_base(best_ago)) * 86400.0 / maxf(1.0, paid - p_ago)
	var average := p_now * 86400.0 / paid
	return marginal / average if average > 0.0 else INF


func rebirth_good_time() -> bool:
	## The Rebirth page's Good time: a rebirth is open and the tree is young,
	## or waiting has stopped adding to this run's points per day.
	if rebirth_pending() <= 0 or tree_complete():
		return false
	if rebirths() < Data.REBIRTH_BONUS.size():
		return true
	return rebirth_rate_trend() <= 1.0


func start_level() -> int:
	return clampi(1 + int(rb("level")), 1, Data.MAX_LEVEL)


func do_rebirth() -> int:
	## Starts a new run: money and assets go, the tree and the rest stay.
	var got := rebirth_pending()
	if got <= 0:
		return 0
	night_end()   # C5: a Casino night in play ends first (what is left comes back as cash)
	got = rebirth_pending()
	if got <= 0:
		return 0
	# Nothing owed is lost: order deals pay now and waiting rewards are
	# claimed, so they count in this run's net worth (rebirth_pending did).
	_pay_out(true)
	_bot_rebirth()   # 1.8: the Bot Trader's balance comes back to cash first
	if not rewards.is_empty():
		claim_all()
		recalc()
	got = maxi(got, rebirth_pending())
	unlock_tick()   # C1: what this run reached stays open
	var keep := {}
	var d := to_dict()
	for k in REBIRTH_KEEP:
		keep[k] = d[k]
	var keep_sci := sci
	# A climb or crash round can't carry into a new run.
	for rk in ["tower_round", "crash_round"]:
		(keep["ui"] as Dictionary).erase(rk)
	_reset_state()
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
	for ck in ["wheel_day", "jp_salt", "night", "night_given"]:   # a Casino night comes once, ever
		if kc.has(ck):
			casino[ck] = kc[ck]
	sci = keep_sci
	_videos_rebirth()   # the channel keeps 20% of its subscribers and half its skill
	rebirth["count"] = int(rebirth.get("count", 0)) + 1
	rebirth["earned"] = int(rebirth.get("earned", 0)) + got
	_rb_cache = {}
	counters["run_started"] = now()
	counters["run_twist"] = 0.0     # C4: Calm until a twist is picked
	counters["twist_pick"] = 1.0
	counters.erase("run_1b_s")     # this run's times start again (the bests stay)
	counters.erase("run_10b_s")
	counters["run_tracked"] = 1.0
	counters["run_best_day"] = 0.0
	counters["run_best_day_at"] = 0.0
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


func _earn_goal(hours: float, floor_v: float) -> float:
	return maxf(floor_v, income_per_hour * hours)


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
	v = safe_money(v)
	var a := absf(v)
	var sign := "-" if v < 0.0 else ""
	if a < 1000.0:
		return sign + CUR + "%.2f" % a
	if a < 1e9:
		return sign + CUR + group(int(floor(a)))
	return money_short(v)


static func cash_text(v: float) -> String:
	## Cash to the penny while it fits on screen (£1,385.62). From ten million
	## it switches to four figures, like £177.9M.
	v = safe_money(v)
	var a := absf(v)
	if a >= 1e7:
		return _short(v, 4)
	var whole := floorf(a)
	var pence := int(floor((a - whole) * 100.0 + 0.0001))
	return ("-" if v < 0.0 else "") + CUR + group(int(whole)) + ".%02d" % pence


static func money_short(v: float) -> String:
	## Three figures, no trailing zeros: £32K, £1.2M, £12.27M, £383K.
	v = safe_money(v)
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
		var e := int(floor(log(a) / log(10.0)))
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
