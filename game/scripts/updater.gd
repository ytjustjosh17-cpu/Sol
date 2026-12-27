extends Node
## Finds new builds on GitHub and gets them in with as little fuss as possible.
## Phone: a newer Sol.apk downloads by itself in the background, is checked
## against the release's SHA-256, and then one tap (Profile > Install) opens
## Android's installer (Android always shows its own install screen).
## Settings > Update automatically (phone: user://update.cfg; PC:
## window.cfg) off: nothing downloads until the player taps. A phone on a
## metered connection (mobile data, when Android can tell) waits for Wi-Fi.
## PC (Kit.desktop, Windows): a newer Sol.exe downloads by itself beside the
## running one as Sol.exe.new and is checked the same way. It only goes in
## when the player clicks "Update ready · Restart": the file's SHA-256 is
## checked again, then a small helper (in the save folder) checks it once
## more, swaps the file once the game has gone and starts the new Sol.exe.
## Closing Sol never swaps anything. A checked Sol.exe.new is kept across
## starts, so a crash never means a second 100 MB download. A folder Sol
## can't write to (Program Files) or any other failure falls back to the old
## way: the checked file goes to Downloads and is shown there. The last
## fallback is the release page.

signal update_available(version: String)
signal update_ready(version: String)   # downloaded and checked: one quiet toast
signal check_finished(found: bool)
signal state_changed

const API := "https://api.github.com/repos/ytjustjosh17-cpu/Sol/releases/latest"
const DOWNLOAD := "https://github.com/ytjustjosh17-cpu/Sol/releases/latest/download/Sol.apk"   # browser fallback
const RELEASE_PAGE := "https://github.com/ytjustjosh17-cpu/Sol/releases/latest"   # desktop fallback
const APK := "Sol.apk"
const EXE := "Sol.exe"
# The in-app download takes the exact release it checked (not "latest", which
# could change in between) and checks the file against that release's SHA-256.
const TAG_FILE := "https://github.com/ytjustjosh17-cpu/Sol/releases/download/%s/%s"
const APK_PATH := "user://update.apk"
const APK_META := "user://update.txt"
const EXE_META := "user://update_exe.txt"   # PC: the version a kept Sol.exe.new holds
const CFG := "user://update.cfg"            # phone: Update automatically
const AUTHORITY := "com.redsunholdings.game.fileprovider"
const MIN_GAP_S := 600.0
const MIN_APK_BYTES := 5000000
const MIN_EXE_BYTES := 20000000
# PC in-place update: file names in the running exe's folder.
const NEW_EXE := "Sol.exe.new"
const OLD_EXE := "Sol.exe.old"
const HELPER := "Sol-update.ps1"
const HELPER_PATH := "user://Sol-update.ps1"   # written in the save folder, never beside the game
const WAIT_EXIT_S := 60          # the helper waits this long for the game to close
const RELAUNCHED := "user://relaunched.txt"   # CI: the restarted game writes this
const AUTO_TRIES := 2            # background downloads of one release per run (a click always tries)

enum State { IDLE, CHECKING, AVAILABLE, DOWNLOADING, READY, INSTALLING, FAILED }

var state := State.IDLE
var latest_version := ""
var progress := 0.0
var _http: HTTPRequest
var _dl: HTTPRequest
var _sha: HTTPRequest
var _tag := ""          # the release tag the check found, e.g. "v1.3.104"
var _want_sha := ""     # that release's Sol.apk (or Sol.exe) SHA-256
var saved_path := ""    # desktop: the checked file (Sol.exe.new beside the game, or Sol-<version>.exe in Downloads)
var _part := ""         # desktop: the file being downloaded, renamed once checked
var _last := -1e9
var _timer: Timer
var _asked := false     # the player clicked (not a background download): go on to install
var _in_place := false  # desktop: this download goes beside the game and swaps in
var _handed_over := false
var _told := ""         # the version update_ready was sent for
var _tries := {}        # release tag -> background downloads started this run
var _metered := false   # phone: the last check saw a metered connection (mobile data)
var _backoff_until := 0.0   # unix time: GitHub said "too many" (403/429); background checks wait until then
const BACKOFF_MIN_S := 3600.0   # at least an hour, whatever the reset header says
# Seams for tests (and the CI smoke): -1 works it out once; the PC can be
# told where it runs, how to start a process and how to quit.
var _self_ok := -1
var exe_path_override := ""
var spawn_fn: Callable = func(path: String, args: PackedStringArray) -> int: return OS.create_process(path, args)
var quit_fn: Callable = func(): _quit_for_update()
var relaunch_args := PackedStringArray()   # CI: what the restarted game is started with


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_http = HTTPRequest.new()
	_http.timeout = 10.0
	_http.body_size_limit = 1 << 20   # a release's JSON is a few KB
	add_child(_http)
	_http.request_completed.connect(_on_checked)
	_dl = HTTPRequest.new()
	_dl.timeout = 120.0
	_dl.max_redirects = 10
	_dl.download_chunk_size = 262144
	_dl.body_size_limit = 400 << 20   # Sol.apk and Sol.exe are far smaller
	add_child(_dl)
	_dl.request_completed.connect(_on_downloaded)
	_sha = HTTPRequest.new()
	_sha.timeout = 20.0
	_sha.max_redirects = 10
	_sha.body_size_limit = 4096   # one line: the hash and the file name
	add_child(_sha)
	_sha.request_completed.connect(_on_sha)
	if WebHost.on():
		_web_start()   # 1.9.x: a browser learns of a new Sol from the site itself
		return
	_cleanup_old_download()
	var args := OS.get_cmdline_user_args()
	# CI-only flags: a player's copy ignores them (GitHub's runners set
	# GITHUB_ACTIONS=true, and the helper passes it on to the new game).
	var ci := smoke_allowed()
	if ci and args.has("--smoke-relaunched"):
		# CI: the game the update helper started. Say where it runs, then quit.
		_write_text(RELAUNCHED, "RELAUNCHED %s\n" % OS.get_executable_path())
		GameLog.info("update", "Started again after the update: %s" % OS.get_executable_path().get_file())
		get_tree().quit.call_deferred(0)
		return
	if ci and args.has("--smoke-selfupdate"):
		# CI: swap in a planted Sol.exe.new (no network).
		_smoke_swap.call_deferred()
		return
	_cleanup_swap_files()
	if ci and args.has("--smoke-exit"):
		# CI's start-up check of the Windows build (no network).
		add_child(load("res://scripts/exe_smoke.gd").new())
		return
	# Only the real Windows build (export feature, not the --desktop test arg)
	# checks by itself, so tests and renders never touch the network. Android's
	# first check comes from main.gd; the desktop's from here.
	if OS.has_feature("desktop"):
		get_tree().create_timer(3.0).timeout.connect(func(): check())
	if OS.has_feature("android") or OS.has_feature("desktop"):
		_timer = Timer.new()
		_timer.wait_time = MIN_GAP_S
		_timer.autostart = true
		_timer.timeout.connect(func(): check())
		add_child(_timer)


