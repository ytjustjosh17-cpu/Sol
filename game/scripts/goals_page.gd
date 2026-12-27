class_name GoalsPage
extends Page
## What to do now first: rewards to claim, the daily gift, today's goals and
## the event. Then this week, this month and the season. The reward shows
## once, in each header. Wide screens: the second half is a second column.

var _day_title: Label
var _day_note: Label
var _week_title: Label
var _week_note: Label
var _month_note: Label
var _day_box: VBoxContainer
var _week_box: VBoxContainer
var _month_box: VBoxContainer
var _day_done: Label
var _week_done: Label
var _sig := ""
var _month_sig := ""
var _season_bar: SeasonBar
var _season_title: Label
var _season_note: Label
var _season_hint: Label
# Rewards calendar (1.3.x): seven boxes, a missed day just waits.
var _cal_best: Label
var _cal_strip: CalGrid   # the seven boxes, each with its day and what it pays
var _cal_claim: Button
var _cal_next: Label
var _cal_sig := ""


func _init() -> void:
	super("Goals", true)


# Wide screens (room for two 300 unit columns): two columns, the season, calendar and this
# month on the left, what to claim, today and this week on the right. On a
# phone the same nodes stack in today's order (this month last); turning the
# screen only moves them, never rebuilds them.
var _cols: AdaptiveCols
var _left: VBoxContainer
var _right: VBoxContainer


func build() -> void:
	Game.unlock_seen("goals")   # C1: looked at, so no more New
	if Kit.desktop:
		_build_desk()   # a dashboard (see the desktop part below)
		HorizonBand.attach(self)
		return
	wide = true   # two columns get up to 1040 (Page centres it); a phone held sideways the full width
	compact_title_land = true
	_cols = AdaptiveCols.new(2)
	body.add_child(_cols)
	_left = _col_box(_cols)
	_right = _col_box(_cols)
	# Finished goals, season rewards, day milestones and old gifts wait here
	# for a tap. Calendar gifts and monthly goals claim in their own cards.
	_left.add_child(GoalsClaims.new())   # every kind: the one place to claim
	_build_calendar()
	var d := _header(_left)
	_day_title = d[0]
	_day_note = d[1]
	_day_box = card(_left)
	var plan := card(_left)   # the run plan's step, on a run with a plan
	padded(plan, 16, 12).add_child(PlanCard.new(plan.get_parent() if plan.get_parent() != _left else plan))
	# 1.10 B4: the city event (or the next one).
	var ec := card(_left)
	padded(ec, 16, 12).add_child(CityEventCard.new())
	_event_card = ec.get_parent()
	_place_event()
	var w := _header(_right)
	_week_title = w[0]
	_week_note = w[1]
	_week_box = card(_right)
	var mo := _header(_right)
	(mo[0] as Label).text = "This month"
	_month_note = mo[1]
	_month_box = card(_right)
	# The weekly season bar last: goals, golden suns and the day's first tap fill it.
	var sc := card(_right)
	var sp0 := padded(sc, 16, 6)
	# The whole card is one tap: its sheet says what each prize is and how
	# points come (the icons alone said nothing, a3 L20).
	var tapw := PanelContainer.new()
	tapw.name = "SeasonInfo"
	tapw.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	sp0.add_child(tapw)
	var sp := VBoxContainer.new()
	sp.add_theme_constant_override("separation", 6)
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tapw.add_child(sp)
	var tb := UI.flat_button()
	tb.pressed.connect(func():
		Kit.tick()
		_season_info())
	tapw.add_child(tb)
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 6)
	sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sp.add_child(sh)
	_season_title = UI.label("Season", UI.FS_BODY, UI.TEXT, true)
	_season_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sh.add_child(_season_title)
	_season_note = UI.label("", UI.FS_CAPTION, UI.SUB)
	_season_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sh.add_child(_season_note)
	var chev := Icon.new("chevron", UI.sub(), 16.0)
	chev.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sh.add_child(chev)
	_season_bar = SeasonBar.new()
	_season_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sp.add_child(_season_bar)
	_season_hint = UI.label("", UI.FS_CAPTION, UI.SUB)
	_season_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sp.add_child(_season_hint)


func _col_box(into: Control) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	if into != null:
		into.add_child(v)
	return v


func entered() -> void:
	## Content arrives in order, card by card, as on any page.
	if _desk:
		Motion.enter_stagger([_dk_left, _dk_right])
		return
	var items: Array = [_title_label]
	items.append_array(_left.get_children())
	items.append_array(_right.get_children())
	Motion.enter_stagger(items)


func _header(parent: Control) -> Array:
	## Section title with a small line under it (reward once, then when it
	## resets), and a quiet right-hand note (hidden until it has text).
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	parent.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	var t := UI.label("", UI.FS_BODY, UI.TEXT, true)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t)
	var right := UI.label("", UI.FS_CAPTION, UI.SUB)
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right.visible = false
	top.add_child(right)
	var n := UI.label("", UI.FS_CAPTION, UI.SUB)
	v.add_child(n)
	return [t, n, right]


# ---- daily gift (the rewards calendar) --------------------------------------------------------

func _build_calendar() -> void:
	var hd := _header(_left)
	(hd[0] as Label).text = "Daily gift"
	(hd[1] as Label).visible = false   # no caption: the boxes say it
	_cal_best = hd[2]
	var c := card(_left)
	var p := padded(c, 12, 12)
	_cal_strip = CalGrid.new()
	p.add_child(_cal_strip)
	_cal_claim = button("Claim", false, _claim_calendar)
	_cal_claim.custom_minimum_size.y = UI.BTN_H
	p.add_child(_cal_claim)
	_cal_next = UI.label("", UI.FS_CAPTION, UI.SUB)
	_cal_next.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(_cal_next)


func _cal_waiting() -> Array:
	## [cash waiting, a Rush waiting] in calendar gifts (what Claim pays).
	var amt := 0.0
	var rush := false
	for rw in Game.rewards:
		if String(rw.get("key", "")).begins_with("cal:"):
			amt += float(rw.get("amount", 0.0))
			if String(rw.get("boost", "")) == "rush":
				rush = true
	return [amt, rush]


