extends "res://tests/round16b_test.gd"
## Round 17: our own fixes read again as if they were someone else's: a tap
## held back must not leave anything behind it, nor stop a tap you meant.
##   godot --headless --path game -s res://tests/round17b_test.gd               (phone)
##   godot --headless --path game -s res://tests/round17b_test.gd -- --desktop  (PC)


func _run() -> void:
	await process_frame
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	root.size = Vector2i(1440, 900) if kit.desktop else Vector2i(390, 844)
	g.sim_time = -1.0
	g.reduce_motion = false   # a suite before it in the lane (stake_test) leaves it on, and the sun stands still
	g._tz_ms = 1 << 60
	g.reset_game()
	root.add_child(load("res://scenes/main.tscn").instantiate())
	await create_timer(0.8).timeout
	main = root.get_child(root.get_child_count() - 1)
	await _hold_after_a_double()
	await _sun_missed_then_caught()
	if kit.desktop:
		await _backup_file_once()
	_wipe_slots()
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _buy_button() -> Button:
	for d in root.find_children("*", "BusinessDetail", true, false):
		if d._buy != null and d._buy.is_visible_in_tree():
			return d._buy
	return null


func _held_units(b: Button) -> int:
	## How many units holding the buy button for 1.6 s gets.
	var n := _units()
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = b.get_global_rect().get_center()
		e.global_position = e.position
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		root.push_input(e, true)
		await create_timer(1.6 if down else 0.1).timeout
	return _units() - n


func _hold_after_a_double() -> void:
	## On a computer a second click held back once stopped "hold to keep
	## buying" until Sol was opened again: nothing took the mark off.
	g.reset_game()
	_grown()
	for k in g.biz:
		g.biz[k]["stage"] = 4   # room for many units
	g.recalc()
	await _at(1)
	if kit.desktop:
		var t: DeskTable = main._pages[1].find_children("*", "DeskTable", true, false).filter(func(x): return x.is_visible_in_tree())[0]
		await _press_spot((t._rows_box.get_child(0) as Control).get_global_rect().get_center())
	else:
		main._pages[1].push_page.emit(BusinessDetail.new("shop"))
	await create_timer(0.9).timeout
	var b := _buy_button()
	_ok(b != null, "hold: (setup) a company's buy button shows")
	if b == null:
		return
	if not kit.desktop:
		for sc in root.find_children("*", "ScrollContainer", true, false):
			if sc.is_ancestor_of(b):
				sc.ensure_control_visible(b)
		await create_timer(0.7).timeout
	var before := await _held_units(b)
	_ok(before > 2, "hold: holding +1 keeps buying (%d)" % before)
	# A button that comes under the second click of a double click: held back.
	var hits := [0]
	var late := Button.new()
	late.top_level = true
	late.size = Vector2(120, 40)
	late.pressed.connect(func(): hits[0] += 1)
	var at := Vector2(root.size) * 0.5
	var pad := ColorRect.new()   # nothing under the first click
	pad.top_level = true
	pad.color = Color.TRANSPARENT
	pad.size = Vector2(200, 120)
	pad.position = at - pad.size * 0.5
	var over := CanvasLayer.new()
	over.layer = 120
	root.add_child(over)
	over.add_child(pad)
	await create_timer(0.8).timeout
	await _press_spot(at)
	late.position = at - late.size * 0.5
	pad.add_child(late)
	await create_timer(0.12).timeout
	await _press_spot(at, MOUSE_BUTTON_LEFT, true)
	_ok(hits[0] == 0, "hold: (setup) the second click of a double click is held back")
	await create_timer(0.8).timeout
	await _press_spot(at)
	_ok(hits[0] == 1, "hold: (setup) a click later presses it")
	await create_timer(0.8).timeout
	await _press_spot(at + Vector2(90, 0))   # again, so a held back click is the last one
	late.position += Vector2(90, 0)
	await create_timer(0.12).timeout
	await _press_spot(at + Vector2(90, 0), MOUSE_BUTTON_LEFT, true)
	_ok(hits[0] == 1, "hold: (setup) one moved under a second click is held back too")
	over.queue_free()
	await create_timer(0.8).timeout
	_ok(b.is_visible_in_tree(), "hold: (setup) the buy button still shows")
	var after := await _held_units(b)
	_ok(after > 2, "hold: and holding +1 keeps buying after that (%d)" % after)
	await _hush()


func _sun_missed_then_caught() -> void:
	## The sun drifts: a tap just ahead of it, then one as it comes under the
	## same finger, is a miss and a catch, not a double tap.
	g.reset_game()
	_grown()
	for mash in [false, true]:
		await _at(0)
		await create_timer(0.8).timeout
		var s := _sun()
		s._t = Data.SUN_STAY_S * 0.4
		await process_frame
		await process_frame
		var r := s.get_global_rect()
		var way := signf(s._to.x - s._from.x)
		var n := _caught_n()
		var at := Vector2(r.end.x + 5.0 if way > 0.0 else r.position.x - 5.0, r.get_center().y)
		await _press_spot(at)
		_ok(_caught_n() == n, "sun: (setup) the first tap is just ahead of it")
		var tries := 0
		for i in (8 if mash else 1):
			await create_timer(0.12 if mash else 0.2).timeout
			while not mash and is_instance_valid(s) and not s.is_queued_for_deletion() and not s.get_global_rect().has_point(at):
				await process_frame   # until the sun itself is under the finger
			if not is_instance_valid(s) or s._caught:
				break
			if s.get_global_rect().has_point(at):
				tries += 1
			await _press_spot(at)
		_ok(_caught_n() == n + 1.0 and tries == 1, "sun: %s catches it at the first tap on it (%d, %d taps on it)" % ["tapping on" if mash else "tapped again", int(_caught_n() - n), tries])
		if is_instance_valid(s):
			s.queue_free()
		await _hush()


func _backup_file_once() -> void:
	## Round 18: a double click on Save or Load a backup file did it twice (two
	## file windows on Windows). Read here where there is no such window: the
	## file is written to, and read from, a folder.
	var dir := ProjectSettings.globalize_path("user://r18_backup")
	DirAccess.make_dir_recursive_absolute(dir)
	await _at(7)
	var page: SettingsPage = main._pages[7]
	SettingsPage.backup_dir = dir
	var file := dir.path_join(SettingsPage.backup_name())
	var save: Button = page.find_child("SaveFile", true, false)
	var from: Button = page.find_child("LoadFile", true, false)
	_ok(save != null and from != null, "backup file: (setup) both rows are there")
	for gap in [0.12, 0.7]:
		save.pressed.emit()
		var first := FileAccess.file_exists(file)
		DirAccess.remove_absolute(file)
		await create_timer(gap).timeout
		save.pressed.emit()
		_ok(first and FileAccess.file_exists(file) == (gap > 0.5), "backup file: Save clicked again after %.2f s saves %s" % [gap, "again" if gap > 0.5 else "once"])
		await _hush()
		await create_timer(0.7).timeout
	for gap in [0.12, 0.7]:
		from.pressed.emit()
		var asked: bool = kit.has_open()
		while kit.close_top():
			pass
		await create_timer(gap).timeout
		from.pressed.emit()
		_ok(asked and kit.has_open() == (gap > 0.5), "backup file: Load clicked again after %.2f s asks %s" % [gap, "again" if gap > 0.5 else "once"])
		await _hush()
		await create_timer(0.7).timeout
	SettingsPage.backup_dir = ""
	g.set_auto_backup_on(false)
	DirAccess.remove_absolute(file)
	DirAccess.remove_absolute(dir)
