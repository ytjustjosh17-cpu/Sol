class_name MoveDevice
## Carrying a game to another device (1.12; part of Saves since 1.13). The
## cloud code is SavesPage's; this file has what works without the cloud too:
##   Backup code: the short code (S2, SaveCode) to copy or share, and a link
##          to the web game with the code after "#" (the part of an address a
##          browser never sends).
##   Get:   one box takes a cloud code, a backup code or a link. Each asks
##          before it replaces this game.
##   Link:  the web game reads "#S2..." once at start, clears it from the
##          address bar (no history, no bookmark keeps it) and asks first.

const GET_AT := "Profile, Saves, Get a game here"   # where a code goes on the other device


static func backup_sheet(why: String) -> void:
	## The short backup code: copy it, share it (phone browser) or copy a link.
	var code: String = Game.short_code()
	var took := func():   # only a code that left counts as a backup, never just opening this
		SettingsPage._mark_backup()
		Game.changed.emit()   # Saves shows when the last one was
	var lead := (why + " Use a backup code instead. " if why != "" else "") + "Copy it and send it to yourself. On the other device: %s." % GET_AT + _stays()
	var acts: Array = [
		{"text": "Copy code", "style": "primary", "call": func():
			DisplayServer.clipboard_set(code)
			took.call()
			Kit.haptic("success")
			Kit.toast("Copied")},
	]
	if WebHost.can_share():
		acts.append({"text": "Share", "style": "secondary", "call": func():
			WebHost.share_text(code)
			took.call()})
	if CloudSave.base() != "":
		acts.append({"text": "Copy link", "style": "secondary", "call": func():
			DisplayServer.clipboard_set(link(code))
			took.call()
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
	Kit.sheet("Get a game here", "Type the cloud code, or paste a backup code or link.", [
		{"text": "Continue", "style": "primary", "call": func(): take(box.text)},
		{"text": "Cancel", "style": "secondary"},
	], true, box)
	# The keyboard's Enter is Continue (its button can sit under the keyboard).
	box.text_submitted.connect(func(t: String):
		Kit.close_top()
		take(t))


static func kind(text: String) -> String:
	## "backup" (S2 or SOL1, a link too), "cloud" (a cloud code), or "" (neither).
	# A cloud code first: one in a thousand starts "S2", like a backup code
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
			Kit.sheet("Code not found", "A cloud code has 10 letters and numbers. A backup code starts with S2 or SOL1.", [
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
