extends "res://scripts/game_state.gd"
## Saving (1.9, D2): the save file, backup codes, migrating old saves, save
## safety, save slots, rolling backups and the PC backup file, moved out of
## game_state.gd with no change in behaviour. This file is the Game autoload;
## game_state.gd (the rules) is its base, so everything here reads the game
## state directly, and the few calls the rules make into saving are stubs
## there that these functions fill in.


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
		"ibost_until": ibost_until, "ibost_ready_at": ibost_ready_at, "frenzy_until": frenzy_until, "rush_until": rush_until,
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
		"recordings": recordings, "videos": _vids_saved(), "channel": channel,
		"sol_version": _app_version(), "rbp_x": rbp_x, "lf": lf.duplicate(true),
		"away_card": _away_saved(),
	}


func _away_saved() -> Dictionary:
	## v59: the away card while it waits to be read, so closing Sol or opening
	## another game first doesn't lose it. News only: its money is already paid.
	if not away_unseen or away_seconds < 600.0:
		return {}
	return {"s": away_seconds, "earned": away_earned, "parts": away_parts.duplicate()}


func _away_load(v) -> void:
	## The card as it was left; anything damaged reads as none.
	if typeof(v) != TYPE_DICTIONARY or not _num(v.get("s")) or not _num(v.get("earned")) or typeof(v.get("parts")) != TYPE_DICTIONARY:
		return
	var p := {}
	for k in AWAY_PARTS:
		var x = (v["parts"] as Dictionary).get(k, 0.0)
		if not _num(x) or float(x) < 0.0:
			return
		p[k] = float(x)
	if float(v["s"]) < 600.0 or float(v["earned"]) < 0.0:
		return
	away_seconds = float(v["s"])
	away_earned = float(v["earned"])
	away_parts = p
	away_unseen = true


const AWAY_PARTS := ["income", "dividends", "mined", "staking", "interest", "terms_waiting", "deals", "loan_repaid", "banked", "expansions",
	"mined_sold", "away_h", "cap_h", "capped_h", "deals_paid", "managers_started", "videos"]


# The five big keys (price and net-worth history, news) are most of the save
# (about 210 of 225 KB late on) and of the time to write it (about 13 of 15 ms):
# their JSON is kept and reused until they change, so a save after a casino
# bet costs about a millisecond instead of a frame and a half. A key's text
# is rebuilt when it is marked stale (each place that changes it clears the
# cache) or when its cheap fingerprint (sizes and newest entries) changes.
const HEAVY_KEYS := ["price_hist", "hist_q", "hist_h", "hist_m", "history", "news"]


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


# Any number that could be 1e60 or more: an exponent of 60 or more, or a run of
# 60 digits. With none, every number is finite and under _too_big's limit.
static var _big_num := RegEx.create_from_string("[eE]\\+?0*([6-9][0-9]|[0-9]{3,})|[0-9]{60,}")
var _read_clean := false   # the last _read_save's text had no such number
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
	var left := _book_left_hands()   # paused mid-hand: the file holds the hand as left
	counters["worth_saved"] = net_worth()   # pt4: the Saves page reads it (history can be hours old)
	var text := save_json()
	_unbook_left_hands(left)
	if not left.is_empty():
		_left_saved = true
		_guard_strict()   # nor may a copy of this file come back after playing on (no second go)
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


func guard_time_of(game: String) -> float:
	## The restore guard's time for a game that isn't open: now, or its own
	## last mark when that is later (its clock ran ahead).
	_guard_load()
	var v = _guard.get(game + "@", 0.0) if game.is_valid_int() else 0.0
	return maxf(now(), float(v) if _num(v) else 0.0)


func _guard_ahead(started: float) -> float:
	## How far codes of this game run ahead of this device's guard clock
	## ("<id>+"). A game brought here from a device with a fast clock keeps
	## that device's time in its codes, or carrying it back was refused there
	## as "older than a bet" for as long as its clock was ahead.
	_guard_load()
	var v = _guard.get(str(int(started)) + "+", 0.0)
	return maxf(0.0, float(v)) if _num(v) else 0.0


func _guard_brought(at: float) -> void:
	## A code written at `at`, by its own device's clock, is the game here now.
	if sim_time >= 0.0 or not is_finite(at) or at > 1.0e10:
		return   # (a nonsense time would freeze the guard)
	var ahead := at - _guard_tick()
	if ahead > _guard_ahead(started_at):
		_guard[str(int(started_at)) + "+"] = ahead
	_guard_write()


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


func _guard_soft() -> void:
	## For what is had once with nothing to gamble on again (a sun, the free
	## wheel, a gift, a Landfall match, a property, a loan): an older backup
	## code can't come back past it, but an older copy made here can, because
	## _keep_live() keeps the random ones used up. In real play one of these
	## happens in every visit, and it greyed nearly every older copy (r7).
	if sim_time >= 0.0:
		return
	_guard_load()
	_guard[str(int(started_at)) + "s"] = _guard_tick()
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
	## "123v" recording, "123s" a sun, match or gift, "123r" rebirths, "123@" the guard's clock, "123+" how far its codes run ahead, "123c" the clock record).
	var i := k.length()
	while i > 0 and not k[i - 1].is_valid_int():
		i -= 1
	return k.substr(0, i)


func _guard_write() -> void:
	## Keeps the records of the 50 newest games (it grew by one per new game,
	## for ever). This game's records are always kept, and so is every game
	## with a bet, trade, video or rebirth mark ("!", "t", "v", "r"): 1.10 play test, 55
	## quick Start overs pushed a game's bet mark out and an old code could
	## then undo the bet. Marked games are few (one per game played), so the
	## file stays small.
	var games := {}
	var marked := {}
	for k in _guard.keys():
		var ks := String(k)
		var gid := _guard_game(ks)
		games[gid] = true
		if ks.ends_with("!") or ks.ends_with("t") or ks.ends_with("v") or ks.ends_with("r") or ks.ends_with("s"):
			marked[gid] = true
	if games.size() > 50:
		var ids: Array = games.keys()
		ids.sort_custom(func(a, b): return float(a) > float(b))
		var keep := {str(int(started_at)): true}
		keep.merge(marked)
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


func backup_code() -> String:
	## The long code ("SOL1:"): backup files and the cloud. Players copy
	## short_code().
	var raw := JSON.stringify(_code_dict()).to_utf8_buffer()
	var packed := raw.compress(FileAccess.COMPRESSION_GZIP)
	return BACKUP_PREFIX + str(raw.size()) + ":" + Marshalls.raw_to_base64(packed)


func short_code() -> String:
	## 1.12: the same backup, much shorter ("S2", SaveCode), to copy by hand.
	return SaveCode.encode(_code_dict())


func _code_dict() -> Dictionary:
	var d := to_dict()
	# pt3 D, G: the code's time is the guard's (never back, later than any
	# mark before it), so a bet after it always refuses it and a code made
	# after a bet (or after a visit with the clock ahead) never is. A restore
	# sets saved_at to now() anyway; nothing else reads a code's.
	d["saved_at"] = _guard_tick() + _guard_ahead(started_at)
	_guard_clock_rec()   # pt3 C: a code made before any save still leaves this game's clock record
	if sim_time < 0.0:
		_guard_write()
	for k in ["price_hist", "hist_q", "hist_h", "hist_m", "news"]:
		d.erase(k)
	# Secrets stay on the phone: a casino round in play (its outcome is fixed
	# when it starts) and the jackpot salt. A restore re-rolls the salt and
	# keeps the live rounds anyway. Copies, so the live game keeps them.
	var dui: Dictionary = (d["ui"] as Dictionary).duplicate(true)
	dui["paid"] = _paid_ids(dui)   # r16: which rounds its chips have paid for, never their outcome
	dui.erase("tower_round")
	dui.erase("crash_round")
	dui.erase("slots_free")   # 1.9.x: free spins in play (bought or won) stay here too, or a code replays them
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
	return d


const LIVE_ROUNDS := ["tower_round", "crash_round", "slots_free"]


static func _round_ids(v) -> Array:
	## A casino round in play (or each machine's free spins), by what was paid
	## for it: a short stamp of the game or machine, stake and cost.
	var out: Array = []
	if typeof(v) != TYPE_DICTIONARY:
		return out
	var recs: Array = [v]
	if typeof(v.get("held")) == TYPE_DICTIONARY:
		recs.append_array((v["held"] as Dictionary).values())
	for x in recs:
		if typeof(x) == TYPE_DICTIONARY:
			var what := str(x.get("theme", x.get("mode", "")))
			for v2 in [x.get("stake", x.get("line")), x.get("cost")]:
				what += " %.4f" % log(maxf(1e-9, safe_num(v2)))   # by its size, so a save's rounding can't change it
			out.append("%06x" % (what.hash() & 0xffffff))
	return out


const PAID_MAX := 10


static func _paid_ids(u: Dictionary) -> Array:
	## r16: every round this game's chips have paid for that isn't over: those
	## in play here, and (ui.paid) those left in play on the device it came from.
	var out: Array = []
	for rk in LIVE_ROUNDS:
		out.append_array(_round_ids(u.get(rk)))
	var had = u.get("paid")
	if typeof(had) == TYPE_ARRAY:
		for x in had:
			if typeof(x) == TYPE_STRING and (x as String).length() == 6 and not out.has(x):
				out.append(x)
	return out.slice(0, PAID_MAX)


static func safe_num(v) -> float:
	return float(v) if _num(v) and is_finite(float(v)) else 0.0


