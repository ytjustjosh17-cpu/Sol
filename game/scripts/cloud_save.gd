class_name CloudSave
extends Node
## Cloud save (1.9): sends the game's own backup code (Game.backup_code())
## to Sol's small server and gets a
## short restore code back; on another device the code brings the backup
## code back, and Game.restore_code() checks it (the restore guard) as for a
## pasted code. No account, no name, no device id. Offline-first: when the
## server can't be reached nothing changes and the player is told calmly.
## Logs never hold a code or a save. The server is in server/ (Vercel).

const TIMEOUT := 20.0
const CODE_LEN := 10
const ALPHABET := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"   # as the server's: no I, L, O, U
const DAYS := 90

signal finished(ok: bool, value: String)   # value: the restore code or backup code, else the message to show (NEWER: see reply)

const NEWER := "newer"   # 1.10 D1: the cloud holds a later save of this game than this device saw

var reply := {}   # the last answer's JSON (n, meta, cloud), {} when none

var _http: HTTPRequest
var _kind := ""


static func on() -> bool:
	## Shown only once the server's address is set (Data.CLOUD_URL), or in a
	## browser, where the server is the page's own site (WebHost.origin()).
	return base() != ""


static func base() -> String:
	return WebHost.origin() if WebHost.on() else Data.CLOUD_URL


static func norm_code(text: String) -> String:
	## What a player typed, as the server reads it: spaces and dashes go, and
	## letters people mix up become the ones in the alphabet. "" if not a code.
	var c := text.to_upper().replace(" ", "").replace("-", "").replace("O", "0").replace("I", "1").replace("L", "1").replace("U", "V")
	if c.length() != CODE_LEN:
		return ""
	for ch in c:
		if not ALPHABET.contains(ch):
			return ""
	return c


static func pretty(code: String) -> String:
	## "ABCDE-12345": easier to read out and type.
	return code.substr(0, 5) + "-" + code.substr(5) if code.length() == CODE_LEN else code


static func message(result: int, status: int, err: String) -> String:
	## The calm words for a request that didn't work. Nothing was changed.
	if result != HTTPRequest.RESULT_SUCCESS:
		return "Can't reach the cloud right now. Nothing changed."
	match err:
		"not_found":
			return "No save with that code. Codes last %d days." % DAYS
		"bad_code":
			return "That doesn't look like a code. It has %d letters and numbers." % CODE_LEN
		"too_many":
			return "Too many tries. Try again in an hour."
		"bad_save":
			return "This save can't go to the cloud. Use Backup instead."
		"not_set_up":
			return "Cloud save isn't ready yet. Nothing changed."
	return "The cloud didn't answer properly. Nothing changed." if status >= 500 or status == 0 else "That didn't work. Nothing changed."


static func read(result: int, status: int, body: PackedByteArray, want: String) -> Dictionary:
	## {ok, value}: value is the field wanted ("code" or "data"), checked, or
	## the message to show.
	var j = JSON.parse_string(body.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS else null
	var err := Updater.text_of(j, "error")   # any other type is no error word (it once stopped the reply)
	if result == HTTPRequest.RESULT_SUCCESS and status == 409 and err == NEWER:
		return {"ok": false, "value": NEWER}
	if result == HTTPRequest.RESULT_SUCCESS and status == 200 and typeof(j) == TYPE_DICTIONARY and typeof(j.get(want)) == TYPE_STRING:
		var v := String(j[want])
		if want == "code" and norm_code(v) == v:
			return {"ok": true, "value": v}
		if want == "data" and v.begins_with(Game.BACKUP_PREFIX):
			return {"ok": true, "value": v}
	return {"ok": false, "value": message(result, status, err)}


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.timeout = TIMEOUT
	_http.body_size_limit = 2 << 20   # a backup code is well under the server's 900K
	add_child(_http)
	_http.request_completed.connect(_done)


func busy() -> bool:
	return _kind != ""


func upload(data: String, code := "", base := 0, meta := {}, force := false, id := "", sent := []) -> bool:
	## Sends a backup code; finished() brings the restore code. With this
	## game's code, the server replaces that save (the same code comes back)
	## if it is still number `base` (the last this device saw), or with
	## `force`; else finished() says NEWER and `reply.cloud` has its facts.
	## `meta` is numbers only (play, worth, rb). False when another request is
	## under way or there is no server. `id` is a random number for this upload,
	## `sent` those of uploads whose answer never came (they may have landed).
	var payload := {"data": data, "base": maxi(0, base), "meta": meta}
	if id != "":
		payload["id"] = id
		payload["sent"] = sent
	if norm_code(code) != "":
		payload["code"] = norm_code(code)
	if force:
		payload["force"] = true
	return _send("save", payload)


func download(code: String) -> bool:
	## Asks for the backup code saved under a restore code (in the body, never
	## the address); finished() brings it, or the message.
	return _send("load", {"code": norm_code(code)})


func _send(kind: String, payload: Dictionary) -> bool:
	if busy() or not on():
		return false
	_kind = kind
	var err := _http.request(base() + "/api/" + kind, ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify(payload))
	if err != OK:
		_kind = ""
		finished.emit.call_deferred(false, message(HTTPRequest.RESULT_CANT_CONNECT, 0, ""))
		return true
	GameLog.info("cloud", "Request sent (%s)" % kind)
	return true


func _done(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var kind := _kind
	_kind = ""
	var j = JSON.parse_string(body.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS else null
	reply = j if typeof(j) == TYPE_DICTIONARY else {}
	var r := read(result, status, body, "code" if kind == "save" else "data")
	GameLog.info("cloud", "%s: %s (HTTP %d)" % [kind, "ok" if bool(r["ok"]) else "not done", status])
	finished.emit(bool(r["ok"]), String(r["value"]))
