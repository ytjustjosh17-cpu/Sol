class_name SavesPage
extends Page
## Saves (1.8; the one place for saving and moving since 1.13, from Profile
## and Settings): another device first (the cloud code, a code from
## elsewhere, a backup code), then up to Game.SLOT_MAX games here, each a
## whole game of its own, and the older copies of the open game. Open,
## rename, start a new game in an empty slot (confirmed), delete one that
## isn't open (confirmed; it can come back once). Restoring an older copy
## goes through the backup code's checks.

var _slots: VBoxContainer
var _copies: VBoxContainer
var _cloud_card: VBoxContainer   # 1.9: cloud save (hidden until there is a server)


func _init() -> void:
	super("Saves", true)


func build() -> void:
	# A phone or tablet: another device and Games on the left, the copies (and
	# a file) on the right when wide; one column on a phone and a computer.
	var outer := body
	var tc: TwoCol = null
	if not Kit.desktop:
		tc = TwoCol.new()
		outer.add_child(tc)
		body = tc.left
	_cloud_rows()
	section("Games")
	_note("Up to %d here, each a whole game of its own." % Game.SLOT_MAX)
	_slots = card()
	if tc != null:
		body = tc.right
	section("Older copies of this game")
	_note("Sol keeps copies itself. None can undo a bet, trade or upload.")
	_copies = card()
	if WebHost.on():
		_file_rows()
	body = outer
	_fill()
	Game.game_reset.connect(_fill)
	Game.game_reset.connect(_cloud_fill)   # each game has its own code: never the last game's under this one


func _note(t: String) -> Label:
	var l := UI.label(t, Kit.fs_secondary(), UI.sub())
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(l)
	return l


func _fill() -> void:
	if _slots == null:
		return
	for c in _slots.get_children():
		c.queue_free()
	for c in _copies.get_children():
		c.queue_free()
	for n in range(1, Game.SLOT_MAX + 1):
		if n > 1:
			separator(_slots)
		var s := Game.slot_summary(n)
		var r := Row.new("", "", true)
		r.name = "Slot%d" % n
		r.set_texts(slot_title(s), slot_words(s))
		_wrap(r)
		_slots.add_child(r)
		r.pressed.connect(func():
			Kit.tick()
			_slot_menu(n))
	var list: Array = Game.older_copies()
	if list.is_empty():
		var r := Row.new("", "", false)
		r.set_texts("No older copies yet", "One is kept each time you open the game.")
		_copies.add_child(r)
	for i in list.size():
		if i > 0:
			separator(_copies)
		var cp: Dictionary = list[i]
		var why := String(cp["why"])
		var r := Row.new("", "", why == "")
		r.name = "Copy%d" % i
		var sub := "Cash %s · worth %s" % [Game.money_short(float(cp["cash"])), Game.money_short(float(cp["worth"]))]
		r.set_texts(when_words(float(cp["at"])), sub if why == "" else sub + "\n" + why)
		_wrap(r)
		_copies.add_child(r)
		if why != "":
			r.title_l.add_theme_color_override("font_color", UI.sub())
			for side in ["margin_top", "margin_bottom"]:
				r._m.add_theme_constant_override(side, 12)   # three lines or more: they touched the line under the row
		r.pressed.connect(func():
			Kit.tick()
			if why != "":
				Kit.toast(why)
			else:
				_ask_copy(cp))


# ---- a game in a file (1.10 D2, a browser only) ------------------------------
# A browser keeps games in its own storage, which clearing site data deletes.
# The file holds the game's backup code; loading it asks first and passes the
# same checks as a pasted code (the restore guard).