const GOAL_ICONS := {"taps": "earn", "earn": "coins", "boost": "bolt", "sun": "sparkle", "suns": "sparkle",
	"level": "level", "units": "plus", "expand": "stats", "deal": "pie", "service": "gear", "job": "business",
	"invest": "invest", "item": "items", "wheel": "diamond", "days": "clock", "goals": "list", "weeklies": "list"}


static func left_text(s: float) -> String:
	## The page's one time wording: "3d 15h left".
	return Light.clk(s) + " left"


static func note_text(reward: float, left_s: float, done: bool) -> String:
	## A list's header note; a finished list offers no more reward.
	if done:
		return "All done · " + left_text(left_s)
	return "+%s each · %s" % [Game.money_short(reward), left_text(left_s)]


static func _all_done(goals: Array) -> bool:
	for t in goals:
		if not bool(t["done"]):
			return false
	return not goals.is_empty()


static func how_for(id: String) -> String:
	## Data.goal_how, made to fit what is on screen now.
	if id == "units" and not Game.biz.is_empty():
		return "Buy units in a company on Business."
	if id == "deal" or id == "deals":
		var often := "One per %d to %d min." % [int(Data.DEAL_EVERY_MIN[0]), int(Data.DEAL_EVERY_MIN[1])]
		if not Game.deal.is_empty():
			return Data.act_words("A deal is waiting on Business. Tap it and take it.")
		return "Deals appear on Business. " + often
	return String(HOW_SHORT.get(id, Data.goal_how(id)))


# The Today rows' own shorter words for two of Data.GOAL_HOW's lines.
const HOW_SHORT := {"earn": "Income and taps count.", "item": "Buy any item on Items."}


static func season_text() -> String:
	## The season sheet: each prize in words, then how points come. All
	## numbers from Data and the game.
	var lines: Array = []
	for m in Game.season_milestones():
		var what := ""
		match String(m["kind"]):
			"cash":
				# r8: a claimed prize names no sum (it showed today's price, not what was paid).
				what = "Cash" if bool(m["claimed"]) else Game.money_short(float(m["amount"]))
			"rush":
				what = "Rush: " + rush_text()
			"frenzy":
				what = "Frenzy: taps ×%d for %d s" % [int(Data.FRENZY_MULT), int(Data.FRENZY_S)]
		lines.append("%d points: %s%s" % [int(m["pts"]), what, "  (got)" if bool(m["reached"]) else ""])
	var p: Dictionary = Data.SEASON_PTS
	lines.append("")
	lines.append("Points: daily goal %d, weekly goal %d, golden sun %d, first tap of the day %d." % [int(p["daily"]), int(p["weekly"]), int(p["sun"]), int(p["first_tap"])])
	return "\n".join(lines)


func _season_info() -> void:
	Kit.sheet("Season", season_text(), [{"text": "Close", "style": "plain"}])


static func goal_icon(id: String) -> String:
	## A glyph for the kind of goal (desktop lists), so rows tell apart at a
	## glance; the flag for a kind not listed.
	return String(GOAL_ICONS.get(id, "goal"))


static func rush_text() -> String:
	return Light.rush_text()


func _refresh_calendar() -> void:
	var st := Game.calendar_state()
	var best := maxi(int(float(Game.counters.get("best_streak", 0.0))), Game.streak)
	_cal_best.visible = best > 1
	_cal_best.text = "Best run %d days" % best
	var wt := _cal_waiting()
	var sig := str(st) + str(wt)
	if sig == _cal_sig:
		return
	_cal_sig = sig
	_cal_strip.set_days(st)
	var ready := bool(st["ready"])
	_cal_claim.visible = ready
	_cal_next.visible = not ready or bool(wt[1])
	if ready:
		var amt := float(wt[0])
		var parts: Array = []
		if amt > 0.0:
			parts.append(Game.money_short(amt))
		if bool(wt[1]):
			parts.append("Rush")
		_cal_claim.text = "Claim " + " and ".join(parts) if not parts.is_empty() else "Claim"
		if bool(wt[1]):
			_cal_next.text = "Rush: " + rush_text()   # the name alone said nothing
	else:
		_cal_next.text = "Next box when you play today"
		if bool(st["today"]):
			# After day 7 the boxes still show this week: say what next week's first pays.
			_cal_next.text = "Next box tomorrow" if int(st["next_box"]) > 0 else "Tomorrow, day 1: %s" % String(st["next"])


func _claim_calendar() -> void:
	var wt := _cal_waiting()
	var got := Game.claim_calendar()
	if got <= 0.0 and not bool(wt[1]):
		return
	Kit.haptic("success")
	Kit.sound("fanfare")
	if got > 0.0:
		Kit.toast("+" + Game.money_short(got), true)
		Kit.fly_money(_cal_claim.get_global_rect().get_center(), got)
	if bool(wt[1]):
		Kit.toast("Rush on: " + rush_text(), true)
	Game.flush_changes()


var _event_card: Control
var _event_home := -1


func _place_event() -> void:
	## A one-day event is gone tomorrow, so on its day it sits above Today;
	## won, or on any other day, the city event keeps its place below.
	if _event_home < 0:
		_event_home = _event_card.get_index()
	var ev := Game.week_event()
	var want: int = _day_title.get_parent().get_parent().get_index() if not ev.is_empty() and not bool(ev["won"]) else _event_home
	if _event_card.get_index() > want or (want == _event_home and _event_card.get_index() != want):
		_left.move_child(_event_card, want)


