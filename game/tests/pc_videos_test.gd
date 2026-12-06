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
## leaving part-way keeps the rounds played (the rest score 0). Every button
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
		if not area.grow(1.0).encloses(r):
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
	g._pc_grant(["camera", "editor", "tube", "mail"])
	while kit.close_top():
		await _settle(0.2)
	print("NOTE  %s" % ("computer" if desk else "phone"))
	load("res://scripts/pc/pc_boot.gd").shown = true
	page = load("res://scripts/pc/pc_desktop_page.gd").new()
	page.set_meta("desk_full", true)
	await _push(page)
	shell = page.shell
	for id in ["camera", "editor", "tube", "mail"]:
		_ok(shell.icon(id) != null, "the desktop shows %s" % id)
	await _camera()
	await _editor()
	await _camera_weak()
	await _camera_quick()
	await _tube()
	await _mail()
	await _double_taps()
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
	var hr: Rect2 = cam.game._how.get_global_rect()
	var cr: Rect2 = Rect2(cam.game.get_global_rect().position + cam.game.stage_rect.get_center() - Vector2(20, 40), Vector2(40, 80))
	_ok(cam.game.get_global_rect().encloses(hr) and hr.size.y < 140.0 and not hr.intersects(cr), "and fits inside the game, a short card clear of the count (%s)" % hr)
	var ids: Array = [cam.game.id]
	for s in [80, 90, 71]:
		cam._on_round(s)
		await _settle(0.05)
		if cam.game != null:
			ids.append(cam.game.id)
	_ok(ids.size() == 3 and ids[0] != ids[1] and ids[1] != ids[2], "each round a different game, never the same twice in a row %s" % str(ids))
	_ok(not cam.taking and cam.scroll.visible, "the take ends and the setup comes back")
	var rec: Dictionary = g.recordings[-1] if g.recordings.size() > n0 else {}
	var avg := roundi((80 + 90 + 71) / 3.0)
	_ok(not rec.is_empty() and int(rec["score"]) == avg and String(rec["topic"]) == "cars" and int(rec["len"]) == 3, "the average (%d) is recorded as a Long Cars video" % avg)
	_ok(not rec.is_empty() and int(rec["q"]) == g.cam_quality(avg) and int(rec["q"]) > avg, "it records at the webcam's quality (%d)" % (int(rec["q"]) if not rec.is_empty() else -1))
	_ok(not rec.is_empty() and cam.result_l.text == "Score %d, recorded at %d." % [avg, int(rec["q"])], "the result shows what it recorded at (%s)" % cam.result_l.text)
	await _settle(0.3)
	_ok(cam.scroll.get_global_rect().grow(1.0).encloses(cam.result_box.get_global_rect()), "the page scrolls to the result (%s in %s)" % [cam.result_box.get_global_rect(), cam.scroll.get_global_rect()])
	_ok(not cam.tip_l.visible, "the first-take tip has gone")
	# Leaving during the first 3-2-1 records nothing; leaving mid-round keeps a 0.
	cam.len_seg.select(0, true)
	await _settle(0.05)
	await _click(cam.rec_b)
	var n1: int = g.recordings.size()
	var held: String = cam.game.id if cam.game != null else ""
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
	_ok(g.recordings.size() == n1 + 1 and int(g.recordings[-1]["score"]) == 0, "leaving part-way keeps the take, the round not played scores 0")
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
	await _settle(0.5)   # past the one-tap guard (Record was just tapped)
	await _click(cam.retry_b)
	_ok(g.recordings.is_empty() and cam.taking, "Try again deletes it and records again")
	await _close(cam)
	cam = await _open("camera")
	cam.len_seg.select(0, true)
	await _click(cam.rec_b)
	if cam.taking:
		cam._on_round(80)
	await _settle(0.3)
	_ok(not cam.retry_b.visible and cam.result_sub.text.contains("Video Editor"), "a good take says edit it next (%s)" % cam.result_sub.text)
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
	_ok(not row.is_empty() and (row["sub"] as Label).text.contains("edited %d" % g.final_quality(int(good["q"]))), "a recording shows what an edit gives (%s)" % ((row["sub"] as Label).text if not row.is_empty() else "none"))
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
	_ok(tb.pay_l.text == "Pay starts at %s subscribers." % g.group(int(Data.VID_PAY_SUBS_MIN)) and not tb.merch_l.visible, "no pay before %s subscribers (%s)" % [g.group(int(Data.VID_PAY_SUBS_MIN)), tb.pay_l.text])
	_ok(tb._pre.has("notes") and not (tb._pre["notes"] as Label).text.contains("Pay starts"), "\"Pay starts at\" shows once (the channel card), not again in the preview (%s)" % (tb._pre["notes"] as Label).text if tb._pre.has("notes") else "")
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
	await _click(tb.thumbs[1])
	_ok(tb.thumb_i == 1 and tb.thumbs[1].chosen, "a tap picks Big text")
	tb.refresh_app()
	var pre: Dictionary = g.upload_preview(vid, 2, 1)
	var shown_v: String = tb._pre["views"].get_node("Value").text
	var shown_r: String = tb._pre["rpm"].get_node("Value").text
	var shown_p: String = tb._pre["pay"].get_node("Value").text
	var VK = load("res://scripts/pc/apps/vid_kit.gd")
	_ok(shown_v == VK.count(float(pre["views"])) and shown_r == g.money_short(float(pre["rpm"])) and shown_p == g.money_short(float(pre["pay"])), "the preview shows upload_preview exactly (%s views, %s a 1,000, %s)" % [shown_v, shown_r, shown_p])
	await _click(tb.upload_b)
	var v: Dictionary = g.video_by_id(vid)
	_ok(String(v.get("state", "")) == "uploading" and int(v["title_i"]) == 2 and int(v["thumb_i"]) == 1, "Upload sends it with the title and thumbnail picked")
	# What the upload fixed is what was shown (a viral hit's extra is never shown before).
	var vx := float(v["vx"])
	var rpm_shown_basis := float(v["rpm"]) * vx / (1.0 + (vx - 1.0) * Data.VID_VIRAL_PAY)
	_ok(VK.count(float(v["pot"]) / vx) == shown_v and g.money_short(rpm_shown_basis) == shown_r, "the views and pay a 1,000 fixed are the ones shown (x%.1f viral)" % vx)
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
	if not r.is_empty():
		_ok((r["views"] as Label).text == "%s views" % VK.count(float(v["views"])), "its views are the game's (%s)" % (r["views"] as Label).text)
		tb.refresh_app()
		_ok((r["spark"].pts as Array) == g.video_curve(vid), "its curve is video_curve")
	tb.name_f.text = "Sam makes films"
	tb.name_f.text_submitted.emit(tb.name_f.text)
	await _settle(0.1)
	_ok(g.channel_name() == "Sam makes films", "the channel name is kept (%s)" % g.channel_name())
	await _fit("VidTube with a video", tb, false)
	await _close(tb)