static func _paid_part(d: Dictionary, live: Dictionary, rk: String) -> Dictionary:
	## r16: the round in play here as far as a code's game has paid for it
	## ({}: not at all; free spins machine by machine). Chips from a device that
	## never made the bet once came back beside the bet itself.
	var v = live["ui"].get(rk)
	if typeof(v) != TYPE_DICTIONARY:
		return {}
	var ids = (d.get("ui", {}) as Dictionary).get("paid")
	if typeof(ids) != TYPE_ARRAY:
		# A code from an older Sol doesn't say: at least as much bet in all, then.
		var a := safe_num((d.get("counters", {}) as Dictionary).get("casino_bet"))
		return v if a >= safe_num((live["counters"] as Dictionary).get("casino_bet")) * (1.0 - 1e-9) else {}
	var recs: Array = [v]
	if typeof(v.get("held")) == TYPE_DICTIONARY:
		recs.append_array((v["held"] as Dictionary).values())
	var out := {}
	for x in recs:
		if typeof(x) != TYPE_DICTIONARY:
			continue
		var one: Dictionary = (x as Dictionary).duplicate()
		one.erase("held")
		if not (ids as Array).has(_round_ids(one)[0]):
			continue
		if out.is_empty():
			out = one
		else:
			if not out.has("held"):
				out["held"] = {}
			out["held"][str(one.get("theme", ""))] = one
	return out


static func _no_take(ch):
	## A copy of a saved channel record without its take under way.
	if typeof(ch) != TYPE_DICTIONARY:
		return ch
	var out: Dictionary = (ch as Dictionary).duplicate()
	out.erase("take")
	return out


const CODE_HISTORY_MAX := 300
const CLOCK_KEYS := ["clock_seen", "clock_pulls", "clock_pull_day", "clock_note", "clock_wait", "clock_wait_day"]


static func _thin(list: Array, most: int) -> Array:
	## At most `most` points, evenly spread, always keeping the newest.
	if list.size() <= most:
		return list
	var out: Array = []
	var step := float(list.size() - 1) / float(most - 1)
	for i in most:
		out.append(list[int(round(i * step))])
	return out


