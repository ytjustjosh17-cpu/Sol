class_name PcEditor
extends AppWindow
## Video Editor (1.7, PLAN_1.7.md section 8): your editing skill (level, a
## bar to the next, the next effect), the edits running (a timeline filling
## with clips and the time left, polled while the window is open), the
## recordings waiting (what an edit makes of each, Game.final_quality, how
## long it takes, Edit and Delete with a confirm) and the videos ready for
## VidTube. Every number is read from Game.
##
## Lists are rebuilt only when what is in them changes (an id or a state);
## a poll just moves bars and times, so a row never vanishes under a finger.

var skill_l: Label
var skill_bar: VidKit.Bar
var next_l: Label
var fx_l: Label
var slots_l: Label
var editing_cap: Label
var editing_box: VBoxContainer
var recs_cap: Label
var recs_box: VBoxContainer
var ready_cap: Label
var ready_box: VBoxContainer
var empty_l: Label
var _sig := ""
var _edit_rows := {}    # video id -> {bar, left}
var _rec_btns := {}     # recording id -> {edit, del, sub}


func _init() -> void:
	super()
	pref_size = Vector2(480, 600)


func build_app() -> void:
	# Skill.
	var sc := VidKit.card()
	content.add_child(VidKit.wrap(sc))
	var head := HBoxContainer.new()
	sc.add_child(head)
	var t := UI.label("Editing skill", Kit.fs_body(), UI.TEXT, true)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	skill_l = UI.label("", Kit.fs_secondary(), UI.TEXT, true)
	skill_l.name = "SkillLevel"
	head.add_child(skill_l)
	skill_bar = VidKit.Bar.new()
	skill_bar.name = "SkillBar"
	sc.add_child(skill_bar)
	next_l = AppWindow.line("", UI.sub(), Kit.fs_caption())
	sc.add_child(next_l)
	fx_l = AppWindow.line("", UI.sub(), Kit.fs_caption())
	sc.add_child(fx_l)
	slots_l = AppWindow.line("", UI.sub())
	content.add_child(slots_l)
	editing_cap = VidKit.caption("Editing")
	content.add_child(editing_cap)
	editing_box = _list()
	recs_cap = VidKit.caption("Recordings")
	content.add_child(recs_cap)
	recs_box = _list()
	ready_cap = VidKit.caption("Ready to upload")
	content.add_child(ready_cap)
	ready_box = _list()
	empty_l = AppWindow.line("No recordings yet. Record one in Camera.", UI.sub())
	content.add_child(empty_l)


func _list() -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", 8)
	content.add_child(b)
	return b


func _signature() -> String:
	var s := ""
	for r in Game.recordings:
		s += "r%d," % int(r["id"])
	for v in Game.videos:
		var st := String(v["state"])
		if st == "editing" or st == "edited":
			s += "%s%d," % [st, int(v["id"])]
	return s


func refresh_app() -> void:
	if skill_l == null:
		return
	var lv := Game.skill_level()
	skill_l.text = "Level %d of %d" % [lv, Data.VID_SKILL_MAX]
	skill_bar.set_p(Game.skill_progress())
	var nx: Dictionary = Game.next_effect()
	if nx.is_empty():
		next_l.text = "Every effect unlocked."
	else:
		next_l.text = "Next effect: %s at level %d (+%d quality)" % [String(nx["name"]), int(nx["level"]), int(nx["pts"])]
	var fx: Array = Game.skill_effects().map(func(e): return String(e["name"]))
	fx_l.text = "Effects: %s" % ", ".join(fx)
	fx_l.visible = not fx.is_empty()
	var n := Game.editing_count()
	var cap := Game.edit_slots()
	slots_l.text = "Editing %d of %d.%s" % [n, cap, " More memory edits more." if cap < 3 else ""]
	var sig := _signature()
	if sig != _sig:
		_sig = sig
		_rebuild()
	_tick()


func _rebuild() -> void:
	for box in [editing_box, recs_box, ready_box]:
		for c in (box as Node).get_children():
			c.queue_free()
	_edit_rows.clear()
	_rec_btns.clear()
	var editing: Array = []
	var ready: Array = []
	for v in Game.videos:
		match String(v["state"]):
			"editing":
				editing.append(v)
			"edited":
				ready.append(v)
	for v in editing:
		editing_box.add_child(_edit_row(v))
	for r in Game.recordings:
		recs_box.add_child(_rec_row(r))
	for v in ready:
		ready_box.add_child(_ready_row(v))
	editing_cap.visible = not editing.is_empty()
	editing_box.visible = not editing.is_empty()
	recs_cap.visible = not Game.recordings.is_empty()
	recs_box.visible = not Game.recordings.is_empty()
	ready_cap.visible = not ready.is_empty()
	ready_box.visible = not ready.is_empty()
	empty_l.visible = Game.recordings.is_empty() and editing.is_empty() and ready.is_empty()


static func what(topic: String, len_i: int) -> String:
	return "%s, %s" % [Game.topic_name(topic), String(Data.VID_LENGTHS[clampi(len_i, 1, 3) - 1]["name"])]


