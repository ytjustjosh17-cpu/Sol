class_name RecordsPage
extends Page
## Bests, pushed from Profile. The highest net worth leads in big type; then
## this run's times (so a new run has something to beat), then the all-time
## rows with the day each was set. Records live in Game.counters, so they
## last through rebirths; the run_* ones start again at each rebirth.

const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

var _hero_v: Label
var _hero_when: Label
var _hero_days: VBoxContainer   # wide: Days played sits in the hero, beside the number
var _hero_days_v: Label
var _rows: Array = []
var _days: Row
var _unset: Row          # "5 more to set": the records still at nothing, folded
var _unset_sep: Control
static var unset_open := false
var _run_l: Label
var _run_rows: Array = []
var _grids: Array = []   # the row grids: one column on a phone, two when wide
var _seps: Array = []    # the All time lines (hidden when the rows stand in two columns)
var _past_l: Label       # 1.10: Past runs (phone)
var _past_c: VBoxContainer
var _past_n := -1
var _dt_past: DeskTable  # 1.10: Past runs (computer)
var _dp_past: Control


func _init() -> void:
	super("Records", true)
	compact_title_land = true
	wide = true   # wide screens: the rows in two columns


func build() -> void:
	if Kit.desktop:
		_build_desk()
		return
	# A compact hero: one line of label and date, then the number.
	var hc := card()
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 16)
	padded(hc, 16, 2).add_child(hrow)
	var hp := VBoxContainer.new()
	hp.add_theme_constant_override("separation", 2)
	hp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hrow.add_child(hp)
	_hero_when = UI.label("", UI.FS_CAPTION, UI.SUB)
	hp.add_child(_hero_when)
	_hero_v = UI.display("", 40, UI.TEXT)
	hp.add_child(_hero_v)
	# Wide: Days played moves up here, so the hero's right side isn't
	# empty and All time keeps an even number of rows (no odd cell).
	_hero_days = VBoxContainer.new()
	_hero_days.add_theme_constant_override("separation", 2)
	hrow.add_child(_hero_days)
	var dl := UI.label("Days played", UI.FS_CAPTION, UI.SUB)
	dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hero_days.add_child(dl)
	_hero_days_v = UI.display("", 40, UI.TEXT)
	_hero_days_v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hero_days.add_child(_hero_days_v)
	# This run: times and the best day since the last rebirth.
	_run_l = section("This run", " ")
	var rc := _grid(card())
	for i in range(run_lines().size()):
		var sep: Control = null
		if i > 0:
			separator(rc, 16)
			sep = rc.get_child(rc.get_child_count() - 1)
		var rr := Row.new("", "", false)
		rr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rc.add_child(rr)
		_run_rows.append([sep, rr])
	section("All time")
	var lc := _grid(card())
	var recs: Array = Game.records()
	for i in range(1, recs.size()):
		if i > 1:
			separator(lc, 16)
			_seps.append(lc.get_child(lc.get_child_count() - 1))
		var r := Row.new("", "", false)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lc.add_child(r)
		_rows.append(r)
	separator(lc, 16)
	_seps.append(lc.get_child(lc.get_child_count() - 1))
	_days = Row.new("", "", false)
	_days.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lc.add_child(_days)
	separator(lc, 16)
	_unset_sep = lc.get_child(lc.get_child_count() - 1)
	_unset = Row.new("", "", false)
	_unset.pressed.connect(func():
		Kit.tick()
		unset_open = not unset_open
		refresh())
	lc.add_child(_unset)
	# 1.10: Past runs, newest first (only once there is one).
	_past_l = section("Past runs")
	_past_c = card()
	Kit.layout_changed.connect(func(_l: bool): _relayout())
	_relayout()


func _grid(parent: Control) -> GridContainer:
	## The rows of a card: one column (with lines between) on a phone, two
	## columns side by side when the screen is wide (Kit.cols).
	var g := GridContainer.new()
	g.add_theme_constant_override("h_separation", 0)
	g.add_theme_constant_override("v_separation", 0)
	parent.add_child(g)
	_grids.append(g)
	return g