static func smoke_allowed() -> bool:
	## The --smoke-* flags only work on GitHub's runners, never in a player's copy.
	return OS.get_environment("GITHUB_ACTIONS") == "true"


func asset_name() -> String:
	## The file this build installs from a release: Sol.exe on the PC, Sol.apk on phones.
	return EXE if Kit.desktop else APK


static func release_has(data, file: String) -> bool:
	## True when a GitHub release (the API's JSON) carries a file of that name.
	if typeof(data) != TYPE_DICTIONARY or typeof(data.get("assets")) != TYPE_ARRAY:
		return false
	for a in data["assets"]:
		if typeof(a) == TYPE_DICTIONARY and str(a.get("name", "")) == file:
			return true
	return false


func texts() -> PackedStringArray:
	## Title and button words for the update card in the current state.
	## The PC either restarts into the new version or, when it can't replace
	## itself, saves the file to Downloads and shows it.
	if WebHost.on():
		return PackedStringArray(["Update ready", "Refresh"])   # a browser: save, then load the new Sol
	var pc := Kit.desktop
	match state:
		State.DOWNLOADING:
			return PackedStringArray(["Update", "Downloading %d%%" % int(progress * 100.0)])
		State.INSTALLING:
			return PackedStringArray(["Restarting", "Wait"] if pc else ["Opening installer", "Wait"])
		State.READY:
			if pc:
				return PackedStringArray(["Update ready", "Restart"] if _in_place else ["Update in Downloads", "Show file"])
			return PackedStringArray(["Update ready", "Install"])
		State.FAILED:
			return PackedStringArray(["Update failed", "Try again"])
	if pc:
		return PackedStringArray(["Update ready", "Update" if can_self_update() else "Download"])
	return PackedStringArray(["Update ready", "Update"])


# The update is in Downloads (Sol couldn't swap itself): what to do next.
const DOWNLOADS_SAY := "The new Sol.exe is in Downloads. Close Sol, then put it in place of the old one."


func downloads_say() -> String:
	## 1.8 (S4): names the new file, and says the old Sol.exe is out of date
	## (opened again after the update, it can't play the newer save).
	if saved_path == "":
		return DOWNLOADS_SAY
	return "The new Sol is in Downloads as %s. Close Sol and use it from now on: this Sol.exe is out of date." % saved_path.get_file()


func _say(text: String) -> void:
	## One plain toast, only in a running game (never in a test or a render).
	if OS.get_name() == "Windows" and get_tree().current_scene != null:
		Kit.toast(text)


func chip_tip() -> String:
	## The top bar chip's tooltip for the current state.
	match state:
		State.DOWNLOADING:
			return "Downloading. Click to restart once ready."
		State.INSTALLING:
			return "Restarting"
		State.READY:
			if not _in_place:
				return downloads_say() + " Click to show it."
			return "Click to restart into the new version. Save kept."
		State.FAILED:
			return "Update failed. Click to try again."
	return "New version out. Click to update. Save kept."


func chip_text() -> String:
	## PC top bar: one short line, "" when there is nothing to show.
	if not has_update():
		return ""
	var t := texts()
	if state == State.INSTALLING:
		return t[0]
	if state == State.DOWNLOADING:
		return "Update · %d%%" % int(progress * 100.0)
	return "%s · %s" % [t[0], t[1]]


static func newer_in_downloads(dir: String, current: String) -> String:
	## 1.8 (S4): the newest Sol-<version>.exe in a folder that is newer than
	## `current` (the Downloads route leaves it there), or "". An old Sol.exe
	## opened after an update uses it to say where the new one is.
	if dir == "" or not DirAccess.dir_exists_absolute(dir):
		return ""
	var best := ""
	var best_v := current
	var re := RegEx.create_from_string("^Sol-(\\d+(\\.\\d+){1,3})\\.exe\\z")
	for f in DirAccess.get_files_at(dir):
		var m := re.search(f)
		if m != null and is_newer(m.get_string(1), best_v):
			best_v = m.get_string(1)
			best = dir.path_join(f)
	return best


func current_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0.0.0"))


static func is_newer(a: String, b: String) -> bool:
	## True when version a is newer than b, comparing every part as a number
	## ("1.3.2" > "1.2.97").
	var pa := a.strip_edges().trim_prefix("v").split(".")
	var pb := b.strip_edges().trim_prefix("v").split(".")
	for i in maxi(pa.size(), pb.size()):
		var x := int(pa[i]) if i < pa.size() else 0
		var y := int(pb[i]) if i < pb.size() else 0
		if x != y:
			return x > y
	return false


static func text_of(d, key: String) -> String:
	## d[key] when d is a dictionary and that is text, else "". JSON from the
	## network can hold any type there; a typed assignment would stop the script.
	if typeof(d) != TYPE_DICTIONARY:
		return ""
	var v = d.get(key, "")
	return v if typeof(v) == TYPE_STRING else ""


static func valid_tag(tag: String) -> bool:
	## A release tag Sol uses: "v" and two to four whole numbers ("v1.6.0").
	## Anything else (it goes into file names and links) is ignored. Ends at \z, not
	## $: "$" would also pass a tag ending in a newline.
	var re := RegEx.create_from_string("^v\\d{1,4}(\\.\\d{1,4}){1,3}\\z")   # 1 to 4 digits a part: no 64-bit overflow
	return re.search(tag) != null


static func backoff_until(code: int, headers: PackedStringArray, now: float) -> float:
	## GitHub's "too many requests" (403 or 429): when to ask again (unix
	## time). Its reset time (x-ratelimit-reset) or Retry-After, at least an
	## hour from now; 0 for any other answer.
	if code != 403 and code != 429:
		return 0.0
	var at := now + BACKOFF_MIN_S
	for h in headers:
		var i := h.find(":")
		if i < 0:
			continue
		var k := h.substr(0, i).strip_edges().to_lower()
		var v := h.substr(i + 1).strip_edges()
		if k == "x-ratelimit-reset" and v.is_valid_int():
			at = maxf(at, float(v.to_int()))
		elif k == "retry-after" and v.is_valid_int():
			at = maxf(at, now + float(v.to_int()))
	# A broken clock or header must not stop checks for days.
	return minf(at, now + 86400.0)


# ---- the browser (1.9.x) -------------------------------------------------------
# The site serves version.json beside the game (tools/build_web.sh writes it
# from VERSION). A newer version there is offered like any update: Update in
# Profile, the top bar's chip (PC design) or the band at the top (phone
# design, 1.10.5) saves the game and reloads the page, which loads the new Sol.
# 1.10.5: a tab left open updates by itself once nobody has pressed anything
# for WEB_IDLE_S and nothing is under way (web_block). One try per version:
# if the reload still brings the old Sol (a stale cache), the band stays and
# it never reloads again for that version. The check itself is one reused
# HTTPRequest and one Timer; it waits while the tab is in the background.