static func _base64_ok(t: String) -> bool:
	## Only base64's own characters, in whole groups of four (padding last).
	if t.length() < 8 or t.length() % 4 != 0:
		return false
	var pad := 0
	for i in range(t.length()):
		var c := t.unicode_at(i)
		if c == 61:   # =
			if i < t.length() - 2:
				return false
			pad += 1
		elif pad > 0 or not ((c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 43 or c == 47):
			return false
	return true


func restore_code(text: String, cloud_newer := false, past := 0.0) -> bool:
	## Checks the code fully before touching the current save. cloud_newer:
	## the cloud holds newer play from another device (CloudSync.conflict), so
	## its older clock is no undo; bets, trades and recordings still guard it.
	## past: this game's save was damaged and an older copy opened then (on
	## the guard's clock): marks up to it are of play that copy lost too.
	return _restore(text, cloud_newer, false, past)


func _restore(text: String, cloud_newer: bool, local_copy: bool, past := 0.0) -> bool:
	## local_copy: an older copy made on this device, from the app's own list
	## (restore_copy only, never a typed or cloud code).
	restore_error = ""
	text = SaveCode.clean(text)
	# A phone may capitalise only the first letter wrongly ("s2", "sol1:"): the prefix is case-blind.
	for pre in [SaveCode.PREFIX, BACKUP_PREFIX]:
		if text.length() > pre.length() and text.substr(0, pre.length()).to_upper() == pre.to_upper():
			text = pre + text.substr(pre.length())
	var d = null
	var n := text.length()
	if text.begins_with(SaveCode.PREFIX):
		d = SaveCode.decode(text)   # 1.12 short code
		if typeof(d) != TYPE_DICTIONARY:
			restore_error = "That code has a typo. Copy it again."
			return false
		# The market isn't in a short code: today's is kept below anyway.
		var now_d := to_dict()
		for k in SaveCode.MARKET_KEYS:
			if not d.has(k):
				d[k] = now_d[k]
	else:
		if not text.begins_with(BACKUP_PREFIX):
			restore_error = "That isn't a backup code. It starts with S2 or SOL1."
			return false
		var typo := "That code has a typo. Copy it again."
		var parts := text.substr(BACKUP_PREFIX.length()).split(":", false, 1)
		if parts.size() != 2 or not parts[0].is_valid_int():
			restore_error = typo
			return false
		n = int(parts[0])
		if n <= 0 or n > 5000000:
			restore_error = typo
			return false
		# A10: check the text before decoding it (a damaged code made the
		# engine log an error from base64 and from the decompressor).
		if not _base64_ok(parts[1]):
			restore_error = typo
			return false
		var packed := Marshalls.base64_to_raw(parts[1])
		# gzip: its magic bytes, and the size it says it holds (its last 4 bytes)
		if packed.size() < 18 or packed[0] != 0x1f or packed[1] != 0x8b:
			restore_error = typo
			return false
		var k := packed.size()
		if (int(packed[k - 4]) | (int(packed[k - 3]) << 8) | (int(packed[k - 2]) << 16) | (int(packed[k - 1]) << 24)) != n:
			restore_error = typo
			return false
		var raw := packed.decompress(n, FileAccess.COMPRESSION_GZIP)
		if raw.size() != n:
			restore_error = typo
			return false
		d = JSON.parse_string(raw.get_string_from_utf8())
	if typeof(d) != TYPE_DICTIONARY or not d.has("version") or not d.has("cash"):
		return false
	restore_error = _refusal(d, cloud_newer, local_copy, {}, past)
	if restore_error != "":
		GameLog.info("save", "Restore refused: %s" % restore_error)
		return false
	# Going back to a copy can itself be undone: the game as it is now joins
	# the older copies first (never one that didn't load whole).
	var whole := _load_whole and not save_blocked
	# So does any game a code replaces (another game, or this one played on
	# somewhere else): .bak alone is gone two saves later.
	if whole:
		keep_copy_now()
	# The game as it was just before the restore, kept apart from the normal
	# save rotation, so a restore can always be undone by hand.
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.copy_absolute(ProjectSettings.globalize_path(SAVE_PATH), ProjectSettings.globalize_path(SAVE_PRE_RESTORE))
	d = _migrate(d, prices)   # old codes: convert coins from their saved prices to today's
	_copy_at = float(d["saved_at"]) if _num(d.get("saved_at")) else now()   # r7: for _keep_live's megaproject hold
	d["saved_at"] = now()  # no time passes on restore, so it can't re-roll the market
	# Keep today's market and deal, so a restore can't rewind prices or re-roll a deal.
	var live := to_dict()
	var own_market = d.get("market") if not text.begins_with(SaveCode.PREFIX) else null   # (a short code has none: today's was put in)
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
	# 1.9.x: free spins in play too (an older copy or a code made mid-feature
	# brought back spins already played, to be played again for a better run).
	# Another game never gets them: this one paid for them, on its own bets.
	var dui: Dictionary = d.get("ui", {})
	var other := _num(d.get("started_at")) and not _same_start(float(d["started_at"]), float(live["started_at"]))
	if other:
		# r13: the prices are the world's, the alerts are each game's own. The
		# last game's offer goes with it (deal_wait stays: nothing to re-roll).
		var mk: Dictionary = (live["market"] as Dictionary).duplicate()
		var al = own_market.get("alerts") if typeof(own_market) == TYPE_DICTIONARY else null
		mk["alerts"] = al if typeof(al) == TYPE_ARRAY else []
		d["market"] = mk
		d["deal"] = {}
	d["away_card"] = {}   # v59: old news, and already paid: a code or an older copy brings none
	for rk in LIVE_ROUNDS:
		if local_copy and rk != "crash_round" and typeof(dui.get(rk)) == TYPE_DICTIONARY and (other or _runs(d) != _runs(live) or not live["ui"].has(rk)):
			# r14: an older copy of a game a reset, a code or a rebirth ended
			# keeps its own spins and climb (paid for, and lost without a word).
			# Every spin and pick marks the guard, so none is played twice.
			continue
		var part: Dictionary = {} if local_copy or other else _paid_part(d, live, rk)
		if live["ui"].has(rk) and local_copy and not other:
			dui[rk] = live["ui"][rk]
		elif not part.is_empty():
			dui[rk] = part
		else:
			dui.erase(rk)
	if not local_copy and typeof(dui.get("paid")) == TYPE_ARRAY:
		# What it paid for and left on the other device goes along, so taking
		# the game back there finds the round still in play.
		var left := _paid_ids({"paid": dui["paid"]})
		for rk in LIVE_ROUNDS:
			for x in _round_ids(dui.get(rk)):
				left.erase(x)
		dui["paid"] = left
	if typeof(dui.get("paid")) != TYPE_ARRAY or (dui["paid"] as Array).is_empty():
		dui.erase("paid")
	# r6: this device's settings stay (text size, sound, motion, numbers,
	# screen), as a switch of game keeps them: a restore brings a game back,
	# not another device's choices (the layout also kept the old text size).
	for sk in SETTINGS_UI:
		if live["ui"].has(sk):
			dui[sk] = live["ui"][sk]
		else:
			dui.erase(sk)
	d["vibrate"] = live["vibrate"]
	d["reduce_motion"] = live["reduce_motion"]
	d["ui"] = dui
	# M1: never a take from a code (an older Sol's code may carry one): the
	# live Camera, if a take runs, records it once itself.
	d["channel"] = _no_take(d.get("channel"))
	if local_copy:
		_keep_live(d, live, whole)
	elif cloud_newer and whole and _num(d.get("started_at")) and _same_start(float(d["started_at"]), float(live["started_at"])):
		_keep_had(d, live)
	# Fresh jackpot luck: a restored backup can't replay a known run of rolls.
	if typeof(d.get("casino")) == TYPE_DICTIONARY:
		d["casino"]["jp_salt"] = _new_salt()
	# A restore is the player's choice: it may replace a save made by a newer
	# Sol (that one is kept in save.pre_restore.json).
	if not _write_save(_json_finite(d)):
		restore_error = "Can't save. Game kept."
		return false
	_restoring = true
	load_held()
	_restoring = false
	if not local_copy:
		_guard_brought(_copy_at)
	recalc()
	if _redo_goals:
		_redo_goals = false
		_redo_earn_goals()   # r7: "Earn £X" was set from the poor run after the rebirth: sized for this one
	GameLog.info("save", "Restored from %s (%s)" % ["an older copy" if local_copy else "backup code", GameLog.bytes(n)])
	game_reset.emit()   # r7: open pages and PC windows drop what they remember of the game that was here
	changed.emit()
	return true


func _refusal(d: Dictionary, cloud_newer: bool, local_copy: bool, twins := {}, past := 0.0) -> String:
	## Why this save can't replace the game, "" when it can. Changes nothing.
	## An older copy made here (local_copy) may be older than the game, but
	## never past a bet, trade, recording or anything else that marks it.
	if _num(d["version"]) and float(d["version"]) > float(SAVE_VERSION) and float(d["version"]) < 1.0e6:
		return "Made by a newer Sol. Update first."
	var bad_why := save_problem(d)
	if bad_why != "":
		GameLog.warn("save", "Damaged save refused: %s" % bad_why)
		return "Damaged: Sol can't use this copy" if local_copy else "Code damaged. Game kept."
	if not restore_guard or sim_time >= 0.0:
		return ""
	# 1.8: one game lives in one slot: a copy in a second slot would be an
	# undo (play one, switch back to the other).
	if _num(d.get("started_at")):
		var sa := float(d["started_at"])
		if not twins.has(sa):
			twins[sa] = game_in_other_slot(sa)
		var twin := int(twins[sa])
		if twin != 0:
			return "This game is already in %s." % slot_name(twin) if twin > 0 else "This game is in the deleted %s. Bring it back in Saves." % slot_name(-twin)
	_guard_load()
	var gk := str(int(float(d.get("started_at", 0.0))))
	# pt3 D: the latest time the copy knew (a save file holds its clock
	# record too; a code's saved_at is already on the guard's clock).
	var at := float(d["saved_at"]) if _num(d.get("saved_at")) else 0.0
	if typeof(d.get("counters")) == TYPE_DICTIONARY and _num(d["counters"].get("clock_seen")):
		at = maxf(at, float(d["counters"]["clock_seen"]))
	if not local_copy:
		at -= _guard_ahead(float(d.get("started_at", 0.0)))   # a code's time, on this device's clock
	# After a casino bet, no older backup of this game may come back, with
	# no 10-minute allowance (else: back up, gamble, restore if down).
	if _marked(gk + "!", at, past):
		return "Before a bet or promotion: can't go back past it" if local_copy else "Older than a bet, spin or sun. Use it on a new device."
	if not local_copy and not cloud_newer and _marked(gk + "s", at, past):   # (the cloud's newer play keeps today's used up: _keep_had)
		return "Older than a sun, spin, match or loan. Use it on a new device."
	if _marked(gk + "t", at, past):
		return "Before your last trade: can't go back past it" if local_copy else "Older than your last trade. Use a newer code."
	if _marked(gk + "v", at, past):
		return "Before your last recording or upload: can't go back past it" if local_copy else "Older than your last recording or upload. Use a newer code."
	# A copy from before a rebirth may come back (a rebirth tapped by mistake):
	# the points it gave go with it, and the confirm says so (copy_words).
	if not local_copy and not cloud_newer and _guard.has(gk) and at < float(_guard[gk]) - 600.0:
		return "Older than this game. Use it on a new device."
	return ""


func _marked(key: String, at: float, past: float) -> bool:
	## A save from `at` is older than this mark (one made after `past`).
	return _guard.has(key) and at <= float(_guard[key]) and float(_guard[key]) > past


var _redo_goals := false   # today's goals came back from another run (_keep_live)
var _copy_at := 0.0   # the restored copy's own saved_at (before it is set to now)


func _keep_had(d: Dictionary, live: Dictionary) -> void:
	## The cloud's newer play of this same game takes over: what either device
	## has had of today's suns, free spin, Landfall and goals stays had, so
	## nothing comes twice (the money made here goes with the game left).
	var a := int(live["sun_day"])
	var b := int(d.get("sun_day", -1))
	if a > b:
		for k in ["sun_wait", "sun_day", "sun_count"]:
			d[k] = live[k]
	elif a == b:
		d["sun_count"] = maxi(int(d.get("sun_count", 0)), int(live["sun_count"]))
		d["sun_wait"] = maxf(float(d.get("sun_wait", 0.0)), float(live["sun_wait"]))
	var dc = d.get("counters")
	var lc: Dictionary = live["counters"]
	if typeof(dc) == TYPE_DICTIONARY:
		_day_most(dc, lc, "suns_today_day", ["suns_today"])
	if typeof(d.get("casino")) == TYPE_DICTIONARY:
		d["casino"]["wheel_day"] = maxi(int(d["casino"].get("wheel_day", -1)), int((live["casino"] as Dictionary).get("wheel_day", -1)))
	var dl = d.get("lf")
	var ll: Dictionary = live["lf"]
	if typeof(dl) == TYPE_DICTIONARY:
		_day_most(dl, ll, "day", ["plays"])
		_day_most(dl, ll, "ph_day", ["ph"])
		dl["played"] = maxi(int(dl.get("played", 0)), int(ll.get("played", 0)))   # a match's seed comes from it: none is played again
		dl["xw"] = maxi(int(dl.get("xw", -1)), int(ll.get("xw", -1)))
		if int(ll.get("b_day", -1)) > int(dl.get("b_day", -1)):
			for k in ["b_day", "b_used", "b_until"]:
				dl[k] = ll[k]
		elif int(ll.get("b_day", -1)) == int(dl.get("b_day", -1)):
			dl["b_used"] = bool(dl.get("b_used", false)) or bool(ll.get("b_used", false))
		if typeof(dl.get("won")) == TYPE_DICTIONARY:
			for k in (ll["won"] as Dictionary).keys():
				dl["won"][k] = maxi(int(dl["won"].get(k, -1)), int(ll["won"][k]))
	if _runs(d) == _runs(live) and typeof(dc) == TYPE_DICTIONARY and float(lc.get("loan_heat_at", 0.0)) > float(dc.get("loan_heat_at", 0.0)):
		for k in ["loan_heat", "loan_heat_at"]:
			dc[k] = lc.get(k, 0.0)   # a loan taken here still makes the next one dearer


static func _day_most(to: Dictionary, from: Dictionary, day: String, counts: Array) -> void:
	## Counts kept for one day: the later day's, or the most of the same day's.
	var a := int(from.get(day, -1))
	var b := int(to.get(day, -1))
	for k in counts:
		if a > b:
			to[k] = from.get(k, 0)
		elif a == b:
			to[k] = maxf(float(to.get(k, 0.0)), float(from.get(k, 0.0)))
	to[day] = maxi(a, b)


func _keep_live(d: Dictionary, live: Dictionary, whole: bool) -> void:
	## Going back to an older copy: what would otherwise be rolled, chosen or
	## paid a second time stays as it is now (the rest is refused by the marks
	## in _refusal, or pays once in the game you go back to).
	# Dividends: the hours since the copy are not paid again as a lump.
	d["div_hour"] = live["div_hour"]
	# r7: the time since the copy is time away for a megaproject stage: it
	# doesn't build on by itself (as mega_hold does past the away cap).
	var gap := maxf(0.0, now() - _copy_at)
	var dm = d.get("mega")
	if gap > 0.0 and typeof(dm) == TYPE_DICTIONARY:
		for mk in dm.keys():
			var mm = dm[mk]
			if typeof(mm) == TYPE_DICTIONARY and _num(mm.get("until")) and float(mm["until"]) > _copy_at:
				mm["until"] = float(mm["until"]) + gap
	if not whole:
		return
	if int(float(d.get("started_at", 0.0))) != int(float(live["started_at"])):
		# Another game (from before a reset): nothing of this one goes into it.
		# r8: what that game itself had had since the copy stays had, as its
		# newest copy says, or Start over and back re-armed today's wheel.
		live = _newest_copy_of(float(d.get("started_at", 0.0)))
		if live.is_empty():
			return
	# Goals are drawn at random: an earlier day, week or month (or another
	# set from before a rebirth) keeps today's.
	for pair in [["daily", "day"], ["weekly", "week"], ["monthly", "month"]]:
		var now_book: Dictionary = live[pair[0]]
		if not now_book.is_empty() and _book_sig(d.get(pair[0]), pair[1]) != _book_sig(now_book, pair[1]):
			# r7: today's list, but started again: what was done and paid
			# since went back with the copy (its money isn't in it), so each
			# goal can be done, and paid, once in the game you go back to.
			var fresh: Dictionary = now_book.duplicate(true)
			# r18: a goal the copy has too, from the same day, comes back as it is
			# there: one paid before the copy was made was paid a second time.
			var old_book = d.get(pair[0])
			var had := {}
			if typeof(old_book) == TYPE_DICTIONARY and int(float(old_book.get(pair[1], -1))) == int(float(now_book.get(pair[1], -2))):
				for t in old_book.get("tasks", []):
					if typeof(t) == TYPE_DICTIONARY:
						had[str(t.get("id", ""))] = t
			var list: Array = fresh.get("tasks", [])
			for i in list.size():
				var t = list[i]
				if typeof(t) != TYPE_DICTIONARY:
					continue
				if had.has(str(t.get("id", ""))):
					list[i] = (had[str(t.get("id", ""))] as Dictionary).duplicate(true)
					continue
				t["done"] = false
				t["progress"] = 0.0
				t.erase("claimed")
			d[pair[0]] = fresh
			_redo_goals = _redo_goals or _runs(d) != _runs(live)
	# r7: what is had once a day, or rolled by luck, stays had: its money went
	# with the game left behind, so nothing is paid twice or rolled again.
	for k in ["sun_wait", "sun_day", "sun_count", "lf"]:
		d[k] = live[k]
	var once = d.get("counters")
	if typeof(once) == TYPE_DICTIONARY:
		for ck in ["suns", "suns_at", "suns_today", "suns_today_day"]:
			if (live["counters"] as Dictionary).has(ck):
				once[ck] = live["counters"][ck]
	if typeof(d.get("casino")) == TYPE_DICTIONARY and (live["casino"] as Dictionary).has("wheel_day"):
		d["casino"]["wheel_day"] = live["casino"]["wheel_day"]
	if _runs(d) != _runs(live):
		return
	# Loans taken since still make the next one dearer for a while.
	if typeof(once) == TYPE_DICTIONARY:
		for ck in ["loan_heat", "loan_heat_at"]:
			if (live["counters"] as Dictionary).has(ck):
				once[ck] = live["counters"][ck]
	# The Bot Trader's own trades since: a loss isn't undone (money put in or
	# taken out marks a trade, so a copy from before that is refused).
	d["bot"] = live["bot"]
	# The run's plan is chosen once: it isn't offered again.
	var cn = d.get("counters")
	var now_cn: Dictionary = live["counters"]
	if typeof(cn) == TYPE_DICTIONARY and float(cn.get("twist_pick", 0.0)) > 0.0 and float(now_cn.get("twist_pick", 0.0)) <= 0.0:
		cn["run_twist"] = now_cn.get("run_twist", 0.0)
		cn.erase("twist_pick")


func _newest_copy_of(started: float) -> Dictionary:
	## The newest older copy of the game that started at `started` ({}: none),
	## in any of the saved games' places (r16: moved to another by a code, its
	## free spin of today came again back here). Newest by the time saved in
	## it: a file made in the same second as another is named a second late.
	var best := {}
	for n in range(1, SLOT_MAX + 1):
		for f in ring_files(slot_dir_of(n)) + ring_files(_bin_dir(n)):
			if not _same_start(float(_copy_facts(String(f["path"]))[0]), started):
				continue
			var j := JSON.new()
			if j.parse(FileAccess.get_file_as_string(String(f["path"]))) != OK:
				continue
			var c = j.data
			if typeof(c) == TYPE_DICTIONARY and _num(c.get("started_at")) and _same_start(float(c["started_at"]), started) and safe_num(c.get("saved_at")) > safe_num(best.get("saved_at")) and save_problem(c) == "":
				best = c
	return _migrate(best, prices) if not best.is_empty() else {}


static func _book_sig(book, period: String) -> String:
	## A goal list's day (week, month) and which goals are in it.
	if typeof(book) != TYPE_DICTIONARY:
		return ""
	var ids: Array = []
	for t in book.get("tasks", []):
		ids.append(str(t.get("id", "")) if typeof(t) == TYPE_DICTIONARY else "")
	return "%d %s" % [int(float(book.get(period, -1))), ",".join(ids)]


static func _runs(d: Dictionary) -> int:
	var r = d.get("rebirth")
	return int(float(r.get("count", 0))) if typeof(r) == TYPE_DICTIONARY else 0


func _copy_worth_now(d: Dictionary) -> float:
	## What a copy's game is worth once back: as saved, with its shares and
	## coins at today's prices and (same run) today's Bot Trader.
	var w := saved_worth(d)
	var then = d.get("prices")
	if typeof(then) != TYPE_DICTIONARY:
		return w
	for key in ["shares", "coins"]:
		var book = d.get(key)
		if typeof(book) != TYPE_DICTIONARY:
			continue
		for sym in book.keys():
			var h = book[sym]
			if typeof(h) == TYPE_DICTIONARY and price(sym) > 0.0 and then.has(sym):
				w += (float(h.get("qty", 0.0)) + float(h.get("staked", 0.0))) * (price(sym) - float(then[sym]))
	var b = d.get("bot")
	if typeof(b) == TYPE_DICTIONARY and int(float(d.get("started_at", 0.0))) == int(started_at) and _runs(d) == rebirths():
		var was := float(b.get("cash", 0.0))
		var held = b.get("hold")
		if typeof(held) == TYPE_DICTIONARY:
			for sym in held.keys():
				was += float(held[sym]) * float(then.get(sym, 0.0)) * (1.0 - Data.SELL_SPREAD)
		w += bot_value() - was
	return safe_money(w)


var SAVE_PRE_RESTORE := "user://save.pre_restore.json"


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


func save_problem(d: Dictionary, numbers_ok := false) -> String:
	## Why a backup code's data can't be used ("" when it's fine): every field
	## this version knows must have the type it saves, and no number may be
	## inf or NaN. Checked before anything is written.
	var ref := to_dict()
	for k in d.keys():
		if ref.has(k) and not _same_kind(d[k], ref[k]):
			return "field %s has the wrong type" % k
	if not _num(d.get("version")) or not _num(d.get("cash")):
		return "no version or cash"
	# numbers_ok: the text had no number of 1e60 or more (_read_clean) and
	# nothing changed it since, so both walks would pass.
	if not numbers_ok and not _all_finite(d):
		return "a number is not finite"
	if not numbers_ok and _too_big(d):
		return "a number is far too big"
	var ver := float(d.get("version"))
	if ver < 1.0 or ver > float(SAVE_VERSION):
		return "unknown save version"
	# Savings and chips are never below zero in play (cash can be, a little, by a loan).
	for pair in [["bank", "saved"], ["casino", "chips"]]:
		var box = d.get(pair[0], {})
		if typeof(box) == TYPE_DICTIONARY and _num(box.get(pair[1], 0.0)) and float(box.get(pair[1], 0.0)) < 0.0:
			return "%s is below zero" % pair[1]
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
			# Before v46 a loan has its payment; from v46 what is owed and its interest.
			for f in (["amount", "owed", "rate_h", "acc", "at", "left", "next"] if (ln as Dictionary).has("owed") else ["amount", "payment", "left", "next"]):
				if not _num(ln.get(f)):
					return "the loan is damaged"
			if (ln as Dictionary).has("owed") and (float(ln["owed"]) < 0.0 or float(ln["rate_h"]) < 0.0 or float(ln["rate_h"]) > 1.0 or float(ln["acc"]) < 0.0):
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
	var text := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(text)
	# 1.4: a number too big for a float (1e999 in the text) reads as inf; repair it.
	# Speed pass: a text with no number of 1e60 or more (the usual save) has
	# nothing to repair, so the walk is skipped (_read_clean also lets
	# save_problem skip its number walks). Same result, about 10 ms less.
	_read_clean = typeof(parsed) == TYPE_DICTIONARY and _big_num.search(text) == null
	if _read_clean:
		return parsed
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
		# v32 (1.8) brought the town map's own field ("map"); the map is gone
		# since v44, which drops it, so nothing is added here.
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
		# past the first Data.NIGHT_NEED in its first run is offered it once, the same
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
	if v < 44:
		# v44: the town map removed. Its field (a seed for where pins sat, the
		# made-up or real choice, which made-up town) is dropped; nothing else
		# read it. The area itself was never in the save (the map's own files,
		# deleted once at start: Game.forget_map_files()).
		d.erase("map")
		v = 44
	if v < 45:
		# v45 (1.11): Landfall, never played: no claims, no x2.
		if typeof(d.get("lf")) != TYPE_DICTIONARY:
			d["lf"] = lf_default()
		v = 45
	if v < 46:
		# v46 (1.11.x): loans run interest by the hour and can be paid early.
		# A loan running across the update keeps its own terms: its fee is
		# already in the payments, so it moves over with no interest of its
		# own (rate_h 0, no least fee), the same payments and the same total.
		var bk46 = d.get("bank", {})
		if typeof(bk46) == TYPE_DICTIONARY and typeof(bk46.get("loan")) == TYPE_DICTIONARY:
			bk46["loan"] = loan_v46(bk46["loan"])
		v = 46
	if v < 47:
		# v47: the casino's day-by-day result (counters.cas_day) starts empty;
		# the all-time and per-game totals already recorded stay as they are.
		var cn47 = d.get("counters", {})
		if typeof(cn47) == TYPE_DICTIONARY and typeof(cn47.get("cas_day")) != TYPE_ARRAY:
			cn47["cas_day"] = []
		v = 47
	if v < 48:
		# v48 (1.11.x): rakeback, none earned yet (its week starts at the first bet).
		if typeof(d.get("casino")) == TYPE_DICTIONARY:
			var dc48: Dictionary = d["casino"]
			dc48["rk"] = 0.0
			dc48["rk_ready"] = 0.0
			dc48["rk_wk"] = -1.0
		v = 48
	if v < 49:
		# v49 (1.11.4): videos already out keep their views and pay (luck 1,
		# no roll; one uploaded under 1,000 subscribers now pays its stored
		# rate too, as views pay from the first); an edit running now needs
		# half the time left, as new ones.
		var vids49 = d.get("videos", [])
		if typeof(vids49) == TYPE_ARRAY:
			for vd in vids49:
				if typeof(vd) != TYPE_DICTIONARY:
					continue
				vd["lk"] = 1.0
				if String(vd.get("state", "")) == "editing":
					for k49 in ["work", "left"]:
						if typeof(vd.get(k49)) in [TYPE_INT, TYPE_FLOAT]:
							vd[k49] = float(vd[k49]) * 0.5
		v = 49
	if v < 50:
		_migrate_v50(d)
		v = 50
	if v < 51:
		# v51 (1.11.x, owner): tired taps are gone, so the thumb's saved heat goes too.
		var c51: Variant = d.get("counters")
		if typeof(c51) == TYPE_DICTIONARY:
			(c51 as Dictionary).erase("tap_heat")
			(c51 as Dictionary).erase("tap_heat_at")
		v = 51
	if v < 52:
		# v52 (1.11.x): Landfall remembers the troop share and the map size;
		# older saves start at the default share on the small map.
		var lf52: Variant = d.get("lf")
		if typeof(lf52) == TYPE_DICTIONARY:
			(lf52 as Dictionary)["send"] = Data.LF_SEND_DEFAULT
			(lf52 as Dictionary)["size"] = "small"
		v = 52
	if v < 53:
		# v53 (1.12): Landfall levels. The map replaces the size (small is the
		# island, large the archipelago); XP, rank, challenges, looks, mode
		# and totals start at their defaults (lf_clean fills them in).
		var lf53: Variant = d.get("lf")
		if typeof(lf53) == TYPE_DICTIONARY:
			var l53: Dictionary = lf53
			l53["map"] = "archipelago" if str(l53.get("size", "small")) == "large" else "island"
			l53.erase("size")
			var base53 := lf_default()
			for k in ["mode", "xp", "rp", "xw", "ch", "look", "tot"]:
				if not l53.has(k):
					l53[k] = base53[k]
		v = 53
	if v < 54:
		# v54 (1.12): tree prices grow with depth. Every node owned stays owned
		# and spare points stay spare: "earned" rises by what the owned nodes
		# cost now over what they cost before.
		var r54: Variant = d.get("rebirth")
		if typeof(r54) == TYPE_DICTIONARY and _num((r54 as Dictionary).get("earned")):
			var nodes54: Variant = (r54 as Dictionary).get("nodes", {})
			var up := 0
			if typeof(nodes54) == TYPE_DICTIONARY:
				for id in (nodes54 as Dictionary).keys():
					var n54 := RebirthTree.node(String(id))
					if not n54.is_empty():
						up += maxi(0, int(n54.get("cost", 0)) - int(n54.get("cost_v53", n54.get("cost", 0))))   # never less: a node that now costs less gives points back
			(r54 as Dictionary)["earned"] = int(float((r54 as Dictionary)["earned"])) + up
		v = 54
	if v < 55:
		# v55 (1.12.x): up to three Casino nights in a first run (casino.night_n,
		# nights had). A night already had counts as the first; in a first run
		# the next one then waits for its net worth.
		if typeof(d.get("casino")) == TYPE_DICTIONARY:
			var c55: Dictionary = d["casino"]
			var st := int(c55.get("night", 0)) if _num(c55.get("night", 0)) else 0
			c55["night_n"] = 1 if st == 3 else 0
			var r55: Variant = d.get("rebirth")
			var first := typeof(r55) != TYPE_DICTIONARY or not _num((r55 as Dictionary).get("count", 0)) or int(float((r55 as Dictionary).get("count", 0))) == 0
			if st == 3 and first:
				c55["night"] = 0
		v = 55
	if v < 56:
		# v56: Rush and Frenzy timers are saved (frenzy_until, rush_until load
		# as 0, so an older save has none running).
		v = 56
	if v < 57:
		# v57 (R2): counters.suns_at, loan_heat and loan_heat_at are new and
		# read with defaults (no date, no recent loans); nothing to move.
		v = 57
	if v < 58:
		# v58 (r8): a company's build length (exp_len) and demand pick (dm,
		# dm_w) are new and read with defaults: a build under way counts by
		# today's length, and demand is picked at the next look.
		v = 58
	if v < 59:
		# v59 (r13): the away card not read yet is saved; an older save has none.
		if typeof(d.get("away_card")) != TYPE_DICTIONARY:
			d["away_card"] = {}
		v = 59
	d["version"] = v
	return d


func _migrate_v50(d: Dictionary) -> void:
	## v50 (1.11.x, owner: about 100 points at £10B, not 10,000): points and
	## prices are rescaled. Every node and Mastery rank owned stays owned, and
	## spare points become spare points at the new prices, rounded up, so
	## nobody loses: earned = spent at the new prices + spare x RBP_TREE_X / RBP_SCALE.
	if typeof(d.get("rebirth")) != TYPE_DICTIONARY:
		return
	var r: Dictionary = d["rebirth"]
	if not _num(r.get("earned")):
		return
	var old_spent := 0.0
	var new_spent := 0
	var nodes = r.get("nodes", {})
	if typeof(nodes) == TYPE_DICTIONARY:
		for id in (nodes as Dictionary).keys():
			var n := RebirthTree.node(String(id))
			if not n.is_empty():
				old_spent += float(n.get("base_cost", 0)) * float(Data.RBP_SCALE)
				new_spent += int(n.get("cost_v53", n.get("cost", 0)))   # 1.12: v54 adds the depth curve after
	var m = r.get("mastery", {})
	if typeof(m) == TYPE_DICTIONARY:
		for tr in Data.MASTERY:
			var v = (m as Dictionary).get(String(tr[0]), 0)
			for k in (int(v) if _num(v) else 0):
				old_spent += round(Data.MASTERY_BASE_V49 * pow(Data.MASTERY_GROW, float(k)))
				new_spent += int(round(Data.MASTERY_BASE * pow(Data.MASTERY_GROW, float(k))))
	var spare := maxf(0.0, float(r["earned"]) - old_spent)
	r["earned"] = new_spent + int(ceilf(spare * Data.RBP_TREE_X / float(Data.RBP_SCALE) - 1e-9))


static func loan_v46(ln: Dictionary) -> Dictionary:
	## A loan saved before v46 ({amount, payment, left, next, payments,
	## every_h}) as a v46 loan that pays the same: what is left to pay owed,
	## no interest. An empty or already-moved loan comes back as it was.
	if ln.is_empty() or ln.has("owed"):
		return ln
	var every := float(ln.get("every_h", 4.0))
	var left := int(float(ln.get("left", 0)))
	return {"amount": float(ln.get("amount", 0.0)), "owed": float(ln.get("payment", 0.0)) * float(left), "rate_h": 0.0,
		"acc": 0.0, "at": float(ln.get("next", 0.0)) - every * 3600.0, "paid_int": 0.0, "fee_min": 0.0,
		"next": float(ln.get("next", 0.0)), "left": left, "payments": int(float(ln.get("payments", 5))), "every_h": every,
		"term_h": float(ln.get("payments", 5)) * every, "term": -1}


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
		if c.has("free"):
			out["free"] = float(c.get("free", 0.0)) * f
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
	_demand_w = -1   # a loaded game's demand is read from its own companies
	_demand = {}
	wheel_unshown = {}   # r18: what the last game's wheel still hid came off this one's cash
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
	lf = lf_default()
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
	badge_new = ""
	streak_day = -1
	sun_wait = 900.0
	_auto_acc = 0.0
	_auto_heat = 0.0
	_auto_heat_at = -1.0   # r13: the auto clicker is as tired as this game's save says, never the last game's
	sun_day = -1
	sun_count = 0
	deal_wait = 1500.0
	div_hour = -1
	payouts = []
	history = []
	away_earned = 0.0
	away_seconds = 0.0
	away_parts = {}
	away_notes = []
	started_at = now()
	house_seed = _house_seed_for(started_at)


# A restore under way: a value of the wrong kind in the restored file is put
# right from a new game's, and the file loads. (It counted as damaged, and the
# old game in .bak came back under "Progress restored".)
var _restoring := false


# The last load opened an older copy, or only part of a damaged save: when what
# it opened was saved (0: in part) and the guard's time of the load. CloudSync
# takes it, so the cloud's save is asked about and never replaced by it.
var fell := {}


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
		var clean := _read_clean
		var mended := false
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
			why = save_problem(r, clean and ver == SAVE_VERSION)   # an upgraded save is walked in full
			mended = fixed > 0
			if why == "" and mended and not (_restoring and path == SAVE_PATH):
				why = fixed_text(fixed, tidy_fixed if fixed == tidy_fixed.size() else PackedStringArray(["version"]) + tidy_fixed)
		if why == "":
			_main_good = path == SAVE_PATH
			if damaged:
				load_notice = "Save damaged. Loaded the last good copy."
				fell = {"at": float(r["saved_at"]) if _num(r.get("saved_at")) else 0.0}
			elif _main_good and not mended:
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
				fell = {"at": at}
				load_notice = "Save damaged. Loaded the copy from %s." % Time.get_datetime_string_from_unix_time(int(at), true).substr(0, 16)
				GameLog.warn("save", "Loaded an older copy (%s)" % String(f["path"]).get_file())
				return r
	if not lenient.is_empty():
		GameLog.warn("save", "Loading the save as far as it goes")
		load_notice = "Save damaged. Loaded what it could; a copy is kept."   # 1.8: never silent
		fell = {"at": 0.0}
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
	if seen or not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(_bin_dir(slot))):
		fell = {"lost": true}   # (a slot whose game was deleted lost nothing)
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
		if typeof(ln) != TYPE_DICTIONARY or (not (ln as Dictionary).is_empty() and not (_num(ln.get("amount")) and (_num(ln.get("payment")) or _num(ln.get("owed"))) and _num(ln.get("left")) and _num(ln.get("next")))):
			bk["loan"] = {}
		elif not (ln as Dictionary).is_empty():
			bk["loan"] = loan_v46(ln)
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
	"biz": {"stage": 1, "units": 1, "cond": 1.0, "invested": 0.0, "exp_until": 0.0, "exp_len": 0.0, "dm": 1.0, "dm_w": -1, "mb": 0, "mp": 0, "model": 1, "acc_p": 0.0, "acc_t": 0.0},
	"props": {"held": 0.0},
	"coins": {"qty": 0.0, "cost": 0.0, "staked": 0.0, "stake_until": 0.0, "free": 0.0},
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
# "map" stays: only a v32 to v43 save holds it (v44 drops it), so it still
# says such a save is at least v32; _version_floor reads a v43 mark with no
# map as v44.
const SAVE_MARKS := [[59, "away_card"], [45, "lf"], [43, "mega"], [39, "unlocks"], [38, "pip"], [37, "rbp_x"], [35, "bot"], [34, "sol_version"], [32, "map"], [30, "market"], [29, "videos"], [28, "pc"], [26, "smart_spend"], [25, "house_seed"],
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
	if best >= 14 and typeof(d.get("casino")) == TYPE_DICTIONARY and (d["casino"] as Dictionary).has("rk_wk"):
		best = maxi(best, 48)   # rakeback's record
	if best >= 43 and not d.has("map"):
		best = maxi(best, 44)   # every v32 to v43 save holds the town map's field; v44 dropped it
	var bk_f = d.get("bank")
	if best >= 45 and typeof(bk_f) == TYPE_DICTIONARY and typeof(bk_f.get("loan")) == TYPE_DICTIONARY and (bk_f["loan"] as Dictionary).has("owed"):
		best = maxi(best, 46)   # a v46 loan (the v46 step leaves one alone anyway)
	if best >= 46 and typeof(d.get("counters")) == TYPE_DICTIONARY and (d["counters"] as Dictionary).has("cas_day"):
		best = maxi(best, 47)   # the casino's day-by-day result (its step only fills a missing list)
	if best >= 42 and typeof(d.get("casino")) == TYPE_DICTIONARY and (d["casino"] as Dictionary).has("night_n"):
		best = maxi(best, 55)   # 1.12.x: Casino nights counted (its step never runs over them again)
	return best


const KINDS := {TYPE_INT: "n", TYPE_FLOAT: "n", TYPE_BOOL: "b", TYPE_STRING: "s", TYPE_STRING_NAME: "s",
	TYPE_DICTIONARY: "D", TYPE_ARRAY: "A", TYPE_NIL: ""}


static func free_clean(v) -> Dictionary:
	## The free spins waiting on the slots (ui["slots_free"]): one machine's
	## record, and other machines' under its "held" (r7). Every record gets the
	## same check: a slot we have, whole spins, a real bet, no broken numbers.
	## {} when nothing sound is left.
	if typeof(v) != TYPE_DICTIONARY:
		return {}
	var top := _free_rec(v)
	var held := {}
	var hv = (v as Dictionary).get("held")
	if typeof(hv) == TYPE_DICTIONARY:
		for k in hv:
			var r := _free_rec(hv[k])
			if not r.is_empty() and str(k) == r["theme"] and r["theme"] != top.get("theme", ""):
				held[r["theme"]] = r
	if top.is_empty() and not held.is_empty():   # the main one was damaged: a waiting one takes its place
		var first: String = held.keys()[0]
		top = held[first]
		held.erase(first)
	if not held.is_empty():
		top["held"] = held
	return top


static func _free_rec(v) -> Dictionary:
	if typeof(v) != TYPE_DICTIONARY or not SlotMath.THEMES.has(str(v.get("theme", ""))):
		return {}
	for k in ["left", "line", "run"]:
		if not _num(v.get(k)) or not is_finite(float(v[k])):
			return {}
	var line := float(v["line"])
	if float(v["left"]) < 1.0 or float(v["left"]) > 1000.0 or line <= 0.0 or line > 1e60 or absf(float(v["run"])) > 1e6:
		return {}
	var out := {"theme": str(v["theme"]), "left": int(v["left"]), "line": line, "run": int(v["run"])}
	for k in ["won", "jp", "cost"]:
		var x = v.get(k, 0.0)
		out[k] = maxf(0.0, float(x)) if _num(x) and is_finite(float(x)) else 0.0
	var n = v.get("n", SlotMath.FREE_SPINS)
	out["n"] = clampi(int(n), 1, 1000) if _num(n) and is_finite(float(n)) else SlotMath.FREE_SPINS
	# The meter (Neon Reef) or sticky wilds (Iron Vault); set_free_state clamps them.
	var fs := {}
	var fv = v.get("fs")
	if typeof(fv) == TYPE_DICTIONARY:
		if _num(fv.get("meter")) and is_finite(float(fv["meter"])):
			fs["meter"] = float(fv["meter"])
		if typeof(fv.get("sticky")) == TYPE_DICTIONARY:
			var sk := {}
			for c in fv["sticky"]:
				if str(c).is_valid_int() and _num(fv["sticky"][c]) and is_finite(float(fv["sticky"][c])):
					sk[str(c)] = int(fv["sticky"][c])
			fs["sticky"] = sk
	out["fs"] = fs
	return out


static func _kind_of(v) -> String:
	return KINDS.get(typeof(v), "?")


static func _fits(v, want: String) -> bool:
	var t := typeof(v)
	if want == "n":
		return t == TYPE_INT or (t == TYPE_FLOAT and is_finite(v))
	if want == "nb":
		return t == TYPE_INT or t == TYPE_FLOAT or t == TYPE_BOOL
	return KINDS.get(t, "?") == want


var tidy_fixed: PackedStringArray = []   # what the last tidy_save put right, by path (for the log)


func _fixed(path: String) -> int:
	## One value put right by tidy_save: noted by its path, so the log can
	## name it ("lf.claims[2]") instead of only counting.
	tidy_fixed.append(path)
	return 1


func tidy_save(d: Dictionary) -> int:
	## Puts right every value of the wrong kind before a save is read (S2).
	## Returns how many it changed: 0 for a sound save. The new game's own
	## fields (load_game resets the state first) say what kind each is.
	var ref := to_dict()
	tidy_fixed.clear()
	var n := 0
	for k in d.keys():
		if ref.has(k) and not _same_kind(d[k], ref[k]):
			d[k] = _copy_of(ref[k])
			n += _fixed(String(k))
			continue
		if typeof(d[k]) == TYPE_NIL:
			d.erase(k)
			n += _fixed(String(k))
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
			n += _fixed(path + "." + String(k))
			continue
		if typeof(r) != TYPE_NIL and not _same_kind(v[k], r):
			v[k] = _copy_of(r)
			n += _fixed(path + "." + String(k))
			continue
		if typeof(v[k]) == TYPE_NIL:
			v.erase(k)
			n += _fixed(path + "." + String(k))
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
				n += _fixed(path + ".*." + String(f))
				continue
			n += _tidy_in(rec, f, null, path + ".*." + String(f), depth + 2)
	return n


func _tidy_map(v: Dictionary, kind: String, path: String, depth: int) -> int:
	## A map of ids (prices, companies, holdings, price lists): an entry of
	## the wrong kind goes (the game fills a missing price from its fair
	## price or its start).
	var n := 0
	for id in v.keys():
		if path == "counters" and COUNTER_LISTS.has(id):
			n += _tidy_counter_list(v, String(id))
			continue
		if not _fits(v[id], kind):
			v.erase(id)
			n += _fixed(path + "." + String(id))
	if kind == "D":
		n += _tidy_records(v.values(), SAVE_FIELDS.get(path, {}), path, depth)
	elif kind == "A":
		for id in v.keys():
			n += _tidy_list(v[id], [0.0], path + ".*", depth + 1, true)
	return n


# The two counters that are not plain numbers: the casino's per-game stats
# ("cg": game id -> {rounds, bet, won, ...}) and its day-by-day result
# ("cas_day": [[day, bet, won], ...]). Before 1.11.x the number check took
# "cg" out on every load, so the per-game stats started again each visit.
const COUNTER_LISTS := ["cg", "cas_day"]


func _tidy_counter_list(v: Dictionary, id: String) -> int:
	var x = v[id]
	if id == "cg":
		if typeof(x) != TYPE_DICTIONARY:
			v.erase(id)
			return _fixed("counters." + id)
		var n := 0
		for g in (x as Dictionary).keys():
			var st = x[g]
			if typeof(st) != TYPE_DICTIONARY:
				x.erase(g)
				n += _fixed("counters.cg." + String(g))
				continue
			for k in (st as Dictionary).keys():
				if not _fits(st[k], "n"):
					st.erase(k)
					n += _fixed("counters.cg.%s.%s" % [String(g), String(k)])
		return n
	if typeof(x) != TYPE_ARRAY:
		v.erase(id)
		return _fixed("counters." + id)
	var a: Array = x
	var keep := a.filter(func(e): return typeof(e) == TYPE_ARRAY and (e as Array).size() == 3 and _fits(e[0], "n") and _fits(e[1], "n") and _fits(e[2], "n"))
	var bad := a.size() - keep.size()
	if bad > 0:
		v[id] = keep
		for i in bad:
			_fixed("counters." + id)
	return bad


func _tidy_list(a: Array, ref: Array, path: String, depth: int, strict: bool) -> int:
	## A list: its items have the kind of the new game's first item, or the
	## kind most of them have. A record or list of the wrong kind goes; a
	## plain value that is missing (or a record where a number goes) takes
	## its neighbour's value, so lists of prices and flags keep their length.
	if a.is_empty():
		return 0
	if _tidy_fast and _all_plain_nums(a, _read_clean):
		# Speed pass: a list of finite numbers (price histories, most lists)
		# has nothing to put right whatever kind is wanted of it: its own kind
		# is the majority, and a number fits a number. Same answer as below.
		if ref.is_empty() or _kind_of(ref[0]) == "n" or _kind_of(ref[0]) == "?" or _kind_of(ref[0]) == "":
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
				n += _fixed("%s[%d]" % [path, i])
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
		return _fixed(path)
	for i in bad:
		var j: int = i
		while j >= 0 and bad.has(j):
			j -= 1
		if j < 0:
			j = i
			while bad.has(j):
				j += 1
		a[i] = a[j]
		n += _fixed("%s[%d]" % [path, i])
	return n


static var _tidy_fast := true   # bench_test turns it off to check both give the same


static func _all_plain_nums(a: Array, finite := false) -> bool:
	## Every item a finite number (the usual list in a save). `finite`: the
	## text had no number too big, so a list that is the same after a trip
	## through floats is one (no loop here; anything else takes the loop).
	if finite and a == Array(PackedFloat64Array(a)):
		return true
	for x in a:
		var t := typeof(x)
		if t == TYPE_FLOAT:
			if not is_finite(x):
				return false
		elif t != TYPE_INT:
			return false
	return true


static func fixed_text(n: int, paths: PackedStringArray) -> String:
	## "1 damaged value put right (lf.claims)": the log names what was wrong,
	## so a repair that comes back every load can be traced (1.11.2).
	var shown := paths.slice(0, 6)
	var more := "" if paths.size() <= 6 else ", +%d more" % (paths.size() - 6)
	return "%d damaged value%s put right (%s%s)" % [n, "" if n == 1 else "s", ", ".join(shown), more]


func _keep_old_save(path: String, ver: int) -> void:
	## S3: before an update upgrades a save, the file as it was is kept once
	## as save.v<old>.json. Only the newest SAVE_KEEP_OLD of these stay.
	if ver >= SAVE_VERSION or sim_time >= 0.0:
		return
	var keep := slot_dir + "save.v%d.json" % ver
	if not FileAccess.file_exists(keep):
		if DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(keep)) == OK:
			GameLog.info("save", "Kept the v%d save before upgrading it (%s)" % [ver, keep.get_file()])
		else:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(keep))   # a part copy would count as kept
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
		var c := ch.unicode_at(0)
		# No control, zero-width or direction-flipping characters (as channel names).
		if c >= 32 and c != 127 and not (c >= 0x200B and c <= 0x200F) and not (c >= 0x2028 and c <= 0x202E) and not (c >= 0x2060 and c <= 0x2069) and c != 0xFEFF:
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
	var from_held := save_held != ""   # nothing of a held game was read: it has no settings to carry
	if save_held == "":
		leaving.emit()
		_end_visit()
		save_game()
		if save_failing:
			return "Can't save this game. Free some space first."   # opening another would lose it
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
	if not from_held:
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


