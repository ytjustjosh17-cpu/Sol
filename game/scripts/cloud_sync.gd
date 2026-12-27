class_name CloudSync
extends Node
## Cloud save made easy (1.9.x): one code follows a game across phone, PC and
## browser. The first Save to cloud gets a code; later saves send the same
## code back, which replaces that save on the server and keeps it 90 more
## days. Restoring a code on another device links that device to the same
## code. With "Keep it up to date" on (the default once linked), the game
## saves itself to the cloud when you leave (closing: leave()) and every AUTO_EVERY_S of play.
##
## The link lives in its own local file, per save slot (CFG), never in the
## save, a backup code, the log or a report. It names the game it belongs to
## (its start time), so a new or reset game in that slot never overwrites the
## old game's cloud save. One instance (main.gd adds it): CloudSync.me.
##
## 1.10 D1, no silent overwrites: the link also keeps the number of the
## cloud save this device last saw ("seen"). A save sends it; if another
## device saved since, the server refuses and returns that save's plain facts
## (play time, net worth, rebirths), kept here as "conflict" until the player
## chooses in Saves: keep this device's game (sent with force) or use the
## cloud's (restored; this game is kept as an older copy first). Automatic
## saves wait while a choice is open, and never pop anything up.

const CFG := "user://cloud.cfg"
const AUTO_EVERY_S := 1800.0   # play time between quiet saves
const LEAVE_GAP_S := 300.0     # leaving saves at most this often

static var me: CloudSync

signal changed   # a save or a restore finished (pages refresh)

var _net: CloudSave
var _quiet := false             # the request under way is an automatic one
var _play_s := 0.0
var _then: Callable             # what a page asked to happen after its request
var _for_sec := ""              # the save under way: which slot and game it sent
var _for_game := ""
var _for_code := ""             # the code it was sent under ("": none, or Keep both asking for a new one)


func _ready() -> void:
	me = self
	_net = CloudSave.new()
	add_child(_net)
	_net.finished.connect(_on_finished)


# ---- the link (local file, per slot) ------------------------------------------

static func _sec() -> String:
	return "slot%d" % Game.slot


static func _cfg() -> ConfigFile:
	var c := ConfigFile.new()
	c.load(CFG)
	return c


static func _game_id() -> String:
	## Which game the link belongs to: its start time, as text (a big number
	## stored as a decimal could come back rounded and never match).
	return str(int(Game.started_at))


static func link() -> Dictionary:
	## This game's cloud code: {code, auto, at (unix of the last save, 0 never)},
	## or {} when this game has none (or the slot now holds another game).
	var c := _cfg()
	var s := _sec()
	var code := String(c.get_value(s, "code", ""))
	if CloudSave.norm_code(code) == "" or str(c.get_value(s, "game", "")) != _game_id():
		return {}
	return {"code": code, "auto": bool(c.get_value(s, "auto", true)), "at": float(c.get_value(s, "at", 0.0))}


static func set_link(code: String, auto := true, seen_n := 0) -> void:
	## Links this game to a code, as cloud save number `seen_n` (any open
	## choice is closed: this device now matches the cloud).
	_write_link(_sec(), _game_id(), code, auto, seen_n)


static func _write_link(s: String, game: String, code: String, auto: bool, seen_n: int) -> void:
	var c := _cfg()
	c.set_value(s, "code", CloudSave.norm_code(code))
	c.set_value(s, "game", game)
	c.set_value(s, "auto", auto)
	c.set_value(s, "at", int(Time.get_unix_time_from_system()))   # whole seconds: this file rounds a big decimal to 6 figures, up to 83 minutes out
	c.set_value(s, "seen", maxi(0, seen_n))
	if str(c.get_value(s, "last", "")) == CloudSave.norm_code(code):
		for k in ["last", "last_game", "last_at"]:   # the lost game is back
			if c.has_section_key(s, k):
				c.erase_section_key(s, k)
	for k in ["conflict", "sent", "fell", "renewed"]:
		if c.has_section_key(s, k):
			c.erase_section_key(s, k)
	c.save(CFG)


static func seen() -> int:
	## The number of the cloud save this device last matched (0: unknown).
	return int(_cfg().get_value(_sec(), "seen", 0)) if not link().is_empty() else 0