const WEB_VERSION := "/version.json"
const WEB_EVERY_S := 600.0
const WEB_IDLE_S := 240.0          # 4 minutes with no press: update by itself
const WEB_TICK_S := 5.0            # how often the idle rule looks
const WEB_MARK := "user://web_update.cfg"   # the reload's version, page and whether it was automatic (native tests)
# In a browser the note lives in localStorage: written at once, so it is
# there after the reload. user:// reaches the browser's storage later (an
# async sync), and a reload 0.6 s on could lose it: the one-try guard then
# forgot itself and reloaded again and again (CI smoke_web, 1.11.0).
const WEB_MARK_KEY := "sol_web_update"
var _web_http: HTTPRequest
var web_every_s := WEB_EVERY_S
var web_idle_s := WEB_IDLE_S
var web_checks := 0                # checks sent (tests read it)
var force_web := false             # tests: act as the browser for the band and the idle rule
var _web_tick := 0.0
var _web_gt := 0.0   # game seconds since start: a slow machine counts fewer than real seconds
var _web_start_at := 0.0
var _web_reloading := false
var _web_auto := false             # that reload was by itself
var _web_old_mark := {}            # the note as it was before it
var _web_retry_at := 0.0           # offline: no automatic try before this (Game.now)
var _web_no_net_cb: JavaScriptObject
var _web_dbg := false              # a test's timings: report to the page (window.__solUpd)
var reload_fn: Callable = func(): JavaScriptBridge.eval(REFRESH_JS, true)   # tests swap it


func _web_start() -> void:
	_web_http = HTTPRequest.new()
	_web_http.timeout = 10.0
	_web_http.body_size_limit = 65536
	add_child(_web_http)
	_web_http.request_completed.connect(_on_web_checked)
	# Tests may shorten the timings from the address (?sol_every=2&sol_idle=5).
	var e := WebHost.url_number("sol_every")
	if e > 0.0:
		web_every_s = maxf(1.0, e)
	var i := WebHost.url_number("sol_idle")
	if i > 0.0:
		web_idle_s = maxf(2.0, i)
	_web_dbg = e > 0.0 or i > 0.0
	if _web_dbg:
		state_changed.connect(_web_report)
	get_tree().create_timer(minf(20.0, web_every_s)).timeout.connect(func(): check())
	_timer = Timer.new()
	_timer.wait_time = web_every_s
	_timer.autostart = true
	_timer.timeout.connect(func(): check())
	add_child(_timer)
	_web_start_at = Game.now()
	get_tree().create_timer(1.5).timeout.connect(_web_after_reload)


func web_band() -> bool:
	## The phone design in a browser: the "Update ready" band at the top.
	return (WebHost.on() or force_web) and not Kit.desktop and has_update()


func web_idle() -> float:
	## Seconds since the last press (or since the game started).
	return Game.now() - maxf(Game.last_press(), _web_start_at)


func web_block() -> String:
	## "" when a reload loses nothing now, else what is under way. Timed jobs
	## (edits, uploads, downloads) are in the save and go on after it.
	if Kit.has_open():
		return "a sheet is open"
	if Game.casino_round_live():
		return "a casino round"
	return _playing()


func _playing() -> String:
	## A recording or a Landfall match in play, "" when neither.
	for n in get_tree().root.find_children("*", "MiniGame", true, false):
		if (n as Node).is_inside_tree() and n.playing():
			return "a recording"
	for n in get_tree().root.find_children("*", "PcLandfall", true, false):
		if (n as Node).is_inside_tree() and String(n.get("phase")) == "play":
			return "a Landfall match"
	return ""


func must_wait() -> bool:
	## r15: a click asked for the restart (or the phone's installer), but a
	## download takes minutes: it came down on a crash climb or a match begun
	## meanwhile, and the bet or the match was lost. True (and said) while one
	## is on; the update stays ready. Only what is open now counts, never the
	## save (a Crash round left in one held it with no round to finish): a
	## Tower climb and free spins wait there, and a restart ends the rest.
	if Kit.desktop and not WebHost.on() and not _in_place:
		return false   # nothing restarts: the file is shown in Downloads
	if not wait_said("Update ready. Finish your %s first."):
		return false
	_asked = false
	return true


func wait_said(words: String) -> bool:
	## True, and says `words` (%s: "round", "recording"...), while a reload or
	## restart would lose a bet or a match (1.13: also the browser's "Reload for
	## the computer layout").
	var what := "round" if Lazy.casino_bet_live(get_tree()) else _playing()
	if what == "":
		return false
	Kit.toast(words % what.trim_prefix("a "))
	return true


func _web_auto_tick(delta: float) -> void:
	_web_tick += delta
	_web_gt += delta   # the game's own seconds (what the check Timer counts), for the tests
	if _web_tick < WEB_TICK_S:
		return
	_web_tick = 0.0
	if _web_dbg:
		_web_report()
	if _web_reloading or not has_update() or state == State.INSTALLING or web_idle() < web_idle_s or Game.now() < _web_retry_at:
		return
	if _mark_get("version") == latest_version and bool(_mark_get("auto", false)):
		return   # tried once for this version and still here: the band waits for a tap
	if web_block() != "":
		return
	GameLog.info("update", "Web: updating to v%s by itself (idle %d s)" % [latest_version, int(web_idle())])
	web_reload(true)


func _mark_get(key: String, def: Variant = "") -> Variant:
	if WebHost.on():
		var t = JavaScriptBridge.eval("(function(){try{return localStorage.getItem('%s')||'';}catch(e){return '';}})()" % WEB_MARK_KEY, true)
		var d = JSON.parse_string(String(t)) if t is String and String(t) != "" else null
		return d.get(key, def) if typeof(d) == TYPE_DICTIONARY else def
	var c := ConfigFile.new()
	if c.load(WEB_MARK) != OK:
		return def
	return c.get_value("reload", key, def)


func _mark_set(d: Dictionary) -> void:
	if WebHost.on():
		JavaScriptBridge.eval("(function(){try{localStorage.setItem('%s',%s);}catch(e){}})()" % [WEB_MARK_KEY, JSON.stringify(JSON.stringify(d))], true)
		return
	var c := ConfigFile.new()
	for k in d.keys():
		c.set_value("reload", k, d[k])
	c.save(WEB_MARK)


func _mark_clear() -> void:
	if WebHost.on():
		JavaScriptBridge.eval("(function(){try{localStorage.removeItem('%s');}catch(e){}})()" % WEB_MARK_KEY, true)
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(WEB_MARK))