func refresh() -> void:
	if _desk:
		_refresh_desk()
		return
	if _day_box == null:
		return
	var top_pts := 0
	if not Data.SEASON.is_empty():
		top_pts = int(Data.SEASON[Data.SEASON.size() - 1][0])
	_season_title.text = "Season"
	_season_note.text = left_text(Game.season_week_left_s())
	_season_hint.text = "%d of %d points this week" % [mini(int(Game.season_pts()), top_pts), top_pts]
	_season_bar.refresh()
	_refresh_calendar()
	var left := 86400.0 - fposmod(Game._local_now(), 86400.0)
	# A finished list says so in its own "All done" row, once.
	_day_note.text = "" if _all_done(Game.daily_tasks()) else note_text(Game.daily_reward(), left, false)
	_week_note.text = "" if _all_done(Game.weekly_tasks()) else note_text(Game.weekly_reward(), Game.week_left(), false)
	_month_note.text = note_text(Game.monthly_reward(), Game.month_left(), _all_done(Game.monthly_goals()))
	_day_title.text = "Today"
	_place_event()
	refresh_done_text()
	_week_title.text = "This week"
	var mg := Game.monthly_goals()
	# Rebuild on progress or a claim, not on the open reward (it follows income).
	var msig := ""
	for g in mg:
		msig += "%s:%s:%s:%s:%s|" % [g["id"], g["have"], g["done"], g["claimed"], g["reward"] if g["done"] else 0]
	if msig != _month_sig:
		_month_sig = msig
		_fill_month(mg)
	# Rebuild rows only when something changed, so the page doesn't flicker.
	var sig := str(Game.daily_tasks()) + str(Game.weekly_tasks()) + how_for("units") + how_for("deal")
	if sig == _sig:
		return
	_sig = sig
	_fill(_day_box, Game.daily_tasks())
	_fill(_week_box, Game.weekly_tasks())


func _fill_month(goals: Array) -> void:
	for ch in _month_box.get_children():
		ch.queue_free()
	# Same order as the list in the game (claim_monthly takes that index).
	for i in range(goals.size()):
		if i > 0:
			separator(_month_box, 16)
		var g: Dictionary = goals[i]
		var t := {"id": g["id"], "text": g["text"], "goal": g["need"], "progress": g["have"],
			"done": g["done"], "money": false}
		var idx := i
		var waiting: bool = g["done"] and not g["claimed"]
		_month_box.add_child(GoalRow.new(t, float(g["reward"]) if waiting else -1.0, func(): _claim_month(idx), true))


func _claim_month(i: int) -> void:
	var got := Game.claim_monthly(i)
	if got <= 0.0:
		return
	Kit.haptic("success")
	Kit.sound("fanfare")
	Kit.toast("+" + Game.money_short(got), true)
	Game.flush_changes()


func refresh_done_text() -> void:
	if is_instance_valid(_day_done):
		_day_done.text = "All done · " + left_text(86400.0 - fposmod(Game._local_now(), 86400.0))
	if is_instance_valid(_week_done):
		_week_done.text = "All done · " + left_text(Game.week_left())


func _fill(box: VBoxContainer, tasks: Array) -> void:
	for ch in box.get_children():
		ch.queue_free()
	var all_done := true
	for t in tasks:
		if not t["done"]:
			all_done = false
	if all_done and not tasks.is_empty():
		var m := MarginContainer.new()
		m.add_theme_constant_override("margin_left", 16)
		m.add_theme_constant_override("margin_right", 16)
		m.custom_minimum_size = Vector2(0, UI.ROW_H)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		m.add_child(h)
		var ic := Icon.new("check", UI.TEXT, 22.0)
		ic.set_style(UI.TEXT, true)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(ic)
		var l := UI.label("", UI.FS_SECONDARY, UI.TEXT)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		h.add_child(l)
		if box == _day_box:
			_day_done = l
		else:
			_week_done = l
		box.add_child(m)
		refresh_done_text()
		return
	# Goals still to do first; finished ones (or ones waiting to be claimed)
	# sink to the bottom, quiet, with a tick.
	var order: Array = tasks.duplicate()
	order.sort_custom(func(a, b): return int(GoalRow.finished(a)) < int(GoalRow.finished(b)))
	for i in range(order.size()):
		if i > 0:
			separator(box, 16)
		box.add_child(GoalRow.new(order[i], -1.0, Callable(), box == _week_box))


# ---- desktop (Kit.desktop) -------------------------------------------------------
# The PC home for daily tasks and challenges. On the left, what to do, in
# the order it resets: today, this week, this month. On the right, what you
# get: rewards waiting to claim, the rewards calendar, the week's season
# and your record. Goals are table rows with no header (a glyph for the
# kind, a bar, the count, the reward in the tooltip); a click goes where you
# can work on one. The page starts at the shared left edge and stops at
# Kit.content_max(). Phones never build any of this.


var _desk := false
var _dk_left: VBoxContainer
var _dk_right: VBoxContainer
var _dk_season: DeskPanel
var _dk_season_pts: Label
var _dk_cal: DeskPanel
var _dk_today: DeskPanel
var _dk_week: DeskPanel
var _dk_month: DeskPanel
var _dk_tables := {}   # "day", "week", "month" -> DeskTable
var _dk_cells := {}    # "<list>:<id>:<part>" -> Control kept for the table's cells
var _dk_claims: ClaimList
var _dk_record: DeskPanel
var _dk_rec := {}   # stat key -> DeskPanel.Stat


func _build_desk() -> void:
	_desk = true
	wide = true
	resized.connect(_desk_unstick)
	# Two columns. On the left, what to do: today first, then this week and
	# this month. On the right, what you get: rewards to claim, the daily
	# gift calendar, the week's season and your record.
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 16)
	body.add_child(cols)
	_dk_left = VBoxContainer.new()
	_dk_right = VBoxContainer.new()
	for c in [_dk_left, _dk_right]:
		c.add_theme_constant_override("separation", 16)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		cols.add_child(c)
	_dk_left.size_flags_stretch_ratio = 1.5
	_dk_today = _desk_list_panel("Today", "day")
	_dk_today.name = "TodayPanel"
	_dk_left.add_child(_dk_today)
	_day_note = _dk_today.header_right.get_child(0)
	_dk_week = _desk_list_panel("This week", "week")
	_dk_left.add_child(_dk_week)
	_week_note = _dk_week.header_right.get_child(0)
	_dk_month = _desk_list_panel("This month", "month")
	_dk_left.add_child(_dk_month)
	_month_note = _dk_month.header_right.get_child(0)
	_month_box = _dk_month.body   # where tests and the shots look for this month
	_build_desk_medals()
	_dk_claims = GoalsClaims.new()
	_dk_right.add_child(_dk_claims)
	var plp := DeskPanel.new("Run plan")
	plp.body.add_child(PlanCard.new(plp))
	_dk_right.add_child(plp)
	var evp := DeskPanel.new("City event")   # 1.10 B4 (padded: the card has no rows of its own padding)
	evp.body.add_child(CityEventCard.new())
	_dk_right.add_child(evp)
	_build_desk_calendar()
	_build_desk_season()
	_build_desk_record()


