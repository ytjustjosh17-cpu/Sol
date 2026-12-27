extends SceneTree
## Updater test, offline (no network): which file each build asks a release
## for, and what the PC build does with a download. Run it twice:
##   godot --headless --path game -s res://tests/updater_test.gd               (phone: Sol.apk)
##   godot --headless --path game -s res://tests/updater_test.gd -- --desktop  (PC: Sol.exe)
## Phone: a release with Sol.apk is an update. PC: a release without Sol.exe is
## not; one with it is; the download is checked against its sha256 and size,
## renamed from .part only when it matches, deleted when it doesn't, and the
## PC never writes update.apk. The PC's in-place update (Windows only, so
## driven here through the updater's seams): the helper script's text
## (quoting, the wait for the game, the swap, the old odd-named exe, the
## restart, the self-delete, the SHA-256 check just before the swap), the
## background download that waits (closing Sol never swaps it in), Restart
## (which checks the file again), a checked Sol.exe.new kept across starts,
## Update automatically off (PC and phone), the CI-only smoke flags, and the
## fallback when the helper can't start. Until the Windows build exists (no "Windows
## Desktop" preset in export_presets.cfg) an updater without the desktop path
## is skipped; after that it fails.

var fails := 0


func _initialize() -> void:
	create_timer(240.0).timeout.connect(func():
		print("FAIL  timed out")
		print("Failures: ", fails + 1)
		quit(1))
	_run.call_deferred()


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _has_windows_preset() -> bool:
	var f := FileAccess.open("res://export_presets.cfg", FileAccess.READ)
	return f != null and f.get_as_text().contains("platform=\"Windows Desktop\"")


