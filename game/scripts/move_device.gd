class_name MoveDevice
## Move to another device (1.12): one place in Profile to carry a game from a
## PC, a browser or a phone to another one.
##   Send:  the cloud code (10 letters, XXXXX-XXXXX, no look-alikes), big and
##          with a Copy button. Cloud offline or off: the short backup code
##          (S2, SaveCode) to copy or share, and a link to the web game with
##          the code after "#" (the part of an address a browser never sends).
##   Get:   one box takes a cloud code, a backup code or a link. A backup
##          asks before it replaces this game; a cloud code too (SavesPage).
##   Link:  the web game reads "#S2..." once at start, clears it from the
##          address bar (no history, no bookmark keeps it) and asks first.

const TITLE := "Move to another device"


static func open() -> void:
	Kit.tick()
	Kit.pick(TITLE, [
		["send", "Send this game", Icon.new("upload", UI.TEXT, 22.0)],
		["get", "Get a game here", Icon.new("download", UI.TEXT, 22.0)],
	], "", func(v):
		if v == "send":
			send()
		else:
			get_sheet(), "Carry on where you left off. No account.")


# ---- send -------------------------------------------------------------------

static func send() -> void:
	Game.save_game()
	if not CloudSave.on() or CloudSync.me == null:
		backup_sheet("")
		return
	if CloudSync.me.busy():
		Kit.toast("Saving to cloud…")
		return
	# A waiting sheet the answer replaces: the answer never pops up by itself
	# over another screen (closed first, the answer is dropped; the save stays).
	var wait := Kit.sheet("Sending your game", "Saving to the cloud…", [{"text": "Cancel", "style": "secondary"}])
	if not CloudSync.me.save_now(func(ok: bool, value: String):
		if not _still_open(wait):
			return
		Kit.close_top()
		if not ok and value == CloudSave.NEWER:
			SavesPage.choose_sheet()   # another device saved since: ask, never overwrite
			return
		if not ok:
			backup_sheet(value)   # offline: the backup code still works
			return
		_code_sheet(CloudSave.pretty(value))):
		if _still_open(wait):
			Kit.close_top()


static func _still_open(sheet: Control) -> bool:
	## The sheet is open and on top (nothing opened over it since).
	var st: Array = Kit._stack
	return sheet != null and is_instance_valid(sheet) and not st.is_empty() and st.back()["root"] == sheet


static func _code_sheet(shown: String) -> void:
	Kit.haptic("success")
	var big := UI.label(shown, Kit.fs_figure(), UI.TEXT)
	big.name = "MoveCode"
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Kit.sheet("Your move code", "On the other device: Profile, %s, Get a game here. Type this code. Keep it to yourself.%s" % [TITLE, _stays()], [
		{"text": "Copy code", "style": "primary", "call": func():
			DisplayServer.clipboard_set(shown)
			Kit.toast("Copied")},
		{"text": "Done", "style": "secondary"},
	], true, big)


static func backup_sheet(why: String) -> void:
	## The short backup code: copy it, share it (phone browser) or copy a link.
	var code: String = Game.short_code()
	SettingsPage._mark_backup()
	var lead := (why + " " if why != "" else "") + "Use a backup code instead. Copy it, send it to yourself, then paste it on the other device." + _stays()
	var acts: Array = [
		{"text": "Copy code", "style": "primary", "call": func():
			DisplayServer.clipboard_set(code)
			Kit.haptic("success")
			Kit.toast("Copied")},
	]
	if WebHost.can_share():
		acts.append({"text": "Share", "style": "secondary", "call": func(): WebHost.share_text(code)})
	if CloudSave.base() != "":
		acts.append({"text": "Copy link", "style": "secondary", "call": func():
			DisplayServer.clipboard_set(link(code))
			Kit.haptic("success")
			Kit.toast("Link copied. Open it on the other device.")})
	acts.append({"text": "Done", "style": "plain"})
	var size_l := UI.label("%d characters" % code.length(), Kit.fs_caption(), UI.sub())
	size_l.name = "MoveCodeSize"
	size_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Kit.sheet("Backup code", lead, acts, true, size_l)


