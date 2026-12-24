class_name CityEventCard
extends VBoxContainer
## City events (1.10 B4), shown on Goals: during an event week its name, the
## time left and its three goals with bars; otherwise the next event and the
## badges won. Looks only. Refreshes itself once a second.

var _title: Label
var _right: Label
var _rows: Array = []   # [Label words, Label count, ColorRect fill, Control bar]
var _foot: Label
var _lines: Array = []   # each goal's line (hidden with its bar outside an event)
var _head: HBoxContainer


func _init() -> void:
	name = "CityEvent"
	add_theme_constant_override("separation", 6)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	add_child(head)
	_head = head
	_title = UI.label("", Kit.fs_body(), UI.TEXT, true)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(_title)
	_right = UI.label("", Kit.fs_caption(), UI.sub())
	head.add_child(_right)
	for i in 3:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 8)
		add_child(line)
		_lines.append(line)
		var w := UI.label("", Kit.fs_secondary(), UI.TEXT)
		w.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		w.clip_text = true
		w.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.add_child(w)
		var c := UI.label("", Kit.fs_caption(), UI.sub())
		line.add_child(c)
		var bar := Control.new()
		bar.custom_minimum_size = Vector2(0, 4)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(bar)
		var bg := ColorRect.new()
		bg.color = UI.TRACK
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_child(bg)
		var fill := ColorRect.new()
		fill.color = UI.TEXT
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_child(fill)
		_rows.append([w, c, fill, bar])
	_foot = UI.label("", Kit.fs_caption(), UI.sub())
	_foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_foot)
	var t := Timer.new()
	t.wait_time = 1.0
	t.autostart = true
	t.timeout.connect(refresh)
	add_child(t)
	resized.connect(refresh)
	refresh.call_deferred()


static func badges_text() -> String:
	var n := Game.city_badges().size()
	return "No badges yet" if n == 0 else ("1 badge" if n == 1 else "%d badges" % n)


func refresh() -> void:
	if _week():
		return
	var ev := Game.city_event()
	if ev.is_empty():
		var nx := Game.city_next()
		_title.text = "City events"
		_right.text = badges_text()
		for i in _rows.size():
			(_lines[i] as Control).visible = false
			(_rows[i][3] as Control).visible = false
		_foot.text = "Next: %s, 1 to %d %s. Win its badge." % [String(nx["name"]), Data.CITY_EVENT_DAYS, String(nx["month"])]
		if Kit.desktop:
			# The panel's own title already says City event: no second heading.
			_head.visible = false
			_foot.text += " " + badges_text() + "."
		return
	_head.visible = true
	_title.text = String(ev["name"])
	_right.text = "%s left" % UI.dur(float(ev["left_s"]))
	var goals: Array = ev["goals"]
	for i in _rows.size():
		var r: Array = _rows[i]
		var on := i < goals.size()
		(_lines[i] as Control).visible = on
		(r[3] as Control).visible = on
		if not on:
			continue
		var need := float(goals[i][1])
		var have := Game.city_have(i)
		(r[0] as Label).text = Data.act_words(String(goals[i][2]) % Game.group(int(need)))
		(r[1] as Label).text = "%s / %s" % [Game.group(int(have)), Game.group(int(need))]
		var bar: Control = r[3]
		(r[2] as ColorRect).size = Vector2(bar.size.x * clampf(have / maxf(1.0, need), 0.0, 1.0), bar.size.y)
	_foot.text = "Badge won. It comes back next year." if Game.city_won(int(ev["key"])) else "Finish all three to win the badge."


func _week() -> bool:
	## 1.12.x: on days 5, 6 and 7 played, and on event days after, that
	## day's event takes the card.
	var ev := Game.week_event()
	if ev.is_empty() or (bool(ev["won"]) and not Game.city_event().is_empty()):
		return false   # r8: once the day's event is won, the city event shows again
	_head.visible = true
	_title.text = "Day %d: %s" % [Game.days_played(), String(ev["name"])]
	_right.text = "%s left" % UI.dur(float(ev["left_s"]))
	var goals: Array = ev["goals"]
	for i in _rows.size():
		var r: Array = _rows[i]
		var on := i < goals.size()
		(_lines[i] as Control).visible = on
		(r[3] as Control).visible = on
		if not on:
			continue
		var need := float(goals[i][1])
		var have := Game.week_have(i)
		(r[0] as Label).text = Data.act_words(String(goals[i][2]) % Game.group(int(need)))
		(r[1] as Label).text = "%s / %s" % [Game.group(int(have)), Game.group(int(need))]
		var bar: Control = r[3]
		(r[2] as ColorRect).size = Vector2(bar.size.x * clampf(have / maxf(1.0, need), 0.0, 1.0), bar.size.y)
	_foot.text = ("Done and collected." if Game.reward_for(String(ev["key"])).is_empty() else "Done. Collect it above.") if bool(ev["won"]) else "Finish all three today for %s." % Game.money_short(Game.week_reward())
	return true
