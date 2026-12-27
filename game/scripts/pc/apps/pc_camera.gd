class_name PcCamera
extends AppWindow
## Camera (1.7, PLAN_1.7.md section 7): pick a topic (today's trending ones
## named), a length (Short, Normal, Long: 1, 2 or 3 rounds of mini-games, a
## different game each round, never the one just played) and Calm, then
## Record. The rounds' scores are averaged (a whole number) and handed to
## Game.record_video, which applies the webcam (Game.cam_quality), so the
## mini-games get no bonus of their own. After Data.VID_QUICK_AFTER
## recordings, Quick record skips the game (Game.quick_record_score).
##
## Leaving a take part-way (close, Back, Esc): once a round has finished,
## the take is kept with the rounds not played scored 0 ("a missed round still
## makes a video, just a weaker one"), so a bad round can't be thrown away
## and played again. Leaving before the first round ends (1.8: its play too,
## not only its 3-2-1) records nothing, never a 0-score video, and the next
## take starts with that same game (no picking your favourite). A minimised
## window pauses the game.
##
## 1.8 (PLAN_1.8.md part 3): after a strong take (KEEP_MIN or more) the
## result offers Keep this style: the next take opens with the game you did
## best in, once. The result names the take ("Great take. Edit it in Video
## Editor.").
## 1.13: the lines you rarely need (rounds a length plays, the webcam, how far
## off Quick record is) sit under Details; Long's extra pay and a near Quick
## record still show.

static var last_game := ""            # never the same game twice in a row, across takes
static var held_first := ""           # the game of a take left in its first 3-2-1: the next take plays it
static var keep_first := ""           # Keep this style: the next take opens with this game (once)
static var _rng := RandomNumberGenerator.new()
static var _rng_ready := false

var topic := ""
var length := 1
var calm := false

var storage_l: Label
var block_l: Label
var bar: PanelContainer               # Record's bar, held at the window's foot (never scrolled away)
var _bar_fade: Control = null         # a phone: the soft edge over the scroll's foot
var topic_btns := {}                  # topic id -> TopicBtn
var trend_l: Label
var len_seg: Segmented
var len_l: Label
var calm_sw: Switch
var cam_l: Label
var more: VBoxContainer               # under Details
var more_b: Button
var far_l: Label                      # Details: Quick record while it is far off
var _open := false
var rec_b: Button
var quick_b: Button
var quick_l: Label
var tip_l: Label
var result_box: Control
var result_l: Label
var result_sub: Label
var retry_b: Button
var edit_b: Button                    # 1.9.2: Edit now, on the take's card (one path: Record, Edit, Upload)
var fix_b: Button                     # 1.9.2: storage full: one tap edits the oldest or opens VidTube
var keep_b: Button
var _best_game := ""                  # the game of this take's best round (Keep this style)
var _played: Array = []               # this take's games, in order
var _last_rec := -1                   # the recording the result card is about
var _last_score := -1   # its score, for the card
var _last_low := false
const LOW_TAKE := 15                  # a take under this: offer Try again, never "edit it"
const KEEP_MIN := 80                  # a take this good offers Keep this style

# A take in progress.
var taking := false
var take_calm := false   # this take is on Calm (the switch as Record was tapped)
var rounds := 0
var scores: Array = []
var game: MiniGame = null
var stage: VBoxContainer = null
var round_l: Label = null


func _init() -> void:
	super()
	pref_size = Vector2(480, 640)
	if not _rng_ready:
		_rng.randomize()
		_rng_ready = true