func _run() -> void:
	await process_frame
	await process_frame
	var up = root.get_node_or_null("Updater")
	var kit = root.get_node("Kit")
	var desk: bool = kit.desktop
	print("NOTE  Kit.desktop = %s" % desk)
	_ok(up != null, "the Updater autoload is there")
	if up == null:
		print("Failures: ", fails)
		quit(1)
		return
	var api := ["release_has", "asset_name", "texts", "_on_checked", "_on_downloaded", "_set_state", "has_update"]
	var missing := api.filter(func(m): return not up.has_method(m))
	if not missing.is_empty():
		if _has_windows_preset():
			_ok(false, "the updater has the desktop path (missing %s)" % ", ".join(missing))
		else:
			print("SKIP  the updater has no desktop path yet (%s) and there is no Windows preset" % ", ".join(missing))
		print("Failures: ", fails)
		quit(1 if fails > 0 else 0)
		return
	var both := {"tag_name": "v9.9.9", "assets": [{"name": "Sol.apk"}, {"name": "Sol.apk.sha256"}, {"name": "Sol.exe"}, {"name": "Sol.exe.sha256"}]}
	var apk_only := {"tag_name": "v9.9.9", "assets": [{"name": "Sol.apk"}, {"name": "Sol.apk.sha256"}]}
	_ok(up.release_has(both, "Sol.exe") and up.release_has(both, "Sol.apk"), "release_has finds both files")
	_ok(not up.release_has(apk_only, "Sol.exe") and not up.release_has({}, "Sol.apk") and not up.release_has(null, "Sol.apk"), "release_has: a missing file, an empty release, no release")
	_ok(up.asset_name() == ("Sol.exe" if desk else "Sol.apk"), "this build asks for %s" % up.asset_name())

	# The CI-only smoke flags (--smoke-exit, --smoke-selfupdate) never work in a player's copy.
	var gha := OS.get_environment("GITHUB_ACTIONS")
	OS.set_environment("GITHUB_ACTIONS", "")
	_ok(not up.smoke_allowed(), "the smoke flags are off outside GitHub's runners")
	OS.set_environment("GITHUB_ACTIONS", "true")
	_ok(up.smoke_allowed(), "...and on for CI")
	OS.set_environment("GITHUB_ACTIONS", gha)

	# Results from a fake API answer (no download left by an earlier run: it would count as ready).
	for x in [up.APK_PATH, up.APK_META]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(x))
	up.latest_version = ""
	up._set_state(up.State.CHECKING)
	up._on_checked(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), JSON.stringify(apk_only).to_utf8_buffer())
	if desk:
		_ok(up.state == up.State.IDLE and not up.has_update(), "PC: a release with only Sol.apk is not an update")
	else:
		_ok(up.state == up.State.AVAILABLE, "phone: a release with Sol.apk is an update")
	up._set_state(up.State.CHECKING)
	up._on_checked(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), JSON.stringify(both).to_utf8_buffer())
	_ok(up.state == up.State.AVAILABLE and up.latest_version == "9.9.9", "a release with both files is an update")
	var t: PackedStringArray = up.texts()
	_ok(t.size() >= 2 and t[1] == ("Download" if desk else "Update") and t[0] == "Update ready", "words when an update is ready: %s" % str(t))
	up.progress = 0.42
	up.state = up.State.DOWNLOADING
	_ok(up.texts()[1] == "Downloading 42%", "words while downloading")
	up.state = up.State.READY
	_ok(up.texts()[1] == ("Show file" if desk else "Install"), "words when downloaded: %s" % str(up.texts()))
	await _tags_and_backoff(up)

	if not desk:
		# Phone: a background download (no tap) waits, checked, for one tap.
		var rn := [0]
		up.update_ready.connect(func(_v): rn[0] += 1)
		var apk := PackedByteArray()
		apk.resize(5100000)
		var fa := FileAccess.open(up.APK_PATH, FileAccess.WRITE)
		fa.store_buffer(apk)
		fa.close()
		up._want_sha = FileAccess.get_sha256(up.APK_PATH)
		up._asked = false
		up.state = up.State.DOWNLOADING
		up._on_downloaded(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), PackedByteArray())
		_ok(up.state == up.State.READY and rn[0] == 1 and up._downloaded_version() == "9.9.9",
			"phone: a background download waits, checked, and says so once")
		_ok(up.texts()[0] == "Update ready" and up.texts()[1] == "Install", "phone: one tap installs: %s" % str(up.texts()))
		up.start_update(true)
		_ok(up.state == up.State.READY, "phone: a background fetch never opens the installer by itself")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(up.APK_PATH))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(up.APK_META))
		# Settings > Update automatically on a phone (its own small file, not the save).
		_ok(up.auto_on(), "phone: Update automatically is on by default")
		up.set_auto(false)
		_ok(not up.auto_on() and not up.fetches_alone(), "phone: switched off, nothing downloads by itself")
		up.set_auto(true)
		_ok(up.auto_on(), "phone: switched back on")
		up._metered = true
		_ok(not up.fetches_alone(), "phone: on mobile data nothing downloads by itself")
		up._metered = false
	if desk:
		var dir := ProjectSettings.globalize_path("user://updater_test")
		DirAccess.make_dir_recursive_absolute(dir)
		up.saved_path = dir.path_join("Sol-9.9.9.exe")
		up._part = up.saved_path + ".part"
		var blob := PackedByteArray()
		blob.resize(21000000)
		# A checked file: renamed from .part.
		var f := FileAccess.open(up._part, FileAccess.WRITE)
		f.store_buffer(blob)
		f.close()
		up._want_sha = FileAccess.get_sha256(up._part)
		up.state = up.State.DOWNLOADING
		up._on_downloaded(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), PackedByteArray())
		_ok(up.state == up.State.READY and FileAccess.file_exists(up.saved_path) and not FileAccess.file_exists(up._part), "PC: a checked download is renamed to Sol-9.9.9.exe")
		# Wrong fingerprint: deleted, failed.
		f = FileAccess.open(up._part, FileAccess.WRITE)
		f.store_buffer(blob)
		f.close()
		up._want_sha = "0".repeat(64)
		up._asked = true
		up.state = up.State.DOWNLOADING
		up._on_downloaded(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), PackedByteArray())
		_ok(up.state == up.State.FAILED and not FileAccess.file_exists(up._part), "PC: a wrong fingerprint deletes the file and fails")
		# Too small: deleted, failed.
		f = FileAccess.open(up._part, FileAccess.WRITE)
		f.store_string("tiny")
		f.close()
		up._asked = true
		up.state = up.State.DOWNLOADING
		up._on_downloaded(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), PackedByteArray())
		_ok(up.state == up.State.FAILED and not FileAccess.file_exists(up._part), "PC: a too-small file is refused")
		_ok(not FileAccess.file_exists("user://update.apk"), "PC never writes update.apk")
		# A background download that fails waits for the next check (no browser).
		f = FileAccess.open(up._part, FileAccess.WRITE)
		f.store_string("tiny")
		f.close()
		up._asked = false
		up.state = up.State.DOWNLOADING
		up._on_downloaded(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), PackedByteArray())
		_ok(up.state == up.State.AVAILABLE and not FileAccess.file_exists(up._part), "PC: a failed background download tries again later")
		DirAccess.remove_absolute(up.saved_path)
		DirAccess.remove_absolute(dir)
		_in_place(up, kit, blob)
	await _licences()
	_downloads_words(up)
	await _web_idle_rule(up, kit)
	await _web_page()
	await _blocked_page(up, kit)
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _tags_and_backoff(up) -> void:
	## Version numbers compare as numbers, only plain tags are used, and a
	## "too many requests" answer stops background checks until GitHub's reset.
	_ok(up.is_newer("1.6.0", "1.5.3") and up.is_newer("v1.6.0", "1.5.3") and not up.is_newer("1.5.3", "1.6.0"),
		"1.6.0 is newer than 1.5.3, not the other way")
	_ok(up.is_newer("1.5.10", "1.5.9") and up.is_newer("1.10.0", "1.9.99") and not up.is_newer("1.5.3", "1.5.3"),
		"each part compares as a number (1.5.10 > 1.5.9), and equal is not newer")
	for tg in ["v1.6.0", "v1.5", "v1.5.3.2", "v10.20.300"]:
		_ok(up.valid_tag(tg), "tag %s is used" % tg)
	for tg in ["1.6.0", "v1", "v1.6.0-beta", "v1.6.0/../x", "v1.6.0.0.0", "v1..6", "vx.y", "", "v1.6.0 ", "v1.6.0\n"]:
		_ok(not up.valid_tag(tg), "tag '%s' is refused" % tg)
	_ok(not up.valid_tag("v99999999999999999999.0") and not up.valid_tag("v1.12345.0"), "a version part of 5+ digits is refused (no number overflow)")
	_ok(up.web_version_of('{"version": 1}') == "" and up.web_version_of('{"version": ["1.2.0"]}') == "" and up.web_version_of('{"version": "1.2.0"}') == "1.2.0",
		"version.json with a number or a list as its version is no version, and doesn't stop the script")
	_ok(not load("res://scripts/cloud_save.gd").read(HTTPRequest.RESULT_SUCCESS, 400, '{"error": ["a"]}'.to_utf8_buffer(), "code").ok and not load("res://scripts/cloud_save.gd").read(HTTPRequest.RESULT_SUCCESS, 200, '{"data": 5}'.to_utf8_buffer(), "data").ok,
		"a cloud reply with odd types is a calm failure")
	_ok(up._http.body_size_limit > 0 and up._sha.body_size_limit > 0 and up._dl.body_size_limit > 0, "every update request has a size cap")
	var before_state = up.state
	var before_ver: String = up.latest_version
	up.latest_version = ""
	up._set_state(up.State.CHECKING)
	up._on_checked(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), '{"tag_name": 5, "assets": 7}'.to_utf8_buffer())
	_ok(up.state == up.State.IDLE, "a release whose tag is a number ends the check (it once stuck it on Checking for good)")
	up.latest_version = ""
	up._set_state(up.State.CHECKING)
	var odd := {"tag_name": "v9.9.9/../../Sam", "assets": [{"name": "Sol.apk"}, {"name": "Sol.exe"}]}
	up._on_checked(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), JSON.stringify(odd).to_utf8_buffer())
	_ok(up.state == up.State.IDLE and up.latest_version == "", "a release with an odd tag is not an update")
	# 403 / 429: at least an hour, or GitHub's reset time when later.
	var now := 1_800_000_000.0
	_ok(up.backoff_until(200, PackedStringArray(), now) == 0.0, "no back-off on a normal answer")
	_ok(is_equal_approx(up.backoff_until(403, PackedStringArray(), now), now + 3600.0), "a 403 with no headers waits an hour")
	_ok(is_equal_approx(up.backoff_until(403, PackedStringArray(["X-RateLimit-Reset: %d" % int(now + 7200.0)]), now), now + 7200.0),
		"a 403 waits for x-ratelimit-reset when that is later")
	_ok(is_equal_approx(up.backoff_until(403, PackedStringArray(["x-ratelimit-reset: %d" % int(now + 60.0)]), now), now + 3600.0),
		"...but never less than an hour")
	_ok(is_equal_approx(up.backoff_until(429, PackedStringArray(["Retry-After: 5400"]), now), now + 5400.0), "a 429 follows Retry-After")
	_ok(is_equal_approx(up.backoff_until(429, PackedStringArray(["Retry-After: 99999999"]), now), now + 86400.0), "a silly header waits at most a day")
	up._backoff_until = 0.0
	up._set_state(up.State.CHECKING)
	up._on_checked(HTTPRequest.RESULT_SUCCESS, 403, PackedStringArray(), PackedByteArray())
	var real_now := Time.get_unix_time_from_system()
	_ok(up.state == up.State.IDLE and up._backoff_until >= real_now + 3500.0, "a 403 starts the back-off")
	var held: float = up._backoff_until
	up._set_state(up.State.CHECKING)
	up._on_checked(HTTPRequest.RESULT_SUCCESS, 403, PackedStringArray(), PackedByteArray())
	_ok(absf(up._backoff_until - held) < 5.0, "a second 403 keeps the same back-off (logged once)")
	up._last = -1e9
	up.check()
	_ok(up.state == up.State.IDLE, "a background check waits while backed off (no request)")
	up._backoff_until = 0.0
	up.latest_version = before_ver
	up._set_state(before_state)