func _web_after_reload() -> void:
	## After a reload: the new Sol says so once and opens the tab you were
	## on. Still the old one (a stale cache): keep the mark, so the idle rule
	## never tries this version again.
	var v := String(_mark_get("version"))
	if v == "":
		return
	if is_newer(v, current_version()):
		GameLog.warn("update", "Web: reloaded for v%s but this is still v%s; no more automatic tries" % [v, current_version()])
		return
	var page := int(_mark_get("page", 0))
	_mark_clear()
	var m := get_tree().current_scene
	if m != null and m.has_method("show_page") and page > 0:
		m.show_page(page)
	Kit.toast("Updated to v%s" % current_version())


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and _web_http != null:
		check()   # back to the tab: is there a newer Sol? (at most every 10 minutes)


func _web_check() -> void:
	var origin := WebHost.origin()
	if origin == "" or WebHost.hidden():
		_last = -1e9   # a tab in the background: check when it comes back
		return
	if _web_http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return   # the last check is still on its way
	web_checks += 1
	if not has_update():
		_set_state(State.CHECKING)   # an update already waiting stays offered while it looks again (no blinking band)
	# A fresh copy every time (the time in the address), never a cached one.
	if _web_http.request("%s%s?t=%d" % [origin, WEB_VERSION, int(Time.get_unix_time_from_system())]) != OK:
		_set_state(State.AVAILABLE if latest_version != "" else State.IDLE)
		check_finished.emit(false)


static func web_version_of(body: String) -> String:
	## The version in version.json ({"version": "1.9.2"}), "" if it isn't one.
	var d = JSON.parse_string(body)
	var v := text_of(d, "version")
	return v if valid_tag("v" + v) else ""


func _web_report() -> void:
	## Tests only (_web_dbg): what the check is doing, and whether it grows.
	var d := {"checks": web_checks, "gt": snappedf(_web_gt, 0.01), "every": web_every_s, "state": int(state), "latest": latest_version, "current": current_version(),
		"band": web_band(), "idle": int(web_idle()), "block": web_block(), "nodes": get_tree().get_node_count(),
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))}
	JavaScriptBridge.eval("window.__solUpd=%s;" % JSON.stringify(d), true)


