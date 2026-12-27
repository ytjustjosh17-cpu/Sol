extends SceneTree
## The video apps on the PC (1.7 step 2): Camera, Video Editor, VidTube and
## Mail, on a phone and on a computer.
##   godot --headless --path game -s res://tests/pc_videos_test.gd             (phone; check_all runs it with touch)
##   godot --headless --path game -s res://tests/pc_videos_test.gd -- --desktop (computer)
## Every number a window shows is compared with the game's: storage, Quick
## record, what a score records at, what an edit gives, the upload preview
## against what the upload fixes, views, sponsor pay, Stats. The main buttons
## (a topic, Record, Edit, Delete, a title, a thumbnail, Upload, Accept,
## Decline) are pressed for real, with a finger's wobble on a phone. A take
## plays a different mini-game each round, its average is recorded, and
## leaving part-way keeps the rounds played (the rest score 0; 1.8: none
## finished, nothing kept). Every button
## fits: 48 units on a phone, inside the window.
## Scripts are loaded by path: a class name here would compile before the
## autoloads exist.

const MIN_TAP := 48.0
const MIN_CLICK := 28.0

var fails := 0
var main
var g
var kit
var desk := false
var page   # the desktop page
var shell


func _initialize() -> void:
	create_timer(300.0).timeout.connect(func():
		print("FAIL  timed out")
		print("Failures: ", fails + 1)
		quit(1))
	_run.call_deferred()


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _settle(t := 0.05) -> void:
	await create_timer(t).timeout
	await process_frame