func _licences() -> void:
	## Settings > Licences: every text in licences.gd matches its file in
	## game/assets, Godot's parts come from the engine, and the page opens a
	## licence's text on a tap.
	var L = load("res://scripts/licences.gd")
	var names := []
	for item in L.LIST:
		names.append(String(item["name"]))
		var path := String(item["file"])
		if path != "":
			var want := FileAccess.get_file_as_string(path).replace("\r\n", "\n")
			_ok(want != "" and String(item["text"]) == want, "licences: the %s text matches %s" % [item["name"], path])
		_ok(L.text_of(item).length() > 100, "licences: %s has its text" % item["name"])
	for need in ["Godot Engine", "Inter", "Phosphor Icons", "Casino sounds", "Switzer and Tanker"]:
		_ok(names.has(need), "licences: %s is listed" % need)
	_ok(L.text_of(L.LIST[0]).contains("Godot Engine contributors"), "licences: Godot's MIT text comes from the engine")
	var parts: Array = L.engine_parts()
	var has_ft := parts.any(func(x): return String(x["name"]).contains("FreeType"))
	_ok(parts.size() > 10 and has_ft, "licences: the engine's parts are listed (%d, FreeType too)" % parts.size())
	var ft: Dictionary = parts.filter(func(x): return String(x["name"]).contains("FreeType"))[0] if has_ft else {}
	_ok(not has_ft or L.licence_text(String(ft["licence"])).length() > 100, "licences: FreeType's licence text is there")
	var page = load("res://scripts/licences_page.gd").new()
	root.add_child(page)
	for i in 4:
		await process_frame
	var rows: Array = page.find_children("*", "Row", true, false)
	_ok(rows.size() == L.LIST.size() + parts.size(), "licences page: one row each (%d)" % rows.size())
	if rows.size() > 1:
		rows[1].pressed.emit()
		await process_frame
		var box: Control = page.text_box(rows[1])
		var lab: Label = box.find_children("*", "Label", true, false)[0] if box != null else null
		_ok(box != null and box.visible and lab != null and lab.text.contains("SIL Open Font License"), "licences page: a tap shows the licence text")
		rows[1].pressed.emit()
		_ok(box != null and not box.visible, "licences page: a second tap hides it")
	page.queue_free()
	await process_frame


