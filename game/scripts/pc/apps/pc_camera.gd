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
## Leaving a take part-way (close, Back, Esc): once a round has begun, the
## take is kept with the rounds not played scored 0 ("a missed round still
## makes a video, just a weaker one"), so a bad round can't be thrown away
## and played again. Leaving during the first 3-2-1 records nothing, and the
## next take starts with that same game (no picking your favourite). A
## minimised window pauses the game.

static var last_game := ""            # never the same game twice in a row, across takes
static var held_first := ""           # the game of a take left in its first 3-2-1: the next take plays it
static var _rng := RandomNumberGenerator.new()
static var _rng_ready := false

var topic := ""
var length := 1
var calm := false

var storage_l: Label
var block_l: Label
var topic_btns := {}                  # topic id -> BevelButton
var trend_l: Label
var len_seg: Segmented
var len_l: Label
var calm_sw: Switch
var cam_l: Label
var rec_b: Button
var quick_b: Button
var quick_l: Label
var tip_l: Label
var result_box: Control
var result_l: Label

# A take in progress.
var taking := false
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
	storage_l = AppWindow.line("", UI.sub())
	content.add_child(storage_l)
	block_l = AppWindow.line("", UI.TEXT)
	block_l.visible = false
	content.add_child(block_l)
	# Topic.
	content.add_child(VidKit.caption("Topic"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	content.add_child(grid)
	for t in Data.VID_TOPICS:
		var id := String(t)
		var b := PcLook.BevelButton.new(Game.topic_name(id))
		b.name = "Topic_" + id
		b.custom_minimum_size = Vector2(0, 40 if Kit.desktop else 48)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true   # two even columns (the words shorten with "..." if they must)
		b.pressed.connect(func():
			Kit.tick()
			pick_topic(id))
		grid.add_child(b)
		topic_btns[id] = b
	grid.resized.connect(func(): _radios(grid.size.x / 2.0 >= RADIO_W))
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
	cw.add_child(AppWindow.line("Slower games, wider windows", UI.sub(), Kit.fs_caption()))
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
	# Record, and Quick record once it opens.
	rec_b = VidKit.act_btn("Record", true)
	rec_b.name = "Record"
	rec_b.pressed.connect(_record)
	content.add_child(rec_b)
	quick_b = VidKit.act_btn("Quick record")
	quick_b.name = "QuickRecord"
	quick_b.pressed.connect(_quick)
	content.add_child(quick_b)
	quick_l = AppWindow.line("", UI.sub(), Kit.fs_caption())
	quick_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(quick_l)
	cam_l = AppWindow.line("", UI.sub(), Kit.fs_caption())
	content.add_child(cam_l)
	# The last take.
	var rc := VidKit.card()
	result_box = VidKit.wrap(rc)
	result_box.visible = false
	content.add_child(result_box)
	result_l = AppWindow.line("", UI.TEXT)
	rc.add_child(result_l)
	rc.add_child(AppWindow.line("Edit it in Video Editor.", UI.sub(), Kit.fs_caption()))


const FIRST_TIP := "First take? Each game shows how to play before its 3-2-1. Calm makes the games slower and the green wider."


static func first_take() -> bool:
	## No mini-game take recorded yet (the count Quick record waits on).
	return Game.quick_record_left() >= Data.VID_QUICK_AFTER


const RADIO_W := 150.0   # a topic button this wide has room for its radio dot


func _radios(on: bool) -> void:
	## An old-style radio dot before each topic, the chosen one filled, where
	## the buttons have room for it (a narrow phone shows the pressed-in
	## button alone, so no name is cut short).
	for id in topic_btns:
		var b: PcLook.BevelButton = topic_btns[id]
		if on == b.lead.is_valid():
			continue
		if on:
			var tid := String(id)
			b.set_lead(func(ci: CanvasItem, r: Rect2):
				var c := r.get_center()
				var rad := minf(r.size.x, r.size.y) * 0.36
				ci.draw_circle(c, rad + 1.5, PcLook.DARK)
				ci.draw_circle(c, rad, UI.TEXT)
				if topic == tid:
					ci.draw_circle(c, rad * 0.5, UI.INK), 34.0)
		else:
			b.lead = Callable()
			b.alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.queue_redraw()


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
	for id in topic_btns:
		(topic_btns[id] as PcLook.BevelButton).set_down(id == topic)
	var tr: Array = Game.trending_topics()
	var tn: Array = tr.map(func(t): return Game.topic_name(String(t)))
	trend_l.text = "Trending today: %s. A trending topic gets more views." % " and ".join(tn) if not tn.is_empty() else ""
	var n := rounds_for(length)
	len_l.text = "%d round%s of mini-games%s" % [n, "" if n == 1 else "s", ". Long videos pay more a view." if length == 3 else ""]
	tip_l.visible = first_take()
	tip_l.text = FIRST_TIP
	var ready := Game.quick_record_ready()
	quick_b.visible = ready
	if ready:
		quick_b.text = "Quick record · score %d" % Game.quick_record_score()
		quick_l.text = "Your average less a tenth, no mini-game"
	else:
		var left := Game.quick_record_left()
		quick_l.text = "%d more recording%s to unlock Quick record" % [left, "" if left == 1 else "s"]
	var cl := Game.part_level("cam")
	if cl > 0:
		cam_l.text = "Webcam and mic, level %d: a score of %d records at %d." % [cl, Game.VID_CAM_SHOW, Game.cam_quality(Game.VID_CAM_SHOW)]
	else:
		cam_l.text = "A better webcam and mic (My Computer) raise every score."


# ---- a take -----------------------------------------------------------------

func _record() -> void:
	if not BusinessPage.once(self):
		return   # a fast double tap starts one take
	var why := Game.record_block_reason()
	if why != "":
		AppWindow.no(rec_b, why)
		return
	if taking:
		return
	Kit.tick()
	taking = true
	rounds = rounds_for(length)
	scores = []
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
	if Game.quick_record(topic, length):
		Kit.haptic("success")
		_show_result("Quick record: score %d, recorded at %d." % [s, Game.cam_quality(s)])
	else:
		AppWindow.no(quick_b, "Can't record now")
	refresh_app()


func _stage_open() -> void:
	## The game takes the whole window while it plays (not inside the scroll,
	## so a drag never scrolls the page).
	if scroll != null:
		scroll.visible = false
	stage = VBoxContainer.new()
	stage.name = "Take"
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.add_theme_constant_override("separation", 0)
	stage.draw.connect(func(): stage.draw_rect(Rect2(Vector2.ZERO, stage.size), UI.BG, true))
	add_child(stage)
	# A phone held sideways leaves the window too short for a game: the take
	# then covers the whole window, title bar too (Back still leaves).
	_frame = null
	if not Kit.desktop and size.y < SHORT_H:
		var n := get_parent()
		while n != null and not (n is PcWindow):
			n = n.get_parent()
		_frame = n as Control
		if _frame != null:
			stage.top_level = true
			stage.set_anchors_preset(Control.PRESET_TOP_LEFT)   # placed by hand from here
			_fit_stage()
	var top := MarginContainer.new()
	for k in ["margin_left", "margin_right"]:
		top.add_theme_constant_override(k, AppWindow.pad())
	top.add_theme_constant_override("margin_top", 6)
	top.add_theme_constant_override("margin_bottom", 6)
	stage.add_child(top)
	round_l = UI.label("", Kit.fs_secondary(), UI.sub(), true)
	round_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	top.add_child(round_l)


const SHORT_H := 380.0   # a window shorter than this: the take covers its title bar
var _frame: Control = null


func _fit_stage() -> void:
	if stage == null or _frame == null or not is_instance_valid(_frame):
		return
	var r := _frame.get_global_rect()
	if stage.global_position != r.position or stage.size != r.size:
		stage.global_position = r.position
		stage.size = r.size


func _next_round() -> void:
	var id := MiniGames.pick(_rng, last_game)
	if scores.is_empty() and held_first != "":
		id = held_first   # a take left in its 3-2-1 can't re-roll the game
	held_first = ""
	last_game = id
	game = MiniGames.make(id)
	game.size_flags_vertical = Control.SIZE_EXPAND_FILL
	game.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	game.input_hook = Game.note_input
	game.setup(calm, 0.0)   # the webcam's bonus is Game.cam_quality's, not the game's
	game.finished.connect(_on_round)
	# Its own size before it lays out (a game laid out at nothing draws
	# negative rects for a frame); the stage's box then fits it exactly.
	game.size = Vector2(maxf(size.x, 320.0), maxf(size.y - 40.0, 300.0))
	stage.add_child(game)
	round_l.text = "Round %d of %d: %s" % [scores.size() + 1, rounds, String(MiniGames.NAMES.get(id, id))]
	game.start()


func _on_round(score: int) -> void:
	scores.append(clampi(score, 0, 100))
	if is_instance_valid(game):
		game.queue_free()
	game = null
	if scores.size() < rounds:
		_next_round()
		return
	_end_take()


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
	if Game.record_video(topic, length, s):   # once-ok: the take's end, not a tap
		Kit.haptic("success")
		_show_result("Score %d, recorded at %d." % [s, Game.cam_quality(s)])
	else:
		var why := Game.record_block_reason()
		Kit.toast(why if why != "" else "Can't record now")
	refresh_app()


func _show_result(text: String) -> void:
	result_l.text = text
	result_box.visible = true
	Motion.pop(result_box, 1.02)
	_scroll_to_result()


func _scroll_to_result() -> void:
	## The take's result sits at the foot of the page: scroll it into view
	## (the window is back from the game, laid out a frame or two later).
	if scroll == null or not is_inside_tree():
		return
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(self) and is_instance_valid(result_box) and result_box.is_visible_in_tree():
		scroll.ensure_control_visible(result_box)


func _process(_d: float) -> void:
	_fit_stage()
	_keep_take()
	# A minimised window pauses the round (its own clock stops).
	if game != null and is_instance_valid(game):
		game.manual = not is_visible_in_tree()


func _take_now() -> Array:
	## [begun, score so far] of the take under way (see the header).
	var got := scores.duplicate()
	var begun := not scores.is_empty() or (game != null and is_instance_valid(game) and game.state != MiniGame.COUNT and game.state != MiniGame.IDLE)
	if game != null and is_instance_valid(game) and game.state >= MiniGame.RESULT:
		got.append(clampi(game.score, 0, 100))   # its card was showing: the round was played
	return [begun, take_score(got, rounds)]


func _enter_tree() -> void:
	if not Game.leaving.is_connected(_keep_take):
		Game.leaving.connect(_keep_take)   # a quit between two frames still keeps the take


func _keep_take() -> void:
	## E3: the take so far waits in Game (every save writes it), so quitting
	## the game mid-take keeps it like leaving the window does.
	if not taking:
		return
	var now: Array = _take_now()
	if not bool(now[0]):
		return
	var tk: Dictionary = Game.pending_take()
	if tk.is_empty() or int(tk["score"]) != int(now[1]) or String(tk["topic"]) != topic:
		Game.set_pending_take(topic, length, int(now[1]))


func _exit_tree() -> void:
	## Left part-way: keep what was played (see the header).
	if not taking:
		return
	taking = false
	Game.clear_pending_take()
	var now: Array = _take_now()   # the same rule as the take kept for a quit
	if not bool(now[0]) and is_instance_valid(game):
		held_first = game.id
	if bool(now[0]) and Game.record_block_reason() == "":
		Game.record_video(topic, length, int(now[1]))   # once-ok: leaving part-way, not a tap