func _mouse(pos: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = pos
	e.global_position = pos
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(e, true)


func _move(pos: Vector2, rel: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.relative = rel
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(e, true)


func _click(c: Control) -> void:
	## A real press and release on the control's middle, with a few pixels
	## of finger wobble on a phone. Scrolls it into view first.
	await _into_view(c)
	var p := c.get_global_rect().get_center()
	_mouse(p, true)
	await process_frame
	if not desk:
		for d in [Vector2(2, 1), Vector2(3, 3)]:
			_move(p + d, Vector2(1, 1))
			await process_frame
		p += Vector2(3, 3)
	_mouse(p, false)
	await _settle(0.1)


func _into_view(c: Control) -> void:
	var n := c.get_parent()
	while n != null and not (n is ScrollContainer):
		n = n.get_parent()
	if n != null:
		(n as ScrollContainer).ensure_control_visible(c)
		await _settle(0.05)


func _push(p: Control) -> void:
	main.set("_last_push_ms", -100000)   # pushes in a test come faster than a thumb
	main.push(p)
	await _settle(0.5)


func _top():
	return main._stack[-1] if not main._stack.is_empty() else null


func _buttons_ok(where: String, n: Node, area: Rect2, need := true) -> void:
	## Every pressable button showing is big enough and inside `area`.
	var small: Array = []
	var out: Array = []
	var seen := 0
	for c in n.find_children("*", "BaseButton", true, false):
		var b := c as BaseButton
		if not b.is_visible_in_tree() or b.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			continue
		var r := b.get_global_rect()
		var sc := b.get_parent()
		var hidden := false
		while sc != null:
			if sc is ScrollContainer:
				hidden = not (sc as Control).get_global_rect().intersects(r)
				break
			sc = sc.get_parent()
		if hidden:
			continue
		seen += 1
		if minf(r.size.x, r.size.y) < (MIN_CLICK if desk else MIN_TAP) - 0.5:
			small.append("%s %dx%d" % [b.name, int(r.size.x), int(r.size.y)])
		var seen_r := r
		if sc is ScrollContainer:
			# Part scrolled off the top or foot is only scrolled; sideways never is.
			var sr := (sc as Control).get_global_rect()
			var y0 := maxf(r.position.y, sr.position.y)
			seen_r = Rect2(r.position.x, y0, r.size.x, minf(r.end.y, sr.end.y) - y0)
		if not area.grow(1.0).encloses(seen_r):
			out.append("%s at %s" % [b.name, r])
	_ok((seen > 0 or not need) and small.is_empty(), "%s: every button is at least %d units (%d checked) %s" % [where, int(MIN_CLICK if desk else MIN_TAP), seen, ", ".join(small)])
	_ok(out.is_empty(), "%s: no button outside the window %s" % [where, ", ".join(out)])


func _open(id: String):
	## The app's window: a window on the desktop on a computer, a pushed page on a phone.
	main.set("_last_push_ms", -100000)   # pushes in a test come faster than a thumb
	shell.open_app(id)
	await _settle(0.6)
	if desk:
		var w = shell.window_of(id)
		return w.app if w != null else null
	var t = _top()
	return t.app if t != null and t.get("app") != null else null


func _area(app) -> Rect2:
	if desk:
		return shell.window_of(app.app_id).get_global_rect()
	return _top().get_global_rect()


func _close(app) -> void:
	if desk:
		var w = shell.window_of(app.app_id)
		if w != null:
			shell.close_window(w)
	else:
		main.pop()
	await _settle(0.6)
	main.set("_last_push_ms", -100000)


func _fit(where: String, app, need := true) -> void:
	## Every button, scrolled through the whole window.
	var sc: ScrollContainer = app.scroll
	if sc == null:
		_buttons_ok(where, app, _area(app))
		return
	sc.scroll_vertical = 0
	await _settle(0.1)
	_buttons_ok(where, app, _area(app), need)
	var bar := sc.get_v_scroll_bar()
	if bar.max_value - bar.page > 4.0:
		sc.scroll_vertical = int(bar.max_value)
		await _settle(0.1)
		_buttons_ok(where + " (scrolled down)", app, _area(app), false)
		sc.scroll_vertical = 0
		await _settle(0.05)


func _named(n: Node, nm: String) -> Control:
	var f: Array = n.find_children(nm, "Control", true, false)
	for c in f:
		if (c as Control).is_visible_in_tree():
			return c
	return f[0] if not f.is_empty() else null


func _run() -> void:
	Engine.max_fps = 0
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	desk = bool(kit.desktop)
	root.size = Vector2i(1440, 900) if desk else Vector2i(390, 844)
	g.reset_game(true)
	g.ui["guide_done"] = true
	g.reduce_motion = true
	g.streak_day = g._today()
	g.streak_unseen = []
	g.counters["rivals"] = float(Data.RIVALS.size())
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _settle(0.6)
	g.cash = 1.0e9
	g._pc_grant(["camera", "editor", "tube", "studio", "mail"])
	while kit.close_top():
		await _settle(0.2)
	print("NOTE  %s" % ("computer" if desk else "phone"))
	load("res://scripts/pc/pc_boot.gd").shown = true
	page = load("res://scripts/pc/pc_desktop_page.gd").new()
	page.set_meta("desk_full", true)
	await _push(page)
	shell = page.shell
	for id in ["camera", "editor", "tube", "studio", "mail"]:
		_ok(shell.icon(id) != null, "the desktop shows %s" % id)
	await _camera()
	await _editor()
	await _camera_weak()
	await _camera_quick()
	await _tube()
	await _tube_lists()
	await _mail()
	await _studio()
	await _studio_lists()
	await _double_taps()
	await _flow192()
	await _stats()
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


# ---- Camera ---------------------------------------------------------------------

func _camera() -> void:
	var cam = await _open("camera")
	_ok(cam != null and cam.get_script().resource_path.ends_with("pc_camera.gd"), "Camera opens its own window")
	if cam == null:
		return
	_ok(cam.storage_l.text == "Storage: %d of %d used" % [g.rec_used(), g.rec_slots()], "storage shows the game's numbers (%s)" % cam.storage_l.text)
	var tr: Array = g.trending_topics()
	_ok(not tr.is_empty() and cam.trend_l.text.contains(g.topic_name(String(tr[0]))), "today's trending topic is named (%s)" % cam.trend_l.text)
	_ok(not cam.quick_b.visible and cam.quick_l.text.begins_with("%d more recordings" % Data.VID_QUICK_AFTER), "Quick record waits: %s" % cam.quick_l.text)
	_ok(cam.tip_l.is_visible_in_tree() and cam.tip_l.text.contains("Calm"), "before the first take a tip says how it goes (%s)" % cam.tip_l.text)
	# 1.13: what you rarely need is under Details.
	_ok(not cam.len_l.visible and not cam.quick_l.visible and not cam.more.visible, "a Short take: no line about rounds, and Quick record far off says nothing")
	cam.scroll.ensure_control_visible(cam.more_b)
	await _settle(0.1)
	await _click(cam.more_b)
	await _settle(0.1)
	_ok(cam.more.is_visible_in_tree() and cam.far_l.is_visible_in_tree() and cam.far_l.text == cam.quick_l.text and cam.more_b.text == "Less", "Details tells both (%s)" % cam.far_l.text)
	_ok(Data.VID_LENGTHS.all(func(l): return cam.rounds_text().contains("%s %d" % [String(l["name"]), int(l["rounds"])])), "and how many games each length plays (%s)" % cam.rounds_text())
	await _fit("Camera, Details open", cam)
	await _click(cam.more_b)
	await _settle(0.7)   # the double tap guard: what folds up under the pointer ignores a tap this soon
	_ok(cam.score_text("Score 100", 100) == "Score 100." or g.cam_quality(100) != 100, "a take that records at its own score says it once")
	await _fit("Camera", cam)
	# A webcam and mic three levels up: a score records higher (so "recorded at" is not the score).
	g.pc["parts"]["cam"] = 3
	cam.refresh_app()
	_ok(g.cam_quality(g.VID_CAM_SHOW) > g.VID_CAM_SHOW and cam.cam_l.text.contains("records at %d" % g.cam_quality(g.VID_CAM_SHOW)), "the webcam line is the game's (%s)" % cam.cam_l.text)
	await _click(cam.topic_btns["cars"])
	_ok(cam.topic == "cars" and cam.topic_btns["cars"].down, "a tap picks the topic")
	cam.len_seg.select(2, true)
	await _settle(0.1)
	_ok(cam.length == 3 and cam.len_l.text.begins_with("%d rounds" % int(Data.VID_LENGTHS[2]["rounds"])), "Long is three rounds (%s)" % cam.len_l.text)
	_ok(cam.len_l.is_visible_in_tree(), "and says it pays more")
	var n0: int = g.recordings.size()
	await _click(cam.calm_sw)
	_ok(bool(g.ui.get("cam_calm", false)) and cam.calm, "Calm is on and remembered")
	await _click(cam.rec_b)
	_ok(cam.taking and cam.game != null and cam.game.is_inside_tree(), "Record starts a take with a mini-game")
	if not cam.taking or cam.game == null:
		return
	_ok(cam.game.calm, "the game plays calm")
	_ok(cam.game.input_hook.is_valid(), "the game notes input for the away timer (input_hook)")
	_ok(not cam.scroll.visible and cam.game.get_global_rect().size.x >= 280.0 and cam.game.get_global_rect().size.y >= 300.0, "the game fills the window (%s)" % cam.game.get_global_rect().size)
	_ok(cam.round_l.text.begins_with("Round 1 of 3"), "the round is named (%s)" % cam.round_l.text)
	await _settle(0.1)
	_ok(cam.game.state == cam.game.COUNT and cam.game.how != "" and cam.game._how.is_visible_in_tree() and cam.game._how.get_global_rect().size.y > 20.0, "How to play shows over the 3-2-1 (%s)" % cam.game.how)
	for i in 20:   # a loaded machine may still be sizing the window: wait for the layout
		var sr: Rect2 = cam.game.get_global_rect()
		var r2: Rect2 = cam.game._how.get_global_rect()
		var c2 := Rect2(sr.position + cam.game.stage_rect.get_center() - Vector2(20, 40), Vector2(40, 80))
		if sr.encloses(r2) and not r2.intersects(c2):
			break
		await _settle(0.05)
	var hr: Rect2 = cam.game._how.get_global_rect()
	var cr: Rect2 = Rect2(cam.game.get_global_rect().position + cam.game.stage_rect.get_center() - Vector2(20, 40), Vector2(40, 80))
	_ok(cam.game.get_global_rect().encloses(hr) and hr.size.y < 140.0 and not hr.intersects(cr), "and fits inside the game, a short card clear of the count (%s)" % hr)
	# The smallest tall phone (320x568): the card still stays clear of the count.
	if not desk:
		root.size = Vector2i(320, 568)
		for i in 30:
			await _settle(0.05)
			var sr3: Rect2 = cam.game.get_global_rect()
			var h3: Rect2 = cam.game._how.get_global_rect()
			var c3 := Rect2(sr3.position + cam.game.stage_rect.get_center() - Vector2(20, 40), Vector2(40, 80))
			if sr3.encloses(h3) and not h3.intersects(c3) and sr3.size.x <= 330.0:
				break
		var sr4: Rect2 = cam.game.get_global_rect()
		var h4: Rect2 = cam.game._how.get_global_rect()
		var c4: Rect2 = cam.game._count_lbl.get_global_rect()
		_ok(cam.game._how.visible and sr4.encloses(h4) and not h4.intersects(c4), "at 320x568 the How to play card is inside the game and clear of the count (card %s, count %s, game %s)" % [h4, c4, sr4])
		# Every mini game at that size, not only the one that came up.
		var gsz: Vector2 = cam.game.size
		for mid in MiniGames.IDS:
			var host := Control.new()
			host.size = gsz
			root.add_child(host)
			var mg = MiniGames.make(mid)
			mg.setup(false, 0.0)
			mg.size = gsz
			host.add_child(mg)
			mg.start()   # as the Camera does: a game is never drawn before it starts
			await _settle(0.15)
			var hm: Rect2 = mg._how.get_global_rect()
			var cm: Rect2 = mg._count_lbl.get_global_rect()
			_ok(mg.get_global_rect().encloses(hm) and not hm.intersects(cm), "at 320x568 %s: How to play clear of the count (card %s, count %s)" % [mid, hm, cm])
			host.queue_free()
			await _settle(0.05)
		root.size = Vector2i(390, 844)
		await _settle(0.3)
	var ids: Array = [cam.game.id]
	for s in [96, 100, 94]:   # on Calm: 81, 85 and 79 counted
		cam._on_round(s)
		await _settle(0.05)
		if cam.game != null:
			ids.append(cam.game.id)
	_ok(ids.size() == 3 and ids[0] != ids[1] and ids[1] != ids[2], "each round a different game, never the same twice in a row %s" % str(ids))
	_ok(not cam.taking and cam.scroll.visible, "the take ends and the setup comes back")
	var rec: Dictionary = g.recordings[-1] if g.recordings.size() > n0 else {}
	# A Calm take (pt2 1): each round counts Data.VID_CALM_SHARE of its score.
	var avg := roundi((g.calm_score(96) + g.calm_score(100) + g.calm_score(94)) / 3.0)
	_ok(g.calm_score(90) == int(floor(90 * Data.VID_CALM_SHARE + 0.0001)) and g.calm_score(90) < 90, "a Calm round counts %d%% of its score (90 counts %d)" % [int(Data.VID_CALM_SHARE * 100.0), g.calm_score(90)])
	_ok(cam.calm_text().contains("%d%%" % int(round(Data.VID_CALM_SHARE * 100.0))), "the Calm switch says what a Calm round counts (%s)" % cam.calm_text())
	_ok(not rec.is_empty() and int(rec["score"]) == avg and String(rec["topic"]) == "cars" and int(rec["len"]) == 3, "the Calm average (%d) is recorded as a Long Cars video" % avg)
	_ok(not rec.is_empty() and int(rec["q"]) == g.cam_quality(avg) and int(rec["q"]) > avg, "it records at the webcam's quality (%d)" % (int(rec["q"]) if not rec.is_empty() else -1))
	_ok(not rec.is_empty() and cam.result_l.text == "Score %d on Calm (%d%%), recorded at %d." % [avg, int(round(Data.VID_CALM_SHARE * 100.0)), int(rec["q"])], "the result shows what it recorded at (%s)" % cam.result_l.text)
	# 1.8: a strong take names itself and offers Keep this style, which opens
	# the next take with the game that went best (here round two's, 100), once.
	_ok(cam.result_sub.text.begins_with("Good take.") and cam.keep_b.is_visible_in_tree(), "a strong take says so and offers Keep this style (%s)" % cam.result_sub.text)
	await _click(cam.keep_b)
	_ok(cam.keep_first == String(ids[1]) and cam.keep_b.disabled and cam.keep_b.text == "Next take: %s" % String(MiniGames.NAMES[ids[1]]), "Keep this style holds the best round's game (%s)" % cam.keep_b.text)
	await _settle(0.3)
	_ok(cam.scroll.get_global_rect().grow(1.0).encloses(cam.result_box.get_global_rect()), "the page scrolls to the result (%s in %s)" % [cam.result_box.get_global_rect(), cam.scroll.get_global_rect()])
	_ok(not cam.tip_l.visible, "the first-take tip has gone")
	# Leaving during the first 3-2-1 records nothing; leaving mid-round keeps a 0.
	cam.len_seg.select(0, true)
	await _settle(0.05)
	await _click(cam.rec_b)
	var n1: int = g.recordings.size()
	var held: String = cam.game.id if cam.game != null else ""
	_ok(held == String(ids[1]) and cam.keep_first == "", "the next take opens with the kept game, once (%s)" % held)
	await _close(cam)
	_ok(g.recordings.size() == n1, "leaving during the 3-2-1 records nothing")
	cam = await _open("camera")
	await _click(cam.rec_b)
	_ok(cam.game != null and cam.game.id == held, "and the next take plays that same game, no re-roll (%s)" % held)
	if cam.game != null:
		cam.game.manual = true
		for i in 40:
			cam.game.advance(0.1)
	_ok(cam.game != null and cam.game.playing(), "the round is under way")
	await _close(cam)
	# 1.8 (pt6 2): no round finished yet, so nothing is saved (never a 0-score
	# recording), and the next take plays that same game again.
	_ok(g.recordings.size() == n1 and g.pending_take().is_empty(), "leaving before the first round ends records nothing")
	cam = await _open("camera")
	await _click(cam.rec_b)
	_ok(cam.game != null and cam.game.id == held, "and the next take plays that same game again (%s)" % held)
	if cam.game != null:
		cam._on_round(0)   # a round played to the end that scored 0 is a real take
		await _settle(0.05)
	_ok(g.recordings.size() == n1 + 1 and int(g.recordings[-1]["score"]) == 0, "a round played to its end is kept, even at 0")
	await _close(cam)
	cam = await _open("camera")
	_ok(cam.block_l.visible and cam.block_l.text.begins_with(g.record_block_reason()) and g.record_block_reason() != "", "a full store says why (%s)" % cam.block_l.text)
	cam.scroll.scroll_vertical = 0
	await _settle(0.1)
	var ar: Rect2 = _area(cam).grow(1.0)
	_ok(ar.encloses(cam.rec_b.get_global_rect()) and ar.encloses(cam.block_l.get_global_rect()) and cam.block_l.is_visible_in_tree(), "Record and why it can't record sit in view at the top of the page (%s, %s)" % [cam.rec_b.get_global_rect(), ar])
	_ok(bool(cam.rec_b.get_meta("blocked", false)), "and Record is greyed while it can't record")
	await _click(cam.rec_b)
	_ok(not cam.taking, "Record with no room only shakes")
	if not desk:
		await _close(cam)


func _camera_weak() -> void:
	## A mashed take (a very low score): Try again deletes it and records
	## again; nothing nudges to edit it. VidTube never picks a weak video
	## first when a better one is ready.
	var keep_r: Array = g.recordings.duplicate(true)
	var keep_v: Array = g.videos.duplicate(true)
	var keep_c: Dictionary = g.channel.duplicate(true)
	g.recordings = []
	g.videos = []
	var cam = await _open("camera")
	if cam == null:
		return
	cam.len_seg.select(0, true)
	await _settle(0.05)
	await _click(cam.rec_b)
	_ok(cam.taking and not cam.bar.visible, "a take hides the Record bar")
	if cam.taking:
		cam._on_round(2)
	await _settle(0.3)
	var n: int = g.recordings.size()
	_ok(n == 1 and cam.retry_b.is_visible_in_tree() and not cam.result_sub.text.contains("Video Editor"), "a weak take offers Try again, not an edit (%s)" % cam.result_sub.text)
	await _settle(0.7)   # past the one-tap guard (Record was just tapped)
	await _click(cam.retry_b)
	_ok(g.recordings.is_empty() and cam.taking, "Try again deletes it and records again")
	await _close(cam)
	cam = await _open("camera")
	cam.len_seg.select(0, true)
	await _click(cam.rec_b)
	if cam.taking:
		cam._on_round(80)
	await _settle(0.3)
	_ok(not cam.retry_b.visible and cam.result_sub.text.contains("Edit it next") and cam.edit_b.visible, "a good take says edit it next, with Edit now (%s)" % cam.result_sub.text)
	await _close(cam)
	# Two edited videos, a weak one first: VidTube picks the better one.
	g.recordings = []
	g.videos = []
	g.record_video("crypto", 1, 0)
	g.record_video("cars", 1, 70)
	for r in g.recordings.duplicate():
		g.edit_video(int(r["id"]))
		g._tick_videos(24.0 * 3600.0)   # one edit at a time (no extra memory)
	var ed: Array = g.videos.filter(func(v): return String(v["state"]) == "edited")
	var tb = await _open("tube")
	var best: Dictionary = {}
	for v in ed:
		if best.is_empty() or int(v["q"]) > int(best["q"]):
			best = v
	_ok(tb != null and ed.size() == 2 and tb.sel == int(best["id"]), "VidTube picks the best video first, not the weak one (q %s)" % str(ed.map(func(v): return int(v["q"]))))
	await _close(tb)
	g.recordings = keep_r
	g.videos = keep_v
	g.channel = keep_c


func _camera_quick() -> void:
	g.channel["mg_n"] = Data.VID_QUICK_AFTER
	g.channel["mg_sum"] = 76.0 * float(Data.VID_QUICK_AFTER)
	if not desk:
		await _short_take()
	var cam = await _open("camera")
	if cam == null:
		return
	cam.refresh_app()
	var qs: int = g.quick_record_score()
	_ok(cam.quick_b.visible and cam.quick_b.text.ends_with("score %d" % qs), "Quick record shows its score (%s)" % cam.quick_b.text)
	var n: int = g.recordings.size()
	await _click(cam.quick_b)
	_ok(g.recordings.size() == n + 1 and bool(g.recordings[-1]["quick"]) and int(g.recordings[-1]["score"]) == qs, "Quick record records at that score")
	_ok(cam.result_l.text.contains("recorded at %d" % int(g.recordings[-1]["q"])), "and says what it recorded at (%s)" % cam.result_l.text)
	await _close(cam)


func _short_take() -> void:
	## A phone held sideways: the take covers the window, title bar too, and
	## Back still leaves (recording nothing in the 3-2-1).
	root.size = Vector2i(844, 390)
	await _settle(0.5)
	var cam = await _open("camera")
	var n: int = g.recordings.size()
	await _click(cam.rec_b)
	await _settle(0.2)
	var gr: Rect2 = cam.game.get_global_rect() if cam.game != null else Rect2()
	_ok(cam.stage != null and cam.stage.top_level and gr.size.x >= 600.0 and gr.size.y >= 255.0, "sideways the take covers the window (%s)" % gr.size)
	_ok(Rect2(Vector2.ZERO, Vector2(root.size)).encloses(gr), "and stays on screen")
	main.pop()
	await _settle(0.6)
	_ok(_top() == page and g.recordings.size() == n, "Back leaves the take")
	root.size = Vector2i(390, 844)
	await _settle(0.5)


# ---- Video Editor -----------------------------------------------------------------

func _editor() -> void:
	g.channel["xp"] = g.skill_xp_for(10)   # skill 10: an edit lifts the quality (and Subtitles are in)
	var ed = await _open("editor")
	_ok(ed != null and ed.get_script().resource_path.ends_with("pc_editor.gd"), "Video Editor opens")
	if ed == null:
		return
	_ok(ed.skill_l.text == "Level %d of %d" % [g.skill_level(), Data.VID_SKILL_MAX], "the skill level is the game's (%s)" % ed.skill_l.text)
	var nx: Dictionary = g.next_effect()
	_ok(ed.next_l.text.contains(String(nx["name"])) and ed.next_l.text.contains("level %d" % int(nx["level"])), "the next effect is named (%s)" % ed.next_l.text)
	var good: Dictionary = g.recordings[0]
	var gid := int(good["id"])
	var row: Dictionary = ed._rec_btns.get(gid, {})
	_ok(not row.is_empty() and (row["sub"] as Label).text.contains("→ %d" % g.final_quality(int(good["q"]))), "a recording shows what an edit gives (%s)" % ((row["sub"] as Label).text if not row.is_empty() else "none"))
	_ok(not row.is_empty() and not (row["sub"] as Label).text.contains(":"), "its time reads like 8m, not 8:00")
	await _fit("Video Editor", ed)
	var shown_q: int = g.final_quality(int(good["q"]))
	await _click(row["edit"])
	var v: Dictionary = g.video_by_id(gid)
	_ok(shown_q > int(good["q"]), "skill 10 lifts the quality (%d to %d)" % [int(good["q"]), shown_q])
	_ok(not v.is_empty() and String(v["state"]) == "editing" and int(v["q"]) == shown_q, "Edit starts the edit at the quality shown (%d)" % shown_q)
	ed.refresh_app()
	await _settle(0.1)
	_ok(ed._edit_rows.has(gid) and ed.editing_box.visible, "the edit shows its timeline")
	# A second edit with one slot: it shakes and says why.
	var other: Dictionary = g.recordings[0]
	var orow: Dictionary = ed._rec_btns.get(int(other["id"]), {})
	if not orow.is_empty():
		await _click(orow["edit"])
		_ok(g.recording_by_id(int(other["id"])).size() > 0 and g.editing_count() == 1, "a second edit waits for memory")
	# Halfway: the bar and the time left follow the game.
	g._tick_videos(g.edit_left_s(gid) * 0.5)
	ed._tick()
	var bar = ed._edit_rows[gid]["bar"]
	_ok(absf(bar.p - g.edit_progress(gid)) < 0.01 and absf(bar.p - 0.5) < 0.05, "the timeline is half full (%.2f)" % bar.p)
	_ok(String(ed._edit_rows[gid]["left"].text).begins_with(load("res://scripts/ui.gd").dur(g.edit_left_s(gid))), "the time left is the game's (%s)" % ed._edit_rows[gid]["left"].text)
	await _fit("Video Editor editing", ed)
	# Delete the take that scored 0, with a confirm.
	var zero := -1
	for r in g.recordings:
		if int(r["score"]) == 0:
			zero = int(r["id"])
	var zrow: Dictionary = ed._rec_btns.get(zero, {})
	_ok(not zrow.is_empty(), "the 0 take is listed")
	if not zrow.is_empty():
		await _click(zrow["del"])
		await _settle(0.5)
		_ok(kit.has_open() and g.recording_by_id(zero).size() > 0, "Delete asks first")
		var yes: Button = null
		for b in kit._stack.back()["root"].find_children("*", "Button", true, false):
			if (b as Button).text == "Delete" and (b as Button).is_visible_in_tree():
				yes = b
		if yes != null:
			await _click(yes)
			await _settle(0.5)
		_ok(g.recording_by_id(zero).is_empty(), "Delete takes it away")
	g._tick_videos(g.edit_left_s(gid) + 1.0)
	ed.refresh_app()
	await _settle(0.1)
	_ok(String(g.video_by_id(gid)["state"]) == "edited" and ed.ready_box.visible, "a finished edit is ready to upload")
	await _close(ed)


# ---- VidTube -------------------------------------------------------------------------

func _tube() -> void:
	g.channel["subs"] = 5000.0   # paid from Data.VID_PAY_SUBS_MIN
	var tb = await _open("tube")
	_ok(tb != null and tb.get_script().resource_path.ends_with("pc_tube.gd"), "%s opens" % Data.TUBE_NAME)
	if tb == null:
		return
	_ok(tb.title() == Data.TUBE_NAME, "its name comes from Data (%s)" % tb.title())
	var UIs = load("res://scripts/ui.gd")
	g.channel["subs"] = 0.0
	tb.refresh_app()
	_ok(tb.pay_l.text.begins_with("Views pay ") and not tb.merch_l.visible, "1.11.4: views pay from the first subscriber (%s)" % tb.pay_l.text)
	_ok(tb._pre.has("notes") and not (tb._pre["notes"] as Label).text.contains("Pay starts"), "no \"Pay starts at\" anywhere (%s)" % (tb._pre["notes"] as Label).text if tb._pre.has("notes") else "")
	var tt: String = (tb._pre["time"] as Label).text if tb._pre.has("time") else ""
	_ok(tt.begins_with("Upload takes ") and not tt.contains(":"), "the upload time reads like 8m, not 8:00 (%s)" % tt)
	_ok(g.upload_secs(tb.sel) < tb.SLOW_S or tt.contains("Speed Test"), "a slow upload says where faster internet comes from (%s)" % tt)
	g.channel["subs"] = 250000.0
	tb.refresh_app()
	_ok(tb.awards_p.get_node("Value").text == String(Data.VID_AWARDS[0][1]) and g.award_level() == 1, "a Silver award at 250K (%s)" % tb.awards_p.get_node("Value").text)
	_ok(tb.merch_l.visible and tb.merch_l.text.contains(UIs.per_h(g.merch_per_hour())), "the merch line is merch_per_hour (%s)" % tb.merch_l.text)
	var vp: float = tb.views_pay_h()
	_ok(absf(vp + g.merch_per_hour() - g.video_pay_per_hour()) < 0.01 and tb.pay_l.text.contains(UIs.per_h(vp)), "the pay line is views alone, merch on its own line, never counted twice (%s / %s)" % [tb.pay_l.text, tb.merch_l.text])
	g.channel["subs"] = 5000.0
	tb.refresh_app()
	_ok(tb.subs_l.text == load("res://scripts/pc/apps/vid_kit.gd").count(5000.0) and tb.pay_l.text.contains(load("res://scripts/ui.gd").per_h(g.video_pay_per_hour())), "subscribers and pay are the game's (%s, %s)" % [tb.subs_l.text, tb.pay_l.text])
	var vid: int = tb.sel
	_ok(vid >= 0 and String(g.video_by_id(vid).get("state", "")) == "edited", "the edited video is chosen to upload")
	await _fit("VidTube", tb)
	await _click(_named(tb, "Title2"))
	_ok(tb.title_i == 2, "a tap picks the third title")
	var st: int = tb.thumbs[1].style   # 1.8: shown in the video's own order
	await _click(tb.thumbs[1])
	_ok(tb.thumb_i == st and tb.thumbs[1].chosen and g.thumb_order(vid)[1] == st, "a tap picks the second thumbnail shown (%s)" % String(Data.VID_THUMBS[st]))
	tb.refresh_app()
	var pre: Dictionary = g.upload_preview(vid, 2, st)
	var shown_v: String = tb._pre["views"].get_node("Value").text
	var shown_r: String = tb._pre["rpm"].get_node("Value").text
	var shown_p: String = tb._pre["pay"].get_node("Value").text
	var VK = load("res://scripts/pc/apps/vid_kit.gd")
	var ptx: Dictionary = tb.preview_texts(pre)
	_ok(shown_v == VK.range_text(float(pre["lo"]), float(pre["hi"])) and shown_r == g.money_short(float(pre["rpm"])) and shown_p == ptx["pay"], "the preview shows upload_preview exactly (%s views, %s a 1,000, %s)" % [shown_v, shown_r, shown_p])
	_ok(tb._pre["subs"].get_node("Value").text == "about " + VK.count(float(pre["subs"])), "and the new subscribers it expects")
	# 1.11.4: every option shows its likely views, the best reach marked.
	var ch: Dictionary = g.upload_choices(vid, 2, st)
	var best_t := -1
	for i in 3:
		var row = _named(tb, "Title%d" % i)
		var sub_l: Label = row.find_child("Sub", true, false) if row != null else null
		_ok(sub_l != null and sub_l.text == tb.option_text(ch["titles"][i]) and sub_l.visible == bool(ch["titles"][i]["best"]), "title %d says Best reach only when it is (%s)" % [i, sub_l.text if sub_l != null else "none"])
		if bool(ch["titles"][i]["best"]):
			best_t = i
	_ok(best_t >= 0 and tb.option_text(ch["titles"][best_t]) == "Best reach", "the best title says Best reach")
	for h in 3:
		var bl: Label = tb._opt.get("b%d" % h)
		_ok(bl != null and bl.visible == bool(ch["thumbs"][h]["best"]), "thumbnail %s says Best reach only when it is" % String(Data.VID_THUMBS[h]))
	_ok(tb.thumbs[0].tooltip_text == String(Data.VID_THUMB_STYLE[tb.thumbs[0].style]["tag"]), "a thumbnail's tip is its trade-off from Data")
	# 1.12.27: the rest sits under Details, shut until asked for.
	var det: Button = tb._pre["details"]
	var fold: Control = tb._pre["fold"]
	_ok(not fold.visible and fold.is_ancestor_of(tb._pre["rpm"]) and fold.is_ancestor_of(tb._pre["parts"]) and tb._pre["viral"].is_visible_in_tree(), "the preview is four lines; pay per 1,000 and the viral parts wait under Details")
	await _click(det)
	_ok(fold.visible and det.text == "Less", "Details opens them")
	await _fit("VidTube with Details open", tb, false)
	await _click(det)
	_ok(not fold.visible and det.text == "Details", "and shuts them")
	_ok(not tb.chan_more.visible, "the channel's totals are folded")
	await _settle(0.7)   # clear of the double-tap guard
	await _click(tb.chan_b)
	_ok(tb.chan_more.visible and tb.awards_p.is_visible_in_tree(), "the channel's Details shows its totals")
	await _settle(0.7)
	await _click(tb.chan_b)
	_ok(not tb.chan_more.visible, "and shuts them")
	var shown_vc: String = tb._pre["viral"].get_node("Value").text
	_ok(shown_vc == tb.pct(g.viral_chance(vid, 2, st)) and (tb._pre["parts"] as Node).get_child_count() == g.viral_parts(vid, 2, st).size(), "the viral chance shown is viral_chance, with its %d parts (%s)" % [g.viral_parts(vid, 2, st).size(), shown_vc])
	var boost_n0 := int(g.channel.get("boost_n", 0))
	_ok(float(pre["boost"]) <= g.starter_boost() + 1e-9 and (float(pre["boost"]) > 1.0) == (g.starter_boost() > 1.0) and (tb._pre["notes"] as Label).text.contains("New channel boost") == (float(pre["boost"]) > 1.0), "the starter boost is shown when it applies (x%s)" % str(pre["boost"]))
	await _click(tb.upload_b)
	var v: Dictionary = g.video_by_id(vid)
	_ok(String(v.get("state", "")) == "uploading" and int(v["title_i"]) == 2 and int(v["thumb_i"]) == st, "Upload sends it with the title and thumbnail picked")
	_ok(absf(float(v["vc"]) - float(pre["viral"])) < 1e-9 and float(v["sb"]) == float(pre["boost"]) and int(g.channel["boost_n"]) == boost_n0 + (1 if float(pre["boost"]) > 1.0 else 0), "the upload rolls against the chance shown (%s) and takes the boost shown" % shown_vc)
	# What the upload fixed is what was shown (a viral hit's extra is never shown before).
	var vx := float(v["vx"])
	var lk := float(v["lk"])
	_ok(absf(float(v["pot"]) - float(pre["views"]) * lk * vx) < 0.01 and lk >= float(Data.VID_LUCK_CLAMP[0]) and lk <= float(Data.VID_LUCK_CLAMP[1]), "the views fixed are the middle shown x its luck (x%.2f) x viral (x%.1f)" % [lk, vx])
	_ok(absf(float(v["rpm"]) * float(v["pot"]) / 1000.0 - g.upload_pay(float(v["pot"]), int(v["len"]), float(pre["day_soft"]), float(pre["pay_soft"]))) < 0.01, "its pay is views_pay for its own views")
	tb.refresh_app()
	await _settle(0.1)
	var trn = tb._transfers.get(vid)
	g._tick_videos(g.upload_left_s(vid) * 0.4)
	tb._tick_upload()
	_ok(trn != null and trn.pct_l.text == "%d%%" % int(floor(g.upload_progress(vid) * 100.0)), "the upload bar follows the game (%s)" % (trn.pct_l.text if trn != null else "none"))
	g._tick_videos(g.upload_left_s(vid) + 6.0 * 3600.0)
	tb.refresh_app()
	await _settle(0.1)
	v = g.video_by_id(vid)
	var r: Dictionary = tb._vid_rows.get(vid, {})
	_ok(String(v["state"]) == "live" and not r.is_empty(), "the live video is listed")
	tb.refresh_app()   # the same frame as the check: the game's views move on between frames
	r = tb._vid_rows.get(vid, {})
	v = g.video_by_id(vid)
	if not r.is_empty():
		_ok((r["views"] as Label).text == "%s views" % VK.count(g.video_views(v)), "its views are the game's (%s)" % (r["views"] as Label).text)
		_ok((r["money"] as Label).text == "%s earned" % g.money_short(float(v["earned"])) and (r["rpm"] as Label).text == "%s per 1,000 views" % g.money_short(float(v["rpm"])), "its results show earned and pay per 1,000 views, as paid (%s, %s)" % [(r["money"] as Label).text, (r["rpm"] as Label).text])
		tb.refresh_app()
		_ok((r["spark"].pts as Array) == g.video_curve(vid), "its curve is video_curve")
		var was_open: bool = r["fold"].visible
		r["more"].pressed.emit()
		var now_open: bool = r["fold"].visible and r["fold"].is_ancestor_of(r["rpm"]) and r["fold"].is_ancestor_of(r["extra"]) and r["fold"].is_ancestor_of(r["spark"])
		await _settle(0.2)
		await _fit("VidTube with a video open", tb, false)
		var fr: Rect2 = r["fold"].get_global_rect()
		var sr: Rect2 = tb.scroll.get_global_rect()
		now_open = now_open and (fr.end.y <= sr.end.y + 1.0 or r["fold"].get_parent().get_global_rect().position.y <= sr.position.y + 1.0)   # scrolled into view
		# (the longest it says, in the narrowest page: it wraps, it never widens the row)
		_ok(r["rpm"].get_combined_minimum_size().x < 60.0 and r["extra"].get_combined_minimum_size().x < 60.0, "an open video never widens its page")
		r["more"].pressed.emit()
		_ok(not was_open and now_open and not r["fold"].visible and (desk or r["more"].size.y >= 47.5), "a video row opens its rate, likes and chart with Details, and shuts again")
	tb.name_f.text = "Sam makes films"
	tb.name_f.text_submitted.emit(tb.name_f.text)
	await _settle(0.1)
	_ok(g.channel_name() == "Sam makes films", "the channel name is kept (%s)" % g.channel_name())
	await _fit("VidTube with a video", tb, false)
	await _close(tb)


func _tube_lists() -> void:
	## 1.12.27: the newest three videos show; Show more opens the rest. The
	## same for the edited videos to pick from (the chosen one always shows).
	var keep: Array = g.videos.duplicate(true)
	var live: Dictionary = {}
	for v in g.videos:
		if String(v["state"]) in ["live", "done"]:
			live = v
	_ok(not live.is_empty(), "lists: a video to copy")
	if live.is_empty():
		return
	var set_up := func(n_live: int, n_edited: int) -> void:
		g.videos = []
		for i in n_live + n_edited:
			var c: Dictionary = live.duplicate(true)
			c["id"] = 90000 + i
			if i >= n_live:
				c["state"] = "edited"
				c["q"] = 90 - (i - n_live)   # the oldest is the best
			g.videos.append(c)
	set_up.call(3, 0)
	var tb = await _open("tube")
	_ok(tb._vid_rows.size() == 3 and not tb.all_b.visible, "lists: three videos, no Show more")
	set_up.call(5, 0)
	tb.refresh_app()
	await _settle(0.1)
	_ok(tb._vid_rows.keys() == [90004, 90003, 90002] and tb.all_b.visible and tb.all_b.text == "Show more", "lists: five videos show the newest three and Show more (%s)" % str(tb._vid_rows.keys()))
	_ok(desk or tb.all_b.size.y >= 47.5, "lists: Show more is a full tap target")
	await _fit("VidTube with Show more", tb, false)
	await _click(tb.all_b)
	await _settle(0.1)
	_ok(tb._vid_rows.size() == 5 and tb.all_b.text == "Show less" and not tb.more_l.visible, "lists: Show more shows all five")
	await _click(tb._vid_rows[90000]["more"])
	await _settle(0.1)
	_ok(tb._open_vid == 90000, "lists: an older video opens")
	await _click(tb.all_b)
	await _settle(0.1)
	_ok(tb._vid_rows.size() == 3 and tb._open_vid == -1 and tb.all_b.text == "Show more", "lists: Show less folds back to three, nothing left open")
	set_up.call(tb.SHOW_MAX + 2, 0)
	tb.refresh_app()
	_ok(not tb.more_l.visible, "lists: folded, the older count stays quiet")
	await _settle(0.1)
	await _click(tb.all_b)
	_ok(tb._vid_rows.size() == tb.SHOW_MAX and tb.more_l.visible and tb.more_l.text.contains("2"), "lists: past the most listed, the rest are counted (%s)" % tb.more_l.text)
	set_up.call(0, 5)
	tb.refresh_app()
	await _settle(0.1)
	var pick := func() -> Array: return tb.up_box.find_children("Pick_*", "", true, false).filter(func(c): return not c.is_queued_for_deletion())
	_ok(tb.sel == 90000 and pick.call().size() == 3 and _named(tb, "Pick_90000") != null and _named(tb, "Pick_90004") != null, "lists: three edited videos to pick from, the chosen one among them")
	await _click(_named(tb, "ShowPicks"))
	await _settle(0.1)
	_ok(pick.call().size() == 5, "lists: Show more shows every edited video")
	await _settle(0.7)
	await _click(_named(tb, "Pick_90001"))
	await _settle(0.7)
	await _click(_named(tb, "ShowPicks"))
	await _settle(0.1)
	_ok(tb.sel == 90001 and pick.call().size() == 3 and _named(tb, "Pick_90001") != null, "lists: folded again, the picked one still shows")
	g.videos = keep
	tb.refresh_app()
	await _close(tb)


# ---- Mail ------------------------------------------------------------------------------

func _find_btn(n: Node, text: String) -> Button:
	for b in n.find_children("*", "Button", true, false):
		if (b as Button).text == text and (b as Button).is_visible_in_tree():
			return b
	return null


func _mail() -> void:
	g.channel["sponsors"] = []
	g._new_sponsor()
	g._new_sponsor()
	var ml = await _open("mail")
	_ok(ml != null and ml.get_script().resource_path.ends_with("pc_mail.gd"), "Mail opens")
	if ml == null:
		return
	var sps: Array = g.sponsors()
	_ok(sps.size() == 2 and ml._rows.size() == 2, "both offers are listed")
	var a: Dictionary = sps[0]
	var off = _named(ml, "Deal_%d" % int(a["id"]))
	var texts: Array = off.find_children("*", "Label", true, false).map(func(l): return l.text) if off != null else []
	_ok(texts.has(ml.offer_text(a)) and ml.offer_text(a).contains(g.money_short(float(a["pay"]))) and ml.offer_text(a).contains(g.topic_name(String(a["topic"]))), "an offer shows its topic and pay %s" % str(texts))
	_ok(not String(a["from"]).is_empty() and Data.VID_BRANDS[String(a["topic"])].has(String(a["from"])), "it comes from a made-up company for its topic (%s)" % String(a["from"]))
	_ok(String(ml._rows[int(a["id"])]["left"].text).contains(load("res://scripts/ui.gd").dur(g.sponsor_left_s(int(a["id"])))), "and the time left to answer")
	await _fit("Mail", ml)
	var ida := int(a["id"])
	var idb := int(sps[1]["id"])
	await _click(ml._rows[ida]["accept"])
	ml.refresh_app()
	await _settle(0.1)
	_ok(String(g._sponsor(ida).get("state", "")) == "deal" and ml.subject(g._sponsor(ida)) == "Deal on" and String(ml._rows[ida]["left"].text) == "%s left to upload it." % load("res://scripts/ui.gd").dur(g.sponsor_left_s(ida)), "Accept takes the deal: the sender's line says so, the line below only the time (%s)" % ml._rows[ida]["left"].text)
	await _settle(0.7)   # (one tap a moment: BusinessPage.once)
	await _click(ml._rows[idb]["decline"])
	_ok(g._sponsor(idb).is_empty(), "Decline sends the offer away")
	# A matching video: uploaded, live, the email says Ready to claim; Claim pays it once.
	var sa: Dictionary = g._sponsor(ida)
	sa["pay"] = 5000.0   # (this test game has no company income to price an offer from)
	g.pc["parts"]["storage"] = 5
	g.videos = g.videos.filter(func(v): return String(v["state"]) in ["live", "done"])
	g.recordings = []
	g.record_video(String(sa["topic"]), 3, 90)
	var rid: int = int(g.recordings[-1]["id"])
	g.edit_video(rid)
	g._tick_videos(g.edit_left_s(rid) + 1.0)
	var pre: Dictionary = g.upload_preview(rid, 0, 0)
	g.upload_video(rid, 0, 0)
	_ok(String(g._sponsor(ida)["state"]) == "up" and float(pre["sponsor"]) > 0.0, "a video that meets the deal carries it (%s; deal %s, video %s)" % [g.money_short(float(pre.get("sponsor", 0.0))), str(g._sponsor(ida)), str(g.video_by_id(rid).get("state", "none"))])
	var dot0: bool = load("res://scripts/pc/pc_news.gd").is_new("mail")
	g._tick_videos(g.upload_left_s(rid) + 1.0)
	ml.refresh_app()
	await _settle(0.1)
	var cl: Button = ml._rows[ida].get("claim")
	_ok(String(g._sponsor(ida)["state"]) == "ready" and cl != null and cl.text.contains(g.money_short(float(pre["sponsor"]))) and ml.subject(g._sponsor(ida)) == "Ready to claim" and not ml._rows[ida]["left"].visible, "once live, the email says Ready to claim (%s)" % (cl.text if cl != null else "no button"))
	_ok(load("res://scripts/pc/pc_news.gd").is_new("mail") and not dot0, "and Mail gets its dot")
	var e0: float = float(g.counters.get("sponsor_earned", 0.0))
	await _settle(0.5)
	if cl != null:
		await _click(cl)
	var got: float = float(g.counters.get("sponsor_earned", 0.0)) - e0
	_ok(absf(got - float(pre["sponsor"])) < 0.01 and String(g._sponsor(ida)["state"]) == "done" and not load("res://scripts/pc/pc_news.gd").is_new("mail"), "Claim pays exactly that (%s), and the dot goes" % g.money_short(got))
	# Delete: a finished email goes at once; money to claim asks first.
	ml.refresh_app()
	await _settle(0.7)
	await _click(ml._rows[ida]["delete"])
	_ok(g._sponsor(ida).is_empty(), "Delete takes a claimed email away")
	g._new_sponsor()
	var idc: int = int(g.sponsors()[-1]["id"])
	g._sponsor(idc)["state"] = "ready"
	g._sponsor(idc)["got"] = 500.0
	ml.refresh_app()
	await _settle(0.7)   # past the guard every Delete shares
	await _click(ml._rows[idc]["delete"])
	await _settle(0.4)
	_ok(kit.has_open() and not g._sponsor(idc).is_empty(), "deleting money to claim asks first")
	var keep: Button = _find_btn(kit._stack.back()["root"], "Keep it") if kit.has_open() else null
	if keep != null:
		await _click(keep)
		await _settle(0.4)
	_ok(not g._sponsor(idc).is_empty(), "Keep it keeps it")
	g.claim_deal(idc)
	var titles: Array = ml.notes().map(func(n): return String(n[0]))
	_ok(titles.has("Brand deals are open") and not titles.has("Your first video is up") and not titles.has("Welcome to Mail"), "notes come from the channel; once brands write the first-video and welcome notes have gone %s" % str(titles))
	ml.refresh_app()
	await _settle(0.1)
	var nd = _named(ml, "Note_deals")
	var nb: Control = nd.get_node_or_null("Delete") if nd != null else null
	if nb != null:
		await _click(nb)
	_ok(g.note_deleted("deals") and not ml.notes().map(func(n): return String(n[2])).has("deals"), "a note can be deleted")
	# 1.13: past three finished emails the rest wait behind Show more; one
	# that waits for you is never folded away.
	var keep_sp: Array = g.channel["sponsors"].duplicate(true)
	g.channel["sponsors"] = []
	for i in 8:
		g._new_sponsor()
	for i in g.sponsors().size():
		g.sponsors()[i]["state"] = "ready" if i < 2 else "done"
		g.sponsors()[i]["got"] = 100.0
	var total: int = g.sponsors().size()
	ml.refresh_app()
	await _settle(0.1)
	_ok(total >= 6 and ml._rows.size() == 5 and ml._rows.has(int(g.sponsors()[0]["id"])) and ml.old_b.visible, "mail: %d emails, 2 to claim and 3 finished show" % total)
	_ok(ml.find_children("Claim", "Button", true, false).filter(func(b): return b.get_theme_stylebox("normal") is StyleBoxFlat and (b.get_theme_stylebox("normal") as StyleBoxFlat).bg_color == load("res://scripts/ui.gd").TEXT).size() == 1, "mail: one filled Claim")
	ml.scroll.ensure_control_visible(ml.old_b)
	await _settle(0.1)
	await _click(ml.old_b)
	await _settle(0.1)
	_ok(ml._rows.size() == total and ml.old_b.text == "Show less", "mail: Show more shows them all")
	# The notes fold the same way.
	var subs0 = g.channel["subs"]
	g.channel["subs"] = 2.0e7
	ml.refresh_app()
	await _settle(0.1)
	var note_n: int = ml.notes().size()
	var rows := func() -> int: return ml.notes_box.get_children().filter(func(x): return not x.is_queued_for_deletion()).size()
	var few: int = rows.call()
	ml.notes_b.pressed.emit()
	await _settle(0.1)
	# (a rule between each two)
	_ok(note_n > 3 and ml.notes_b.is_visible_in_tree() and ml.notes_b.text == "Show less" and rows.call() - few == (note_n - 3) * 2, "mail: of %d notes three show, then Show more shows the rest" % note_n)
	ml._all_notes = false
	g.channel["subs"] = subs0
	g.channel["sponsors"] = keep_sp
	ml._all_old = false
	ml.refresh_app()
	ml.scroll.scroll_vertical = 0
	await _settle(0.1)
	await _click(ml.clear_b)
	_ok(ml.notes().is_empty() and g.sponsors().filter(func(sp): return String(sp["state"]) in ["done", "gone"]).is_empty(), "Clear old takes claimed deals and notes away")
	await _close(ml)


# ---- Studio (1.8) -------------------------------------------------------------------

func _studio() -> void:
	g.channel["subs"] = 5000.0
	var su = await _open("studio")
	_ok(su != null and su.get_script().resource_path.ends_with("pc_studio.gd"), "%s Studio opens" % Data.TUBE_NAME)
	if su == null:
		return
	var VK = load("res://scripts/pc/apps/vid_kit.gd")
	su.show_tab(0)
	await _settle(0.1)
	su.refresh_app()   # the same frame as the check: views today move on between frames
	_ok(su._nums["Subs"].text == VK.count(5000.0) and su._nums["ViewsToday"].text == VK.count(g.views_today()) and su._nums["PayWeek"].text == g.money_short(g.pay_days(7)), "Overview's numbers are the game's (%s subscribers, %s views today)" % [su._nums["Subs"].text, su._nums["ViewsToday"].text])
	var days: Array = g.channel_days(Data.VID_DAYS_KEEP)
	var cb_n: int = su.chart.bars.size() if su.chart != null else -1
	var cb_last: float = float(su.chart.bars[-1]) if cb_n > 0 else -1.0
	_ok(cb_n == days.size() and absf(cb_last - float(days[-1]["views"])) <= maxf(1.0, cb_last * 0.01), "the 30-day chart's bars are channel_days (%d bars, today %.0f of %.0f)" % [cb_n, cb_last, float(days[-1]["views"])])
	# 1.13: today's four lines, the rest under Details; three goals and every one to claim.
	_ok(su._nums["PayToday"].is_visible_in_tree() and not su._nums["PayWeek"].is_visible_in_tree() and not su._nums["Best"].is_visible_in_tree(), "Overview: today shows, the week and the totals wait")
	var nd = _named(su, "NumbersDetails")
	await _into_view(nd)
	await _click(nd)
	await _settle(0.1)
	_ok(su._nums["PayWeek"].is_visible_in_tree() and su._nums["Viral"].is_visible_in_tree() and _named(su, "NumbersDetails").text == "Less", "Overview: Details opens them")
	var all_g: Array = g.channel_goals()
	var due: int = all_g.filter(func(x): return x["done"] and not x["claimed"]).size()
	var gn := func() -> int: return su.find_children("Goal_*", "", true, false).filter(func(x): return not x.is_queued_for_deletion()).size()
	_ok(gn.call() == maxi(3, due) and su._goal_btns.size() == due, "Overview: %d goals show, every one to claim among them (%d)" % [gn.call(), due])
	var sg = _named(su, "ShowGoals")
	if sg != null:
		await _into_view(sg)
		await _click(sg)
		await _settle(0.1)
	_ok(gn.call() == all_g.size(), "Overview: Show more shows all %d" % all_g.size())
	await _fit("Studio Overview", su)
	# Videos: open one and read a bar.
	su.show_tab(1)
	await _settle(0.1)
	var vids: Array = g.videos.filter(func(v): return String(v["state"]) in ["live", "done"])
	_ok(not vids.is_empty(), "a video is out")
	if not vids.is_empty():
		var vid := int(vids[-1]["id"])
		var row = _named(su, "Video_%d" % vid)
		var ob: Control = row.find_child("Open", true, false) if row != null else null
		if ob != null:
			await _click(ob)
		await _settle(0.1)
		var c: Dictionary = g.video_chart(vid)
		_ok(su.open_vid == vid and su.chart != null and su.chart.bars.size() == (c["bars"] as Array).size(), "a tap opens its chart")
		if su.chart != null and not c.is_empty():
			# Whole bars before now are in; the bar now is part way; all the bars are the curve over the chart's span.
			var past := 0.0
			for i in int(c["now"]):
				past += float(c["bars"][i]["views"])
			var cur: float = float(c["bars"][int(c["now"])]["views"]) if int(c["now"]) < (c["bars"] as Array).size() else 0.0
			var all := 0.0
			for b in c["bars"]:
				all += float(b["views"])
			var vv: Dictionary = g.video_by_id(vid)
			var span_s: float = float((c["bars"] as Array).size()) * (3600.0 if String(c["unit"]) == "hour" else 86400.0)
			var want_all: float = float(vv["pot"]) * g.view_share(span_s) + (float(vv["pr_v"]) if int(vv.get("pr_k", 0)) > 0 else 0.0)
			_ok(past <= float(c["total"]) + 1.0 and float(c["total"]) <= past + cur + 1.0 and absf(all - want_all) <= want_all * 0.01 + 1.0, "the bars add up to the views in (%.0f to %.0f around %.0f) and the curve over the chart (%.0f of %.0f)" % [past, past + cur, float(c["total"]), all, want_all])
			var rr: Array = su.chart.readout(0)
			_ok(String(rr[0][0]) == "%s views" % VK.count(float(c["bars"][0]["views"])), "a bar reads its own number (%s)" % String(rr[0][0]))
			await _into_view(su.chart)
			var cr: Rect2 = su.chart.get_global_rect()
			var pr: Rect2 = su.chart._plot()
			var px := cr.position.x + pr.position.x + pr.size.x / float(su.chart.bars.size()) * 0.5
			_mouse(Vector2(px, cr.position.y + pr.get_center().y), true)
			await process_frame
			_mouse(Vector2(px, cr.position.y + pr.get_center().y), false)
			await _settle(0.1)
			_ok(su.chart.pick == 0, "a tap on the first bar reads it")
		_ok(su._nums["VSubs"].is_visible_in_tree() and su._nums["VSubs"].text.contains(VK.count(float(g.video_by_id(vid)["subs"]))), "and its subscribers (%s)" % su._nums["VSubs"].text)
		_ok(su._nums["VNums_%d" % vid].text.split(" · ").size() == 2, "a video's row is views and money (%s)" % su._nums["VNums_%d" % vid].text)
		await _fit("Studio Videos", su, false)
	# Promote: the card is promo_preview; the button promotes once.
	var live: Array = g.videos.filter(func(v): return String(v["state"]) == "live")
	su.show_tab(2)
	await _settle(0.1)
	_ok(not live.is_empty() and su.pr_vid >= 0, "a live video is picked to promote")
	if su.pr_vid >= 0 and su.promo_b != null:
		var pre: Dictionary = g.promo_preview(su.pr_vid, su.pr_size)
		var tx: Dictionary = su.promo_texts(pre)
		_ok(su._nums["PViews"].text == tx["views"] and su._nums["Price"].text == g.money_short(float(pre["price"])), "the card shows promo_preview (%s, %s)" % [su._nums["PViews"].text, su._nums["Price"].text])
		_ok(su._nums["PSubs"].text == tx["subs"] and (not g.monetised() or su._nums["PPay"].text == tx["pay"]) and su._nums["PNoPay"].visible == not g.monetised(), "and its subscribers and ad pay (%s, %s)" % [su._nums["PSubs"].text, su._nums["PPay"].text])
		var pv: int = su.pr_vid
		var s0: float = float(g.counters.get("promo_spent", 0.0))
		await _click(su.promo_b)
		var v: Dictionary = g.video_by_id(pv)
		_ok(g._promo_on(v) and absf(float(g.counters.get("promo_spent", 0.0)) - s0 - float(pre["price"])) < 0.01 and float(v["pr_v"]) >= float(pre["lo"]) - 1e-6 and float(v["pr_v"]) <= float(pre["hi"]) + 1e-6, "Promote pays the price shown and lands inside the range shown (%s views)" % VK.count(float(v["pr_v"])))
		await _fit("Studio Promote", su, false)
	# Team: hire, the card is the game's, let go.
	su.show_tab(3)
	await _settle(0.1)
	var tx0: Dictionary = su.editor_texts(0)
	_ok(su._nums["Wage_0"].text == tx0["wage"] and su._nums["Lv_0"].text == tx0["level"] and su._nums["Lv_0"].is_visible_in_tree() == (su.same_text() == ""), "an editor's card is the game's (%s, level %s)" % [tx0["wage"], tx0["level"]])
	_ok(su.same_text() == "" or (su._nums["Same"].text.contains("level %s" % tx0["level"]) and su._nums["Same"].text.contains("becomes %s" % tx0["q"])), "alike editors say it once (%s)" % su._nums["Same"].text)
	var hb: Button = su._hire_btns.get(0)
	await _settle(0.5)
	if hb != null:
		await _click(hb)
	_ok(g.editor_tier() == 0, "Hire takes the editor on")
	await _fit("Studio Team", su, false)
	var fb = _named(su, "Fire")
	await _settle(0.5)
	if fb != null:
		await _click(fb)
	_ok(g.editor_tier() == -1, "Let go lets them go")
	# Goals: a done goal claims once and floats a golden sun.
	su.show_tab(0)
	g.channel["uploaded"] = maxi(10, int(g.channel["uploaded"]))
	su.refresh_app()
	await _settle(0.1)
	var suns0: float = float(g.counters.get("suns", 0))
	var gb: Button = su._goal_btns.get("videos10")
	_ok(gb != null, "a done goal shows Claim")
	await _settle(0.5)
	if gb != null:
		await _click(gb)
	_ok(float(g.counters.get("suns", 0)) == suns0 + 1.0 and "videos10" in (g.channel["goals"] as Array) and not g.claim_channel_goal("videos10"), "Claim pays one golden sun, once (%s)" % g.last_sun)
	await _close(su)


func _studio_lists() -> void:
	## 1.13: Studio lists three, then Show more; the video picked to promote
	## always among them.
	var keep: Array = g.videos.duplicate(true)
	var su = await _open("studio")
	if su == null or keep.is_empty():
		_ok(false, "studio lists: open, with a video to copy")
		return
	var one: Dictionary = keep.filter(func(v): return String(v["state"]) in ["live", "done"])[-1]
	g.videos = []
	for i in 12:
		var v: Dictionary = one.duplicate(true)
		v["id"] = 90000 + i
		v["state"] = "live"
		v["pr_k"] = 0
		g.videos.append(v)
	su.show_tab(1)
	await _settle(0.1)
	var n := func(what: String) -> int: return su.find_children(what, "", true, false).filter(func(x): return not x.is_queued_for_deletion()).size()
	_ok(n.call("Video_*") == 3, "studio lists: three videos (%d)" % n.call("Video_*"))
	await _into_view(_named(su, "ShowVideos"))
	await _click(_named(su, "ShowVideos"))
	await _settle(0.1)
	_ok(n.call("Video_*") == 12, "studio lists: Show more shows all twelve (%d)" % n.call("Video_*"))
	# One opened past the third stays when the list folds up or the sort changes.
	su.open_vid = 90002
	su.refresh_app()
	await _settle(0.1)
	await _settle(0.7)
	await _into_view(_named(su, "ShowVideos"))
	await _click(_named(su, "ShowVideos"))
	await _settle(0.1)
	_ok(n.call("Video_*") == 3 and _named(su, "Video_90002") != null and su.chart != null and su.chart.is_visible_in_tree(), "studio lists: Show less keeps the open video and its chart")
	su.sort_i = 1
	su.refresh_app()
	await _settle(0.1)
	_ok(n.call("Video_*") == 3 and _named(su, "Video_90002") != null, "studio lists: so does another order")
	su.sort_i = 0
	su.open_vid = -1
	su.show_tab(2)
	await _settle(0.1)
	_ok(su._nums["PViews"].is_visible_in_tree() and not su._nums["PAvg"].is_visible_in_tree(), "studio lists: Promote's averages wait")
	await _into_view(_named(su, "PromoDetails"))
	await _click(_named(su, "PromoDetails"))
	await _settle(0.1)
	_ok(su._nums["PAvg"].is_visible_in_tree() and su._nums["PToday"].is_visible_in_tree(), "studio lists: its Details opens them")
	_ok(n.call("PickVid_*") == 3, "studio lists: three to promote (%d)" % n.call("PickVid_*"))
	su.pr_vid = 90004
	su.refresh_app()
	await _settle(0.1)
	_ok(n.call("PickVid_*") == 3 and _named(su, "PickVid_90004") != null, "studio lists: an older one picked still shows")
	g.videos = keep
	await _close(su)


# ---- a fast double tap acts once -------------------------------------------------------

const DT_GAPS := [80, 200]
const ONCE_MS := 500   # BusinessPage.ONCE_MS


func _tap_once(p: Vector2) -> void:
	_mouse(p, true)
	await process_frame
	if not desk:
		_move(p + Vector2(2, 1), Vector2(2, 1))
		await process_frame
		p += Vector2(2, 1)
	_mouse(p, false)


func _double_tap(c: Control, gap_ms: int) -> int:
	## Two taps on the same spot `gap_ms` apart (real time, with wobble on a
	## phone). Returns the real gap: a slow frame can stretch it past the guard.
	await _into_view(c)
	var p := c.get_global_rect().get_center()
	await _tap_once(p)
	var t1 := Time.get_ticks_msec()
	await create_timer(maxf(0.0, float(gap_ms) - 8.0) / 1000.0).timeout
	await _tap_once(p)
	var gap := Time.get_ticks_msec() - t1
	await _settle(0.6)
	return gap


func _count(state: String) -> int:
	return g.videos.filter(func(v): return String(v["state"]) == state).size()


func _flow192() -> void:
	## 1.9.2 (owner: "video making easier"): one path, Record, Edit, Upload.
	## Edit now on the take's card starts that edit; the editor's Upload
	## opens VidTube with that video chosen; full storage offers one tap.
	g.cash = 1.0e9
	g.recordings = []
	g.videos = []
	g.pc["parts"]["ram"] = 0
	g.pc["parts"]["storage"] = 0
	var cam = await _open("camera")
	cam.len_seg.select(0, true)
	await _click(cam.rec_b)
	if cam.taking:
		cam._on_round(80)
	var tr := 0
	while not cam.edit_b.is_visible_in_tree() and tr < 40:   # the take's end lands a moment later under load
		tr += 1
		await _settle(0.1)
	await _settle(0.75)   # a round takes seconds: Edit now comes well after the tap on Record
	var rid: int = int(g.recordings[-1]["id"]) if not g.recordings.is_empty() else -1
	var want_s: float = g.edit_secs(rid)
	_ok(cam.edit_b.visible and cam.result_sub.text.contains(UI.dur(want_s)), "flow: the take's card offers Edit now with the edit's real time (%s)" % cam.result_sub.text)
	await _click(cam.edit_b)
	await _settle(0.3)
	var v: Dictionary = g.video_by_id(rid)
	_ok(not v.is_empty() and String(v["state"]) == "editing" and g.editing_count() == 1 and not cam.edit_b.visible, "flow: Edit now starts that edit, once (%d editing)" % g.editing_count())
	# A second take while the only slot is busy: the card says when it frees.
	# Past the camera's one-tap guard first (Edit now was just tapped; a
	# loaded machine took the Record tap inside it).
	if cam.has_meta("once_ms"):
		cam.remove_meta("once_ms")
	var n_rec: int = g.recordings.size()
	await _click(cam.rec_b)
	if cam.taking:
		cam._on_round(80)
	await _settle(0.3)
	var tw := 0
	while g.recordings.size() == n_rec and tw < 20:   # the take's end lands a moment later under load
		tw += 1
		if cam.taking:
			cam._on_round(80)
		await _settle(0.1)
	# A frame pays real time (1.12.x), so the wait can tick past a minute mark between the text and this check.
	_ok(not cam.edit_b.visible and cam.result_sub.text.contains("busy") and range(0, 20).any(func(d): return cam.result_sub.text.contains(UI.dur(g.edit_free_in_s() + float(d)))), "flow: a busy editor says when it frees (%s)" % cam.result_sub.text)
	# Full storage: one tap edits the oldest once a slot is free.
	g._tick_videos(24.0 * 3600.0)
	while g.rec_room() > 0:
		g.record_video("cars", 1, 60)
	cam.refresh_app()
	await _settle(0.2)
	_ok(cam.fix_b.visible and cam.fix_b.text == "Edit oldest", "flow: full storage offers Edit oldest (%s)" % cam.fix_b.text)
	var oldest: int = int(g.recordings[0]["id"])
	await _click(cam.fix_b)
	await _settle(0.3)
	_ok(String(g.video_by_id(oldest).get("state", "")) == "editing", "flow: Edit oldest edits the oldest recording")
	await _close(cam)
	# The editor's Upload opens VidTube with that video chosen (not the best one).
	g._tick_videos(24.0 * 3600.0)
	var ready: Array = g.videos.filter(func(x): return String(x["state"]) == "edited")
	_ok(ready.size() >= 2, "flow: two videos ready to upload (%d)" % ready.size())
	if ready.size() < 2:
		return
	ready.sort_custom(func(a, b): return int(a["q"]) < int(b["q"]))
	var low_id: int = int(ready[0]["id"])
	var ed = await _open("editor")
	var up: Control = ed.find_child("Ready_%d" % low_id, true, false)
	up = up.find_child("Upload", true, false) if up != null else null
	_ok(up != null, "flow: an edited video has an Upload button")
	if up == null:
		return
	main.set("_last_push_ms", -100000)
	await _click(up)
	await _settle(0.6)
	var tb = shell.window_of("tube").app if desk and shell.window_of("tube") != null else (_top().app if _top() != null and _top().get("app") != null else null)
	_ok(tb != null and tb.app_id == "tube" and tb.sel == low_id and tb.up_cap.get_index() == 0, "flow: Upload opens %s with that video chosen, upload first (sel %d of %d)" % [Data.TUBE_NAME, tb.sel if tb != null else -1, low_id])
	if tb != null:
		await _close(tb)
	await _close(ed)


func _double_taps() -> void:
	## Quick record, Edit, Upload and Accept: a double tap 80 or 200 ms apart
	## acts once (the lists are rebuilt after each, so the second tap would
	## land on the next row's button). A try whose taps landed further apart
	## than the guard (a slow machine) is tried again, up to 3 times.
	g.cash = 1.0e9
	g.channel["mg_n"] = Data.VID_QUICK_AFTER
	g.channel["mg_sum"] = 70.0 * float(Data.VID_QUICK_AFTER)
	g.pc["parts"]["storage"] = 5
	g.pc["parts"]["ram"] = 2
	g.videos = []
	for gap in DT_GAPS:
		var ok := false
		var real := 0
		for attempt in 3:
			g.recordings = []
			var cam = await _open("camera")
			if cam == null:
				break
			cam.refresh_app()
			real = await _double_tap(cam.quick_b, gap)
			ok = g.recordings.size() == 1
			await _close(cam)
			if real < ONCE_MS:
				break
		_ok(ok, "Quick record: a double tap %d ms apart records once (gap %d ms, %d recordings)" % [gap, real, g.recordings.size()])
	for gap in DT_GAPS:
		var ok := false
		var real := 0
		for attempt in 3:
			g.recordings = []
			g.videos = []
			g.quick_record("crypto", 1)
			g.quick_record("cars", 1)
			var ed = await _open("editor")
			if ed == null:
				break
			ed.refresh_app()
			await _settle(0.1)
			var b: Control = _named(ed, "Edit")
			real = await _double_tap(b, gap)
			ok = _count("editing") == 1
			await _close(ed)
			if real < ONCE_MS:
				break
		_ok(ok, "Edit: a double tap %d ms apart edits one recording (gap %d ms, %d editing)" % [gap, real, _count("editing")])
	for gap in DT_GAPS:
		var ok := false
		var real := 0
		for attempt in 3:
			g.recordings = []
			g.videos = []
			g.quick_record("crypto", 1)
			g.quick_record("cars", 1)
			for r in g.recordings.duplicate():
				g.edit_video(int(r["id"]))
				g._tick_videos(24.0 * 3600.0)
			var tb = await _open("tube")
			if tb == null or tb.upload_b == null:
				break
			real = await _double_tap(tb.upload_b, gap)
			ok = _count("uploading") == 1 and _count("edited") == 1
			await _close(tb)
			if real < ONCE_MS:
				break
		_ok(ok, "Upload: a double tap %d ms apart sends one video (gap %d ms, %d uploading)" % [gap, real, _count("uploading")])
	for gap in DT_GAPS:
		var ok := false
		var real := 0
		for attempt in 3:
			g.channel["sponsors"] = []
			g._new_sponsor()
			g._new_sponsor()
			var ml = await _open("mail")
			if ml == null or ml._rows.is_empty():
				break
			var first: int = int(g.sponsors()[0]["id"])
			real = await _double_tap(ml._rows[first]["accept"], gap)
			ok = g.sponsors().filter(func(sp): return bool(sp["accepted"])).size() == 1
			await _close(ml)
			if real < ONCE_MS:
				break
		_ok(ok, "Accept: a double tap %d ms apart takes one offer (gap %d ms)" % [gap, real])
	for gap in DT_GAPS:
		var ok := false
		var real := 0
		for attempt in 3:
			g.channel["sponsors"] = []
			g._new_sponsor()
			var sp: Dictionary = g.sponsors()[0]
			sp["state"] = "ready"
			sp["got"] = 1000.0
			var e0: float = float(g.counters.get("sponsor_earned", 0.0))
			var ml = await _open("mail")
			if ml == null or not ml._rows.has(int(sp["id"])):
				break
			real = await _double_tap(ml._rows[int(sp["id"])]["claim"], gap)
			ok = absf(float(g.counters.get("sponsor_earned", 0.0)) - e0 - 1000.0) < 0.01
			await _close(ml)
			if real < ONCE_MS:
				break
		_ok(ok, "Claim: a double tap %d ms apart pays once (gap %d ms)" % [gap, real])
	for gap in DT_GAPS:
		var ok := false
		var real := 0
		for attempt in 3:
			g.channel["pr_n"] = 0
			g.recordings = []
			for t in ["cars", "tech"]:
				g.record_video(t, 1, 70)
				var rid: int = int(g.recordings[-1]["id"])
				g.edit_video(rid)
				g._tick_videos(g.edit_left_s(rid) + 1.0)
				g.upload_video(rid, 0, 0)
				g._tick_videos(g.upload_left_s(rid) + 1.0)
			var live: Array = g.videos.filter(func(v): return String(v["state"]) == "live")
			for v in live:
				v["pr_k"] = 0.0
			if live.size() < 2:
				break
			var su = await _open("studio")
			if su == null:
				break
			su.show_tab(2)
			await _settle(0.1)
			if su.promo_b == null:
				break
			var s0: float = float(g.counters.get("promo_spent", 0.0))
			var price: float = g.promo_price(su.pr_size, su.pr_vid)
			real = await _double_tap(su.promo_b, gap)
			ok = absf(float(g.counters.get("promo_spent", 0.0)) - s0 - price) < 0.01 and g.videos.filter(func(v): return g._promo_on(v)).size() == 1
			await _close(su)
			if real < ONCE_MS:
				break
		_ok(ok, "Promote: a double tap %d ms apart promotes once (gap %d ms)" % [gap, real])


func _stats() -> void:
	var sp
	if desk:
		# A computer: Stats is a section (13), not a pushed page.
		main._clear_stack()
		await _settle(0.3)
		main.set("_last_tab_ms", -100000)
		main.tab_request(13)
		await _settle(0.5)
		sp = main._pages[13] if main._pages.size() > 13 else null
	else:
		sp = load("res://scripts/stats_page.gd").new()
		await _push(sp)
	_ok(sp != null and sp.get_script().resource_path.ends_with("stats_page.gd"), "Stats opens")
	if sp == null:
		return
	sp.refresh()
	var cells: Dictionary = sp._cells
	_ok(cells.has("videos") and (cells["videos"] as Label).text == sp._money(g.video_earned()), "Stats: from videos is video_earned (%s)" % ((cells["videos"] as Label).text if cells.has("videos") else "none"))
	_ok(cells.has("videos_h") and (cells["videos_h"] as Label).text == load("res://scripts/ui.gd").per_h(g.video_pay_per_hour()), "Stats: videos an hour is video_pay_per_hour (%s)" % ((cells["videos_h"] as Label).text if cells.has("videos_h") else "none"))
	# 1.13: only money that pays now is in the legend; a phone shows the
	# first few totals above nothing, the rest behind "Show more".
	var SP = load("res://scripts/stats_page.gd")
	_ok(SP.nothing(load("res://scripts/ui.gd").per_h(0.0)) and SP.nothing(g.money_short(0.0)) and not SP.nothing("£1"), "Stats: £0 and £0 an hour count as nothing")
	if not desk:
		_ok(sp._mix.paying().all(func(pt): return float(pt[1]) > 0.0), "Stats: the legend lists what pays now")
		var shown := func() -> Array:
			return cells.values().filter(func(l): return l.is_visible_in_tree())
		var some: int = cells.values().filter(func(l): return not SP.nothing(l.text)).size()
		_ok(shown.call().size() == mini(some, SP.CELLS_SHOWN) and shown.call().all(func(l): return not SP.nothing(l.text)), "Stats: %d of %d totals first" % [shown.call().size(), some])
		if some > SP.CELLS_SHOWN:
			_ok(sp._more.visible and sp._more.title_l.text == "Show %d more" % (some - SP.CELLS_SHOWN), "Stats: Show more says how many (%s)" % sp._more.title_l.text)
			sp._more.pressed.emit()
			_ok(shown.call().size() == some, "Stats: Show more shows them all (%d)" % shown.call().size())
		main.pop()
		await _settle(0.5)