func _file_rows() -> void:
	section("File")
	var c := card()
	var sv := Row.new("download", "", true)
	sv.name = "FileSave"
	sv.set_texts("Save to a file", "Keeps a copy in Downloads")
	sv.pressed.connect(func():
		if not BusinessPage.once(sv):
			return   # a double click saved two files
		Kit.tick()
		Game.save_game()
		WebHost.download_text(file_name(Time.get_datetime_dict_from_system()), Game.backup_code())
		Kit.toast("Saved to a file"))
	c.add_child(sv)
	separator(c)
	var ld := Row.new("upload", "", true)
	ld.name = "FileLoad"
	ld.set_texts("Load a file", "A game saved to a file before")
	ld.pressed.connect(func():
		if not BusinessPage.once(ld):
			return   # a double click opened two file pickers
		Kit.tick()
		WebHost.pick_text(func(text: String): _file_loaded(text)))
	c.add_child(ld)


static func file_name(t: Dictionary) -> String:
	## "sol-game-2026-12-13.txt": the date only, nothing about the player.
	return "sol-game-%04d-%02d-%02d.txt" % [int(t.get("year", 2026)), int(t.get("month", 1)), int(t.get("day", 1))]


static func _file_loaded(text: String) -> void:
	# Either kind of backup code, as on a PC. An empty or far too big file
	# comes as "" (WebHost.pick_text): said too, never a pick that does nothing.
	text = text.strip_edges()
	if MoveDevice.kind(text) != "backup":
		Kit.haptic("error")
		Kit.toast("That file isn't a Sol game. Nothing changed.")
		return
	Kit.alert("Load this game?", "Replaces your progress here with the game in the file.", [
		{"text": "Cancel", "style": "secondary", "default": true},   # r6: Enter never replaces the game
		{"text": "Load", "style": "primary", "call": func():
			if match_asks():
				return
			if Game.restore_code(text):
				Kit.haptic("success")
				Kit.toast("Game loaded", true)
			else:
				Kit.haptic("error")
				var why := String(Game.restore_error)
				Kit.toast(why if why != "" and not why.contains("typo") else "That file is damaged. Nothing changed.")},
	])


# ---- cloud save (1.9) ---------------------------------------------------------
# One code follows the game (CloudSync): the page shows it, saves now, keeps
# it up to date, and restores from another code. The sheets are static so
# Profile and the first-run guide open the same ones.
const CLOUD_NOTE := "One code carries your game to another phone, PC or browser. It lasts %d days unused. No account."
var _dev_note: Label


func _cloud_rows() -> void:
	section("Another device")
	_dev_note = _note("")
	_cloud_card = card()
	_cloud_fill()
	if CloudSync.me != null:
		CloudSync.me.changed.connect(_cloud_fill)


func _cloud_fill() -> void:
	if _cloud_card == null or not is_instance_valid(_cloud_card):
		return
	for c in _cloud_card.get_children():
		c.queue_free()
	var l := CloudSync.link()
	_dev_note.text = WebHost.ONLY_HERE_LONG if WebHost.on() and l.is_empty() else (CLOUD_NOTE % CloudSave.DAYS if CloudSave.on() else "A backup code carries your game to another phone, PC or browser.")
	if CloudSave.on():
		_cloud_own(l)
	var dn := Row.new("download", "", true)
	dn.name = "CloudRestore"
	dn.set_texts("Get a game here", "Type or paste a code")
	_wrap(dn)
	dn.pressed.connect(MoveDevice.get_sheet)
	_cloud_card.add_child(dn)
	separator(_cloud_card)
	# A backup code works with no cloud. Its age warns only while nothing else keeps the game.
	var bk := Row.new("copy", "", true)
	bk.name = "BackupCode"
	bk.set_texts("Backup code", SettingsPage.backup_words())
	_wrap(bk)
	bk.sub_l.add_theme_color_override("font_color", UI.WARN if SettingsPage.backup_old() and not bool(l.get("auto", false)) else UI.sub())
	bk.pressed.connect(func():
		Kit.tick()
		MoveDevice.backup_sheet(""))
	_cloud_card.add_child(bk)
	_backup_row = bk


var _backup_row: Row


func refresh() -> void:
	if is_instance_valid(_backup_row) and _backup_row.sub_l.text != SettingsPage.backup_words():
		_backup_row.set_texts("Backup code", SettingsPage.backup_words())
		_backup_row.sub_l.add_theme_color_override("font_color", UI.sub())