static func conflict() -> Dictionary:
	## The cloud's newer save, when another device saved since this one last
	## matched it: {n, play, worth, rb, at}; {} when there is no choice to make.
	if link().is_empty():
		return {}
	var txt := String(_cfg().get_value(_sec(), "conflict", ""))
	if txt == "":
		return {}   # no choice open (parsing "" logged an engine error every check; 1.10 play test)
	var j = JSON.parse_string(txt)
	return j if typeof(j) == TYPE_DICTIONARY else {}


static func _set_conflict(cloud: Dictionary, sec := "") -> void:
	var c := _cfg()
	var d := {}
	for k in ["n", "play", "worth", "rb", "at"]:
		d[k] = float(cloud.get(k, 0.0)) if (cloud.get(k) is float or cloud.get(k) is int) else 0.0
	c.set_value(sec if sec != "" else _sec(), "conflict", JSON.stringify(d))
	c.save(CFG)


static func fell() -> float:
	## This game's save was damaged and an older copy opened, and the cloud's
	## is later: when that was, on the restore guard's clock (0: it wasn't).
	return float(str(_cfg().get_value(_sec(), "fell", "0"))) if not link().is_empty() else 0.0


func _take_fall() -> void:
	## After a damaged save: this device no longer matches any cloud save, so
	## the next one sent is refused and the player is asked which to keep.
	## (The older copy once went straight over the newer cloud save.)
	var f: Dictionary = Game.fell
	Game.fell = {}
	if f.has("lost"):
		_note_lost()
		return
	var l := link()
	if f.is_empty() or l.is_empty() or float(l["at"]) <= float(f["at"]) + 60.0:
		return   # nothing later in the cloud from this device (another's is asked about anyway)
	var c := _cfg()
	c.set_value(_sec(), "seen", 0)
	c.set_value(_sec(), "fell", "%.4f" % Game._guard_tick())   # as text: a big decimal comes back rounded
	if c.has_section_key(_sec(), "sent"):
		c.erase_section_key(_sec(), "sent")   # or its own last upload would be replaced unasked
	c.save(CFG)
	_play_s = maxf(_play_s, AUTO_EVERY_S - 5.0)   # ask soon, before much is played on the older copy


static func _note_lost() -> void:
	## No copy here could be opened, so a new game began: the code of the game
	## that was here is kept apart, for Saves to offer (last_code()).
	var c := _cfg()
	var code := CloudSave.norm_code(str(c.get_value(_sec(), "code", "")))
	if code == "" or str(c.get_value(_sec(), "game", "")) == _game_id():
		return
	var was := str(c.get_value(_sec(), "game", ""))
	c.set_value(_sec(), "last", code)
	c.set_value(_sec(), "last_game", was)
	c.set_value(_sec(), "last_at", str(Game.guard_time_of(was)))   # text: ConfigFile rounds big decimals
	c.save(CFG)


static func last_code() -> String:
	## The cloud code of the game this device lost ("" when none was).
	## Not while that game is open again (brought back another way).
	var c := _cfg()
	if str(c.get_value(_sec(), "last_game", "")) == _game_id():
		return ""
	return CloudSave.norm_code(str(c.get_value(_sec(), "last", "")))


static func lost_at() -> float:
	## When it was lost: its cloud save passes the bets made before that (they
	## went with it), never later ones.
	return float(str(_cfg().get_value(_sec(), "last_at", "0")))


static func renewed() -> bool:
	## The old code ran out (90 days unused), so the last save got a new one.
	return bool(_cfg().get_value(_sec(), "renewed", false)) if not link().is_empty() else false


static func _set_renewed(sec: String, on: bool) -> void:
	var c := _cfg()
	c.set_value(sec, "renewed", on)
	c.save(CFG)


static func _sent() -> Array:
	## The ids of this game's uploads whose answer never came: any of them may
	## be the save the cloud now holds, and it is this device's own.
	var v = _cfg().get_value(_sec(), "sent", []) if not link().is_empty() else []
	return v if v is Array else []


func _asked_by() -> void:
	## Which game the request about to go is for: every request calls this, or
	## its answer lands on whichever game asked last.
	_for_sec = _sec()
	_for_game = _game_id()
	_for_code = ""