func build_app() -> void:
	topic = String(Game.ui.get("cam_topic", ""))
	if topic not in Data.VID_TOPICS:
		var tr: Array = Game.trending_topics()
		topic = String(tr[0]) if not tr.is_empty() else String(Data.VID_TOPICS[0])
	length = clampi(int(Game.ui.get("cam_len", 1)), 1, 3)
	calm = bool(Game.ui.get("cam_calm", false))
	# Topic.
	content.add_child(VidKit.caption("Topic"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	content.add_child(grid)
	for t in Data.VID_TOPICS:
		var id := String(t)
		var b := TopicBtn.new(Game.topic_name(id))
		b.name = "Topic_" + id
		b.pressed.connect(func():
			Kit.tick()
			pick_topic(id))
		grid.add_child(b)
		topic_btns[id] = b
	trend_l = AppWindow.line("", UI.sub(), Kit.fs_caption())
	content.add_child(trend_l)
	# Length.
	content.add_child(VidKit.caption("Length"))
	var names: Array = []
	for lv in Data.VID_LENGTHS:
		names.append(String(lv["name"]))
	len_seg = Segmented.new(names)
	len_seg.name = "Length"
	len_seg.select(length - 1)
	len_seg.changed.connect(func(i: int):
		Kit.tick()
		length = i + 1
		Game.ui["cam_len"] = length
		refresh_app())
	content.add_child(len_seg)
	len_l = AppWindow.line("", UI.sub(), Kit.fs_caption())
	content.add_child(len_l)
	# Calm.
	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 10)
	content.add_child(crow)
	var cw := VBoxContainer.new()
	cw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cw.add_theme_constant_override("separation", 0)
	cw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	crow.add_child(cw)
	cw.add_child(UI.label("Calm", Kit.fs_body(), UI.TEXT, true))
	cw.add_child(AppWindow.line(calm_text(), UI.sub(), Kit.fs_caption()))
	calm_sw = Switch.new(calm)
	calm_sw.name = "Calm"
	calm_sw.toggled_on.connect(func(on: bool):
		calm = on
		Game.ui["cam_calm"] = on)
	crow.add_child(calm_sw)
	# A tip before the first take (none recorded yet).
	tip_l = AppWindow.line("", UI.TEXT, Kit.fs_caption())
	tip_l.name = "FirstTip"
	content.add_child(tip_l)
	# The last take.
	var rc := VidKit.card()
	result_box = VidKit.wrap(rc)
	result_box.visible = false
	content.add_child(result_box)
	result_l = AppWindow.line("", UI.TEXT, Kit.fs_body())
	result_l.add_theme_font_override("font", UI.SEMI)
	rc.add_child(result_l)
	result_sub = AppWindow.line("", UI.sub(), Kit.fs_caption())
	rc.add_child(result_sub)
	edit_b = VidKit.act_btn("Edit now", true)
	edit_b.name = "EditNow"
	edit_b.visible = false
	edit_b.pressed.connect(_edit_now)
	rc.add_child(edit_b)
	retry_b = VidKit.act_btn("Try again")
	retry_b.name = "TryAgain"
	retry_b.visible = false
	retry_b.pressed.connect(_try_again)
	rc.add_child(retry_b)
	keep_b = VidKit.act_btn("Keep this style")
	keep_b.name = "KeepStyle"
	keep_b.visible = false
	if not Kit.desktop:
		keep_b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # "Next take: Cut on the beat" at Extra text pushed the page wider than its window
	keep_b.pressed.connect(_keep_style)
	rc.add_child(keep_b)
	quick_l = AppWindow.line("", UI.sub(), Kit.fs_caption())
	content.add_child(quick_l)
	more_b = VidKit.details_btn("CameraDetails")
	more_b.pressed.connect(func():
		Kit.tick()
		_open = not _open
		refresh_app()
		if _open:
			await get_tree().process_frame   # laid out: bring what opened into view
			await get_tree().process_frame
			if is_instance_valid(more) and more.is_visible_in_tree():
				scroll.ensure_control_visible(more))
	content.add_child(more_b)
	more = VBoxContainer.new()
	more.name = "CameraMore"
	more.add_theme_constant_override("separation", 6)
	content.add_child(more)
	more.add_child(AppWindow.line(rounds_text(), UI.sub(), Kit.fs_caption()))
	far_l = AppWindow.line("", UI.sub(), Kit.fs_caption())
	more.add_child(far_l)
	cam_l = AppWindow.line("", UI.sub(), Kit.fs_caption())
	more.add_child(cam_l)
	_build_bar()


func _build_bar() -> void:
	## Record at the window's foot, always in view: what stops it (or the
	## storage) on one line, then Record, and Quick record beside it once it
	## opens. The scroll above ends where the bar starts.
	bar = PanelContainer.new()
	bar.name = "RecordBar"
	var sb := UI.box(PcLook.WELL, 0, AppWindow.pad(), 10)
	sb.border_width_top = 1
	sb.border_color = UI.DIM
	if not Kit.desktop:
		sb.content_margin_bottom = PcWindow.Fade.H   # clear of the window's soft foot
	bar.add_theme_stylebox_override("panel", sb)
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	add_child(bar)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	bar.add_child(col)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	col.add_child(line)
	storage_l = UI.label("", Kit.fs_caption(), UI.sub())
	storage_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(storage_l)
	block_l = UI.label("", Kit.fs_caption(), UI.TEXT, true)
	block_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	block_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	block_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	block_l.visible = false
	line.add_child(block_l)
	fix_b = VidKit.act_btn("Edit oldest")
	fix_b.name = "StorageFix"
	fix_b.visible = false
	fix_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fix_b.pressed.connect(_storage_fix)
	line.add_child(fix_b)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	col.add_child(row)
	rec_b = VidKit.act_btn("Record", true)
	rec_b.name = "Record"
	rec_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rec_b.pressed.connect(_record)
	row.add_child(rec_b)
	quick_b = VidKit.act_btn("Quick record")
	quick_b.name = "QuickRecord"
	quick_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quick_b.pressed.connect(_quick)
	row.add_child(quick_b)
	if not Kit.desktop:
		# A phone: the list melts into the bar, so more above reads as "scroll".
		_bar_fade = PcWindow.Fade.new()
		_bar_fade.name = "BarFade"
		_bar_fade.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		add_child(_bar_fade)
	bar.resized.connect(_fit_bar)
	bar.minimum_size_changed.connect(_fit_bar)
	resized.connect(_fit_bar)
	_fit_bar.call_deferred()


const LOW_LIST := 190.0   # the least height for the choices above a pinned Record


func _place_bar(low: bool) -> void:
	var to: Control = content if low else self
	if bar == null or bar.get_parent() == to:
		return
	bar.reparent(to, false)
	if low:
		content.move_child(bar, calm_sw.get_parent().get_index() + 1)
	else:
		bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_fit_bar()


func _fit_bar() -> void:
	## The bar's height off the bottom of the scroll, so nothing hides under it.
	if bar == null or scroll == null:
		return
	var h := bar.get_combined_minimum_size().y
	# A split screen: the pinned bar left no room to pick a topic, so Record
	# scrolls with the list there.
	var low := not Kit.desktop and size.y > 0.0 and size.y - h < LOW_LIST
	if low != (bar.get_parent() == content):
		_place_bar.call_deferred(low)
		return
	if low:
		scroll.offset_bottom = 0.0
		_bar_fade.visible = false
		return
	bar.offset_top = -h
	bar.offset_bottom = 0.0
	scroll.offset_bottom = -h if bar.visible else 0.0
	if _bar_fade != null:
		_bar_fade.offset_bottom = scroll.offset_bottom
		_bar_fade.offset_top = scroll.offset_bottom - PcWindow.Fade.H
		_bar_fade.visible = scroll.visible


static func rounds_text() -> String:
	## "Mini-games a take: Short 1, Normal 2, Long 3."
	return "Mini-games a take: %s." % ", ".join(Data.VID_LENGTHS.map(func(l): return "%s %d" % [String(l["name"]), int(l["rounds"])]))


const QUICK_NEAR := 3   # Quick record's countdown shows from this many recordings to go


static func calm_text() -> String:
	## The Calm switch's line: what it does and what it costs (Data's share).
	return "Slower games. Counts %d%% of the score." % int(round(Data.VID_CALM_SHARE * 100.0))


const FIRST_TIP := "First take? Calm slows the games down."


static func first_take() -> bool:
	## No mini-game take recorded yet (the count Quick record waits on).
	return Game.quick_record_left() >= Data.VID_QUICK_AFTER


## A topic: a quiet outlined choice, so Record stays the one filled shape
## (DESIGN.md). The chosen one has a raised fill and a bright edge, and its
## words in semibold (more than colour says which it is).
class TopicBtn:
	extends Button
	var down := false

	func _init(t: String) -> void:
		text = t
		focus_mode = Control.FOCUS_NONE
		autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # two even columns: a long name ("Tech reviews") takes a second line, never "..."
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		custom_minimum_size = Vector2(0, 36 if Kit.desktop else 48)
		add_theme_font_size_override("font_size", Kit.fs_secondary())
		_paint()

	func set_down(on: bool) -> void:
		if on != down:
			down = on
			_paint()

	func _paint() -> void:
		var r := 6 if Kit.desktop else 12
		if down:
			UI.paint(self, UI.RAISED, UI.TEXT, r, UI.TEXT)
		else:
			UI.paint_outline(self, UI.TEXT, r)
		add_theme_font_override("font", UI.SEMI if down else UI.REG)


func pick_topic(id: String) -> void:
	topic = id
	Game.ui["cam_topic"] = id
	refresh_app()


func rounds_for(len_i: int) -> int:
	return int(Data.VID_LENGTHS[clampi(len_i, 1, 3) - 1]["rounds"])


func refresh_app() -> void:
	if storage_l == null:
		return
	storage_l.text = "Storage: %d of %d used" % [Game.rec_used(), Game.rec_slots()]
	var why := Game.record_block_reason()
	block_l.text = why + "." if why != "" and not why.ends_with(".") else why
	block_l.visible = why != ""
	storage_l.visible = not why.begins_with("Storage")   # "Storage full" says it already
	_paint_rec(rec_b, why == "", true)
	var fix := storage_fix()
	fix_b.visible = fix != ""
	if fix != "":
		fix_b.text = "Edit oldest" if fix == "edit" else "Upload one"
	for id in topic_btns:
		(topic_btns[id] as TopicBtn).set_down(id == topic)
	var tr: Array = Game.trending_topics()
	var tn: Array = tr.map(func(t): return Game.topic_name(String(t)))
	var tf := "Trending today: %s (more views)." if Kit.desktop else "Trending: %s (more views)."   # a phone: one line
	trend_l.text = tf % (" and " if Kit.desktop else ", ").join(tn) if not tn.is_empty() else ""
	var n := rounds_for(length)
	len_l.text = "%d round%s of mini-games%s" % [n, "" if n == 1 else "s", ", more pay a view" if length == 3 else ""]
	len_l.visible = length == 3   # only Long has more to say (the rest is under Details)
	tip_l.visible = first_take()
	tip_l.text = FIRST_TIP
	var ready := Game.quick_record_ready()
	quick_b.visible = ready
	if ready:
		quick_b.text = "Quick · score %d" % Game.quick_record_score()
		_paint_rec(quick_b, why == "", false)
		quick_l.text = "Quick record: your average less a tenth, no mini-game."
		quick_l.visible = true
	else:
		var left := Game.quick_record_left()
		quick_l.text = "%d more recording%s to unlock Quick record" % [left, "" if left == 1 else "s"]
		quick_l.visible = left <= QUICK_NEAR
		far_l.text = quick_l.text
	far_l.visible = not ready and not quick_l.visible
	more.visible = _open
	more_b.text = "Less" if _open else "Details"
	var cl := Game.part_level("cam")
	cam_l.visible = cl > 0
	cam_l.text = "Webcam level %d: a score of %d records at %d." % [cl, Game.VID_CAM_SHOW, Game.cam_quality(Game.VID_CAM_SHOW)] if cl > 0 else ""
	if result_box.visible and _last_score >= 0:
		_paint_next(_last_score, _last_low)   # the card counts down and offers Edit once the editor is free
	_fit_bar()


static func _paint_rec(b: Button, can: bool, primary: bool) -> void:
	## Blocked: greyed (still tappable, so a tap shakes and says why).
	var r := 8 if Kit.desktop else 26
	b.set_meta("blocked", not can)
	if not can:
		UI.paint_off(b, r)
	elif primary:
		UI.paint(b, UI.TEXT, UI.INK, r)
	else:
		UI.paint_outline(b, UI.TEXT, r)


# ---- a take -----------------------------------------------------------------

func _record() -> void:
	if not BusinessPage.once(self):
		return   # a fast double tap starts one take
	_start_take()


func _try_again() -> void:
	## A very weak take: delete it and record again at once (the delete
	## un-counts it as Video Editor's delete does; the game is a new pick).
	if not BusinessPage.once(self):
		return
	if _last_rec >= 0 and not Game.recording_by_id(_last_rec).is_empty():
		Game.delete_recording(_last_rec)
	_last_rec = -1
	result_box.visible = false
	refresh_app()
	_start_take()


func _start_take() -> void:
	var why := Game.record_block_reason()
	if why != "":
		AppWindow.no(rec_b, why)
		return
	if taking:
		return
	Kit.tick()
	taking = true
	take_calm = calm
	rounds = rounds_for(length)
	scores = []
	_played = []
	_best_game = ""
	_stage_open()
	_next_round()


func _quick() -> void:
	if not BusinessPage.once(self):
		return   # a fast double tap records once
	var why := Game.record_block_reason()
	if why != "":
		AppWindow.no(quick_b, why)
		return
	var s := Game.quick_record_score()
	_best_game = ""   # no game played: nothing to keep
	if Game.quick_record(topic, length):
		Kit.haptic("success")
		_show_result(score_text("Quick record: score %d" % s, s), s)
	else:
		AppWindow.no(quick_b, "Can't record now")
	refresh_app()


func _stage_open() -> void:
	## The game takes the whole window while it plays (not inside the scroll,
	## so a drag never scrolls the page).
	if scroll != null:
		scroll.visible = false
	if bar != null:
		bar.visible = false
	stage = VBoxContainer.new()
	stage.name = "Take"
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.add_theme_constant_override("separation", 0)
	stage.draw.connect(func(): stage.draw_rect(Rect2(Vector2.ZERO, stage.size), UI.BG, true))
	add_child(stage)
	# A phone held sideways leaves the window too short for a game: the take
	# then covers the whole window, title bar too (Back still leaves).
	_frame = null
	_fit_stage()
	var top := MarginContainer.new()
	for k in ["margin_left", "margin_right"]:
		top.add_theme_constant_override(k, AppWindow.pad())
	top.add_theme_constant_override("margin_top", 6)
	top.add_theme_constant_override("margin_bottom", 6)
	stage.add_child(top)
	round_l = UI.label("", Kit.fs_secondary(), UI.sub(), true)
	round_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # wraps, never "..."
	top.add_child(round_l)


const SHORT_H := 380.0   # a window shorter than this: the take covers its title bar
var _frame: Control = null


func _fit_stage() -> void:
	if stage == null:
		return
	var cover := not Kit.desktop and size.y < SHORT_H   # looked at again on every frame: the phone may be turned during a take
	if cover and _frame == null:
		var n := get_parent()
		while n != null and not (n is PcWindow):
			n = n.get_parent()
		if n != null and (n as PcWindow).bare:
			return   # the app has the screen already: over its name the take would run under the cash pill
		_frame = n as Control
		if _frame != null:
			stage.top_level = true
			stage.set_anchors_preset(Control.PRESET_TOP_LEFT)   # placed by hand from here
	elif not cover and _frame != null:
		_frame = null
		stage.top_level = false
		stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _frame == null or not is_instance_valid(_frame):
		return
	var r := _frame.get_global_rect()
	if stage.global_position != r.position or stage.size != r.size:
		stage.global_position = r.position
		stage.size = r.size


func _next_round() -> void:
	var id := MiniGames.pick(_rng, last_game)
	if scores.is_empty() and keep_first != "":
		id = keep_first   # Keep this style, once
	if scores.is_empty() and held_first != "":
		id = held_first   # a take left in its 3-2-1 can't re-roll the game
	if scores.is_empty():
		keep_first = ""
	held_first = ""
	_played.append(id)
	last_game = id
	game = MiniGames.make(id)
	game.size_flags_vertical = Control.SIZE_EXPAND_FILL
	game.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	game.input_hook = Game.note_input
	game.setup(take_calm, 0.0)   # the webcam's bonus is Game.cam_quality's, not the game's
	game.finished.connect(_on_round)
	# Its own size before it lays out (a game laid out at nothing draws
	# negative rects for a frame); the stage's box then fits it exactly.
	game.size = Vector2(maxf(size.x, 320.0), maxf(size.y - 40.0, 300.0))
	stage.add_child(game)
	round_l.text = "Round %d of %d: %s" % [scores.size() + 1, rounds, String(MiniGames.NAMES.get(id, id))]
	game.start()


func _on_round(score: int) -> void:
	var best := -1
	for v in scores:
		best = maxi(best, int(v))
	if counted(score) > best and scores.size() < _played.size():
		_best_game = String(_played[scores.size()])
	scores.append(counted(score))
	if is_instance_valid(game):
		game.queue_free()
	game = null
	if scores.size() < rounds:
		_next_round()
		return
	_end_take()


func counted(score: int) -> int:
	## A round's score as the take counts it: on Calm, Game.calm_score.
	return Game.calm_score(score) if take_calm else clampi(score, 0, 100)


static func take_score(got: Array, of: int) -> int:
	## The take's score: the rounds' average, a whole number (rounds not
	## played count as 0).
	var sum := 0
	for s in got:
		sum += int(s)
	return clampi(roundi(float(sum) / float(maxi(1, of))), 0, 100)


func _end_take() -> void:
	var s := take_score(scores, rounds)
	taking = false
	Game.clear_pending_take()
	if is_instance_valid(stage):
		stage.queue_free()
	stage = null
	if scroll != null:
		scroll.visible = true
	if bar != null:
		bar.visible = true
	if Game.record_video(topic, length, s):   # once-ok: the take's end, not a tap
		Kit.haptic("success")
		_show_result(score_text("Score %d%s" % [s, " on Calm (%d%%)" % int(round(Data.VID_CALM_SHARE * 100.0)) if take_calm else ""], s), s)
	else:
		var why := Game.record_block_reason()
		Kit.toast(why if why != "" else "Can't record now")
	refresh_app()


static func score_text(said: String, s: int) -> String:
	## "Score 88, recorded at 92." The second half only when the webcam lifts it.
	var q := Game.cam_quality(s)
	return said + (", recorded at %d." % q if q != s else ".")


func _show_result(text: String, score: int) -> void:
	## A good take: edit it next. A very weak one (a mashed take): Try again
	## deletes it and records again, and nothing nudges you to edit it.
	_last_rec = int(Game.recordings[-1]["id"]) if not Game.recordings.is_empty() else -1
	var low := score < LOW_TAKE and _last_rec >= 0
	result_l.text = text
	retry_b.visible = low
	_last_score = score
	_last_low = low
	_paint_next(score, low)
	keep_b.visible = score >= KEEP_MIN and _best_game != "" and not low
	keep_b.text = "Keep this style"
	keep_b.disabled = false
	result_box.visible = true
	Motion.pop(result_box, 1.02)
	_scroll_to_result()


func _paint_next(score: int, low: bool) -> void:
	## The take's next step (1.9.2): Edit now when the editor can take it,
	## else why not and when (never a bare "go to another app").
	edit_b.visible = false
	if low:
		result_sub.text = "A weak take. Try again, or keep it."
		return
	var word := MiniGame.word_for(score)
	if not PcApi.installed("editor"):
		result_sub.text = "%s. Get Video Editor in App Installer to edit it." % word
		return
	if Game.recording_by_id(_last_rec).is_empty():
		var v := Game.video_by_id(_last_rec)
		var st := String(v.get("state", ""))
		if st == "editing":
			result_sub.text = "Editing. Ready to upload in %s." % UI.dur(Game.edit_left_s(_last_rec))
		elif st == "edited":
			result_sub.text = "Edited. Upload it in VidTube."
		else:
			result_sub.text = "%s." % word
		return
	var why := Game.edit_block_reason(_last_rec)
	if why == "":
		result_sub.text = "%s. Edit it next: quality %d, ready in %s." % [word, Game.final_quality(int(Game.recording_by_id(_last_rec)["q"])), UI.dur(Game.edit_secs(_last_rec))]
		edit_b.visible = true
	else:
		result_sub.text = "%s. The editor is busy: free in %s." % [word, UI.dur(Game.edit_free_in_s())]


func _edit_now() -> void:
	if not BusinessPage.once(self):
		return   # a fast double tap starts one edit
	var why := Game.edit_block_reason(_last_rec)
	if why != "":
		AppWindow.no(edit_b, why)
		return
	if Game.edit_video(_last_rec):
		Kit.haptic("success")
		edit_b.visible = false
		var v := Game.video_by_id(_last_rec)
		result_sub.text = "Editing. Ready to upload in %s." % UI.dur(Game.edit_left_s(_last_rec)) if not v.is_empty() else "Editing."
		refresh_app()
	else:
		AppWindow.no(edit_b, "Can't edit that now")


func storage_fix() -> String:
	## Storage full: "edit" (the oldest recording can be edited now), "upload"
	## (an edited video waits and VidTube is in) or "" (nothing to do but wait).
	if Game.rec_room() > 0:
		return ""
	if not Game.recordings.is_empty() and Game.edit_block_reason(int(Game.recordings[0]["id"])) == "":
		return "edit"
	if PcApi.installed("tube"):
		for v in Game.videos:
			if String(v["state"]) == "edited":
				return "upload"
	return ""


func _storage_fix() -> void:
	if not BusinessPage.once(self):
		return
	match storage_fix():
		"edit":
			if Game.edit_video(int(Game.recordings[0]["id"])):
				Kit.haptic("success")
				Kit.toast("Editing your oldest recording")
		"upload":
			Kit.tick()
			go_app("tube")
	refresh_app()


func _keep_style() -> void:
	## The next take opens with the game this one went best in (once).
	if _best_game == "":
		return
	Kit.tick()
	keep_first = _best_game
	keep_b.text = "Next take: %s" % String(MiniGames.NAMES.get(_best_game, _best_game))
	keep_b.disabled = true


func _scroll_to_result() -> void:
	## The take's result sits at the foot of the page: scroll it into view
	## (the window is back from the game, laid out a frame or two later).
	if scroll == null or not is_inside_tree():
		return
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(self) and is_instance_valid(result_box) and result_box.is_visible_in_tree():
		scroll.ensure_control_visible(result_box)
		if not Kit.desktop:
			# A phone: the result and its button sit last, so show the very foot
			# (ensure_control_visible can stop a few units short of the bar).
			await get_tree().process_frame
			if is_instance_valid(self) and scroll != null:
				var vb := scroll.get_v_scroll_bar()
				scroll.scroll_vertical = int(vb.max_value - vb.page)


func _process(_d: float) -> void:
	_fit_stage()
	_keep_take()
	# A minimised window pauses the round (its own clock stops).
	if game != null and is_instance_valid(game):
		game.manual = not is_visible_in_tree()


func _take_now() -> Array:
	## [begun, score so far] of the take under way (see the header).
	var got := scores.duplicate()
	# 1.8 (pt6 2): begun once a round has finished (its card showing): a take
	# left before that saves nothing (never a 0-score recording), and the next
	# take plays the same game again (held_first), so leaving can't re-roll it.
	var begun := not scores.is_empty() or (game != null and is_instance_valid(game) and game.state >= MiniGame.RESULT)
	if game != null and is_instance_valid(game) and game.state >= MiniGame.RESULT:
		got.append(counted(game.score))   # its card was showing: the round was played
	return [begun, take_score(got, rounds)]


func _enter_tree() -> void:
	if not Game.leaving.is_connected(_keep_take):
		Game.leaving.connect(_keep_take)   # a quit between two frames still keeps the take
		Game.game_reset.connect(_drop_take)


func _drop_take() -> void:
	## The game under this window changed (another slot, a reset). On a
	## computer the window stays open: its take was kept with the game it
	## belongs to, so going on with it here made a second video of one take.
	## (A restored code of this game: the take joins it as the window closes.)
	if taking and _kept_at == Engine.get_process_frames():
		taking = false
		if is_instance_valid(stage):
			stage.queue_free()
		stage = null
		if scroll != null:
			scroll.visible = true
		if bar != null:
			bar.visible = true
	_last_rec = -1   # numbers start again in every game: Try again deleted the other game's video
	result_box.visible = false
	refresh_app()


var _kept_at := -1   # the frame _keep_take last ran for a game being left


func _keep_take() -> void:
	## E3: the take so far waits in Game (every save writes it), so quitting
	## the game mid-take keeps it like leaving the window does.
	if not taking:
		return
	_kept_at = Engine.get_process_frames()
	var now: Array = _take_now()
	if not bool(now[0]):
		return
	var tk: Dictionary = Game.pending_take()
	if tk.is_empty() or int(tk["score"]) != int(now[1]) or String(tk["topic"]) != topic:
		Game.set_pending_take(topic, length, int(now[1]))


func _exit_tree() -> void:
	## Left part-way: keep what was played (see the header).
	if not taking or Kit.moving_pages:
		return
	taking = false
	Game.clear_pending_take()
	var now: Array = _take_now()   # the same rule as the take kept for a quit
	if not bool(now[0]) and is_instance_valid(game):
		held_first = game.id
	if bool(now[0]) and Game.record_block_reason() == "":
		Game.record_video(topic, length, int(now[1]))   # once-ok: leaving part-way, not a tap