func _cloud_own(l: Dictionary) -> void:
	## This game's own cloud code: what needs an answer, save now, keep it up to date.
	if not CloudSync.conflict().is_empty():
		# 1.10 D1: another device saved newer play; nothing is replaced until the player picks.
		var ch := Row.new("update", "", true)
		ch.name = "CloudChoose"
		ch.set_texts("Choose which game to keep", "Another device saved newer play" if CloudSync.fell() <= 0.0 else "The save here was damaged. The cloud's is newer")
		_wrap(ch)
		ch.pressed.connect(func(): choose_sheet())
		_cloud_card.add_child(ch)
		separator(_cloud_card)
	var last := CloudSync.last_code()
	if last != "":
		var lr := Row.new("download", "", true)
		lr.name = "CloudLast"
		lr.set_texts("Your last game is in the cloud", "The save here was lost. Tap to get it back")
		_wrap(lr)
		lr.pressed.connect(func(): _cloud_fetch(last))
		_cloud_card.add_child(lr)
		separator(_cloud_card)
	if CloudSync.renewed():
		var nw := Row.new("update", "", false)
		nw.name = "CloudRenewed"
		nw.set_texts("New cloud code: %s" % CloudSave.pretty(String(l["code"])), "The old one ran out after 90 days unused")
		_wrap(nw)
		_cloud_card.add_child(nw)
		separator(_cloud_card)
	var up := Row.new("upload", "", true)
	up.name = "CloudSave"
	if l.is_empty():
		up.set_texts("Save to cloud", "Get a code")
	else:
		up.set_texts("Save now", CloudSync.status_line())
		_wrap(up)
	up.pressed.connect(func(): save_sheet())
	_cloud_card.add_child(up)
	if not l.is_empty():
		separator(_cloud_card)
		var sw_row := Row.new("clock", "", false)
		sw_row.name = "CloudAuto"
		sw_row.set_texts("Keep it up to date", "When you leave, and every 30 min")
		_wrap(sw_row)
		var sw := Switch.new(bool(l["auto"]))
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sw.mouse_filter = Control.MOUSE_FILTER_IGNORE   # the row takes the tap (as in Settings)
		sw_row._h.add_child(sw)
		sw_row.pressed.connect(func():
			Kit.tick()
			sw.set_on(not sw.on)
			CloudSync.set_auto(sw.on))
		_cloud_card.add_child(sw_row)
	separator(_cloud_card)


static func _cloud_busy() -> bool:
	## True while the cloud is still answering (a save by itself on a slow
	## network takes up to 20 seconds): said, never a tap that does nothing.
	if not CloudSync.me.busy():
		return false
	Kit.toast("The cloud is still busy. Try again in a moment.")
	return true


static func save_sheet() -> void:
	## Save to cloud (now), then show the code to keep.
	if CloudSync.me == null or _cloud_busy():
		return
	Kit.tick()
	var from := where()
	if CloudSync.me.save_now(func(ok: bool, value: String):
		if where() != from:
			# r15: a sheet that opened by itself up to 20 s later covered Cash
			# out in a Crash round begun meanwhile.
			Kit.toast(late_words(ok, value))
			return
		if not ok and value == CloudSave.NEWER:
			choose_sheet()   # another device saved since: ask, never overwrite
			return
		if not ok:
			Kit.haptic("error")
			MoveDevice.backup_sheet(value)   # offline: the backup code still works
			return
		Kit.haptic("success")
		var shown := CloudSave.pretty(value)
		var fresh := "A new one: the old code ran out after 90 days unused.\n" if CloudSync.renewed() else ""
		if fresh != "":
			CloudSync._set_renewed(CloudSync._sec(), false)
			CloudSync.me.changed.emit()
		code_card(shown, fresh)):
		Kit.toast("Saving to cloud…")


static func code_card(shown: String, fresh := "") -> void:
	## The code, big, with where to type it.
	var big := UI.label(shown, Kit.fs_figure(), UI.TEXT)
	big.name = "CloudCode"
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	Kit.sheet("Your cloud code", "%sOn the other device: %s. Anyone with this code can load this game, so keep it to yourself.%s" % [fresh, MoveDevice.GET_AT, MoveDevice._stays()], [
		{"text": "Copy code", "style": "primary", "call": func():
			DisplayServer.clipboard_set(shown)
			Kit.toast("Copied")},
		{"text": "Done", "style": "secondary"},
	], true, big)