func _upload(force := false) -> bool:
	_take_fall()
	var sent := _sent()
	var id := Crypto.new().generate_random_bytes(8).hex_encode()   # new each time: says nothing about the device
	if not link().is_empty():
		# Written down before it goes: a lost answer or a closed app still knows it.
		var c := _cfg()
		c.set_value(_sec(), "sent", ([id] + sent).slice(0, 8))
		c.save(CFG)
	_asked_by()
	_for_code = String(link().get("code", ""))
	return _net.upload(Game.backup_code(), _for_code, seen(), facts_now(), force, id, sent)


static func facts_now() -> Dictionary:
	## This game's plain facts, sent with each save (numbers only).
	return {"play": int(float(Game.counters.get("play_s", 0.0))), "worth": maxf(0.0, Game.net_worth()), "rb": Game.rebirths()}


static func facts_text(d: Dictionary) -> String:
	## "12h 30m played · £1.2B net worth · 2 rebirths" ("" facts: unknown).
	if float(d.get("play", 0.0)) <= 0.0 and float(d.get("worth", 0.0)) <= 0.0:
		return "Saved before Sol kept these details"
	var rb := int(d.get("rb", 0))
	return "%s played · %s net worth · %d rebirth%s" % [UI.dur(float(d.get("play", 0.0))), Game.money_short(float(d.get("worth", 0.0))), rb, "" if rb == 1 else "s"]


static func set_auto(on: bool) -> void:
	var c := _cfg()
	if c.has_section_key(_sec(), "code"):
		c.set_value(_sec(), "auto", on)
		c.save(CFG)


static func forget() -> void:
	## "Stop using this code": the cloud save stays until it expires; this
	## device just stops sending to it.
	var c := _cfg()
	var kept := {}
	for k in ["last", "last_game", "last_at"]:
		if c.has_section_key(_sec(), k):
			kept[k] = c.get_value(_sec(), k)
	if c.has_section(_sec()):
		c.erase_section(_sec())
		for k in kept:
			c.set_value(_sec(), k, kept[k])
		c.save(CFG)


func keep_both(then: Callable) -> bool:
	## r8: this device's game goes to the cloud under a code of its own; the
	## game under the old code stays there as it is. The old link holds until
	## the new code is here (_on_finished), so a lost answer changes nothing.
	if busy() or not CloudSave.on():
		return false
	Game.save_game()
	_quiet = false
	_then = then
	_asked_by()
	return _net.upload(Game.backup_code(), "", 0, facts_now(), false, Crypto.new().generate_random_bytes(8).hex_encode(), [])


static func status_line() -> String:
	## "ABCDE-12345 · saved 5 min ago", or what to do when there is no code.
	var l := link()
	if l.is_empty():
		return WebHost.ONLY_HERE if WebHost.on() else "Not saved to the cloud yet"
	if not conflict().is_empty():
		return "Newer play in the cloud: choose which to keep"
	var ago := Time.get_unix_time_from_system() - float(l["at"])
	var when := "just now" if ago < 90.0 else "%s ago" % UI.dur(ago)
	return "%s · saved %s" % [CloudSave.pretty(String(l["code"])), when]


# ---- requests ----------------------------------------------------------------

func busy() -> bool:
	return _net.busy()


func save_now(then: Callable = Callable(), force := false) -> bool:
	## Saves this game to the cloud, under its code when it has one. `force`
	## (the player chose this device's game) replaces a newer cloud save.
	if busy() or not CloudSave.on():
		return false
	Game.save_game()
	_quiet = false
	_then = then
	return _upload(force)


func restore(code: String, then: Callable) -> bool:
	## Fetches the save under a code; `then` gets (ok, backup code or message).
	if busy() or not CloudSave.on():
		return false
	_quiet = false
	_then = then
	_pending_code = CloudSave.norm_code(code)
	_asked_by()
	return _net.download(code)


var _pending_code := ""
var _got_n := 0   # the number of the save the last restore brought (an automatic save may answer after it)


static func fetched_newer(code: String) -> bool:
	## The save just fetched under this game's own code is later than the one
	## this device last saw: another device's newer play, never an undo.
	return me != null and me._got_n > seen() and String(link().get("code", "-")) == CloudSave.norm_code(code)