func ring_files(of_slot := "") -> Array:
	## The copies, newest first: [{path, at}] (of_slot: another saved game's folder).
	var out: Array = []
	var dir := ring_dir() if of_slot == "" else of_slot + "backups/"
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(dir)):
		return out   # pt4: none yet (reading a missing folder logs an engine error)
	for f in DirAccess.get_files_at(ProjectSettings.globalize_path(dir)):
		var m := _RING_NAME.search(f)
		if m != null:
			out.append({"path": dir + f, "at": float(m.get_string(1))})
	out.sort_custom(func(a, b): return float(a["at"]) > float(b["at"]))
	return out


static var _RING_NAME := RegEx.create_from_string("^save-(\\d+)\\.json$")


const UNDO_NOTE := "before_rebirth.txt"   # beside the copies: the name of the one kept before the last rebirth or Start over


func keep_copy_now(before_rebirth := false) -> void:
	## Saves, then keeps this game as an older copy (Saves > Older copies):
	## 1.10 D1, before the cloud's game replaces it.
	if sim_time >= 0.0:
		return
	save_game()
	if FileAccess.file_exists(SAVE_PATH):
		_ring_keep(SAVE_PATH, true, before_rebirth)


func _ring_keep(from: String, always := false, before_rebirth := false) -> void:
	## Copies a good save file into the ring, then keeps only what the ring
	## holds (the newest RING_SESSIONS, and the newest of each of the last
	## RING_DAYS days).
	if sim_time >= 0.0 or not FileAccess.file_exists(from):
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ring_dir()))
	var t := int(Time.get_unix_time_from_system())
	var dest := ring_dir() + "save-%d.json" % t
	while FileAccess.file_exists(dest):
		if not always:
			return
		t += 1   # this game must be kept, even the same second as another copy
		dest = ring_dir() + "save-%d.json" % t
	if DirAccess.copy_absolute(ProjectSettings.globalize_path(from), ProjectSettings.globalize_path(dest)) != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(dest))   # a full disk: no part copy
		return
	_ring_day_at = float(t)
	if before_rebirth:
		var f := FileAccess.open(ring_dir() + UNDO_NOTE, FileAccess.WRITE)
		if f != null:
			f.store_string(dest.get_file())
			f.close()
	_ring_prune()


