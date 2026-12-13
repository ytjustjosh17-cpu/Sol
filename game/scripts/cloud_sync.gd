class_name CloudSync
extends Node
## Cloud save made easy (1.9.x): one code follows a game across phone, PC and
## browser. The first Save to cloud gets a code; later saves send the same
## code back, which replaces that save on the server and keeps it 90 more
## days. Restoring a code on another device links that device to the same
## code. With "Keep it up to date" on (the default once linked), the game
## saves itself to the cloud when you leave and every AUTO_EVERY_S of play.
##
## The link lives in its own local file, per save slot (CFG), never in the
## save, a backup code, the log or a report. It names the game it belongs to
## (its start time), so a new or reset game in that slot never overwrites the
## old game's cloud save. One instance (main.gd adds it): CloudSync.me.

const CFG := "user://cloud.cfg"
const AUTO_EVERY_S := 1800.0   # play time between quiet saves
const LEAVE_GAP_S := 300.0     # leaving saves at most this often

static var me: CloudSync

signal changed   # a save or a restore finished (pages refresh)

var _net: CloudSave
var _quiet := false             # the request under way is an automatic one
var _play_s := 0.0
var _then: Callable             # what a page asked to happen after its request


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


static func set_link(code: String, auto := true) -> void:
	var c := _cfg()
	var s := _sec()
	c.set_value(s, "code", CloudSave.norm_code(code))
	c.set_value(s, "game", _game_id())
	c.set_value(s, "auto", auto)
	c.set_value(s, "at", Time.get_unix_time_from_system())
	c.save(CFG)


static func set_auto(on: bool) -> void:
	var c := _cfg()
	if c.has_section_key(_sec(), "code"):
		c.set_value(_sec(), "auto", on)
		c.save(CFG)


static func forget() -> void:
	## "Stop using this code": the cloud save stays until it expires; this
	## device just stops sending to it.
	var c := _cfg()
	if c.has_section(_sec()):
		c.erase_section(_sec())
		c.save(CFG)


static func status_line() -> String:
	## "ABCDE-12345 · saved 5 min ago", or what to do when there is no code.
	var l := link()
	if l.is_empty():
		return "Not saved to the cloud yet"
	var ago := Time.get_unix_time_from_system() - float(l["at"])
	var when := "just now" if ago < 90.0 else "%s ago" % UI.dur(ago)
	return "%s · saved %s" % [CloudSave.pretty(String(l["code"])), when]


# ---- requests ----------------------------------------------------------------

func busy() -> bool:
	return _net.busy()


func save_now(then: Callable = Callable()) -> bool:
	## Saves this game to the cloud, under its code when it has one.
	if busy() or not CloudSave.on():
		return false
	Game.save_game()
	_quiet = false
	_then = then
	return _net.upload(Game.backup_code(), String(link().get("code", "")))


func restore(code: String, then: Callable) -> bool:
	## Fetches the save under a code; `then` gets (ok, backup code or message).
	if busy() or not CloudSave.on():
		return false
	_quiet = false
	_then = then
	_pending_code = CloudSave.norm_code(code)
	return _net.download(code)


var _pending_code := ""


static func adopt(code: String) -> void:
	## After a restore from the cloud: this device now keeps that code up to date.
	set_link(code, true)


func _on_finished(ok: bool, value: String) -> void:
	var quiet := _quiet
	_quiet = false
	var then := _then
	_then = Callable()
	if ok and value.begins_with(Game.BACKUP_PREFIX):
		pass   # a restore: the page asks first, then calls adopt()
	elif ok:
		set_link(value, bool(link().get("auto", true)))
		changed.emit()
	elif quiet:
		GameLog.info("cloud", "Automatic cloud save not done (it tries again later)")
	if then.is_valid():
		then.call(ok, value)


# ---- automatic saves ---------------------------------------------------------

func _auto_due(min_gap: float) -> bool:
	var l := link()
	return not l.is_empty() and bool(l["auto"]) and CloudSave.on() and not busy() \
		and Time.get_unix_time_from_system() - float(l["at"]) >= min_gap and Game.sim_time < 0.0


func _auto_save() -> void:
	Game.save_game()
	_quiet = true
	_then = Callable()
	_net.upload(Game.backup_code(), String(link()["code"]))


func _process(delta: float) -> void:
	_play_s += minf(delta, 1.0)
	if _play_s >= AUTO_EVERY_S:
		_play_s = 0.0
		if _auto_due(AUTO_EVERY_S * 0.5):
			_auto_save()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_CLOSE_REQUEST]:
		if _auto_due(LEAVE_GAP_S):
			_auto_save()   # leaving: the cloud copy catches up (sent; a closed app may not wait for the answer)