const NEAR_MEDALS := 4   # rows in "Close to a medal"
var _dk_medals: DeskPanel
var _dk_medal_note: Label


func _build_desk_medals() -> void:
	## The medals nearest to done, one per kind, under this month: what to
	## aim for next, so the left column carries on rather than stopping.
	_dk_medals = DeskPanel.new("Close to a medal", true)
	_dk_medals.name = "MedalsPanel"
	_dk_medal_note = DeskUI.caption("")
	_dk_medals.header_right.add_child(_dk_medal_note)
	var t := DeskTable.new([
		{"key": "goal", "title": "Medal", "min": 200, "ratio": 1.6},
		{"key": "prog", "title": "Progress", "min": 44},
		{"key": "count", "title": "", "width": 128, "align": "right", "sortable": false},
	])
	t.selectable = false
	t.set_header_visible(false)
	t.row_clicked.connect(func(_id):
		Kit.tick()
		push_page.emit(Lazy.page(Lazy.ACHIEVEMENTS_PAGE)))   # opens the Achievements section
	_dk_medals.body.add_child(t)
	_dk_tables["medals"] = t
	_dk_left.add_child(_dk_medals)


static func near_medals(n: int) -> Array:
	## The `n` locked achievements closest to done, at most one of each kind:
	## [{id, title, m, p (0..1)}], nearest first.
	var vals := {}
	var best := {}
	for a in Game.achievements():
		if Game.achieved.has(a["id"]):
			continue
		var m := String(a["m"])
		if not vals.has(m):
			vals[m] = Game.metric(m)
		var p := clampf(float(vals[m]) / maxf(float(a["goal"]), 0.000001), 0.0, 0.999)
		if not best.has(m) or p > float(best[m]["p"]):
			best[m] = {"id": String(a["id"]), "title": String(a["title"]), "m": m, "p": p}
	var out: Array = best.values()
	out.sort_custom(func(x, y): return float(x["p"]) > float(y["p"]))
	return out.slice(0, n)


func _refresh_desk_medals() -> void:
	_dk_medal_note.text = "%d of %d medals" % [Game.achieved.size(), Game.achievements().size()]
	var rows: Array = []
	for it in near_medals(NEAR_MEDALS):
		var id := String(it["id"])
		var frac := float(it["p"])
		var bar := _desk_cell("medals:%s:bar" % id, func():
			var b := EarnDesk.Bar.new()
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			return b) as EarnDesk.Bar
		bar.set_value(frac, UI.TEXT)
		var lead := _desk_cell("medals:%s:lead" % id, func():
			var ic := Icon.new("trophy", UI.SUB, 18.0)
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			return ic)
		var how := Game.ach_how(String(it["m"]))
		rows.append({"id": id, "cells": {"goal": String(it["title"]), "prog": bar, "count": "%d%%" % int(floor(frac * 100.0))},
			"sort": {"goal": String(it["title"]), "prog": frac}, "lead": lead,
			"tip": "%s: %d%% there.%s Click for every medal." % [String(it["title"]), int(floor(frac * 100.0)), (" " + how) if how != "" else ""]})
	(_dk_tables["medals"] as DeskTable).set_rows(rows)


func _build_desk_season() -> void:
	## The week's season: points over the milestones, how they fill in the tooltip.
	_dk_season = DeskPanel.new("Season")
	_dk_season.name = "SeasonPanel"
	_dk_right.add_child(_dk_season)
	_season_note = DeskUI.caption("")
	_dk_season.header_right.add_child(_season_note)
	var pr := HBoxContainer.new()
	pr.add_theme_constant_override("separation", 8)
	_dk_season.body.add_child(pr)
	_dk_season_pts = UI.label("", Kit.fs_figure(), UI.TEXT, true)
	pr.add_child(_dk_season_pts)
	var pc := DeskUI.caption("points")
	pc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pr.add_child(pc)
	_season_bar = SeasonBar.new()
	_season_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dk_season.body.add_child(_season_bar)
	_season_hint = DeskUI.caption("")   # hidden: the words live in the tooltip
	_season_hint.visible = false
	_dk_season.body.add_child(_season_hint)
	DeskUI.tip(_dk_season, "Goals, golden suns and the first tap each day add points. Resets weekly.")


func _build_desk_record() -> void:
	## What you have done over time, from counters the game already keeps.
	_dk_record = DeskPanel.new("Your record")
	_dk_record.name = "RecordPanel"
	_dk_right.add_child(_dk_record)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 12)
	_dk_record.body.add_child(grid)
	for it in [["days", "Days played"], ["goals", "Goals finished"], ["suns", "Golden suns"],
			["badge", "Next badge"], ["weeks", "Gift weeks"]]:
		var st := DeskPanel.Stat.new(String(it[1]), "", false, 18)
		st.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(st)
		_dk_rec[it[0]] = st