func _ring_prune() -> void:
	# Copies dated after now (the clock was ahead, then put right) count as
	# the oldest: they used to push out every new copy.
	var t := Time.get_unix_time_from_system() + 60.0
	var all := ring_files()
	var files := all.filter(func(f): return float(f["at"]) <= t) + all.filter(func(f): return float(f["at"]) > t)
	# A part-written copy (a full disk) is no copy: it never takes a place
	# from a whole one, and goes.
	files = files.filter(func(f): return _whole_file(String(f["path"])))
	var keep := {}
	# The run before the last rebirth stays, however often Sol is opened.
	if FileAccess.file_exists(ring_dir() + UNDO_NOTE):
		keep[ring_dir() + FileAccess.get_file_as_string(ring_dir() + UNDO_NOTE).strip_edges()] = true
	# And the furthest copy of another game: a browser that lost a game
	# (r7) started new ones over it, and they pushed its last copy out.
	var other := ""
	var most := 0.0
	for f in files:
		var facts := _copy_facts(String(f["path"]))
		if facts[0] > 0.0 and not _same_start(facts[0], started_at) and facts[1] > most:
			most = facts[1]
			other = String(f["path"])
	if other != "":
		keep[other] = true
	for i in mini(RING_SESSIONS, files.size()):
		keep[files[i]["path"]] = true
	var days := {}
	for f in files:
		var day := int(floor(float(f["at"]) / RING_DAY_S))
		if not days.has(day) and days.size() < RING_DAYS:
			days[day] = true
			keep[f["path"]] = true
	for f in all:
		if not keep.has(f["path"]):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(String(f["path"])))