func _in_place(up, kit, blob: PackedByteArray) -> void:
	## The PC replaces its own Sol.exe (helper text, then the flow through seams).
	_ok(up.ps_quote("C:\\a b\\Sam's") == "'C:\\a b\\Sam''s'", "helper: a quote in a path is doubled")
	_ok(up.ps_quote("x\u2019y") == "'x\u2019\u2019y'", "helper: a curly quote is doubled too")
	var plan: Dictionary = up.plan_for("C:/Users/A B/Downloads/Sol 1.4.165.exe")
	_ok(plan["target"] == "C:/Users/A B/Downloads/Sol.exe" and plan["new"] == "C:/Users/A B/Downloads/Sol.exe.new" \
		and plan["script"] == "C:/Users/A B/Downloads/Sol-update.ps1" and plan["running"] == "C:/Users/A B/Downloads/Sol 1.4.165.exe",
		"helper: Sol.exe, Sol.exe.new and the helper sit beside the running exe")
	var sha := "ab".repeat(32)
	var t: String = up.helper_script(4321, plan, true, PackedStringArray(["--headless", "--", "--smoke-relaunched"]), sha.to_upper())
	_ok(t.contains("$gamePid = 4321") and t.contains("Get-Process -Id $gamePid") and t.contains("AddSeconds(60)"),
		"helper: waits for this game's process, at most 60 s")
	_ok(t.contains("$new = 'C:\\Users\\A B\\Downloads\\Sol.exe.new'") and t.contains("$target = 'C:\\Users\\A B\\Downloads\\Sol.exe'") \
		and t.contains("$running = 'C:\\Users\\A B\\Downloads\\Sol 1.4.165.exe'"), "helper: every path quoted whole, spaces and all")
	_ok(t.contains("[System.IO.File]::Move($target, $old)") and t.contains("[System.IO.File]::Move($new, $target)"),
		"helper: the old Sol.exe steps aside, then the new file becomes Sol.exe")
	_ok(t.contains("[System.IO.File]::Move($old, $target)") and t.contains("Start-Sol $running"),
		"helper: if the move fails the old exe goes back and starts")
	var loop := t.substr(t.find("for ($i = 0; $i -lt 20"), t.find("if ($ok) {") - t.find("for ($i = 0; $i -lt 20"))
	_ok(loop != "" and not loop.contains("Delete($old)") and loop.contains("-not [System.IO.File]::Exists($old)"),
		"helper: the old exe is never deleted while the swap is still being tried")
	_ok(t.contains("if ($running -ine $target) { try { [System.IO.File]::Delete($running)"),
		"helper: an old copy under another name is deleted (only when the name differs)")
	_ok(t.contains("$relaunch = $true") and t.contains("if ($relaunch) { Start-Sol $target }") and t.contains("$startArgs = '--headless -- --smoke-relaunched'"),
		"helper: Restart starts the new Sol.exe")
	_ok(t.contains("Remove-Item -LiteralPath $PSCommandPath"), "helper: deletes itself")
	_ok(t.contains("if ($relaunch -and $gone -and"), "helper: after a failed swap the old exe starts only once the game has closed")
	_ok(t.count("\n") == t.count("\r\n") and not t.contains("Remove-Item -Path"), "helper: Windows line ends, literal paths only")
	_ok(t.contains("$want = '%s'" % sha) and t.contains("(Get-Sha $new) -eq $want") and t.contains("if ($gone -and $checked) {"),
		"helper: checks the file's SHA-256 again just before the swap")
	_ok(t.find("$checked = $false") > t.find("$gone = -not"), "helper: the check runs once the game has closed, right before the move")
	var t2: String = up.helper_script(1, up.plan_for("D:/Games/Sol.exe"), false)
	_ok(t2.contains("$want = ''") and t2.contains("$checked = ($want -ne '')"), "helper: with no hash it swaps nothing")
	_ok(up.helper_script(1, plan, true, PackedStringArray(), "x'; Remove-Item C:\\ #").contains("$want = ''"),
		"helper: only a real SHA-256 goes into the script")
	var cmd: PackedStringArray = up.helper_command("C:/a b/Sol-update.ps1")
	_ok(cmd.has("-File") and cmd[cmd.find("-File") + 1] == "C:\\a b\\Sol-update.ps1" and cmd.has("Hidden") and cmd.has("Bypass") and cmd.has("-NoProfile"),
		"helper: started hidden by PowerShell with its own path")

	# The flow, with the seams: a folder that pretends to hold "Sol 1.0.0.exe".
	var dir := ProjectSettings.globalize_path("user://updater_inplace")
	DirAccess.make_dir_recursive_absolute(dir)
	var spawned: Array = []
	var quits := [0]
	var ready_n := [0]
	var spawn_ret := [1234]
	up.exe_path_override = dir.path_join("Sol 1.0.0.exe")
	up.spawn_fn = func(path: String, args: PackedStringArray) -> int:
		spawned.append([path, args])
		return spawn_ret[0]
	up.quit_fn = func(): quits[0] += 1
	up.update_ready.connect(func(_v): ready_n[0] += 1)
	up._self_ok = 1
	up._handed_over = false
	up.latest_version = "9.9.9"
	up.state = up.State.AVAILABLE
	_ok(up.texts()[1] == "Update", "PC in place: the button says Update")
	var win = kit.window
	if win != null:
		win.set_auto_update(false)
		_ok(not up.fetches_alone(), "PC: Update automatically off: nothing downloads by itself")
		win.set_auto_update(true)
	_ok(up.fetches_alone(), "PC in place, Update automatically on: it downloads by itself")
	# A release that keeps failing isn't fetched again and again.
	up._tag = "v9.9.9"
	up._tries = {"v9.9.9": up.AUTO_TRIES}
	up.start_update(true)
	_ok(up.state == up.State.AVAILABLE and int(up._tries["v9.9.9"]) == up.AUTO_TRIES and not up._asked,
		"PC: after %d background tries of one release, only a click downloads it" % up.AUTO_TRIES)
	# A background download, checked: it waits beside the game.
	var p: Dictionary = up.plan_for(up.exe_path_override)
	up._in_place = true
	up._asked = false
	up.saved_path = p["new"]
	up._part = up.saved_path + ".part"
	var f := FileAccess.open(up._part, FileAccess.WRITE)
	f.store_buffer(blob)
	f.close()
	up._want_sha = FileAccess.get_sha256(up._part)
	up.state = up.State.DOWNLOADING
	up._on_downloaded(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), PackedByteArray())
	_ok(up.state == up.State.READY and FileAccess.file_exists(p["new"]) and not FileAccess.file_exists(up._part),
		"PC: a checked background download waits as Sol.exe.new")
	_ok(spawned.is_empty() and quits[0] == 0 and ready_n[0] == 1, "PC: it never restarts by itself, and says it's ready once")
	_ok(up.texts()[0] == "Update ready" and up.texts()[1] == "Restart" and up.chip_text() == "Update ready · Restart",
		"PC: top bar chip says %s" % up.chip_text())
	var found := [null]
	up.check_finished.connect(func(x): found[0] = x, CONNECT_ONE_SHOT)
	up.check(true)
	_ok(up.state == up.State.READY and found[0] == true, "PC: a check while an update waits keeps it")
	# Closing Sol never swaps anything in (the owner's choice: only a click).
	_ok(not up.has_method("apply_on_quit"), "PC: there is no swap on quit")
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	_ok(spawned.is_empty() and up.state == up.State.READY and FileAccess.file_exists(p["new"]),
		"PC: closing Sol leaves the update waiting, untouched")
	# A checked Sol.exe.new survives a restart of the game (no second download).
	FileAccess.open(up.EXE_META, FileAccess.WRITE).store_string("9.9.9")
	up._cleanup_swap_files()
	_ok(FileAccess.file_exists(p["new"]), "PC: a checked Sol.exe.new of a newer version is kept at start")
	# Restart, but the file changed on disk: it is not used.
	var good_sha: String = up._want_sha
	up._want_sha = "00".repeat(32)
	var avail := [0]
	up.state_changed.connect(func(): avail[0] += 1 if up.state == up.State.AVAILABLE else 0)
	up.restart_now()
	_ok(spawned.is_empty() and quits[0] == 0 and not FileAccess.file_exists(p["new"]) and avail[0] > 0,
		"PC: Restart with a file that no longer matches deletes it and offers Update again")
	# Put the good file back.
	f = FileAccess.open(p["new"], FileAccess.WRITE)
	f.store_buffer(blob)
	f.close()
	up._want_sha = good_sha
	up._in_place = true
	up.saved_path = p["new"]
	up.state = up.State.READY
	# Restart: save, helper with a restart and the hash, quit.
	var script: String = up.helper_path()
	up._handed_over = false
	up.relaunch_args = PackedStringArray()
	up.restart_now()
	var body := FileAccess.get_file_as_bytes(script)
	var txt := body.slice(3).get_string_from_utf8()
	_ok(spawned.size() == 1 and String(spawned[0][1][-1]) == script.replace("/", "\\") and quits[0] == 1 and up.state == up.State.INSTALLING \
		and txt.contains("$relaunch = $true") and txt.contains("$want = '%s'" % good_sha),
		"PC: Restart starts the helper with a restart and the file's SHA-256, then quits")
	_ok(body.size() > 3 and body[0] == 0xEF and body[1] == 0xBB and body[2] == 0xBF and not script.begins_with(String(p["dir"])),
		"PC: the helper is written in the save folder (not beside the game), marked UTF-8")
	_ok(up.chip_text() == "Restarting", "PC: chip while restarting")
	# A click during a background download restarts once it is checked.
	up._handed_over = false
	up._asked = false
	f = FileAccess.open(up._part, FileAccess.WRITE)
	f.store_buffer(blob)
	f.close()
	up.state = up.State.DOWNLOADING
	up.start_update()
	_ok(up.state == up.State.DOWNLOADING and up._asked, "PC: a click mid-download is remembered")
	up._on_downloaded(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), PackedByteArray())
	_ok(spawned.size() == 2 and quits[0] == 2, "PC: ...and restarts once the file is checked")
	# The helper can't start: the old way (Downloads) or the release page.
	up._handed_over = false
	up.state = up.State.READY
	spawn_ret[0] = -1
	up.restart_now()
	_ok(quits[0] == 2 and not FileAccess.file_exists(script) and not FileAccess.file_exists(p["new"]) and not up._in_place,
		"PC: no helper: no quit, nothing left beside the game, back to the old way")
	_ok(up.state == up.State.FAILED or (up.state == up.State.READY and up.saved_path.ends_with("Sol-9.9.9.exe")),
		"PC: ...the file is in Downloads or the release page opens (%s)" % up.State.keys()[up.state])
	if up.saved_path.ends_with("Sol-9.9.9.exe"):
		DirAccess.remove_absolute(up.saved_path)
	up._self_ok = -1
	up.exe_path_override = ""
	DirAccess.remove_absolute(dir)