static func late_words(ok: bool, value: String) -> String:
	## What a cloud save's answer says once you are on another page.
	if ok:
		return "Saved to the cloud. Your code is in Saves."
	return "The cloud has newer play. Choose which to keep in Saves." if value == CloudSave.NEWER else value


# A restore passes no time (docs/BALANCE.md, rule on backups), so say so before it.
const NO_AWAY := "A game from the cloud isn't paid for time away."


static func choose_sheet() -> void:
	## 1.10 D1: the cloud holds newer play than this device last saw. Plain
	## facts for both; the one not kept stays as an older copy where it is.
	var cl := CloudSync.conflict()
	if cl.is_empty() or CloudSync.me == null or CloudSync.me.busy():
		return
	Kit.tick()
	var code := String(CloudSync.link().get("code", ""))
	var past := CloudSync.fell()
	var why := "Another device saved to your cloud code since this one did."
	var after := "The one you don't keep stays as an older copy on its device."
	if past > 0.0:
		why = "The save here was damaged, so an older copy opened. The cloud has newer play."
		after = "Use the cloud's and this one stays in Older copies. Keep this one and it replaces the cloud's."
	var facts := "This device: %s\nThe cloud: %s" % [CloudSync.facts_text(CloudSync.facts_now()), CloudSync.facts_text(cl)]
	var words := "%s\n\n%s\n\n%s" % [why, facts, after + "\n\n" + NO_AWAY]
	var low: Label = null
	if Kit.short and not Kit.desktop:
		# A phone held sideways shows two or three lines above the buttons: a
		# wide card, and what you choose between comes first.
		low = UI.label("%s\n\n%s\n\n%s" % [facts, why, after + "\n\n" + NO_AWAY], UI.FS_BODY, UI.sub())
		low.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		low.name = "ChooseFacts"
		low.set_meta("wide_sheet", true)
		words = ""
	Kit.sheet("Which game to keep?", words, [
		{"text": "Use the cloud's game", "style": "primary", "call": func():
			# This game stays in Saves > Older copies (Game._restore keeps it).
			if match_asks():
				return
			var from := where()
			if CloudSync.me.restore(code, func(ok: bool, value: String):
				if ok and moved_on(from):
					return
				if ok and Game.restore_code(value, true, past):   # r6: the cloud's play is newer, though its clock is older than this device's last save
					CloudSync.adopt(code)
					Kit.haptic("success")
					Kit.toast("The cloud's game is here. This one is in Older copies.", true)
				elif ok and cloud_before(Game.restore_error) != "":
					_no_cloud_sheet(cloud_before(Game.restore_error))
				else:
					Kit.haptic("error")
					Kit.toast(Game.restore_error if ok and Game.restore_error != "" else (value if not ok else "That save didn't work. Nothing changed."))
				CloudSync.me.changed.emit()):
				Kit.toast("Loading from cloud…")},
		{"text": "Keep this device's game", "style": "secondary", "call": _overwrite_cloud},
		{"text": "Not now", "style": "plain", "default": true},   # Enter never replaces a game
	], true, low)


static func _overwrite_cloud() -> void:
	if CloudSync.me.save_now(func(ok: bool, value: String):
		if ok:
			Kit.haptic("success")
			Kit.toast("Saved. The cloud now has this device's game.", true)
		else:
			Kit.haptic("error")
			Kit.toast(value)
		CloudSync.me.changed.emit(), true):
		Kit.toast("Saving to cloud…")


static func cloud_before(why: String) -> String:
	## What the cloud's game would undo here ("bet"), from Game's refusal; ""
	## when it was refused for something else (damaged, a newer Sol).
	for w in [["Older than a bet", "bet or promotion"], ["Older than a sun", "sun, spin, match or loan"],
			["Older than your last trade", "trade"], ["Older than your last recording", "recording or upload"]]:
		if why.begins_with(w[0]):
			return w[1]
	return ""