static func _whole_file(path: String) -> bool:
	## A save's text written to its end (its last byte closes the object).
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return true   # held by something else just now (a virus scan): never thrown away for that
	if f.get_length() < 2:
		return false
	f.seek(f.get_length() - 1)
	return f.get_8() == 125   # }


static var _STARTED := RegEx.create_from_string("\"started_at\":\\s*([0-9.eE+]+)")
static var _EARNED := RegEx.create_from_string("\"total_earned\":\\s*([0-9.eE+]+)")


static func _copy_facts(path: String) -> Array:
	## [when a copy's game started, what it has earned], read from the text:
	## a whole parse of each copy would slow every start.
	var t := FileAccess.get_file_as_string(path)
	var a := _STARTED.search(t)
	var e := _EARNED.search(t)
	return [float(a.get_string(1)) if a != null else 0.0, float(e.get_string(1)) if e != null else 0.0]


func _ring_daily() -> void:
	## A game left running for days still gets its day's copy: the main
	## file was just written and read back (_write_tmp), so it is good.
	if sim_time < 0.0 and Time.get_unix_time_from_system() - _ring_day_at >= RING_DAY_S:
		_ring_keep(SAVE_PATH)


func older_copies() -> Array:
	## Settings > Restore an older copy: the ring and .bak, newest first,
	## each with its time and cash: [{path, at, cash, worth, worth_now, why}].
	## why: "" when it can be restored, else the reason it can't.
	var out: Array = []
	var list := ring_files()
	if FileAccess.file_exists(SAVE_BAK):
		list.append({"path": SAVE_BAK, "at": float(FileAccess.get_modified_time(SAVE_BAK))})
	list.append_array(pre_update_files(slot_dir))   # pt4: the copies kept before an update too
	var twins := {}
	for f in list:
		var j := JSON.new()
		if j.parse(FileAccess.get_file_as_string(String(f["path"]))) != OK:
			continue
		var d = j.data
		if typeof(d) != TYPE_DICTIONARY or not _num(d.get("cash")):
			continue
		var at := float(d["saved_at"]) if _num(d.get("saved_at")) else float(f["at"])
		var why := _refusal(d, false, true, twins) if d.has("version") else "Damaged: Sol can't use this copy"
		var rb = d.get("rebirth")
		var pts_then := int(float((rb as Dictionary).get("earned", 0))) if typeof(rb) == TYPE_DICTIONARY else 0
		out.append({"path": f["path"], "at": at, "cash": float(d["cash"]), "worth": saved_worth(d),
			"worth_now": _copy_worth_now(d), "why": why, "runs": _runs(d), "pts": pts_then})
	out.sort_custom(func(a, b): return float(a["at"]) > float(b["at"]))
	# pt4: rows show the minute, so two that would read the same are one. A
	# copy that differs always shows: the game kept before a rebirth or the
	# cloud's was hidden by a save made in the same minute (r7).
	var seen := {}
	var kept: Array = []
	for c in out:
		var m := "%d|%s|%s|%d" % [int(floor(float(c["at"]) / 60.0)), money_short(float(c["cash"])), money_short(float(c["worth"])), int(c["runs"])]
		if not seen.has(m):
			seen[m] = true
			kept.append(c)
	return kept