func _downloads_words(up) -> void:
	## 1.8 (S4): the Downloads route names the new file and says the old
	## Sol.exe is out of date; an old Sol finds a newer Sol-<version>.exe.
	var keep: String = up.saved_path
	up.saved_path = "C:/Somewhere/Downloads/Sol-9.9.9.exe"
	var say: String = up.downloads_say()
	_ok(say.contains("Sol-9.9.9.exe") and say.contains("out of date") and not say.contains("Somewhere"), "1.8: the Downloads route names the new file and says this Sol.exe is out of date (%s)" % say)
	up._in_place = false
	up.state = up.State.READY
	_ok(String(up.chip_tip()).contains("Sol-9.9.9.exe"), "1.8: the PC chip's tip names it too")
	up.saved_path = keep
	up.state = up.State.IDLE
	var dir := ProjectSettings.globalize_path("user://dl_test")
	DirAccess.make_dir_recursive_absolute(dir)
	for n in ["Sol-1.0.0.exe", "Sol-9.9.9.exe", "Sol-9.10.0.exe", "Sol-x.exe", "notes.txt", "Sol-9.11.0.exe.part"]:
		var f := FileAccess.open(dir.path_join(n), FileAccess.WRITE)
		f.store_string("x")
		f.close()
	_ok(String(up.newer_in_downloads(dir, "1.8.0")).get_file() == "Sol-9.10.0.exe" and up.newer_in_downloads(dir, "9.10.0") == "" and up.newer_in_downloads("", "1.0.0") == "",
		"1.8: an old Sol finds the newest newer Sol-<version>.exe in Downloads, and nothing when there is none")
	for n in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(n))
	DirAccess.remove_absolute(dir)