func _edit_row(v: Dictionary) -> Control:
	var id := int(v["id"])
	var col := VBoxContainer.new()
	col.name = "Editing_%d" % id
	col.add_theme_constant_override("separation", 4)
	var h := HBoxContainer.new()
	col.add_child(h)
	var nm := UI.label(what(String(v["topic"]), int(v["len"])), Kit.fs_body(), UI.TEXT, true)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h.add_child(nm)
	var left := UI.label("", Kit.fs_secondary(), UI.sub())
	left.name = "Left"
	h.add_child(left)
	var bar := VidKit.Bar.new(true)
	bar.name = "Timeline"
	col.add_child(bar)
	col.add_child(AppWindow.line("Quality %d when done" % int(v["q"]), UI.sub(), Kit.fs_caption()))
	_edit_rows[id] = {"bar": bar, "left": left}
	return col


func _rec_row(r: Dictionary) -> Control:
	var id := int(r["id"])
	var h := HBoxContainer.new()
	h.name = "Rec_%d" % id
	h.add_theme_constant_override("separation", 8)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_theme_constant_override("separation", 0)
	h.add_child(words)
	var nm := UI.label(what(String(r["topic"]), int(r["len"])), Kit.fs_body(), UI.TEXT, true)
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(nm)
	var sub := AppWindow.line("", UI.sub(), Kit.fs_caption())
	sub.name = "Gives"
	words.add_child(sub)
	var ed := VidKit.act_btn("Edit")
	ed.name = "Edit"
	ed.custom_minimum_size.x = 72.0 if Kit.desktop else 84.0
	ed.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ed.pressed.connect(func(): _edit(id, ed))
	h.add_child(ed)
	var del := IconButton.new("trash", 32.0 if Kit.desktop else 48.0)
	del.name = "Delete"
	del.tooltip_text = "Delete this recording"
	del.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	del.pressed.connect(func(): _ask_delete(id))
	h.add_child(del)
	_rec_btns[id] = {"edit": ed, "del": del, "sub": sub}
	return h


func _ready_row(v: Dictionary) -> Control:
	## An edited video: Upload opens VidTube with it chosen (1.9.2: one path).
	var id := int(v["id"])
	var h := HBoxContainer.new()
	h.name = "Ready_%d" % id
	h.add_theme_constant_override("separation", 8)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	col.add_theme_constant_override("separation", 0)
	h.add_child(col)
	col.add_child(UI.label(what(String(v["topic"]), int(v["len"])), Kit.fs_body(), UI.TEXT, true))
	var has_tube := PcApi.installed("tube")
	col.add_child(AppWindow.line(("Quality %d" % int(v["q"])) if has_tube else "Quality %d. Get %s to upload it." % [int(v["q"]), Data.TUBE_NAME], UI.sub(), Kit.fs_caption()))
	if has_tube:
		var up := VidKit.act_btn("Upload", true)
		up.name = "Upload"
		up.custom_minimum_size.x = 84.0 if Kit.desktop else 96.0
		up.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		up.pressed.connect(func():
			if not BusinessPage.once(self):
				return
			Kit.tick()
			PcTube.want = id
			go_app("tube"))
		h.add_child(up)
	return h


static func gives_text(r: Dictionary) -> String:
	## A recording's line: its quality now, what an edit makes of it, how long.
	return "Quality %d → %d · %s" % [int(r["q"]), Game.final_quality(int(r["q"])), UI.dur(Game.edit_secs(int(r["id"])))]


func _tick_bars() -> void:
	for id in _edit_rows:
		var row: Dictionary = _edit_rows[id]
		var p := Game.edit_progress(int(id))
		(row["bar"] as VidKit.Bar).set_p(maxf(0.0, p))
		(row["left"] as Label).text = UI.dur(Game.edit_left_s(int(id))) + " left"


func _tick() -> void:
	## Bars, times and the per-recording lines (skill and parts move them).
	_tick_bars()
	for id in _rec_btns:
		var r := Game.recording_by_id(int(id))
		if r.is_empty():
			continue
		(_rec_btns[id]["sub"] as Label).text = gives_text(r)


func _process(_d: float) -> void:
	# The timelines move every frame; the rest at the window's refresh rate.
	if not _edit_rows.is_empty() and is_visible_in_tree():
		_tick_bars()


func _edit(id: int, b: Button) -> void:
	if not BusinessPage.once(self):
		return   # the list is rebuilt after an edit: a second tap lands on the next row
	var why := Game.edit_block_reason(id)
	if why != "":
		AppWindow.no(b, why)
		return
	if Game.edit_video(id):
		Kit.haptic("success")
		refresh_app()
	else:
		AppWindow.no(b, "Can't edit that now")


func _ask_delete(id: int) -> void:
	var r := Game.recording_by_id(id)
	if r.is_empty():
		return
	Kit.sheet("Delete this recording?", "%s, quality %d. It can't come back." % [what(String(r["topic"]), int(r["len"])), int(r["q"])], [
		{"text": "Delete", "style": "secondary", "call": func():
			if Game.delete_recording(id):
				Kit.haptic("light")
			else:
				Kit.toast("Your editor took that one. Nothing was deleted.")   # r12: while this was open
			refresh_app()},
		{"text": "Keep", "style": "plain", "default": true},   # r6: Enter never deletes
	])