func _refresh_desk_record() -> void:
	var c: Dictionary = Game.counters
	var days := int(float(c.get("days_played", 0.0)))
	(_dk_rec["days"] as DeskPanel.Stat).set_value(str(days))
	_dk_rec["days"].tooltip_text = "Days you opened Sol. It never resets."
	var next := -1
	for d in Data.DAYS_MILESTONES:
		if int(d) > days:
			next = int(d)
			break
	(_dk_rec["badge"] as DeskPanel.Stat).set_value("Day %d" % next if next > 0 else "All", UI.TEXT if next > 0 else UI.SUB)
	_dk_rec["badge"].tooltip_text = ("At %d days played: a gift of about %s h of income waits in To claim." % [next, str(snappedf(Data.DAYS_REWARD_H, 0.1)).trim_suffix(".0")]) if next > 0 else "Every days-played badge is yours."
	(_dk_rec["goals"] as DeskPanel.Stat).set_value(str(int(float(c.get("goals_done", 0.0)))))
	_dk_rec["goals"].tooltip_text = "Daily and weekly goals finished, all time."
	(_dk_rec["weeks"] as DeskPanel.Stat).set_value(str(int(float(c.get("cal_weeks", 0.0)))))
	_dk_rec["weeks"].tooltip_text = "Full weeks of the rewards calendar: all seven boxes."
	(_dk_rec["suns"] as DeskPanel.Stat).set_value(str(int(float(c.get("suns", 0.0)))))
	_dk_rec["suns"].tooltip_text = "Golden suns caught, all time."


func _fit_column() -> void:
	## Desktop: the shared content rule. The page starts at the sidebar plus
	## Kit's margin and runs to Kit.content_max(), left-aligned (Page centres wide
	## pages; the title moves with the panels).
	super()
	if not _desk or _margin == null or scroll == null:
		return
	var sides := Kit.desk_sides(_scroll_room())   # the shared edges: steady when the inspector opens
	var m := sides.x
	var right := sides.y
	_margin.add_theme_constant_override("margin_left", int(m))
	_margin.add_theme_constant_override("margin_right", int(right))
	if header != null:
		header.offset_left = m
		header.offset_right = -right


func _desk_unstick() -> void:
	## Page centres a wide page with margins worked out from the scroll's
	## width; when the window shrinks, those margins plus two columns can keep
	## the scroll wider than the page. Start from the plain margin, so the
	## scroll can shrink, then let Page centre it again.
	if _margin == null:
		return
	_margin.add_theme_constant_override("margin_left", int(Kit.desk_sides(0.0).x))
	_margin.add_theme_constant_override("margin_right", int(Kit.desk_sides(0.0).x))
	_fit_column.call_deferred()


func _build_desk_calendar() -> void:
	_dk_cal = DeskPanel.new("Daily gift")
	_dk_cal.name = "CalendarPanel"
	_dk_right.add_child(_dk_cal)
	_cal_best = DeskUI.caption("")
	_dk_cal.header_right.add_child(_cal_best)
	DeskUI.tip(_dk_cal, "A box fills each day you play. A missed day just waits.")
	_cal_strip = CalGrid.new()
	_dk_cal.body.add_child(_cal_strip)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	foot.custom_minimum_size.y = Kit.ctrl_h()
	_dk_cal.body.add_child(foot)
	_cal_next = UI.label("", Kit.fs_secondary(), UI.SUB)
	_cal_next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cal_next.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(_cal_next)
	_cal_claim = DeskUI.button("Claim", "secondary")
	_cal_claim.focus_mode = Control.FOCUS_NONE
	_cal_claim.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_cal_claim.pressed.connect(_claim_calendar)
	foot.add_child(_cal_claim)


func _desk_list_panel(title: String, list: String) -> DeskPanel:
	## A panel holding one list of goals as a table: the goal, a bar, the count.
	var p := DeskPanel.new(title, true)
	p.header_right.add_child(DeskUI.caption(""))
	var t := DeskTable.new([
		{"key": "goal", "title": "Goal", "min": 200, "ratio": 1.6},   # goal names stay whole on the smallest window
		{"key": "prog", "title": "Progress", "min": 44, "tip": "How far along it is"},
		{"key": "count", "title": "", "width": 128, "align": "right", "sortable": false},
	])
	t.selectable = false
	t.row_clicked.connect(func(id): _desk_go(list, String(id)))
	# The same Goal / Progress header over all three lists says nothing new:
	# none at all (a glyph, the goal, its bar and count read without one).
	t.set_header_visible(false)
	p.body.add_child(t)
	_dk_tables[list] = t
	return p


func _desk_cell(key: String, make: Callable) -> Control:
	if not _dk_cells.has(key) or not is_instance_valid(_dk_cells[key]):
		_dk_cells[key] = make.call()
	return _dk_cells[key]


func _desk_rows(list: String, tasks: Array, reward: float) -> Array:
	## Table rows for daily or weekly tasks (or this month's, made to look alike).
	var rows: Array = []
	var i := 0
	for t in tasks:
		var id := String(t["id"])
		var done := GoalRow.finished(t)
		var g := float(t["goal"])
		var p := minf(float(t["progress"]), g)
		var frac := clampf(p / g, 0.0, 1.0) if g > 0.0 else 1.0
		var money := bool(t.get("money", false))
		var waiting := float(t.get("claim", -1.0))
		var bar := _desk_cell("%s:%s:bar" % [list, id], func():
			var b := EarnDesk.Bar.new()
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			return b) as EarnDesk.Bar
		bar.set_value(frac, UI.TEXT)
		bar.visible = not done or waiting >= 0.0   # a finished goal has no bar (as on a phone)
		var lead := _desk_cell("%s:%s:lead:%s" % [list, id, done], func():
			var ic := Icon.new("check" if done else goal_icon(id), UI.TEXT if done else UI.SUB, 18.0)
			ic.set_style(UI.TEXT if done else UI.SUB, done)
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			return ic)
		var count = "Done" if done else "%s / %s" % [GoalRow._n(p, money), GoalRow._n(g, money)]
		if waiting >= 0.0:
			var key := "%s:%s:claim" % [list, id]
			var b := _desk_cell(key, func():
				var cb := DeskUI.button("", "secondary")
				cb.focus_mode = Control.FOCUS_NONE
				cb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				cb.custom_minimum_size.y = 28
				cb.pressed.connect(func(): _desk_go(list, id))
				return cb) as Button
			b.text = "Claim " + Game.money_short(waiting)
			count = b
		var stay := GoalRow.STAY.has(id)
		var tip := "%s: %s of %s." % [Data.act_words(String(t["text"])), GoalRow._n(p, money), GoalRow._n(g, money)]
		if how_for(String(t["id"])) != "":
			tip += "\n" + how_for(String(t["id"]))
		if waiting >= 0.0:
			tip += " Done: click to claim %s." % Game.money_short(waiting)
		elif done:
			tip += " Done."
		else:
			tip += " Pays %s when done.%s" % [Game.money_short(reward), "" if stay else " Click to go there."]
		rows.append({"id": id, "cells": {"goal": Data.act_words(String(t["text"])), "prog": bar, "count": count},
			"sort": {"goal": "%d%s" % [int(done), Data.act_words(String(t["text"]))], "prog": frac},
			"lead": lead, "dim": done and waiting < 0.0, "tip": tip, "order": i})
		i += 1
	# Still to do first, finished ones after (as on a phone).
	rows.sort_custom(func(a, b):
		if bool(a["dim"]) != bool(b["dim"]):
			return not bool(a["dim"])
		return int(a["order"]) < int(b["order"]))
	return rows