func restore_copy(path: String) -> bool:
	## Puts an older copy made on this device back. Unlike a code it may be
	## older than the game; a bet, trade, recording or rebirth still can't be undone
	## (_refusal), and the game as it is joins the older copies first.
	restore_error = ""
	if not FileAccess.file_exists(path) or GameLog.file_size(path) > 50 * 1024 * 1024:
		restore_error = "That copy is gone."
		return false
	var raw := FileAccess.get_file_as_string(path).to_utf8_buffer()
	var code := BACKUP_PREFIX + str(raw.size()) + ":" + Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_GZIP))
	return _restore(code, false, true)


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
	c.set_value(sec, "game", "%.3f" % started_at)
	c.set_value(sec, "note", "")
	_auto_file_mine(c, sec, path)
	c.save(AUTO_BK_CFG)
	GameLog.info("save", "Backup file kept up to date: %s" % path.get_file())


func _auto_file_mine(c: ConfigFile, sec: String, path: String) -> void:
	## One file holds one game: another slot that kept this file stops, or
	## opening that game would write over this one's only backup.
	for other in c.get_sections():
		if other != sec and bool(c.get_value(other, "on", false)) and String(c.get_value(other, "path", "")).simplify_path().nocasecmp_to(path.simplify_path()) == 0:
			c.set_value(other, "on", false)
			c.set_value(other, "note", "Game %d uses that file now. Kept up to date: off." % slot)