func _relayout() -> void:
	var n := clampi(Kit.cols, 1, 2)
	for g in _grids:
		(g as GridContainer).columns = n
		for ch in (g as Node).get_children():
			(ch as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if _hero_days != null:
		_hero_days.visible = n == 2
		_days.visible = n == 1
	refresh()


func refresh() -> void:
	if Kit.desktop:
		_refresh_desk()
		return
	if _hero_v == null:
		return
	var recs: Array = Game.records()
	_hero_v.text = Game.money_short(float(recs[0][1]))
	_hero_v.add_theme_font_override("font", ProfilePage.caps_font(_hero_v.text))
	var hw := when_text(float(recs[0][2]), "")
	_hero_when.text = "Highest net worth" + ((" · " + hw.trim_prefix("Set ")) if hw != "" else "")
	_run_l.text = run_title()
	var lines := run_lines()
	for i in range(mini(_run_rows.size(), lines.size())):
		var ln: Array = lines[i]
		var rr: Row = _run_rows[i][1]
		rr.visible = bool(ln[4])
		if _run_rows[i][0] != null:
			(_run_rows[i][0] as Control).visible = rr.visible and Kit.cols < 2
		rr.set_texts(String(ln[0]), String(ln[1]), String(ln[2]))
		rr.value_l.add_theme_color_override("font_color", UI.TEXT if bool(ln[3]) else UI.SUB)
	# Wide: three This run rows stand in three columns (two left Best day
	# alone with an empty half beside it).
	if Kit.cols >= 2:
		var shown := 0
		for rp in _run_rows:
			shown += 1 if (rp[1] as Row).visible else 0
		(_grids[0] as GridContainer).columns = 3 if shown == 3 and _three_fit() else clampi(shown, 1, 2)
		# A clear gap between the pairs, so "Not yet" reads with its own name.
		(_grids[0] as GridContainer).add_theme_constant_override("h_separation", 40)
	var one := Kit.cols < 2
	var above := false   # a row stands above: a line between
	var unset := 0
	for i in range(_rows.size()):
		var rec: Array = recs[i + 1]
		var r: Row = _rows[i]
		var v := float(rec[1])
		unset += int(v <= 0.0)
		r.visible = v > 0.0 or unset_open
		if i > 0:
			(_seps[i - 1] as Control).visible = one and r.visible and above
		above = above or r.visible
		# The date only when it isn't today (three "Set 28 Nov" in a row was
		# noise); an empty record just says "Not yet" once, on the right.
		var sub := when_text(float(rec[2]), "") if v > 0.0 else ""
		r.set_texts(str(rec[0]), sub, value_text(v, str(rec[3])) if v > 0.0 else "Not yet")
		r.value_l.add_theme_color_override("font_color", UI.TEXT if v > 0.0 else UI.SUB)
	_days.set_texts("Days played", "", value_text(float(Game.days_played()), "days"))
	(_seps.back() as Control).visible = one and above and _days.visible
	_unset.visible = unset > 0
	_unset_sep.visible = one and unset > 0
	_unset.set_texts("Show fewer" if unset_open else more_text(unset))
	_unset.title_l.add_theme_color_override("font_color", UI.SUB)
	_hero_days_v.text = str(Game.days_played())
	_refresh_past()


static func more_text(n: int) -> String:
	return "%d more record%s to set" % [n, "" if n == 1 else "s"]


func _three_fit() -> bool:
	## Three across only when every name and time reads whole: at Extra text
	## on a phone held sideways "Time to £10B" was cut to "Time to £1...".
	var most := 0.0
	for rp in _run_rows:
		var rr: Row = rp[1]
		var need := 48.0
		for l: Label in [rr.title_l, rr.value_l]:
			need += l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
		most = maxf(most, need)
	return most * 3.0 + 80.0 <= Kit.page_width() - Kit.margin() * 2.0 - 32.0


const PAST_SHOWN := 10


static func past_lines() -> Array:
	## The newest runs first: [title, sub, value], from Game.past_runs().
	var out: Array = []
	var runs: Array = Game.past_runs()
	for i in range(runs.size() - 1, maxi(-1, runs.size() - 1 - PAST_SHOWN), -1):
		var r: Dictionary = runs[i]
		var tw := String(Data.RUN_TWISTS[int(r["tw"])]["name"])
		out.append(["Run %d · %s" % [int(r["n"]), Game.money_short(float(r["gain"]))], "%s · %s" % [days_text(float(r["days"])), tw], "+%s points" % Game.group(int(r["pts"]))])
	# Rebirths from before 1.10 left no record: one line says so (play test).
	var first := int((runs[0] as Dictionary)["n"]) if not runs.is_empty() else Game.rebirths() + 1
	if first > 1 and runs.size() < PAST_SHOWN:
		out.append([EARLIER, "", ""])
	return out


const EARLIER := "Earlier runs weren't recorded"


static func days_text(d: float) -> String:
	if d < 0.95:
		return UI.dur(maxf(60.0, d * 86400.0))   # r6: a 40-minute run read "0.0 days"
	return "1 day" if absf(d - 1.0) < 0.05 else ("%.1f days" % d if d < 10.0 else "%d days" % roundi(d))


func _refresh_past() -> void:
	if _past_c == null:
		return
	var lines := past_lines()
	(_past_l.get_parent() as Control).visible = not lines.is_empty()   # (section() gives its right-hand label)
	_past_c.get_parent().visible = not lines.is_empty()
	if lines.size() != _past_n:
		_past_n = lines.size()
		for ch in _past_c.get_children():
			ch.queue_free()
		for i in lines.size():
			if i > 0:
				separator(_past_c, 16)
			var r := Row.new("", "", false)
			r.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_past_c.add_child(r)
	var rows: Array = []
	for ch in _past_c.get_children():
		if ch is Row and not ch.is_queued_for_deletion():
			rows.append(ch)
	for i in mini(rows.size(), lines.size()):
		(rows[i] as Row).set_texts(String(lines[i][0]), String(lines[i][1]), String(lines[i][2]))


static func run_start() -> float:
	## When this run began: the last rebirth, or the first day for run 1.
	var t := float(Game.counters.get("run_started", 0.0))
	return t if t > 0.0 else Game.started_at


static func run_title() -> String:
	var day := int(maxf(0.0, Game.now() - run_start()) / 86400.0) + 1
	return "Run %d · day %d" % [Game.rebirths() + 1, day]


static func run_top() -> float:
	## The highest net worth this run (history is cleared at each rebirth).
	var top := Game.net_worth()
	for p in Game.history:
		if (p as Array).size() > 1:
			top = maxf(top, float(p[1]))
	return top


static func run_lines() -> Array:
	## [title, sub, value, reached, shown] for each This run row. Times are
	## from the start of the run (counters run_1b_s, run_10b_s), with the
	## fastest of any run under them (best_1b_s, best_10b_s); then the best
	## day (run_best_day). "Not yet" only when this run really hasn't got
	## there; a mark passed before its time was kept says "Reached".
	var c := Game.counters
	var top := run_top()
	var out: Array = []
	for t in [[1e9, "1b"], [1e10, "10b"]]:
		var v := float(c.get("run_%s_s" % t[1], 0.0))
		var best := float(c.get("best_%s_s" % t[1], 0.0))
		var reached := v > 0.0 or top >= float(t[0])
		var val := span_text(v) if v > 0.0 else ("Reached" if reached else "Not yet")
		out.append(["Time to %s" % Game.money_short(float(t[0])), ("Best %s" % span_text(best)) if best > 0.0 else "",
			val, reached, true])
	var day_best := float(c.get("best_day", 0.0))
	# Before a first rebirth this run is every run, so the all-time day counts.
	# After one, the row waits until the game keeps this run's best day.
	var known := c.has("run_best_day") or Game.rebirths() == 0
	var day := float(c.get("run_best_day", day_best if Game.rebirths() == 0 else 0.0))
	# The all-time best under it only when it is a different day's (it said
	# "Best day £3.7K" twice, a3 L19).
	out.append(["Best day", ("Best of all %s" % Game.money_short(day_best)) if day_best > day + 0.5 else "",
		Game.money_short(day) if day > 0.0 else "Not yet", day > 0.0, known])
	return out


static func span_text(s: float) -> String:
	## "3d 4h", "5h 20m", "40 min": how long something took (a computer: UI.dur).
	if Kit.desktop:
		return UI.dur(maxf(60.0, floorf(s / 60.0) * 60.0))
	var m := int(s / 60.0)
	if m < 60:
		return "%d min" % maxi(1, m)
	if m < 1440:
		return "%dh %02dm" % [m / 60, m % 60]
	return "%dd %dh" % [m / 1440, (m % 1440) / 60]


static func value_text(v: float, kind: String) -> String:
	match kind:
		"rate":
			return UI.per_h(v)
		"days":
			return "%d day%s" % [int(v), "" if int(v) == 1 else "s"]
		"count":
			return Game.group(int(v))
	return Game.money_short(v)


static func when_text(at: float, fallback: String) -> String:
	## "Set 27 Nov" (the year only when it isn't this one).
	if at <= 0.0:
		return fallback
	var d := Game.local_date(at)
	var now := Game.local_date(Game.now())
	if int(d["year"]) == int(now["year"]) and int(d["month"]) == int(now["month"]) and int(d["day"]) == int(now["day"]):
		return fallback   # set today: no date needed
	var s := "Set %d %s" % [int(d["day"]), MONTHS[int(d["month"]) - 1]]
	if int(d["year"]) != int(now["year"]):
		s += " %d" % int(d["year"])
	return s


# ---- desktop (Kit.desktop) ----------------------------------------------------
# The bests as figures across the top (highest net worth, this run's times,
# best day), then every all-time record in a table with the day it was set.

var _d_grid: GridContainer
var _d_cards: Array = []   # [value label, sub label] for: hero, run, then run_lines()
var _dt: DeskTable


func _build_desk() -> void:
	_d_grid = GridContainer.new()
	_d_grid.add_theme_constant_override("h_separation", 16)
	_d_grid.add_theme_constant_override("v_separation", 16)
	body.add_child(_d_grid)
	_d_cards.append(_desk_card("Highest net worth", "Any run", true))
	_d_cards.append(_desk_card("This run", "Since your last rebirth"))
	var tips := ["From the run start", "From the run start", "Most earned in a day"]
	var lines := run_lines()
	for i in range(lines.size()):
		_d_cards.append(_desk_card(String(lines[i][0]), tips[mini(i, tips.size() - 1)]))
	var tp := DeskPanel.new("All time", true)
	body.add_child(tp)
	_dt = DeskTable.new([
		# Fits beside Profile's list with the inspector open (a 1024 window).
		{"key": "name", "title": "Record", "min": 138, "semibold": true},
		{"key": "value", "title": "Best", "width": 142, "align": "right", "sortable": false},
		{"key": "when", "title": "Set", "width": 116, "align": "right", "tip": "The day it was set"},
	], "", true)
	_dt.selectable = false
	tp.body.add_child(_dt)
	# 1.10: Past runs, newest first.
	var pp := DeskPanel.new("Past runs", true)
	_dp_past = pp
	body.add_child(pp)
	_dt_past = DeskTable.new([
		{"key": "run", "title": "Run", "min": 138, "semibold": true},
		{"key": "how", "title": "Length and plan", "min": 138},
		{"key": "pts", "title": "Points", "width": 142, "align": "right", "sortable": false},
	], "", true)
	_dt_past.selectable = false
	pp.body.add_child(_dt_past)
	# A tall window: net worth over every run so far fills the foot (a4 #7).
	body.add_child(SpareChart.new(self, 1, "Net worth over time"))
	resized.connect(_desk_fit)
	_desk_fit()


func _desk_card(caption: String, tip: String, big := false) -> Array:
	var p := DeskPanel.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	DeskUI.tip(p, tip)
	_d_grid.add_child(p)
	p.body.add_theme_constant_override("separation", 2)
	p.body.add_child(DeskUI.caption(caption))
	var v := UI.display("", 32) if big else UI.label("", Kit.fs_figure() - 2, UI.TEXT, true)   # desktop-ok
	v.clip_text = true
	v.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	p.body.add_child(v)
	var s := UI.label("", Kit.fs_caption(), UI.SUB)
	s.clip_text = true
	s.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	p.body.add_child(s)
	return [v, s, p]


func _fit_column() -> void:
	super()
	if Kit.desktop:
		ProfilePage.desk_fit(self)


func _desk_fit() -> void:
	if _d_grid == null:
		return
	var w := size.x
	_d_grid.columns = 2 if w < 760.0 else (3 if w < 1100.0 else 5)


func _refresh_desk() -> void:
	if _dt == null:
		return
	var recs: Array = Game.records()
	var hero: Array = _d_cards[0]
	(hero[0] as Label).text = Game.money_short(float(recs[0][1]))
	(hero[0] as Label).add_theme_font_override("font", ProfilePage.caps_font((hero[0] as Label).text))
	var hw := when_text(float(recs[0][2]), "")
	(hero[1] as Label).text = hw if hw != "" else "Set today"
	var run: Array = _d_cards[1]
	(run[0] as Label).text = "Run %d" % (Game.rebirths() + 1)
	(run[1] as Label).text = "Day %d · started %s" % [int(maxf(0.0, Game.now() - run_start()) / 86400.0) + 1, when_text(run_start(), "today").trim_prefix("Set ")]
	var lines := run_lines()
	for i in range(lines.size()):
		var c: Array = _d_cards[i + 2]
		var ln: Array = lines[i]
		(c[0] as Label).text = String(ln[2])
		(c[0] as Label).add_theme_color_override("font_color", UI.TEXT if bool(ln[3]) else UI.SUB)
		(c[1] as Label).text = String(ln[1]) if String(ln[1]) != "" else " "
		(c[2] as Control).visible = bool(ln[4])
	var rows: Array = []
	var unset: Array = []   # still at nothing: one line, their names in its tooltip
	for i in range(1, recs.size()):
		var rec: Array = recs[i]
		var v := float(rec[1])
		var at := float(rec[2])
		if v <= 0.0:
			unset.append(String(rec[0]))
			continue
		rows.append({"id": "r%d" % i,
			"cells": {"name": String(rec[0]), "value": value_text(v, String(rec[3])), "when": "" if at <= 0.0 else when_text(at, "Today").trim_prefix("Set ")},
			"sort": {"when": at}})
	rows.append({"id": "days", "tip": "Days you opened the game",
		"cells": {"name": "Days played", "value": value_text(float(Game.days_played()), "days"), "when": ""}, "sort": {"when": -1.0}})
	if not unset.is_empty():
		rows.append({"id": "unset", "dim": true, "tip": ", ".join(unset),
			"cells": {"name": more_text(unset.size()), "value": "", "when": ""}, "sort": {"when": -2.0}})
	_dt.set_rows(rows)
	var past := past_lines()
	_dp_past.visible = not past.is_empty()
	var prow: Array = []
	for i in past.size():
		prow.append({"id": "p%d" % i, "sort": {"run": -float(i)}, "cells": {"run": String(past[i][0]), "how": String(past[i][1]), "pts": String(past[i][2])}})
	_dt_past.set_rows(prow)