static func _no_cloud_sheet(what: String) -> void:
	## r8: the cloud's game was last played before a bet here, so it can't
	## replace this one. Overwriting the cloud was the only way on; now both
	## can stay. (Never into another slot: it is the same game, so a lost bet
	## could be played again from there.)
	Kit.haptic("error")
	Kit.sheet("Can't use the cloud's game", "It was last played before your last %s here, so it would undo it.\n\nPlayed there since? Open Sol there, save to the cloud, then try again.\n\nKeep both: this game gets its own cloud code. The cloud's game stays under the old one." % what, [
		{"text": "Keep both", "style": "primary", "call": func():
			var old := CloudSave.pretty(String(CloudSync.link().get("code", "")))
			var from := where()
			if CloudSync.me.keep_both(func(ok: bool, value: String):
				CloudSync.me.changed.emit()
				if not ok:
					Kit.haptic("error")
					Kit.toast(value)
					return
				Kit.haptic("success")
				if where() != from:   # r15: never over another page (this game's own code is in Saves)
					Kit.toast("Both are safe. The cloud's game: %s" % old)
					return
				var codes := "This game: %s\nThe cloud's game: %s" % [CloudSave.pretty(value), old]
				Kit.sheet("Both are safe", codes + "\n\nUse the old code on your other device.", [
					{"text": "Copy both", "style": "primary", "call": func():
						DisplayServer.clipboard_set(codes)
						Kit.toast("Copied")},
					{"text": "Done", "style": "secondary"},
				])):
				Kit.toast("Saving to cloud…")},
		{"text": "Keep only this device's game", "style": "secondary", "call": _overwrite_cloud},
		{"text": "Not now", "style": "plain", "default": true},
	])


static func code_sheet(title := "Restore from cloud", lead := "The code from your other device.") -> void:
	## Type a code; the save under it replaces this game (asked once more).
	if CloudSync.me == null or _cloud_busy():
		return
	Kit.tick()
	var box := LineEdit.new()
	box.placeholder_text = "ABCDE-12345"
	box.max_length = 16
	box.custom_minimum_size.y = Kit.ctrl_h()
	box.add_theme_font_size_override("font_size", Kit.fs_body())
	Kit.sheet(title, lead, [
		{"text": "Continue", "style": "primary", "call": func(): _cloud_fetch(box.text)},
		{"text": "Cancel", "style": "secondary"},
	], true, box)
	# The keyboard's Enter is Continue (its button can sit under the keyboard).
	box.text_submitted.connect(func(t: String):
		Kit.close_top()
		_cloud_fetch(t))


static func _cloud_fetch(text: String) -> void:
	var code := CloudSave.norm_code(text)
	if code == "":
		Kit.haptic("error")
		Kit.toast(CloudSave.message(HTTPRequest.RESULT_SUCCESS, 400, "bad_code"))
		return
	if _cloud_busy():
		return
	var from := where()
	if CloudSync.me.restore(code, func(ok: bool, value: String):
		if ok and moved_on(from):
			return
		if not ok and where() != from:
			Kit.toast(value)   # r15
			return
		if not ok:
			Kit.haptic("error")
			Kit.sheet("Restore from cloud", value, [{"text": "OK", "style": "primary"}])
			return
		# The same question and checks as a pasted backup code (the restore guard).
		Kit.alert("Restore?", "Replaces your progress here with the game from the cloud.\n\n" + NO_AWAY, [
			{"text": "Cancel", "style": "secondary", "default": true},
			{"text": "Restore", "style": "primary", "call": func():
				if match_asks():
					return
				# (Bets made before a game was lost here went with it: they don't hold its cloud save back.)
				var lost := code == CloudSync.last_code()
				if Game.restore_code(value, lost or CloudSync.fetched_newer(code), CloudSync.lost_at() if lost else (CloudSync.fell() if CloudSync.fetched_newer(code) else 0.0)):   # r7: newer play under this game's own code
					CloudSync.adopt(code)   # this device now keeps the same code up to date
					Kit.haptic("success")
					Kit.toast("Progress restored", true)
					CloudSync.me.changed.emit()
				else:
					Kit.haptic("error")
					Kit.toast(Game.restore_error if Game.restore_error != "" else "That save didn't work. Nothing changed.")},
		])):
		Kit.toast("Loading from cloud…")