func _on_web_checked(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var v := web_version_of(body.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS and code == 200 else ""
	var found := v != "" and is_newer(v, current_version())
	if found:
		latest_version = v
		_tag = "v" + v
		_set_state(State.AVAILABLE)
		update_available.emit(v)
		GameLog.info("update", "Web: v%s is out (this is v%s)" % [v, current_version()])
	else:
		_set_state(State.AVAILABLE if has_update() else State.IDLE)
	if _web_dbg:
		_web_report()
	check_finished.emit(found)


const REFRESH_JS := "(function(){var no=function(){if(window.solNoNet)window.solNoNet();};var go=function(){var sw=navigator.serviceWorker;var p=sw?sw.getRegistrations().then(function(rs){return Promise.all(rs.map(function(r){return r.unregister();}));}):Promise.resolve();p.then(function(){return window.caches?caches.keys():[];}).then(function(ks){return Promise.all(ks.map(function(k){return caches.delete(k);}));}).catch(function(){}).then(function(){location.reload();});};if(!navigator.onLine){no();return;}var a=window.AbortController?new AbortController():null;var t=setTimeout(function(){if(a)a.abort();},10000);fetch('version.json?t='+Date.now(),{cache:'no-store',signal:a?a.signal:undefined}).then(function(r){if(!r.ok)throw 0;return r.json();}).then(function(j){clearTimeout(t);if(!j||!j.version)throw 0;go();}).catch(function(){clearTimeout(t);no();});})()"


func web_reload(auto := false) -> void:
	## Saves the game, then reloads the page (the new Sol loads). Notes the
	## version and the tab first (_web_after_reload).
	if _web_reloading:
		return
	_web_reloading = true
	_web_auto = auto
	_web_old_mark = {}
	if String(_mark_get("version")) != "":
		_web_old_mark = {"version": _mark_get("version"), "auto": _mark_get("auto", false), "page": _mark_get("page", 0)}
	if WebHost.on() and _web_no_net_cb == null:
		_web_no_net_cb = JavaScriptBridge.create_callback(func(_args: Array): _web_reload_failed())
		JavaScriptBridge.get_interface("window").solNoNet = _web_no_net_cb
	_set_state(State.INSTALLING)
	# Once tried by itself for this version, always "tried": a tap on the
	# band never earns another automatic try (no reload loop).
	var tried := auto or (String(_mark_get("version")) == latest_version and bool(_mark_get("auto", false)))
	var m := get_tree().current_scene
	_mark_set({"version": latest_version, "auto": tried, "page": int(m.get("_current")) if m != null and m.get("_current") != null else 0})
	Game.save_game()
	# 1.10 D3: drop the installed offline copy first, so the reload is the new Sol.
	get_tree().create_timer(0.6).timeout.connect(func(): reload_fn.call())


func _web_reload_failed() -> void:
	## The page couldn't reach the site (REFRESH_JS): nothing was dropped, the
	## offline copy stays. Put the update back as it was; by itself it tries
	## again after the next check interval, and a tap tries at once.
	if not _web_reloading:
		return
	_web_reloading = false
	_web_retry_at = Game.now() + web_every_s
	if _web_old_mark.is_empty():
		_mark_clear()
	else:
		_mark_set(_web_old_mark)
	_set_state(State.AVAILABLE)
	var m := get_tree().current_scene
	var band: Variant = m.get("_update_band") if m != null else null
	if band is Button:   # main.gd greys it on a tap
		band.disabled = false
		band.text = "Update ready · Tap to refresh"
	GameLog.info("update", "Web: no connection, staying on v%s for now" % current_version())
	if not _web_auto:
		Kit.toast("You're offline. Update when you're back online.")


func has_update() -> bool:
	## Only ever a newer version than this one: an older or equal one (a
	## stale check, a rolled-back release) is never offered.
	return state in [State.AVAILABLE, State.DOWNLOADING, State.READY, State.INSTALLING, State.FAILED] \
		and latest_version != "" and is_newer(latest_version, current_version())


func _set_state(s: State) -> void:
	state = s
	state_changed.emit()


func auto_on() -> bool:
	## Settings > Update automatically (on by default): a found update
	## downloads by itself. PC: window.cfg; phone: user://update.cfg.
	if Kit.desktop:
		return Kit.window.auto_update() if Kit.window != null else true
	var c := ConfigFile.new()
	if c.load(CFG) != OK:
		return true
	return bool(c.get_value("update", "auto", true))


func set_auto(on: bool) -> void:
	## Settings > Update automatically. Turning it on looks again at once.
	if Kit.desktop:
		if Kit.window != null:
			Kit.window.set_auto_update(on)
	else:
		var c := ConfigFile.new()
		c.load(CFG)
		c.set_value("update", "auto", on)
		c.save(CFG)
	state_changed.emit()
	if on and state == State.AVAILABLE and fetches_alone():
		start_update(true)


func fetches_alone() -> bool:
	## True when a found update downloads by itself, in the background: a
	## phone with the setting on and not on mobile data, or a PC that can
	## replace its own Sol.exe with the setting on.
	if Kit.desktop:
		return auto_on() and can_self_update()
	return OS.has_feature("android") and auto_on() and not _metered


func _on_metered() -> bool:
	## Android: true on a metered connection (mobile data). Anything that
	## can't be told (no permission, an old phone) counts as not metered.
	if not OS.has_feature("android") or not Engine.has_singleton("AndroidRuntime"):
		return false
	var context = Engine.get_singleton("AndroidRuntime").getApplicationContext()
	if context == null:
		return false
	var cm = context.getSystemService("connectivity")
	if not _java_ok("ConnectivityManager", false) or cm == null:
		return false
	var m = cm.isActiveNetworkMetered()
	if not _java_ok("isActiveNetworkMetered", false):
		return false
	return bool(m)


# ---- checking ---------------------------------------------------------------

func check(force := false) -> void:
	if state == State.READY:
		check_finished.emit(true)   # a checked update is already waiting
		return
	if state in [State.CHECKING, State.DOWNLOADING, State.INSTALLING]:
		return
	# At most one check every 10 minutes (resuming the app often shouldn't
	# hit the network each time); the first check always runs.
	if not force and _last > 0.0 and Time.get_ticks_msec() / 1000.0 - _last < (minf(MIN_GAP_S, web_every_s - 0.5) if _web_http != null else MIN_GAP_S):
		return
	# GitHub refused us for asking too often: wait until its limit resets
	# (a click still asks).
	if not force and Time.get_unix_time_from_system() < _backoff_until:
		return
	_last = Time.get_ticks_msec() / 1000.0
	if _web_http != null:
		_web_check()
		return
	var before := state
	_set_state(State.CHECKING)
	var err := _http.request(API, ["User-Agent: Sol-game", "Accept: application/vnd.github+json"])
	if err != OK:
		_set_state(before if before != State.CHECKING else State.IDLE)
		check_finished.emit(false)


func _on_checked(result: int, code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and (code == 403 or code == 429):
		var until := backoff_until(code, headers, Time.get_unix_time_from_system())
		if until > _backoff_until + 1.0:
			# Once per back-off, not every ten minutes.
			GameLog.warn("update", "Update check refused (HTTP %d); next check in %d min" % [code, ceili((until - Time.get_unix_time_from_system()) / 60.0)])
		_backoff_until = maxf(_backoff_until, until)
		_set_state(State.AVAILABLE if latest_version != "" else State.IDLE)
		check_finished.emit(false)
		return
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		GameLog.warn("update", "Update check failed (result %d, HTTP %d)" % [result, code])
		_set_state(State.AVAILABLE if latest_version != "" else State.IDLE)
		check_finished.emit(false)
		return
	var data = JSON.parse_string(body.get_string_from_utf8())
	var tag := text_of(data, "tag_name")   # a number or a list here is no tag (it once stopped checking for good)
	# Only a release that carries this build's file counts (an older release
	# has no Sol.exe for the PC).
	if tag != "" and not valid_tag(tag):
		# The tag ends up in a file name (Sol-<version>.exe in Downloads): only
		# plain version numbers are used.
		GameLog.warn("update", "Ignoring a release with an odd tag (%d characters)" % tag.length())
		tag = ""
	var found := tag != "" and is_newer(tag, current_version()) and release_has(data, asset_name())
	GameLog.info("update", "Latest %s, this is v%s, update %s" % [tag, current_version(), "available" if found else "not needed"])
	if found:
		_tag = tag
		latest_version = tag.trim_prefix("v")
		var have := not Kit.desktop and _downloaded_version() == latest_version
		_metered = _on_metered()
		_set_state(State.READY if have else State.AVAILABLE)
		update_available.emit(latest_version)
		if have:
			_announce_ready()
		elif fetches_alone():
			GameLog.info("update", "Fetching v%s in the background" % latest_version)
			start_update(true)
	else:
		_set_state(State.IDLE)
		if Kit.desktop and tag != "":
			_drop_kept_exe()   # nothing newer out: a kept Sol.exe.new is stale
	check_finished.emit(found)


# ---- downloading ------------------------------------------------------------

func start_update(auto := false) -> void:
	## A click on Update (or, with `auto`, the background fetch): download if
	## needed, then install. A background fetch stops once the file is checked.
	if WebHost.on():
		if not auto and has_update() and not must_wait():
			web_reload()
		return
	if not auto:
		_asked = true
	if state == State.READY:
		if not auto and not must_wait():
			install()
		return
	if state == State.DOWNLOADING:
		return   # a click mid-download installs once it is checked (_asked)
	if state == State.INSTALLING:
		return
	_asked = not auto
	if not OS.has_feature("android") and not Kit.desktop:
		open_download()
		return
	if _tag == "":
		if not auto:
			open_download()
		return
	if auto:
		# A release that keeps failing (a bad file, a broken connection) is
		# not fetched over and over: a click still tries.
		if int(_tries.get(_tag, 0)) >= AUTO_TRIES:
			return
		_tries[_tag] = int(_tries.get(_tag, 0)) + 1
	progress = 0.0
	_want_sha = ""
	if Kit.desktop:
		_in_place = can_self_update()
		if _in_place:
			# Beside the running Sol.exe: it swaps in when Sol closes.
			saved_path = _plan()["new"]
		else:
			if auto:
				return   # the old way needs a click
			var dir := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
			if dir == "" or not DirAccess.dir_exists_absolute(dir):
				GameLog.warn("update", "No Downloads folder")
				open_download()
				return
			GameLog.info("update", "Sol can't replace itself where it is; using Downloads")
			_say("Can't update in this folder. The new version goes to Downloads.")
			# A versioned name: the Sol.exe that is running may sit in Downloads.
			saved_path = dir.path_join("Sol-%s.exe" % latest_version)
		_part = saved_path + ".part"
		_remove(_part)
	else:
		_remove(APK_PATH)
	# First the release's fingerprint (tiny), then the app itself.
	var err := _sha.request(TAG_FILE % [_tag, asset_name() + ".sha256"], ["User-Agent: Sol-game"])
	if err != OK:
		GameLog.error("update", "Fingerprint download could not start (error %d)" % err)
		_fail()
		return
	_set_state(State.DOWNLOADING)


func _on_sha(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if state != State.DOWNLOADING:
		return
	var txt := body.get_string_from_utf8().strip_edges()
	var h := txt.split(" ", false)[0].to_lower() if txt != "" else ""
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or h.length() != 64:
		GameLog.error("update", "No fingerprint for %s (result %d, HTTP %d)" % [_tag, result, code])
		_fail()
		return
	_want_sha = h
	if Kit.desktop and FileAccess.file_exists(saved_path) and FileAccess.get_sha256(saved_path).to_lower() == h:
		GameLog.info("update", "v%s is already downloaded" % latest_version)
		if _in_place:
			_write_text(EXE_META, latest_version)
		_downloaded()
		return
	# The PC file is about 100 MB: give it longer than the phone's APK.
	_dl.timeout = 900.0 if Kit.desktop else 120.0
	_dl.download_file = _part if Kit.desktop else APK_PATH
	var err := _dl.request(TAG_FILE % [_tag, asset_name()], ["User-Agent: Sol-game"])
	if err != OK:
		GameLog.error("update", "Download could not start (error %d)" % err)
		_fail()
		return
	GameLog.info("update", "Downloading v%s" % latest_version)


func _process(delta: float) -> void:
	if _web_http != null or force_web:
		_web_auto_tick(delta)
		return
	if state == State.DOWNLOADING:
		var total := _dl.get_body_size()
		if total > 0:
			var p := clampf(float(_dl.get_downloaded_bytes()) / float(total), 0.0, 1.0)
			if absf(p - progress) >= 0.01:
				progress = p
				state_changed.emit()


func _on_downloaded(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if state != State.DOWNLOADING:
		return
	if Kit.desktop:
		_on_exe_downloaded(result, code)
		return
	var size := GameLog.file_size(APK_PATH)
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or size < MIN_APK_BYTES:
		GameLog.error("update", "Download failed (result %d, HTTP %d, %s)" % [result, code, GameLog.bytes(size)])
		_remove(APK_PATH)
		_fail()
		return
	var got := FileAccess.get_sha256(APK_PATH).to_lower()
	if _want_sha == "" or got != _want_sha:
		GameLog.error("update", "Downloaded file doesn't match its fingerprint; deleted")
		_remove(APK_PATH)
		_fail()
		return
	var f := FileAccess.open(APK_META, FileAccess.WRITE)
	if f:
		f.store_string(latest_version)
		f.close()
	GameLog.info("update", "Downloaded v%s (%s)" % [latest_version, GameLog.bytes(size)])
	_downloaded()


func _on_exe_downloaded(result: int, code: int) -> void:
	## Desktop: the same size and fingerprint checks as the APK, then the
	## file gets its real name (Sol.exe.new, or Sol-<version>.exe in Downloads).
	var size := GameLog.file_size(_part)
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or size < MIN_EXE_BYTES:
		GameLog.error("update", "Download failed (result %d, HTTP %d, %s)" % [result, code, GameLog.bytes(size)])
		_remove(_part)
		_fail()
		return
	var got := FileAccess.get_sha256(_part).to_lower()
	if _want_sha == "" or got != _want_sha:
		GameLog.error("update", "Downloaded file doesn't match its fingerprint; deleted")
		_remove(_part)
		_fail()
		return
	_remove(saved_path)
	if DirAccess.rename_absolute(_part, saved_path) != OK:
		GameLog.error("update", "Could not name the downloaded file")
		_remove(_part)
		_fail()
		return
	if _in_place:
		_write_text(EXE_META, latest_version)   # kept across starts (a crash never means a second download)
	GameLog.info("update", "Checked v%s (%s) as %s" % [latest_version, GameLog.bytes(size), saved_path.get_file()])   # the name only: a folder can hold a user name
	_downloaded()


func _downloaded() -> void:
	## A checked file is ready. A click goes straight on to install; a
	## background fetch waits (the PC puts it in when Sol closes).
	progress = 1.0
	_set_state(State.READY)
	if (_asked or (Kit.desktop and not _in_place)) and not must_wait():
		install()
	else:
		_announce_ready()


func _announce_ready() -> void:
	if _told != latest_version:
		_told = latest_version
		update_ready.emit(latest_version)


# ---- installing -------------------------------------------------------------

func install() -> void:
	## Phone: hands the downloaded file to Android's package installer. PC:
	## restarts into the new Sol.exe, or (the old way) shows the checked
	## Sol-<version>.exe in Downloads.
	if Kit.desktop:
		if saved_path != "" and FileAccess.file_exists(saved_path):
			if _in_place:
				restart_now()
			else:
				OS.shell_show_in_file_manager(saved_path)
				_say(downloads_say())
				GameLog.info("update", "Showed v%s in Downloads" % latest_version)
		else:
			_set_state(State.AVAILABLE)
			start_update()
		return
	if not FileAccess.file_exists(APK_PATH):
		_set_state(State.AVAILABLE)
		start_update()
		return
	var ok := _launch_installer(ProjectSettings.globalize_path(APK_PATH))
	if ok:
		GameLog.info("update", "Installer opened for v%s" % latest_version)
		_set_state(State.INSTALLING)
		# If the person backs out of Android's prompt, let them tap again.
		get_tree().create_timer(4.0).timeout.connect(func():
			if state == State.INSTALLING:
				_set_state(State.READY))
	else:
		_fail()


func _launch_installer(path: String) -> bool:
	if not OS.has_feature("android") or not Engine.has_singleton("AndroidRuntime"):
		return false
	var rt = Engine.get_singleton("AndroidRuntime")
	var activity = rt.getActivity()
	var context = rt.getApplicationContext()
	if activity == null or context == null:
		GameLog.error("update", "No Android activity")
		return false
	var file = JavaClassWrapper.wrap("java.io.File").File(path)
	if not _java_ok("File") or file == null:
		return false
	var uri = JavaClassWrapper.wrap("androidx.core.content.FileProvider").getUriForFile(context, AUTHORITY, file)
	if not _java_ok("FileProvider") or uri == null:
		return false
	var intent = JavaClassWrapper.wrap("android.content.Intent").Intent("android.intent.action.VIEW")
	if not _java_ok("Intent") or intent == null:
		return false
	intent.setDataAndType(uri, "application/vnd.android.package-archive")
	intent.addFlags(1 | 268435456)  # grant read permission + new task
	if not _java_ok("Intent setup"):
		return false
	activity.startActivity(intent)
	return _java_ok("startActivity")


func _java_ok(step: String, loud := true) -> bool:
	var ex = JavaClassWrapper.get_exception()
	if ex != null:
		var msg := "%s failed: %s" % [step, str(ex.toString()) if ex.has_method("toString") else str(ex)]
		if loud:
			GameLog.error("update", msg)
		else:
			GameLog.info("update", msg)
		return false
	return true


func _fail() -> void:
	## In-app route failed. A background fetch just tries again at the next
	## check; a click falls back to the browser download, which always works.
	_remove(_part)
	if not _asked:
		GameLog.warn("update", "Background download failed; trying again later")
		_set_state(State.AVAILABLE)
		return
	GameLog.warn("update", "Falling back to the browser download")
	_set_state(State.FAILED)
	open_download()


func open_download() -> void:
	## The PC opens the release page (notes, Sol.exe and its SHA-256), never the APK.
	GameLog.info("update", "Opening download link")
	OS.shell_open(RELEASE_PAGE if Kit.desktop else DOWNLOAD)


# ---- PC: replacing Sol.exe in place ---------------------------------------------
# A running .exe can't overwrite itself, so a small PowerShell helper does it
# once the game has gone, and only after a click on Restart: wait for this
# process, check Sol.exe.new's SHA-256 once more, move it to Sol.exe (the old
# one kept as Sol.exe.old until the new one is in), delete an old odd-named
# copy (such as "Sol 1.4.165.exe"), start Sol.exe, and delete itself. If the
# check or the move fails the old exe is put back and started.

func _exe_path() -> String:
	return exe_path_override if exe_path_override != "" else OS.get_executable_path()


static func plan_for(exe: String) -> Dictionary:
	## Where everything goes for a game running from `exe` (Godot paths).
	var p := exe.replace("\\", "/")
	var dir := p.get_base_dir()
	return {"dir": dir, "running": p, "target": dir.path_join(EXE), "new": dir.path_join(NEW_EXE),
		"old": dir.path_join(OLD_EXE), "script": dir.path_join(HELPER)}   # script: where older builds wrote the helper


func _plan() -> Dictionary:
	return plan_for(_exe_path())


func can_self_update() -> bool:
	## Only the exported Windows build, in a folder it may write to (never
	## Program Files without admin rights). Worked out once.
	if _self_ok < 0:
		_self_ok = 1 if _self_update_possible() else 0
	return _self_ok == 1


func _self_update_possible() -> bool:
	if OS.get_name() != "Windows" or not OS.has_feature("template") or not Kit.desktop:
		return false
	var dir := String(_plan()["dir"])
	var probe := dir.path_join(".sol-write-test")
	var f := FileAccess.open(probe, FileAccess.WRITE)
	if f == null:
		GameLog.info("update", "Can't write beside the game: updates go to Downloads")
		return false
	f.store_string("ok")
	f.close()
	DirAccess.remove_absolute(probe)
	return true


static func _win(path: String) -> String:
	return path.replace("/", "\\")


static func ps_quote(s: String) -> String:
	## A PowerShell literal: single quotes, with every kind of single quote
	## doubled (PowerShell also reads the curly ones as quotes).
	var out := ""
	for ch in s:
		out += ch + ch if ch in ["'", "‘", "’", "‚", "‛"] else ch
	return "'" + out + "'"


static func helper_script(pid: int, plan: Dictionary, relaunch: bool, args := PackedStringArray(), want_sha := "") -> String:
	## The helper's text (PowerShell 5.1, which every Windows 10 and 11 has).
	## Every path is a literal, and only .NET file calls touch them, so
	## spaces, brackets and quotes in a path are safe. `want_sha` is the
	## release's SHA-256: the file is checked again just before the swap, and
	## without a match (or with no hash at all) nothing is swapped.
	var start_args := " ".join(args)
	var want := want_sha.strip_edges().to_lower()
	if want.length() != 64 or not want.is_valid_hex_number():
		want = ""
	var lines := PackedStringArray([
		"# Sol update helper: swaps in the new Sol.exe once the game has closed, then deletes itself.",
		"$ErrorActionPreference = 'Stop'",
		"$gamePid = %d" % pid,
		"$new = %s" % ps_quote(_win(plan["new"])),
		"$target = %s" % ps_quote(_win(plan["target"])),
		"$running = %s" % ps_quote(_win(plan["running"])),
		"$old = %s" % ps_quote(_win(plan["old"])),
		"$relaunch = %s" % ("$true" if relaunch else "$false"),
		"$startArgs = %s" % ps_quote(start_args),
		"$want = %s" % ps_quote(want),
		"function Get-Sha([string]$path) {",
		"  $sha = [System.Security.Cryptography.SHA256]::Create()",
		"  $fs = [System.IO.File]::OpenRead($path)",
		"  try { return ([System.BitConverter]::ToString($sha.ComputeHash($fs))).Replace('-', '').ToLower() } finally { $fs.Dispose(); $sha.Dispose() }",
		"}",
		"function Start-Sol([string]$exe) {",
		"  $si = New-Object System.Diagnostics.ProcessStartInfo",
		"  $si.FileName = $exe",
		"  $si.Arguments = $startArgs",
		"  $si.WorkingDirectory = [System.IO.Path]::GetDirectoryName($exe)",
		"  $si.UseShellExecute = $true",
		"  try { [void][System.Diagnostics.Process]::Start($si) } catch { }",
		"}",
		"# Wait for the game to close (at most %d s)." % WAIT_EXIT_S,
		"$deadline = (Get-Date).AddSeconds(%d)" % WAIT_EXIT_S,
		"while ((Get-Process -Id $gamePid -ErrorAction SilentlyContinue) -and ((Get-Date) -lt $deadline)) { Start-Sleep -Milliseconds 250 }",
		"$ok = $false",
		"$gone = -not (Get-Process -Id $gamePid -ErrorAction SilentlyContinue)",
		"# The file must still be the release's (checked once more, right before the swap).",
		"$checked = $false",
		"try { $checked = ($want -ne '') -and [System.IO.File]::Exists($new) -and ((Get-Sha $new) -eq $want) } catch { }",
		"if (-not $checked) { try { [System.IO.File]::Delete($new) } catch { } }",
		"if ($gone -and $checked) {",
		"  try { if ([System.IO.File]::Exists($old)) { [System.IO.File]::Delete($old) } } catch { }",
		"  # The exe can stay locked for a moment after it closes: try a few times.",
		"  # Sol.exe.old is never deleted until the new Sol.exe is in.",
		"  for ($i = 0; $i -lt 20 -and -not $ok; $i++) {",
		"    try {",
		"      if ([System.IO.File]::Exists($target) -and -not [System.IO.File]::Exists($old)) { [System.IO.File]::Move($target, $old) }",
		"      [System.IO.File]::Move($new, $target)",
		"      $ok = $true",
		"    } catch { Start-Sleep -Milliseconds 500 }",
		"  }",
		"}",
		"if ($ok) {",
		"  try { [System.IO.File]::Delete($old) } catch { }",
		"  # An old copy under another name (such as \"Sol 1.4.165.exe\") goes.",
		"  if ($running -ine $target) { try { [System.IO.File]::Delete($running) } catch { } }",
		"  if ($relaunch) { Start-Sol $target }",
		"} else {",
		"  # Never lose the game: the old Sol.exe goes back if it stepped aside, and starts.",
		"  for ($i = 0; $i -lt 10 -and -not [System.IO.File]::Exists($target) -and [System.IO.File]::Exists($old); $i++) {",
		"    try { [System.IO.File]::Move($old, $target) } catch { Start-Sleep -Milliseconds 500 }",
		"  }",
		"  try { if ([System.IO.File]::Exists($target)) { [System.IO.File]::Delete($new) } } catch { }",
		"  # (Only once the game has closed: never a second copy beside it.)",
		"  if ($relaunch -and $gone -and [System.IO.File]::Exists($running)) { Start-Sol $running }",
		"}",
		"try { Remove-Item -LiteralPath $PSCommandPath -Force } catch { }",
	])
	return "\r\n".join(lines) + "\r\n"


static func helper_command(script: String) -> PackedStringArray:
	## powershell.exe's arguments: hidden, no profile, this one script.
	return PackedStringArray(["-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass",
		"-WindowStyle", "Hidden", "-File", _win(script)])


static func _powershell() -> String:
	var root := OS.get_environment("SystemRoot")
	if root != "":
		var p := root.path_join("System32/WindowsPowerShell/v1.0/powershell.exe")
		if FileAccess.file_exists(p):
			return _win(p)
	return "powershell.exe"


func helper_path() -> String:
	## The helper goes in Sol's own save folder, not beside the game.
	return ProjectSettings.globalize_path(HELPER_PATH).replace("\\", "/")


func _start_helper(relaunch: bool) -> bool:
	## Writes the helper and starts it. False when either fails.
	var p := _plan()
	var script := helper_path()
	var text := helper_script(OS.get_process_id(), p, relaunch, relaunch_args, _want_sha)
	var f := FileAccess.open(script, FileAccess.WRITE)
	if f == null:
		GameLog.error("update", "Could not write the update helper")
		return false
	# A UTF-8 mark first, or PowerShell 5.1 misreads a non-English folder name.
	f.store_buffer(PackedByteArray([0xEF, 0xBB, 0xBF]))
	f.store_buffer(text.to_utf8_buffer())
	f.close()
	var pid: int = spawn_fn.call(_powershell(), helper_command(script))
	if pid <= 0:
		GameLog.error("update", "Could not start the update helper")
		_remove(script)
		return false
	GameLog.info("update", "Update helper started (%s)" % ("restart" if relaunch else "on quit"))
	return true


func restart_now() -> void:
	## Saves, starts the helper (swap, then start the new Sol.exe) and quits.
	## The only way a new Sol.exe goes in: a click. The file is checked
	## against the release's SHA-256 first (it sat on disk since the download).
	if _handed_over or not _in_place or not FileAccess.file_exists(saved_path):
		return
	if not exe_still_good():
		GameLog.error("update", "Sol.exe.new no longer matches its fingerprint; deleted")
		_remove(saved_path)
		_remove(EXE_META)
		_say("The update file changed. Click Update to get it again.")
		_set_state(State.AVAILABLE)
		return
	if has_node("/root/Game"):
		get_node("/root/Game").save_game()
	if not _start_helper(true):
		_to_downloads()
		return
	_handed_over = true
	_set_state(State.INSTALLING)
	quit_fn.call()


func exe_still_good() -> bool:
	## The waiting Sol.exe.new still has the release's SHA-256.
	return _want_sha.length() == 64 and FileAccess.file_exists(saved_path) \
		and FileAccess.get_sha256(saved_path).to_lower() == _want_sha


func _quit_for_update() -> void:
	## The same as the sidebar's Quit: every node hears the close (Game ends
	## the visit and saves, main quits), then quit in case nothing did.
	_handed_over = true
	get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
	if has_node("/root/Game"):
		get_node("/root/Game").save_game()
	get_tree().quit()


func _to_downloads() -> void:
	## The helper couldn't start: the old way. The checked file moves to
	## Downloads as Sol-<version>.exe and is shown there.
	var dir := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	var src := saved_path
	_in_place = false
	_self_ok = 0
	if dir == "" or not DirAccess.dir_exists_absolute(dir) or not FileAccess.file_exists(src):
		_remove(src)
		_asked = true
		_fail()
		return
	var dest := dir.path_join("Sol-%s.exe" % latest_version)
	_remove(dest)
	if DirAccess.copy_absolute(src, dest) != OK:
		_remove(dest)
		_remove(src)
		_asked = true
		_fail()
		return
	_remove(src)
	saved_path = dest
	GameLog.warn("update", "Sol couldn't update itself; v%s is in Downloads" % latest_version)
	_set_state(State.READY)
	_say(downloads_say())
	OS.shell_show_in_file_manager(dest)


func _smoke_swap() -> void:
	## CI only (tools/windows_smoke.ps1, GITHUB_ACTIONS set): treat a planted
	## Sol.exe.new beside the game as a checked update and restart into it,
	## as the Restart click does. No network.
	var t0 := Time.get_ticks_msec()
	while get_tree().current_scene == null and Time.get_ticks_msec() - t0 < 60000:
		await get_tree().process_frame
	for i in 10:
		await get_tree().process_frame
	var p := _plan()
	GameLog.info("smoke", "self-update from %s" % String(p["running"]).get_file())
	if not FileAccess.file_exists(String(p["new"])) or GameLog.file_size(String(p["new"])) < MIN_EXE_BYTES:
		GameLog.error("smoke", "no Sol.exe.new beside the game")
		get_tree().quit(1)
		return
	_in_place = true
	saved_path = String(p["new"])
	_want_sha = FileAccess.get_sha256(saved_path).to_lower()
	latest_version = "999.0.0"
	_set_state(State.READY)
	relaunch_args = PackedStringArray(["--headless", "--", "--smoke-relaunched"])
	restart_now()
	if state != State.INSTALLING:
		get_tree().quit(1)


# ---- storage ----------------------------------------------------------------

func _downloaded_version() -> String:
	if not FileAccess.file_exists(APK_META) or not FileAccess.file_exists(APK_PATH):
		return ""
	return FileAccess.get_file_as_string(APK_META).strip_edges()


func _cleanup_old_download() -> void:
	## Once an update is installed, its downloaded file is deleted so it never wastes space.
	var v := _downloaded_version()
	if FileAccess.file_exists(APK_PATH) and (v == "" or not is_newer(v, current_version())):
		GameLog.info("update", "Removed old update file (%s)" % GameLog.bytes(GameLog.file_size(APK_PATH)))
		_remove(APK_PATH)
		_remove(APK_META)


func _cleanup_swap_files() -> void:
	## PC: what a past update left beside the game goes (an unfinished
	## download, the old exe, a helper from an older build). A checked
	## Sol.exe.new of a version newer than this one stays: the next check
	## compares it with the release's SHA-256 again and uses it if it matches.
	_remove(HELPER_PATH)
	if not can_self_update():
		return
	var p := _plan()
	for k in ["old", "script"]:
		_remove(String(p[k]))
	_remove(String(p["new"]) + ".part")
	var kept := FileAccess.get_file_as_string(EXE_META).strip_edges() if FileAccess.file_exists(EXE_META) else ""
	if kept == "" or not is_newer(kept, current_version()):
		_drop_kept_exe()
	else:
		GameLog.info("update", "Kept the downloaded v%s; it is checked again before it goes in" % kept)


func _drop_kept_exe() -> void:
	if not can_self_update():
		return
	_remove(String(_plan()["new"]))
	_remove(EXE_META)


static func _write_text(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(text)
		f.close()


static func _remove(path: String) -> void:
	if path != "" and FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
