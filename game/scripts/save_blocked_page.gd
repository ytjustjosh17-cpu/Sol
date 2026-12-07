class_name SaveBlockedPage
extends Control
## 1.8 (S1): shown instead of the game when the save can't be played here:
## it was made by a newer Sol (an old Sol.exe opened after an update), or it
## didn't load whole (S2). One calm page, the save untouched: Game never
## saves while save_blocked is set, and nothing here can restore, reset or
## start a game over it. It offers the update and, on a computer, says where
## the newer Sol is when it is in Downloads.

var title_l: Label
var body_l: Label
var where_l: Label
var update_btn: Button
var show_btn: Button
var _newer_exe := ""   # a newer Sol-<version>.exe found in Downloads (computer)


func _ready() -> void:
	name = "SaveBlockedPage"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 16)
	col.custom_minimum_size.x = minf(Kit.page_width() - Kit.margin() * 2.0, 360.0)
	center.add_child(col)
	var sun := SunMark.new()
	sun.radius = 18.0
	sun.custom_minimum_size = Vector2(18.0 * SunMark.WIDE, 18.0 * SunMark.TALL)
	sun.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(sun)
	title_l = UI.label(title_text(), Kit.fs_section(), UI.TEXT, true)
	title_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(title_l)
	body_l = UI.label(body_text(), Kit.fs_body(), UI.sub())
	body_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(body_l)
	if Kit.desktop and Game.save_held == "newer":
		_newer_exe = Updater.newer_in_downloads(OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS), Updater.current_version())
	where_l = UI.label(where_text(), Kit.fs_secondary(), UI.sub())
	where_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	where_l.visible = where_l.text != ""
	col.add_child(where_l)
	var gap := Control.new()
	gap.custom_minimum_size.y = 8.0
	col.add_child(gap)
	update_btn = UI.primary_btn("Check for updates")
	update_btn.pressed.connect(_on_update)
	col.add_child(update_btn)
	show_btn = UI.secondary_btn("Show it in Downloads")
	show_btn.visible = _newer_exe != ""
	show_btn.pressed.connect(func(): OS.shell_show_in_file_manager(_newer_exe))
	col.add_child(show_btn)
	# 1.8: a held game never locks the others (save slots).
	for n in range(1, Game.SLOT_MAX + 1):
		var sm := Game.slot_summary(n)
		if n != Game.slot and Game.slot_used(n) and not bool(sm["newer"]) and not bool(sm["damaged"]):
			var ob := UI.secondary_btn("Open %s" % Game.slot_name(n))
			ob.name = "Open%d" % n
			ob.pressed.connect(_open_other.bind(n))
			col.add_child(ob)
	if Kit.desktop:
		var quit := UI.text_btn("Quit")
		quit.pressed.connect(func(): get_tree().quit())
		col.add_child(quit)
	Updater.state_changed.connect(_sync)
	_sync()
	GameLog.info("save", "Save kept as it is (%s): the game is not opened" % Game.save_held)


func title_text() -> String:
	if Game.save_held == "damaged":
		return "Sol couldn't read all of this save."
	if Game.save_newer != "":
		return "This save is from a newer Sol (v%s)." % Game.save_newer
	return "This save is from a newer Sol."


func body_text() -> String:
	if Game.save_held == "damaged":
		return "Nothing was changed, and a copy is kept. A newer Sol may read it, so check for an update."
	if Kit.desktop:
		return "Open the newer Sol. Your game is safe."
	return "Update Sol to carry on. Your game is safe."


func where_text() -> String:
	if _newer_exe != "":
		return "The newer Sol is in Downloads: %s. Use it in place of this Sol.exe, which is out of date." % _newer_exe.get_file()
	return ""


func _on_update() -> void:
	if Updater.has_update():
		Updater.start_update()
	else:
		Updater.check(true)
	_sync()


func _sync() -> void:
	if update_btn == null:
		return
	if Updater.has_update():
		var t := Updater.texts()
		update_btn.text = String(t[1]) if Updater.state != Updater.State.AVAILABLE else "Update to v%s" % Updater.latest_version
	elif Updater.state == Updater.State.CHECKING:
		update_btn.text = "Checking"
	else:
		update_btn.text = "Check for updates"


func _open_other(n: int) -> void:
	## Opens another game; the screen starts again with it.
	var why := Game.switch_slot(n)
	if why != "":
		Kit.toast(why)
		return
	if get_tree().current_scene != null:
		get_tree().reload_current_scene()