static func _wrap(r: Row) -> void:
	## A narrow phone (or a big Text size): the cash, worth and when wrap
	## onto a second line instead of being cut off (devices_test, 1.8 joins).
	r.sub_l.clip_text = false
	r.sub_l.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	r.sub_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.title_l.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	r.title_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.grow_to_fit()


static func slot_title(s: Dictionary) -> String:
	return String(s["name"]) + (" · open" if bool(s["open"]) else "")


static func slot_words(s: Dictionary) -> String:
	if not bool(s["used"]):
		return "Empty"
	if bool(s["newer"]):
		return "From a newer Sol"
	if bool(s.get("damaged", false)):
		return "Damaged: Sol can't read it"
	var base := "Cash %s · worth %s" % [Game.money_short(float(s["cash"])), Game.money_short(float(s["worth"]))]
	if bool(s["open"]) and not Kit.desktop:
		return base   # a phone: the title already says "open"
	return base + " · " + ("playing now" if bool(s["open"]) else when_words(float(s["played"])))


static func when_words(t: float) -> String:
	## "today 14:05", "3 Dec 14:05".
	if t <= 0.0:
		return "never"
	var d := Game.local_date(t)
	var now := Game.local_date(Time.get_unix_time_from_system())
	var hm := "%02d:%02d" % [int(d["hour"]), int(d["minute"])]
	if int(d["year"]) == int(now["year"]) and int(d["month"]) == int(now["month"]) and int(d["day"]) == int(now["day"]):
		return "today " + hm
	var months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	return "%d %s %s" % [int(d["day"]), months[clampi(int(d["month"]) - 1, 0, 11)], hm]


func _slot_menu(n: int) -> void:
	var s := Game.slot_summary(n)
	var acts: Array = []
	if bool(s["open"]):
		acts.append({"text": "Rename", "style": "primary", "call": _rename.bind(n)})
	elif bool(s["used"]):
		acts.append({"text": "Open", "style": "primary", "call": _open.bind(n)})
		acts.append({"text": "Rename", "style": "secondary", "call": _rename.bind(n)})
		acts.append({"text": "Delete", "style": "secondary", "call": _ask_delete.bind(n)})
	else:
		acts.append({"text": "Start a new game", "style": "primary", "call": _ask_new.bind(n)})
		if Game.can_undelete(n):
			acts.append({"text": "Bring back the deleted game", "style": "secondary", "call": func():
				if Game.undelete_slot(n):
					Kit.toast("%s is back" % Game.slot_name(n))
				else:
					Kit.toast("That game is in another slot now")   # pt3 B: never two copies of one game
				_fill()})
	acts.append({"text": "Close", "style": "secondary"})
	Kit.sheet(String(s["name"]), slot_words(s), acts)


func _open(n: int) -> void:
	if match_asks():
		return
	var why := Game.switch_slot(n)
	if why != "":
		Kit.haptic("error")
		Kit.toast(why)
		return
	Kit.haptic("success")
	# pt4: a game put right on the way in says so, as it does at start.
	Kit.toast(Game.load_notice if Game.load_notice != "" else "Opened %s" % Game.slot_name(n))
	_fill()


static func match_asks() -> bool:
	## r13: a computer: a Landfall match in play asks first, as quitting does,
	## before another game opens (r14: or a copy, a code or a reset).
	var m := Kit.get_tree().root.get_node_or_null("Main")
	return m != null and m._match_asks(null, true)


