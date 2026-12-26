class_name PcNews
extends RefCounted
## What finished on the PC while you weren't looking (1.7): a quiet toast
## when a download or an upload finishes ("Camera installed", "Video
## uploaded"), never a pop-up; a red dot on My PC (Earn's glyph on a phone,
## the sidebar on a computer) and on the app's desktop icon until the app
## is opened; and, after a cold start, a note in the away card for what
## finished while the game was shut.
##
## The dot is worked out from the game, not from events, so it survives a
## restart: an installed app is new until opened (ids in Game.ui
## "pc_opened"), and VidTube is new while more videos are up than when it
## was last opened (Game.ui "pc_up_seen"). An old save starts with every
## installed app seen, quietly. What was still downloading or uploading
## sits in Game.ui "pc_wait" (saved with the game), so a cold start can tell
## what finished while away. No new saved fields: Game.ui is the free-form
## dictionary every page keeps its bits in.

static var _started := false
static var _uploaded := 0           # channel "uploaded" last seen (a rise is a finished upload)
static var _viral := 0              # 1.8: channel "viral_n" last seen (a rise: a video going viral)
static var _ready := 0              # 1.8: brand deals ready to claim last seen
static var away_done: Array = []    # words for the away card ("Camera installed")
static var _away_ref = null         # the Game.away_parts they belong to (a newer time away drops them)


static func start() -> void:
	## Once, from main.gd: seeds an old save, reads what finished while the
	## game was shut, then listens.
	_seed()
	_catch_up()
	_uploaded = int(Game.channel.get("uploaded", 0))
	_viral = int(Game.channel.get("viral_n", 0))
	_ready = Game.deals_ready().size()
	_snap()
	if _started:
		return
	_started = true
	Game.app_installed_sig.connect(_on_installed)
	Game.video_changed.connect(_on_video)
	Game.pc_changed.connect(_snap)
	Game.leaving.connect(_snap)
	Game.game_reset.connect(func():
		_seed()
		_uploaded = int(Game.channel.get("uploaded", 0))
		_viral = int(Game.channel.get("viral_n", 0))
		_ready = Game.deals_ready().size()
		_catch_up()   # r13: what finished in this game while another was open is on its away card
		_snap())


static func _loading() -> bool:
	## r13: another game is being read in: what it did while away was counted
	## against the last game's numbers ("13 videos uploaded", "Going viral").
	return Game._switching or Game._restoring


static func _seed() -> void:
	if not Game.ui.has("pc_opened"):
		Game.ui["pc_opened"] = _installed_ids()   # an old save: nothing is news
	if not Game.ui.has("pc_up_seen"):
		Game.ui["pc_up_seen"] = int(Game.channel.get("uploaded", 0))


static func _installed_ids() -> Array:
	var out: Array = []
	for a in Data.PC_APPS:
		if not bool(a["builtin"]) and Game.app_installed(String(a["id"])):
			out.append(String(a["id"]))
	return out


static func _snap() -> void:
	## What is still on its way (read back after a cold start). Opened apps
	## that are gone (a rebirth resets the PC) drop out, so an app installed
	## again is news again.
	if _loading():
		return
	if Game.ui.has("pc_opened"):
		Game.ui["pc_opened"] = (Game.ui["pc_opened"] as Array).filter(func(id): return Game.app_installed(String(id)))
	var apps: Array = []
	for it in Game.pc.get("installs", []):
		apps.append(String(it["id"]))
	var ups: Array = []
	for v in Game.videos:
		if String(v["state"]) == "uploading":
			ups.append(int(v["id"]))
	Game.ui["pc_wait"] = {"apps": apps, "ups": ups}


static func _catch_up() -> void:
	## A cold start: what was on its way at the last save and is done now
	## finished while the game was shut (the load's time away ran it).
	var w: Dictionary = Game.ui.get("pc_wait", {})
	var done: Array = []
	for id in w.get("apps", []):
		if Game.app_installed(String(id)):
			done.append(installed_text(String(id)))
	var n := 0
	for vid in w.get("ups", []):
		var v := Game.video_by_id(int(vid))
		if not v.is_empty() and String(v["state"]) in ["live", "done"]:
			n += 1
	if n > 0:
		done.append(uploaded_text(n))
	away_done = done
	_away_ref = Game.away_parts


static func away_notes() -> Array:
	## The away card's PC notes: only for the time away they happened in.
	if _away_ref == null or not is_same(Game.away_parts, _away_ref):
		return []
	return away_done


static func installed_text(id: String) -> String:
	return "%s installed" % String(Data.pc_app(id).get("name", id))


static func uploaded_text(n: int) -> String:
	return "Video uploaded" if n == 1 else "%d videos uploaded" % n


static func _on_installed(id: String) -> void:
	if _loading():
		return
	_snap()
	if _installer_showing():
		return   # App Installer shows "Installed" itself
	Kit.toast(installed_text(id))


static func _on_video() -> void:
	if _loading():
		return
	var up := int(Game.channel.get("uploaded", 0))
	if up > _uploaded:
		Kit.toast(uploaded_text(up - _uploaded))
	_uploaded = up
	# 1.8: a quiet toast, never a pop-up: a video going viral, a deal to claim.
	var vn := int(Game.channel.get("viral_n", 0))
	if vn > _viral:
		Kit.toast("Going viral: a video is taking off")
	_viral = vn
	var rd := Game.deals_ready().size()
	if rd > _ready:
		Kit.toast("Brand deal ready to claim in Mail")
	_ready = rd
	_snap()


static func _installer_showing() -> bool:
	var t := Engine.get_main_loop() as SceneTree
	if t == null:
		return false
	for n in t.get_nodes_in_group("pc_installer"):
		if (n as CanvasItem).is_visible_in_tree():
			return true
	return false


# ---- the dot ------------------------------------------------------------------

static func is_new(id: String) -> bool:
	## An installed app not opened since it arrived (VidTube: or with a
	## video up since it was last opened).
	if not Game.pc_owned() or not Game.app_installed(id) or bool(Data.pc_app(id).get("builtin", true)):
		return false
	if not (Game.ui.get("pc_opened", []) as Array).has(id):
		return true
	if id == "mail" and not Game.deals_ready().is_empty():
		return true   # 1.8: money waits to be claimed
	if id == "studio" and Game.channel_goals_ready() > 0:
		return true   # 1.8: a channel goal's golden sun waits
	return id == "tube" and int(Game.channel.get("uploaded", 0)) > int(Game.ui.get("pc_up_seen", 0))


static func has_new() -> bool:
	if not Game.pc_owned():
		return false
	for a in Data.PC_APPS:
		if is_new(String(a["id"])):
			return true
	return false


static func why() -> String:
	## For a computer's tooltip: what the dot is for.
	var names: Array = []
	for a in Data.PC_APPS:
		if is_new(String(a["id"])):
			names.append(String(a["name"]))
	return "" if names.is_empty() else "New on your PC: " + ", ".join(names)


static func opened(id: String) -> void:
	## The app was opened: its news is seen.
	if not Game.ui.has("pc_opened"):
		_seed()
	var seen: Array = Game.ui["pc_opened"]
	if not seen.has(id):
		seen.append(id)
	if id == "tube":
		Game.ui["pc_up_seen"] = int(Game.channel.get("uploaded", 0))