func _web_tick(up) -> void:
	var g = root.get_node("Game")
	if up.web_idle_s < 1.0e6 and up._web_start_at < g.now() - 1.0:
		# Idle a minute (a sheet closing counts as a press on a PC).
		g.last_tap_at = g.now() - 60.0
		g._desk_press_at = g.now() - 60.0
	up._web_tick = 99.0
	up._web_auto_tick(0.0)


func _close_all(kit) -> void:
	## Every sheet closed and gone (a busy machine can take a while).
	for i in 50:
		if not kit.has_open():
			return
		kit.close_top()
		await create_timer(0.1).timeout


func _web_idle_rule(up, kit) -> void:
	## 1.10.5: a browser left alone updates by itself, once per version, never
	## with a sheet open or soon after a press; native builds never do.
	var g = root.get_node("Game")
	_ok(not up.web_band() and up._web_http == null, "native: no browser update band or check")
	var calls := [0]
	var keep_fn: Callable = up.reload_fn
	var keep_state = up.state
	var keep_v: String = up.latest_version
	up.reload_fn = func(): calls[0] += 1
	g.reset_game(true)   # a lane's save from other suites may hold a casino round
	await _close_all(kit)   # nothing left open by earlier checks
	up.force_web = true
	DirAccess.remove_absolute(ProjectSettings.globalize_path(up.WEB_MARK))
	up.latest_version = "999.0.0"
	up._set_state(up.State.AVAILABLE)
	up.web_idle_s = 30.0
	up._web_start_at = g.now()
	_web_tick(up)
	_ok(not up._web_reloading, "browser: nobody idle yet, no reload")
	up._web_start_at = g.now() - 60.0
	g.last_tap_at = g.now() - 60.0
	var sh: Control = kit.sheet("Test sheet", "", [{"text": "Close", "style": "plain"}])
	await process_frame
	_ok(up.web_block() != "", "a sheet open blocks it (%s)" % up.web_block())
	_web_tick(up)
	_ok(not up._web_reloading, "browser: a sheet open, no reload by itself")
	await _close_all(kit)
	_ok(not kit.has_open() and sh != null, "the test sheet closed")
	_web_tick(up)
	_ok(up._web_reloading, "browser: idle and nothing under way, it updates by itself (block: '%s', idle %d s)" % [up.web_block(), int(up.web_idle())])
	await create_timer(0.9).timeout
	_ok(calls[0] == 1 and String(up._mark_get("version")) == "999.0.0" and bool(up._mark_get("auto", false)), "it saved, noted the version and reloaded once (%d)" % calls[0])
	# The reload brought the old Sol back (a stale cache): never again for it.
	up._web_reloading = false
	up._set_state(up.State.AVAILABLE)
	up._web_after_reload()
	_ok(String(up._mark_get("version")) == "999.0.0", "still the old Sol after the reload: the note stays")
	_web_tick(up)
	_ok(not up._web_reloading, "no second automatic reload for the same version (no loop)")
	up.web_reload()   # the band tapped: a reload, but it doesn't earn another automatic try
	await create_timer(0.9).timeout
	up._web_reloading = false
	up._set_state(up.State.AVAILABLE)
	_web_tick(up)
	_ok(calls[0] == 2 and not up._web_reloading and bool(up._mark_get("auto", false)), "a tap reloads; still no automatic retry after it")
	# The new Sol came up: the note goes.
	var c := ConfigFile.new()
	c.set_value("reload", "version", up.current_version())
	c.set_value("reload", "auto", true)
	c.save(up.WEB_MARK)
	up._web_after_reload()
	_ok(not FileAccess.file_exists(up.WEB_MARK), "on the new Sol the note is cleared (and it says Updated once)")
	# Offline at the reload (REFRESH_JS calls back): nothing changes, no note
	# that would stop a later try, and no retry before the next interval.
	up._web_reloading = false
	up._set_state(up.State.AVAILABLE)
	_web_tick(up)
	up._web_reload_failed()
	_ok(not up._web_reloading and up.state == up.State.AVAILABLE and up.has_update() and not FileAccess.file_exists(up.WEB_MARK), "offline at the reload: still offered, not stuck, no one-try note")
	_web_tick(up)
	_ok(not up._web_reloading, "and no retry at once")
	up._web_retry_at = 0.0
	_web_tick(up)
	_ok(up._web_reloading, "it tries again later")
	await create_timer(0.9).timeout
	up._web_reloading = false
	up._web_retry_at = 0.0
	up._mark_clear()
	_ok(up.REFRESH_JS.find("version.json") >= 0 and up.REFRESH_JS.find("navigator.onLine") >= 0, "Refresh reaches the site before it drops anything")
	up.reload_fn = keep_fn
	up.force_web = false
	up.web_idle_s = up.WEB_IDLE_S
	up.latest_version = keep_v
	up._set_state(keep_state)