func set_auto_backup_on(on: bool) -> void:
	var c := _auto_cfg()
	var sec := "slot%d" % slot
	c.set_value(sec, "on", on)
	if on:
		c.set_value(sec, "note", "")
		c.set_value(sec, "game", "%.3f" % started_at)   # the player's choice: this game goes in the file
		_auto_file_mine(c, sec, String(c.get_value(sec, "path", "")))
	c.save(AUTO_BK_CFG)
	if on:
		auto_backup_now("on")


func _auto_cfg_drop(n: int) -> void:
	var c := _auto_cfg()
	if c.has_section("slot%d" % n):
		c.erase_section("slot%d" % n)
		c.save(AUTO_BK_CFG)


func _auto_backup_tick() -> void:
	# (Either way: a clock put back doesn't stop the writes until it catches up.)
	if sim_time < 0.0 and absf(Time.get_unix_time_from_system() - _auto_bk_at) >= AUTO_BK_EVERY_S:
		auto_backup_now("timer")


var _bk_rename := func(a: String, b: String) -> int: return DirAccess.rename_absolute(a, b)   # (a test makes it fail)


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
	var in_file := String(_auto_cfg().get_value("slot%d" % slot, "game", ""))
	if in_file != "" and not _same_start(float(in_file), started_at) and FileAccess.file_exists(path):
		# A new game after a lost save or a reset, or another one restored:
		# the file may be the only copy of the old one.
		err = "That file holds another game. Kept up to date: off."
	elif not DirAccess.dir_exists_absolute(dir):
		err = "The backup file's folder is gone. Kept up to date: off."
	else:
		var text := backup_code() + "\n"
		var tmp := path + ".tmp"
		var keep_tmp := false
		var f := FileAccess.open(tmp, FileAccess.WRITE)
		if f == null:
			err = "Sol can't write the backup file there. Kept up to date: off."
		else:
			f.store_string(text)
			f.close()
			if FileAccess.get_file_as_string(tmp) != text:
				err = "The backup file didn't write in full. Kept up to date: off."
			elif _bk_rename.call(tmp, path) != OK:
				DirAccess.remove_absolute(path)
				if _bk_rename.call(tmp, path) != OK:
					err = "Sol can't replace the backup file. Kept up to date: off."
					if not FileAccess.file_exists(path):
						keep_tmp = true   # the old file is gone: this one is the only backup
						err = "Your backup is in %s. Kept up to date: off." % tmp.get_file()
		if err != "" and not keep_tmp:
			DirAccess.remove_absolute(tmp)
	var c := _auto_cfg()
	var sec := "slot%d" % slot
	if err != "":
		c.set_value(sec, "on", false)
		c.set_value(sec, "note", err)
		c.save(AUTO_BK_CFG)
		GameLog.warn("save", "Backup file not kept up to date (%s)" % why)
		return false
	c.set_value(sec, "at", int(_auto_bk_at))   # (a decimal comes back up to 83 minutes out)
	c.set_value(sec, "game", "%.3f" % started_at)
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
	fell = {}
	var d := _pick_save()
	if d.is_empty():
		if not save_blocked and load_notice == "":
			GameLog.info("save", "No save found, new game")
			if WebHost.calm():
				reduce_motion = true   # a first visit starts as the browser is set; Settings changes it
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
	frenzy_until = float(_field(d, "frenzy_until", 0.0))
	rush_until = float(_field(d, "rush_until", 0.0))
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
	casino["night_n"] = night_n()   # 1.12.x: nights had (v55)
	casino["rk"] = _rk("rk")   # rakeback: a damaged amount reads as none
	casino["rk_ready"] = _rk("rk_ready")
	var rkw := float(casino.get("rk_wk", -1.0))
	casino["rk_wk"] = rkw if is_finite(rkw) and rkw >= 0.0 else -1.0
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
	if ui.has("slots_free"):   # r7: a damaged one is dropped, not played
		var fr := free_clean(ui["slots_free"])
		if fr.is_empty():
			ui.erase("slots_free")
		else:
			ui["slots_free"] = fr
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
	lf = lf_clean(_field(d, "lf", {}))   # 1.11 (before recalc: the x2 is in income)
	var lo: Dictionary = lf["open"]
	var ran := float(_field(d, "saved_at", 0.0)) - float(lo.get("at", 0.0))
	if not lo.is_empty() and ran > -1.0 and ran < Data.LF_MIN_S:
		lo["full"] = false   # r12: cut off this early, leaving was free: the time the app was closed took rank points
		lo["late"] = false
	clamp_buffs(float(_field(d, "saved_at", 0.0)))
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
	_days_from_elsewhere()
	_away_load(_field(d, "away_card", {}))   # before the new time away: it adds to a card that still waits
	apply_offline(now() - maxf(float(_field(d, "saved_at", now())), float(seen) if _num(seen) else 0.0), live_idle if is_finite(live_idle) else 0.0)
	_pc_refund_now()   # 1.7: old miners come back as cash, once (v28 migration marks it)
	if history.is_empty():
		_record_history()
	_start_visit()
	if not counters.has("rivals"):
		counters["rivals"] = float(rivals_beaten())


func _days_from_elsewhere() -> void:
	## A game from a device with a fast clock brings its days: goals, the gift,
	## the free spin and suns stood still here until that day came. When this
	## device's own clock was never ahead they come back to today, with today's
	## used, under the pull-back's own limit (_see_clock) so it can't be farmed.
	## One day ahead is left: it may be another time zone, and passes by itself.
	if sim_time >= 0.0 or float(counters.get("clock_seen", 0.0)) > now() + 86400.0:
		return
	var last := maxi(maxi(streak_day, sun_day), maxi(int(daily.get("day", -1)), int(calendar.get("day", -1))))
	last = maxi(last, maxi(int(casino.get("wheel_day", -1)), int(lf.get("day", -1))))
	# (r16: from UTC+14 to UTC-12 it is two: a date it already is somewhere
	# is a time zone, or today's gifts, goals and spin came twice.)
	if last <= maxi(_today() + 1, int(floor((now() + 14.0 * 3600.0) / 86400.0))):
		return
	if not _clock_pull_ok():
		_wait_day(now())   # days played stand still meanwhile: these count instead
		return
	_use_pull()
	_days_to_today(now())
	GameLog.info("save", "Days %d ahead, from a device with a fast clock: back to today" % (last - _today()))


const BUFF_STACK := 24.0   # Rushes or Frenzies in a row a reload keeps (4 h of Rush)


func clamp_buffs(saved := 0.0) -> void:
	## After a load: no buff or wait runs past its own length from now. The clock
	## set back while Sol was shut (so the in-play pull-back never saw it) once
	## kept a 4 h x2 running, and its wait, for as long as the clock stayed back.
	var t := now()
	if sim_time < 0.0 and saved > t + 1.0:
		# r16: what was played before Sol was shut stays used (each start gave
		# the full length again).
		_pull_buffs(saved - t)
		_last_now = minf(_last_now, t)   # done here: not once more in play
		saved = t
	boost_until = minf(boost_until, t + BOOST_LEN_S)
	boost_ready_at = minf(boost_ready_at, boost_until + BOOST_COOLDOWN_S)
	ibost_until = minf(ibost_until, t + IBOOST_LEN_S)
	ibost_ready_at = minf(ibost_ready_at, ibost_until + IBOOST_COOLDOWN_S)
	# Claims stack: what was left when the game was saved (never past
	# BUFF_STACK of them), or a few when that isn't known.
	var most := func(until: float, one: float) -> float:
		return t + (clampf(until - saved, one * 3.0, one * BUFF_STACK) if saved > 0.0 else one * 3.0)
	frenzy_until = minf(frenzy_until, most.call(frenzy_until, Data.FRENZY_S))
	rush_until = minf(rush_until, most.call(rush_until, Data.RUSH_S))
	if lf.has("b_until") and _num(lf["b_until"]):
		lf["b_until"] = minf(float(lf["b_until"]), t + Data.LF_BOOST_S)


# The ui keys that are settings (Settings page, casino mute, backup reminder).
const SETTINGS_UI := ["tap_buzz", "sci", "news_quiet", "keep_awake", "rotate", "vol", "vol_fx", "vol_ui", "text_size", "cas_mute", "backup_at", "auto_fx_off", "auto_idle"]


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
	# r8: and among the older copies, as it is now: Saves can bring it back,
	# and going back to any copy of it keeps what it has had since.
	if _load_whole and not save_blocked:
		_ring_keep(SAVE_PATH, true, true)   # the file as saved: no save here, its clock would carry into the new game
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
	_reset_state()
	ui = keep_ui
	sci = keep_sci
	prices = keep["prices"]
	price_hist = keep["price_hist"]
	hist_q = keep["hist_q"]
	hist_h = keep["hist_h"]
	hist_m = keep["hist_m"]
	market = keep["market"]
	market["alerts"] = []   # r13: the old game's price alerts rang in the new one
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