static func adopt(code: String) -> void:
	## After a restore from the cloud: this device now keeps that code up to
	## date, as the save number it just loaded.
	var n := me._got_n if me != null else 0
	if String(link().get("code", "-")) == CloudSave.norm_code(code):
		n = maxi(n, seen())   # an automatic save went up while the question was open
	set_link(code, true, n)


func _on_finished(ok: bool, value: String) -> void:
	var quiet := _quiet
	_quiet = false
	var then := _then
	_then = Callable()
	if ok and value.begins_with(Game.BACKUP_PREFIX):
		# A restore: the page asks first, then calls adopt().
		var m = _net.reply.get("meta", {})
		_got_n = int(m.get("n", 0)) if typeof(m) == TYPE_DICTIONARY and (m.get("n") is float or m.get("n") is int) else 0
	elif ok:
		# For the game that was sent, even if another is open by now (a switch
		# or reset while it was on its way linked that one to this code, and
		# its next save replaced this game in the cloud).
		var c := _cfg()
		var held := str(c.get_value(_for_sec, "game", ""))
		var told := bool(c.get_value(_for_sec, "renewed", false)) if held == _for_game else false
		# (Unless the game now in that slot has a link of its own already.)
		if not (_for_sec == _sec() and _for_game != _game_id() and held == _game_id()):
			_write_link(_for_sec, _for_game, value, bool(c.get_value(_for_sec, "auto", true)) if held == _for_game else true, int(_net.reply.get("n", 0)))
			if (told and _for_code != "") or (_for_code != "" and _for_code != CloudSave.norm_code(value)):
				_set_renewed(_for_sec, true)   # until the player has seen the new code
		changed.emit()
	elif value == CloudSave.NEWER:
		# Another device saved since: keep its facts until the player chooses.
		var cl = _net.reply.get("cloud", {})
		if str(_cfg().get_value(_for_sec, "game", "")) == _for_game:
			_set_conflict(cl if typeof(cl) == TYPE_DICTIONARY else {}, _for_sec)
		GameLog.info("cloud", "The cloud has a newer save: waiting for the player to choose")
		changed.emit()
	elif quiet:
		GameLog.info("cloud", "Automatic cloud save not done (it tries again later)")
	if then.is_valid():
		if _for_sec == _sec() and _for_game == _game_id():
			then.call(ok, value)
		else:
			# Another game is open by now: its page would show this code as its
			# own, or load the first game's cloud save over it.
			Kit.toast("The cloud's answer was for your other game. This one hasn't changed.")


# ---- automatic saves ---------------------------------------------------------

func _auto_due(min_gap: float) -> bool:
	var l := link()
	if l.is_empty():
		return false
	# A last save dated ahead of now: the clock was ahead and has been put
	# right. Waiting for it to catch up could stop these saves for months.
	var ago := Time.get_unix_time_from_system() - float(l["at"])
	return bool(l["auto"]) and CloudSave.on() and not busy() and not Game.save_blocked \
		and (ago >= min_gap or ago < -60.0) and Game.sim_time < 0.0 \
		and conflict().is_empty()   # a choice is open: wait for the player


func _auto_save() -> void:
	Game.save_game()
	_quiet = true
	_then = Callable()
	_upload()


func _process(delta: float) -> void:
	if not Game.fell.is_empty():
		_take_fall()
	_play_s += minf(delta, 1.0)
	if _play_s >= AUTO_EVERY_S:
		_play_s = 0.0
		if _auto_due(0.0 if fell() > 0.0 else AUTO_EVERY_S * 0.5):
			_auto_save()


const LEAVE_WAIT_S := 3.0   # closing the window waits at most this long for the cloud


func leave(quit: Callable) -> void:
	## The window is closing: lets the cloud save that is due (or on its way)
	## get there first, so the other device finds this game. Never waits long.
	if _auto_due(LEAVE_GAP_S):
		_auto_save()
	if not busy():
		quit.call()
		return
	var done := [false]
	var once := func(_a = null, _b = null):
		if not done[0]:
			done[0] = true
			quit.call()
	_net.finished.connect(once, CONNECT_ONE_SHOT)
	get_tree().create_timer(LEAVE_WAIT_S, true, false, true).timeout.connect(once)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		if _auto_due(LEAVE_GAP_S):
			_auto_save()   # leaving: the cloud copy catches up (sent; a closed app may not wait for the answer)