# ---- Mail ------------------------------------------------------------------------------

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
	var off = _named(ml, "Offer_%d" % int(a["id"]))
	var texts: Array = off.find_children("*", "Label", true, false).map(func(l): return l.text) if off != null else []
	_ok(texts.has("Make a %s video, get up to %s (a good Long one)." % [g.topic_name(String(a["topic"])), g.money_short(float(a["pay"]))]), "an offer shows its topic and pay %s" % str(texts))
	_ok(String(ml._rows[int(a["id"])]["left"].text).contains(load("res://scripts/ui.gd").dur(g.sponsor_left_s(int(a["id"])))), "and the time left to answer")
	await _fit("Mail", ml)
	var ida := int(a["id"])
	var idb := int(sps[1]["id"])
	await _click(ml._rows[ida]["accept"])
	ml.refresh_app()
	await _settle(0.1)
	_ok(bool(g._sponsor(ida).get("accepted", false)) and String(ml._rows[ida]["left"].text).begins_with("Deal on"), "Accept takes the deal (%s)" % ml._rows[ida]["left"].text)
	await _click(ml._rows[idb]["decline"])
	_ok(g._sponsor(idb).is_empty(), "Decline sends the offer away")
	var titles: Array = ml.notes().map(func(n): return String(n[0]))
	_ok(titles.has("Your first video is up") and titles.has("Video pay is on"), "notes come from the channel %s" % str(titles))
	await _close(ml)


# ---- a fast double tap acts once -------------------------------------------------------

const DT_GAPS := [80, 200]
const ONCE_MS := 450   # BusinessPage.ONCE_MS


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
	if not desk:
		main.pop()
		await _settle(0.5)