func _refresh_desk() -> void:
	var top_pts := 0
	if not Data.SEASON.is_empty():
		top_pts = int(Data.SEASON[Data.SEASON.size() - 1][0])
	_season_note.text = left_text(Game.season_week_left_s())
	_dk_season_pts.text = "%d/%d" % [mini(int(Game.season_pts()), top_pts), top_pts]
	_season_bar.refresh()
	_refresh_calendar()
	if _cal_claim.visible:
		_cal_next.text = ""
		_cal_next.visible = true
	_refresh_desk_record()
	_refresh_desk_medals()
	var left := 86400.0 - fposmod(Game._local_now(), 86400.0)
	_day_note.text = note_text(Game.daily_reward(), left, _all_done(Game.daily_tasks()))
	_week_note.text = note_text(Game.weekly_reward(), Game.week_left(), _all_done(Game.weekly_tasks()))
	_month_note.text = note_text(Game.monthly_reward(), Game.month_left(), _all_done(Game.monthly_goals()))
	(_dk_tables["day"] as DeskTable).set_rows(_desk_rows("day", Game.daily_tasks(), Game.daily_reward()))
	(_dk_tables["week"] as DeskTable).set_rows(_desk_rows("week", Game.weekly_tasks(), Game.weekly_reward()))
	var mt: Array = []
	for g in Game.monthly_goals():
		var waiting: bool = g["done"] and not g["claimed"]
		mt.append({"id": g["id"], "text": g["text"], "goal": g["need"], "progress": g["have"],
			"done": g["done"], "money": false, "claim": float(g["reward"]) if waiting else -1.0})
	(_dk_tables["month"] as DeskTable).set_rows(_desk_rows("month", mt, Game.monthly_reward()))
	_prune_cells()


func _prune_cells() -> void:
	## A kept cell no table shows any more (a goal's lead once it is done, a
	## Claim button once claimed, a medal no longer near) is out of the tree:
	## free it, or it is an orphan node for good (1.8: the owner's report,
	## orphan nodes 3 to 45 in a session). It is made again if needed.
	for k in _dk_cells.keys():
		var c = _dk_cells[k]
		if not is_instance_valid(c):
			_dk_cells.erase(k)
		elif (c as Node).get_parent() == null:
			(c as Node).queue_free()
			_dk_cells.erase(k)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for c in _dk_cells.values():
			if is_instance_valid(c) and (c as Node).get_parent() == null:
				(c as Node).free()


func _desk_go(list: String, id: String) -> void:
	## A click on a goal: claim it (a month goal that waits), else go where
	## you can work on it (as GoalRow does on a phone).
	if list == "month":
		var mg: Array = Game.monthly_goals()
		for i in range(mg.size()):
			if String(mg[i]["id"]) == id and mg[i]["done"] and not mg[i]["claimed"]:
				_claim_month(i)
				return
	var tasks: Array = Game.daily_tasks() if list == "day" else (Game.weekly_tasks() if list == "week" else [])
	for t in tasks:
		if String(t["id"]) == id and GoalRow.finished(t):
			return
	if GoalRow.STAY.has(id):
		return
	var main := get_tree().root.get_node_or_null("Main")
	if main and main.has_method("show_page"):
		Kit.tick()
		main.show_page(int(GoalRow.TAB.get(id, 0)))
		if id == "wheel" and main.has_method("push"):
			main.push(Lazy.casino_page())


class GoalsClaims extends ClaimList:
	## The Goals page's "To claim": calendar gifts and this month's goals have
	## their own Claim on this page, so they aren't listed twice. (r12: last
	## month's have no row any more: hidden here too, nothing could claim them.)
	func _mine() -> Array:
		var out: Array = []
		var month: Array = Game.monthly.get("tasks", []).map(func(t): return String(t.get("key", "")))
		for r in super():
			var k := String(r.get("key", ""))
			if not k.begins_with("cal:") and not month.has(k):
				out.append(r)
		return out

	func _rows() -> Array:
		## Several achievements stand as one row, last, so they never push
		## a goal or an ended term out of the first few.
		var out: Array = []
		var ach: Array = []
		for r in _mine():
			(ach if String(r.get("kind", "")) == "ach" else out).append(r)
		if ach.size() < 2:
			return out + ach
		var sum := 0.0
		var keys: Array = []
		for r in ach:
			sum += float(r.get("amount", 0.0))
			keys.append(String(r["key"]))
		out.append({"key": "ach:all", "kind": "ach", "title": "%d achievements" % ach.size(), "amount": sum, "keys": keys})
		return out