static func where() -> String:
	## The page on show. r14: a cloud answer took up to 20 s, then swapped the
	## game under a casino table or a match begun meanwhile, whose win went to
	## the other game. It asks only while you wait where you were.
	var m := Kit.get_tree().root.get_node_or_null("Main")
	if m == null:
		return ""
	var top: Object = m._stack.back() if not m._stack.is_empty() else null
	return "%d|%d|%s" % [m._current, m._stack.size(), top.get_script().resource_path if top != null and top.get_script() != null else ""]


static func moved_on(from: String) -> bool:
	if where() == from:
		return false
	GameLog.info("cloud", "A game loaded, but the page has changed: not opened")
	Kit.toast("Your cloud game loaded after you left. Try again from Saves.")
	return true


func _ask_new(n: int) -> void:
	Kit.alert("Start a new game?", "%s gets a new game. Your other games stay as they are." % Game.slot_name(n), [
		{"text": "Cancel", "style": "secondary"},
		{"text": "Start", "style": "primary", "call": _open.bind(n)},
	])


func _ask_delete(n: int) -> void:
	Kit.alert("Delete %s?" % Game.slot_name(n), "Its progress goes. You can bring it back once, until you start another game in its place.", [
		{"text": "Keep", "style": "primary"},
		{"text": "Delete", "style": "secondary", "guard_ms": Kit.LOSS_GUARD_MS, "call": func():
			if Game.delete_slot(n):
				Kit.haptic("success")
				Kit.toast("Deleted")
			_fill()},
	])


func _rename(n: int) -> void:
	var box := LineEdit.new()
	box.text = Game.slot_name(n)
	box.max_length = Game.SLOT_NAME_MAX
	box.select_all_on_focus = true
	box.custom_minimum_size.y = Kit.ctrl_h()
	box.add_theme_font_size_override("font_size", Kit.fs_body())
	Kit.sheet("Rename", "A name for this game.", [
		{"text": "Save", "style": "primary", "call": func():
			Game.rename_slot(n, box.text)
			_fill()},
		{"text": "Cancel", "style": "secondary"},
	], true, box)
	box.text_submitted.connect(func(t: String):   # the keyboard's Enter is Save
		Game.rename_slot(n, t)
		_fill()
		Kit.close_top())


static func back_words(s: float) -> String:
	## "20 min", "3 h", "2 days".
	if s < 3600.0:
		return "%d min" % maxi(1, int(s / 60.0))
	if s < 48.0 * 3600.0:
		return "%d h" % int(s / 3600.0)
	return "%d days" % int(s / 86400.0)


static func copy_words(cp: Dictionary) -> String:
	## The confirm: when it goes back to and what that costs, from the copy's
	## own numbers (shares and coins at today's prices) and the game now.
	var diff: float = Game.net_worth() - float(cp["worth_now"])
	var amount := Game.money_short(absf(diff))
	var cost := "the same net worth" if amount == Game.money_short(0.0) else "%s net worth %s" % [amount, "less" if diff > 0.0 else "more"]
	var undo := ""
	if int(cp.get("runs", Game.rebirths())) < Game.rebirths():
		# r6: going back past a rebirth undoes it, and its points go too.
		var gone := maxi(0, int(Game.rebirth.get("earned", 0)) - int(cp.get("pts", 0)))
		undo = ("\nThis undoes your rebirth: the %s point%s it gave go too." % [Game.group(gone), "" if gone == 1 else "s"]) if gone > 0 else "\nThis undoes your rebirth."
	return "Your game goes back to %s.\nYou go back %s: %s.%s Prices stay as they are today. The game you have now is kept as a copy." % [
		when_words(float(cp["at"])), back_words(Game.now() - float(cp["at"])), cost, undo]


func _ask_copy(cp: Dictionary) -> void:
	var path := String(cp["path"])
	Kit.alert("Restore this copy?", copy_words(cp), [
		{"text": "Cancel", "style": "secondary", "default": true},
		{"text": "Restore", "style": "primary", "call": func():
			if match_asks():
				return
			if Game.restore_copy(path):
				Kit.haptic("success")
				Kit.toast("Copy restored", true)
			else:
				Kit.haptic("error")
				Kit.toast(Game.restore_error if Game.restore_error != "" else "That copy didn't work")
			_fill()},
	])