static func _stays() -> String:
	## What a code leaves behind: bets in play never travel (a code could play
	## them twice), so say so while there are some.
	var tw = Game.ui.get("tower_round")
	var climbing: bool = Game.ui.has("crash_round") or (typeof(tw) == TYPE_DICTIONARY and not bool(tw.get("over", false)))
	return " Free spins and rounds in play stay here: finish them first." if Game.waiting_spins() > 0 or climbing else ""


static func link(code: String) -> String:
	## The web game with the code after "#": a browser never sends that part.
	return CloudSave.base() + "/#" + code


# ---- get --------------------------------------------------------------------

static func get_sheet() -> void:
	Kit.tick()
	var box := LineEdit.new()
	box.name = "MoveBox"
	box.placeholder_text = "Code or link"
	box.custom_minimum_size.y = Kit.ctrl_h()
	box.add_theme_font_size_override("font_size", Kit.fs_body())
	Kit.sheet("Get a game here", "Type the move code, or paste a backup code or link.", [
		{"text": "Continue", "style": "primary", "call": func(): take(box.text)},
		{"text": "Cancel", "style": "secondary"},
	], true, box)
	# The keyboard's Enter is Continue (its button can sit under the keyboard).
	box.text_submitted.connect(func(t: String):
		Kit.close_top()
		take(t))


static func kind(text: String) -> String:
	## "backup" (S2 or SOL1, a link too), "cloud" (a move code), or "" (neither).
	# A move code first: one in a thousand starts "S2", like a backup code
	# (which is never this short).
	if CloudSave.norm_code(text.strip_edges()) != "":
		return "cloud"
	var t := code_in(text)
	if t.begins_with(SaveCode.PREFIX) or t.begins_with(Game.BACKUP_PREFIX):
		return "backup"
	return ""


static func code_in(text: String) -> String:
	## The backup code in what was pasted: the code itself, or a link's "#" part.
	var t := SaveCode.clean(text)
	var h := t.find("#")
	if h >= 0:
		t = t.substr(h + 1)
	return t


static func take(text: String) -> void:
	match kind(text):
		"backup":
			ask_restore(code_in(text))
		"cloud":
			if CloudSync.me == null or not CloudSave.on():
				Kit.haptic("error")
				Kit.sheet("No cloud here", "Use a backup code instead.", [{"text": "OK", "style": "primary"}])
				return
			SavesPage._cloud_fetch(text)
		_:
			Kit.haptic("error")
			Kit.sheet("Code not found", "A move code has 10 letters and numbers. A backup code starts with S2 or SOL1.", [
				{"text": "OK", "style": "primary"},
			])


static func ask_restore(code: String, lead := "Replaces the game on this device.") -> void:
	Kit.alert("Replace this game?", lead, [
		{"text": "Cancel", "style": "secondary", "default": true},   # r6: Enter never replaces the game
		{"text": "Replace", "style": "primary", "guard_ms": Kit.LOSS_GUARD_MS, "call": func():
			if SavesPage.match_asks():
				return
			if Game.restore_code(code):
				Kit.haptic("success")
				Kit.toast("Game moved here", true)
			else:
				Kit.haptic("error")
				Kit.sheet("Not restored", Game.restore_error if Game.restore_error != "" else "That code didn't work. Nothing changed.", [
					{"text": "OK", "style": "primary"},
				])},
	])


static func from_link() -> void:
	## Web: a link with a backup code opened the game. Asked once; the code is
	## already gone from the address bar.
	var code := WebHost.take_hash()
	if code.begins_with(SaveCode.PREFIX) or code.begins_with(Game.BACKUP_PREFIX):
		GameLog.info("save", "Move: a link holds a game, asking first")   # never the code itself
		JavaScriptBridge.eval("window.solMoveAsked = (window.solMoveAsked || 0) + 1", true)   # web_smoke reads it
		ask_restore(code, "This link holds a game. Replace the game in this browser with it?")