class CalGrid extends Container:
	## The seven days (1.13): four across then three on a phone, all seven in
	## a row where there is room, fewer where an amount needs it. The last
	## day, the biggest gift, fills what is left of its row.
	const GAP := 6.0
	const ROOMY := 64.0   # seven across only when each box is at least this wide
	var boxes: Array = []
	var cols := 4

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		for i in range(Data.CAL_REWARDS.size()):
			var bx := CalBox.new(true)
			add_child(bx)
			boxes.append(bx)

	func set_days(st: Dictionary) -> void:
		var rw: Array = st["rewards"]
		for i in range(boxes.size()):
			var r: Dictionary = rw[i]
			(boxes[i] as CalBox).set_look(i + 1, bool(r["done"]), i == int(st["box"]), String(r["kind"]) == "rush", String(r["label"]))
		queue_sort()

	func _across() -> int:
		## The most columns every box still fits in.
		var need := 0.0
		for bx in boxes:
			need = maxf(need, (bx as Control).get_combined_minimum_size().x)
		for n in [boxes.size(), 4, 3]:
			var w := (size.x - GAP * float(n - 1)) / float(n)
			if w >= need and (n < 7 or w >= ROOMY):
				return n
		return 2

	func _box_h() -> float:
		var h := 0.0
		for bx in boxes:
			h = maxf(h, (bx as Control).get_combined_minimum_size().y)
		return h

	func _get_minimum_size() -> Vector2:
		var rows := ceili(float(boxes.size()) / float(cols))
		return Vector2(0, _box_h() * float(rows) + GAP * float(rows - 1))

	func _notification(what: int) -> void:
		if what != NOTIFICATION_SORT_CHILDREN or size.x < 2.0:
			return
		var n := _across()
		if n != cols:
			cols = n   # (it hangs on the width alone, so the new height can't change it back)
			update_minimum_size()
		var w := (size.x - GAP * float(cols - 1)) / float(cols)
		var h := _box_h()
		for i in range(boxes.size()):
			var at := Vector2(float(i % cols) * (w + GAP), float(i / cols) * (h + GAP))
			var last := i == boxes.size() - 1
			fit_child_in_rect(boxes[i], Rect2(at, Vector2(size.x - at.x if last else w, h)))


class CalBox extends Control:
	## One calendar day: an outline box, ticked only once its gift is claimed.
	## A gift still waiting has a bright edge and no tick. Big (Goals): the day
	## over what it pays. Small (Earn on a computer): the day number, or the
	## bolt on the Rush day.
	var _n := 1
	var _done := false      # claimed
	var _waiting := false   # filled, its gift not claimed yet
	var _today := false
	var _rush := false
	var _ic: Icon
	var _day: Label         # big only
	var _amt: Label

	func _init(big := false) -> void:
		custom_minimum_size = Vector2(0, 44)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ic = Icon.new("check", UI.TEXT, 20.0)
		_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_ic)
		if big:
			custom_minimum_size.y = 0
			_day = UI.label("", Kit.fs_caption(), UI.sub())
			_amt = UI.label("", Kit.fs_body() if Kit.desktop else UI.FS_SECONDARY, UI.sub(), true)
			for l: Label in [_day, _amt]:
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				add_child(l)
				l.minimum_size_changed.connect(update_minimum_size)
		resized.connect(_place)

	func _get_minimum_size() -> Vector2:
		if _day == null:
			return Vector2.ZERO
		var a := _day.get_combined_minimum_size()
		var b := _amt.get_combined_minimum_size()
		return Vector2(maxf(a.x, b.x) + 12.0, maxf(56.0 if Kit.desktop else 64.0, a.y + b.y + 14.0))

	static func waits(n: int) -> bool:
		## True while day n's gift is filled and not claimed.
		return bool(Game.calendar_state()["rewards"][n - 1]["waiting"])

	func set_look(n: int, done: bool, today: bool, rush: bool, amount := "") -> void:
		_n = n
		_waiting = done and waits(n)
		_done = done and not _waiting
		_today = today
		_rush = rush
		var lit := _waiting or (_today and not _done)
		if _day != null:
			_day.text = "Day %d" % n
			_amt.text = amount
			_amt.modulate.a = 0.0 if _done else 1.0   # the tick stands in its place (its room stays, so the boxes keep their size)
			_amt.add_theme_color_override("font_color", UI.TEXT if lit else UI.sub())
			_day.add_theme_color_override("font_color", UI.TEXT if lit else UI.sub())
		_ic.visible = _done or (rush and _day == null)
		_ic.kind = "bolt" if rush and _day == null else "check"   # the Rush day keeps its bolt, filled once claimed
		_ic.set_style(UI.TEXT if lit or _done else UI.sub(), _done or (_waiting and rush))
		_ic.queue_redraw()
		_place()
		queue_redraw()

	func _place() -> void:
		_ic.position = (size - Vector2(20, 20)) / 2.0
		if _day == null:
			return
		var a := _day.get_combined_minimum_size().y
		var b := _amt.get_combined_minimum_size().y
		var y := (size.y - a - b) / 2.0
		_day.position = Vector2(0, y)
		_day.size = Vector2(size.x, a)
		_amt.position = Vector2(0, y + a)
		_amt.size = Vector2(size.x, b)
		_ic.position = Vector2(size.x / 2.0 - 10.0, y + a + (b - 20.0) / 2.0)

	func _draw() -> void:
		var r := Rect2(Vector2(1, 1), size - Vector2(2, 2))
		var sb := StyleBoxFlat.new()
		var lit := _waiting or (_today and not _done)
		sb.bg_color = Color(0, 0, 0, 0)
		sb.border_color = UI.TEXT if lit else (UI.RAISED if _done else UI.DIM)
		sb.set_border_width_all(2 if lit else 1)
		sb.set_corner_radius_all(10)
		draw_style_box(sb, r)
		if _day == null and not (_done or _rush):
			var f := UI.REG
			var s := str(_n)
			var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
			draw_string(f, Vector2((size.x - w) / 2.0, size.y / 2.0 + 5.5), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UI.TEXT if lit else UI.sub())