func _web_page() -> void:
	## 1.13: the game's half of the website's page (web_page.gd): where the box
	## being typed in is, typed text passed on, and a reload that waits.
	var wp = load("res://scripts/web_page.gd")
	var none := Vector3(-1, -1, -1)
	_ok(not WebHost.on() and WebHost.text_side(1.3, Vector2(667, 315), 360.0, 330.0, 320.0) == 0.0, "outside a browser Text size keeps its own rule")
	var card := GlassPanel.new()
	root.add_child(card)
	card.position = Vector2(20, 100)
	card.size = Vector2(300, 400)
	var le := LineEdit.new()
	card.add_child(le)
	await process_frame
	await process_frame
	var h := card.get_viewport_rect().size.y
	var s: Vector3 = wp.box_span(le)
	var r := le.get_global_rect()
	_ok(absf(s.x * h - r.position.y) < 1.5 and absf(s.y * h - r.end.y) < 1.5, "the page is told where the box is (%.0f to %.0f of %.0f)" % [s.x * h, s.y * h, h])
	_ok(absf(s.z * h - card.get_global_rect().end.y) < 1.5, "and where its card ends (%.0f)" % (s.z * h))
	_ok(wp.box_span(card) == none and wp.box_span(null) == none, "nothing to say for anything but a text box")
	le.visible = false
	_ok(wp.box_span(le) == none, "nor for a hidden one")
	le.visible = true
	# A browser's keyboard fills the box with set_text: no text_changed.
	var got: Array = []
	le.text_changed.connect(func(t: String): got.append(t))
	le.set_text("5000")
	_ok(got.is_empty(), "set_text alone says nothing (the browser's keyboard does this)")
	wp.typed(le)
	_ok(got == ["5000"], "typed text reaches the box's page (%s)" % str(got))
	le.editable = false
	wp.typed(le)
	wp.typed(card)
	_ok(got.size() == 1, "only a box that can be typed in")
	card.queue_free()
	_ok(not root.get_node("Updater").wait_said("Finish your %s first."), "nothing under way: the layout reload goes ahead")
	await process_frame