class GoalRow extends Button:
	## Tap a goal to go where you can work on it. A monthly goal that is done
	## and waiting shows its Claim here instead (tap the row to claim).
	const TAB := {"taps": 0, "earn": 0, "boost": 0, "sun": 0, "level": 0, "suns": 0,
		"units": 1, "expand": 1, "deal": 1, "service": 1, "job": 1, "invest": 2, "item": 3, "wheel": 3}
	const X0 := 16.0   # where the words and the bar start
	const STAY := ["days", "goals", "weeklies"]   # done by playing or on this page: nowhere to go
	var t: Dictionary

	static func finished(task: Dictionary) -> bool:
		## Done, or full and waiting in To claim: either way nothing left to do.
		return bool(task["done"]) or float(task["progress"]) >= float(task["goal"])

	func _init(task: Dictionary, claim_amt := -1.0, on_claim: Callable = Callable(), short := false) -> void:
		## short: no "how" line (this week and month; today's rows teach it).
		t = task.duplicate()
		t["done"] = finished(task)
		var waiting := claim_amt >= 0.0 and on_claim.is_valid()
		var stay := STAY.has(String(t["id"]))
		var how := GoalsPage.how_for(String(t["id"]))
		var tall: bool = how != "" and not t["done"] and not short
		custom_minimum_size = Vector2(0, 56 if t["done"] else (84 if tall else 64))
		focus_mode = Control.FOCUS_NONE
		flat = true
		for st in ["normal", "hover", "focus", "disabled"]:
			add_theme_stylebox_override(st, StyleBoxEmpty.new())
		add_theme_stylebox_override("pressed", UI.box(Color(UI.TEXT, 0.05), 0))
		pressed.connect(func():
			if waiting:
				on_claim.call()
				return
			if t["done"] or stay:
				return
			var main := get_tree().root.get_node_or_null("Main")
			if main and main.has_method("show_page"):
				Kit.tick()
				main.show_page(int(TAB.get(String(t["id"]), 0)))
				if String(t["id"]) == "wheel" and main.has_method("push"):
					main.push(Lazy.casino_page()))   # the daily wheel is in the casino
		var done: bool = t["done"]
		# No glyph in front: every goal had the same flag. A finished one has
		# its tick at the right, where the others have their chevron.
		var l := UI.label(Data.act_words(String(t["text"])), UI.FS_SECONDARY, UI.TEXT if not done else UI.SUB)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # a long goal wraps (the row grows), never "..."
		l.position = Vector2(X0, 17 if done else 12)
		add_child(l)
		var hl: Label = null
		if tall:
			hl = UI.label(how, UI.FS_CAPTION, UI.SUB)   # what to do and where
			hl.name = "How"
			hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			hl.position = Vector2(X0, 36)
			hl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(hl)
		var g := float(t["goal"])
		var p := minf(float(t["progress"]), g)
		var money: bool = t.get("money", false)
		var cnt := UI.label("Done" if done else "%s/%s" % [_n(p, money), _n(g, money)], UI.FS_CAPTION, UI.SUB)
		cnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		cnt.name = "Count"
		if waiting:
			# The one Claim look of the claim lists: an outline pill with the amount.
			cnt.text = "Claim +" + Game.money_short(claim_amt)
			cnt.add_theme_color_override("font_color", UI.TEXT)
			cnt.add_theme_font_override("font", UI.SEMI)
			var sb := ClaimList.claim_pill_box()
			sb.content_margin_left = 12
			sb.content_margin_right = 12
			cnt.add_theme_stylebox_override("normal", sb)
			cnt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			l.add_theme_color_override("font_color", UI.TEXT)
		add_child(cnt)
		var chev: Icon = null
		if done and not waiting:
			chev = Icon.new("check", UI.TEXT, 16.0)
			chev.set_style(UI.TEXT, true)
			add_child(chev)
		elif not done and not stay:
			chev = Icon.new("chevron", UI.DIM, 16.0)
			add_child(chev)
		resized.connect(func():
			var right := size.x - (38.0 if chev else 16.0)
			var cw := cnt.get_minimum_size().x + 2.0
			var chh := 32.0 if waiting else 20.0
			cnt.size = Vector2(cw, chh)
			cnt.position = Vector2(right - cw, (size.y - chh) / 2.0 if waiting else (17.0 if done else 14.0))
			l.size = Vector2(maxf(0.0, right - cw - 12 - X0), 22)
			var extra := 0.0   # lines past the first, in the title and in the how line
			var ln := maxi(1, l.get_line_count())
			l.size.y = 22.0 + float(ln - 1) * l.get_line_height()
			extra += float(ln - 1) * l.get_line_height()
			if hl:
				hl.size = Vector2(maxf(0.0, size.x - 16.0 - X0), 18)
				var hn := maxi(1, hl.get_line_count())
				hl.size.y = 18.0 + float(hn - 1) * hl.get_line_height()
				hl.position.y = 36.0 + float(ln - 1) * l.get_line_height()
				extra += float(hn - 1) * hl.get_line_height()
			var want := (56.0 if t["done"] else (84.0 if tall else 64.0)) + extra
			if absf(custom_minimum_size.y - want) > 0.5:
				custom_minimum_size.y = want
			if chev:
				chev.position = Vector2(size.x - 14 - 16, 19.0 if done else 16.0)   # level with the count, not between the title and the bar
			queue_redraw())

	static func _n(v: float, money: bool) -> String:
		return Game.money_short(v) if money else Game.group(int(v))

	func _draw() -> void:
		var g := float(t["goal"])
		var p := clampf(float(t["progress"]) / g, 0.0, 1.0) if g > 0.0 else 1.0
		var x0 := X0
		var x1 := size.x - 16.0   # one right edge on every row
		var y := size.y - (14.0 if size.y > 70.0 else 16.0)
		if t["done"]:
			return   # a finished goal has no bar
		draw_line(Vector2(x0, y), Vector2(x1, y), UI.track(), 4.0, true)
		if p > 0.0:
			draw_line(Vector2(x0, y), Vector2(x0 + (x1 - x0) * p, y), UI.TEXT, 4.0, true)