func _blocked_page(up, kit) -> void:
	## 1.8 (S1): a save from a newer Sol boots to one calm page, not a game,
	## and nothing saves over it: save.json and .bak stay byte for byte.
	var g = root.get_node("Game")
	var newer := {"version": 99, "cash": 123456.0, "sol_version": "9.9.9", "biz": {}}
	var text := JSON.stringify(newer)
	for p in ["user://save.json", "user://save.json.bak"]:
		var f := FileAccess.open(p, FileAccess.WRITE)
		f.store_string(text if p.ends_with(".json") else text + " ")
		f.close()
	var keep_sim: float = g.sim_time
	g.sim_time = -1.0
	g.load_game()
	_ok(g.save_blocked and g.save_held == "newer" and g.save_newer == "9.9.9", "1.8: a v99 save is held, not loaded (made by Sol 9.9.9)")
	var main = load("res://scenes/main.tscn").instantiate()
	main.quit_fn = func(): pass
	root.add_child(main)
	for i in 4:
		await process_frame
	var page = main.get_node_or_null("SaveBlockedPage")
	_ok(page != null and page.is_visible_in_tree() and String(page.title_l.text) == "This save is from a newer Sol (v9.9.9)." and page.update_btn.visible,
		"1.8: %s: it opens on the blocked page, with an Update button (%s)" % ["PC" if kit.desktop else "phone", page.title_l.text if page != null else "no page"])
	_ok(page != null and String(page.body_l.text) == ("Open the newer Sol. Your game is safe." if kit.desktop else "Update Sol to carry on. Your game is safe."),
		"1.8: it says what to do on this device (%s)" % (page.body_l.text if page != null else ""))
	_ok(main.get_child_count() == 1, "1.8: no game is built behind it (%d children)" % main.get_child_count())
	# Everything that saves in play: a save, the half-minute autosave, going
	# to the background, quitting.
	g.cash += 1.0e9
	g.save_game()
	g._save_tick(120.0)
	g.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	g.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	main.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	g.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await process_frame
	_ok(FileAccess.get_file_as_string("user://save.json") == text and FileAccess.get_file_as_string("user://save.json.bak") == text + " " and not FileAccess.file_exists("user://save.json.tmp"),
		"1.8: nothing saves over it: save.json and .bak are byte for byte as they were, no .tmp")
	if page != null:
		page._newer_exe = "C:/Somewhere/Downloads/Sol-9.9.9.exe"
		_ok(String(page.where_text()).contains("Sol-9.9.9.exe") and String(page.where_text()).contains("out of date") and not String(page.where_text()).contains("Somewhere"),
			"1.8: on a computer it says where the newer Sol is when it is in Downloads")
	g.save_held = "damaged"
	_ok(page != null and String(page.title_text()) == "Sol couldn't read all of this save.", "1.8: a save that didn't load whole says so instead")
	main.queue_free()
	await process_frame
	for p in ["user://save.json", "user://save.json.bak", "user://save.corrupt.json"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	g.load_game()
	g.sim_time = keep_sim
	_ok(not g.save_blocked and g.save_held == "", "a fresh start afterwards plays again")
