class_name PcStudio
extends AppWindow
## VidTube Studio (1.8, PLAN_1.8.md Part 2 and 2b): the channel's own home.
## Four tabs:
##   Overview: subscribers and the road to the next award, today's views and
##     pay, today's trend and the posting streak, the 30-day chart (views as
##     bars, pay as a line), brand deals under way and the channel goals (each
##     pays a golden sun). Details: the week's pay, totals, the best video.
##   Videos: every video out, sorted newest, most views or best pay; tap
##     one to open its subscribers and chart (Game.video_chart).
##   Promote: pick a video and a size; the card shows the range of extra
##     views, subscribers and ad pay (Game.promo_preview), never a promise.
##   Team: hire, swap or let go an editor (Game.hire_editor).
## 1.13: kept short the VidTube way: three of a list then Show more, one
## Details a tab, claims and hires outlined (Promote is the one filled button).
## Every number is read from Game. Lists are rebuilt only when what is in
## them changes; a poll moves the numbers in place.

const TABS := ["Overview", "Videos", "Promote", "Team"]
# Uploads, promotions, views, pay and the streak count days of paid time (the
# channel's own clock), not the calendar (pt2 4).
const PLAY_DAY_TIP := "A play day is 24 hours of game time."
const SHOW_MAX := 20
const SHOW_FEW := 3     # before Show more: videos, videos to promote, goals
const PROMO_SHOW := 8   # Promote: the newest live videos Show more lists
const SORTS := ["Newest", "Most views", "Best pay"]

var tabs: Segmented
var pane: VBoxContainer
var tab := 0
var _sig := ""
var _nums := {}          # label name -> Label, filled by the tab being shown
var chart: VidKit.Chart  # Overview's 30 days, or the open video's
var sort_i := 0
var open_vid := -1
var pr_vid := -1
var pr_size := 1
var promo_b: Button
var _goal_btns := {}
var _hire_btns := {}
var _folds := {}         # what is open: "over", "promo" (Details), "vids", "picks", "goals" (Show more)


func _init() -> void:
	super()
	pref_size = Vector2(760, 700)


func build_app() -> void:
	_make_tabs()
	Kit.layout_changed.connect(_on_turn)
	pane = VBoxContainer.new()
	pane.name = "Pane"
	pane.add_theme_constant_override("separation", 12 if not Kit.desktop else 10)
	content.add_child(pane)


func _tabs_look() -> String:
	## A narrow phone (a folded cover screen) gets the quieter, tighter row so
	## all four fit; otherwise page tabs.
	return "bare" if not Kit.desktop and Kit.page_width() < 380.0 else "tabs"


func _make_tabs() -> void:
	tabs = Segmented.new(TABS, _tabs_look())
	tabs.name = "Tabs"
	tabs.changed.connect(func(i: int):
		Kit.tick()
		show_tab(i))
	content.add_child(tabs)


func _on_turn(_land: bool) -> void:
	## Turned upright, the wide row made the page wider than the screen.
	if tabs == null or tabs.look == _tabs_look():
		return
	var at := tabs.get_index()
	content.remove_child(tabs)
	tabs.queue_free()
	_make_tabs()
	content.move_child(tabs, at)
	tabs.select(tab)


func show_tab(i: int) -> void:
	tab = clampi(i, 0, TABS.size() - 1)
	if tabs != null and tabs.index != tab:
		tabs.select(tab)
	_sig = ""
	refresh_app()
	if scroll != null:
		scroll.scroll_vertical = 0


func refresh_app() -> void:
	if pane == null:
		return
	var sig := _tab_sig()
	if sig != _sig:
		_sig = sig
		for c in pane.get_children():
			c.queue_free()
		_nums.clear()
		_goal_btns.clear()
		_hire_btns.clear()
		chart = null
		promo_b = null
		match tab:
			0: _build_overview()
			1: _build_videos()
			2: _build_promote()
			_: _build_team()
	match tab:
		0: _tick_overview()
		1: _tick_videos()
		2: _tick_promote()
		_: _tick_team()


func _tab_sig() -> String:
	## What, if it changes, means the tab is built again.
	match tab:
		0:
			var deals: Array = Game.deals_open().map(func(sp): return "%d%s" % [int(sp["id"]), String(sp["state"])])
			var goals: Array = Game.channel_goals().map(func(g): return "%s%s%s" % [g["id"], str(g["done"]), str(g["claimed"])])
			return "o|%s|%s|%s|%s" % [str(deals), str(goals), str(Game.merch_open()), str(_folds)]
		1:
			return "v|%s|%d|%d|%d|%s" % [str(_folds), _listed().size(), sort_i, open_vid, str(_shown_vids().map(func(v): return "%d%s%d" % [int(v["id"]), String(v["state"]), int(v.get("pr_k", 0))]))]
		2:
			var ids: Array = _live().map(func(v): return int(v["id"]))
			if pr_vid not in ids:
				pr_vid = -1
				for v in _live():
					if pr_vid < 0 or (int(v.get("pr_k", 0)) == 0 and int(Game.video_by_id(pr_vid).get("pr_k", 0)) > 0):   # (r14: once each, ended or not)
						pr_vid = int(v["id"])   # the newest not promoted yet
			var running: Array = Game.videos.filter(func(v): return Game._promo_on(v)).map(func(v): return int(v["id"]))
			return "p|%s|%s|%d|%d|%s|%s" % [str(_folds), str(ids), pr_vid, pr_size, str(running), Game.promo_block_reason(pr_vid, pr_size)]
		_:
			return "t|%d|%s" % [Game.editor_tier(), str(Game.app_installed("editor"))]


func _few(key: String, most: int) -> int:
	## How many of a list show: three, or up to `most` after Show more.
	return most if _folds.has(key) else SHOW_FEW


func _toggle(b: Button, key: String) -> Button:
	## Show more or Details: opens or folds `key`, and the tab is built again.
	b.pressed.connect(func():
		Kit.tick()
		if _folds.has(key):
			_folds.erase(key)
		else:
			_folds[key] = true
		refresh_app())
	return b


func _num(key: String, l: Label) -> Label:
	l.name = key
	_nums[key] = l
	return l


func _pair(key: String, left: String) -> HBoxContainer:
	var h := VidKit.pair(left, "")
	h.name = key
	_nums[key] = h.get_node("Value")
	return h


func _put(key: String, text: String) -> void:
	if _nums.has(key) and is_instance_valid(_nums[key]):
		(_nums[key] as Label).text = text


# ---- Overview -------------------------------------------------------------------

static func award_next() -> Array:
	## [name, subscribers it needs] of the next creator award, [] at the top.
	var n := Game.award_level()
	if n >= Data.VID_AWARDS.size():
		return []
	return [String(Data.VID_AWARDS[n][1]), float(Data.VID_AWARDS[n][0])]


static func award_progress() -> float:
	## 0..1 from the last award (or none) to the next.
	var nx := award_next()
	if nx.is_empty():
		return 1.0
	var n := Game.award_level()
	var lo := float(Data.VID_AWARDS[n - 1][0]) if n > 0 else 0.0
	return clampf((float(Game.channel.get("subs", 0.0)) - lo) / (float(nx[1]) - lo), 0.0, 1.0)


func _build_overview() -> void:
	var cc := VidKit.card()
	cc.name = "Channel"
	pane.add_child(VidKit.wrap(cc))
	var name_l := UI.label(Game.channel_name(), Kit.fs_body(), UI.TEXT, true)
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cc.add_child(_num("Name", name_l))
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 10)
	cc.add_child(sh)
	sh.add_child(_num("Subs", UI.display("0", UI.FS_FIGURE if not Kit.desktop else Kit.fs_figure())))
	var sw := UI.label("subscribers", Kit.fs_secondary(), UI.sub())
	sw.size_flags_vertical = Control.SIZE_SHRINK_END
	sh.add_child(sw)
	var bar := VidKit.Bar.new()
	bar.name = "AwardBar"
	cc.add_child(bar)
	_nums["AwardBar"] = bar
	cc.add_child(_num("AwardLine", AppWindow.line("", UI.sub(), Kit.fs_caption())))
	# Today; the week, the totals and the best video sit under Details.
	var nc := VidKit.card()
	nc.name = "Numbers"
	pane.add_child(VidKit.wrap(nc))
	var top := HBoxContainer.new()   # Details on the heading's line: no row of its own
	nc.add_child(top)
	var day := VidKit.caption("This play day")
	day.tooltip_text = PLAY_DAY_TIP
	day.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	day.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(day)
	top.add_child(_toggle(VidKit.details_btn("NumbersDetails", _folds.has("over")), "over"))
	nc.add_child(_pair("ViewsToday", "Views"))
	nc.add_child(_pair("PayToday", "Video pay"))
	nc.add_child(_pair("Trend", "Trending today"))
	if Kit.desktop:
		nc.add_child(_pair("Streak", "Posting streak"))
	else:
		# A phone: the long value goes under its label, never squeezing it to a letter a line.
		var stk := VBoxContainer.new()
		stk.name = "Streak"
		stk.add_theme_constant_override("separation", 0)
		stk.add_child(UI.label("Posting streak", Kit.fs_secondary(), UI.sub()))
		var sv := UI.label("", Kit.fs_secondary(), UI.TEXT, true)
		sv.name = "Value"
		sv.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		stk.add_child(sv)
		_nums["Streak"] = sv
		nc.add_child(stk)
	var more := VBoxContainer.new()
	more.name = "NumbersMore"
	more.add_theme_constant_override("separation", 6)
	more.visible = _folds.has("over")
	nc.add_child(more)
	more.add_child(VidKit.rule())
	more.add_child(_pair("PayWeek", "Video pay, last 7 play days"))
	more.add_child(_pair("Views", "Total views"))
	more.add_child(_pair("Viral", "Viral hits"))
	more.add_child(_num("Best", AppWindow.line("", UI.sub(), Kit.fs_caption())))
	more.add_child(AppWindow.line(PLAY_DAY_TIP, UI.sub(), Kit.fs_caption()))
	# 30 days.
	pane.add_child(VidKit.caption("Last 30 play days: views (bars) and pay (line)"))
	chart = VidKit.Chart.new()
	chart.name = "DaysChart"
	pane.add_child(chart)
	# Brand deals under way (Mail).
	var deals: Array = Game.deals_open().filter(func(sp): return String(sp["state"]) in ["deal", "up"])
	if not deals.is_empty():
		pane.add_child(VidKit.caption("Brand deals"))
		for sp in deals:
			var l := AppWindow.line("", UI.TEXT, Kit.fs_secondary())
			pane.add_child(_num("Deal_%d" % int(sp["id"]), l))
	# Channel goals.
	pane.add_child(VidKit.caption("Channel goals (each pays a golden sun)"))
	var gl := VBoxContainer.new()
	gl.name = "Goals"
	gl.add_theme_constant_override("separation", 6 if Kit.desktop else 12)
	pane.add_child(gl)
	var goals := goals_in_order()
	# Every goal with a sun to claim shows, folded or not.
	var ready: int = goals.filter(func(g): return bool(g["done"]) and not bool(g["claimed"])).size()
	for g in goals.slice(0, maxi(ready, _few("goals", goals.size()))):
		gl.add_child(_goal_row(g))
	if goals.size() > maxi(ready, SHOW_FEW):
		pane.add_child(_toggle(VidKit.show_btn("ShowGoals", _folds.has("goals")), "goals"))


static func goals_in_order() -> Array:
	## The channel's goals: ones to claim, then ones to do, then the claimed.
	var out: Array = [[], [], []]
	for g in Game.channel_goals():
		(out[2 if bool(g["claimed"]) else (0 if bool(g["done"]) else 1)] as Array).append(g)
	return out[0] + out[1] + out[2]


func _goal_row(g: Dictionary) -> Control:
	var id := String(g["id"])
	var h := HBoxContainer.new()
	h.name = "Goal_" + id
	h.add_theme_constant_override("separation", 10)
	h.custom_minimum_size = Vector2(0, 48 if not Kit.desktop else 36)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 2)
	h.add_child(col)
	var t := UI.label(String(g["text"]), Kit.fs_secondary(), UI.TEXT if not bool(g["claimed"]) else UI.sub(), not bool(g["claimed"]))
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(t)
	if not bool(g["done"]):
		col.add_child(_num("GoalLeft_" + id, UI.label("", Kit.fs_caption(), UI.sub())))
		var b := VidKit.Bar.new()
		_nums["GoalBar_" + id] = b
		col.add_child(b)
	elif bool(g["claimed"]):
		col.add_child(UI.label("Done", Kit.fs_caption(), UI.sub()))
	else:
		var cb := VidKit.act_btn("Claim")
		cb.name = "Claim"
		cb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		cb.custom_minimum_size = Vector2(96, 48 if not Kit.desktop else 36)
		cb.pressed.connect(func():
			if not BusinessPage.once(self):
				return
			if Game.claim_channel_goal(id):
				Kit.haptic("success")
				Kit.toast(sun_text())
				refresh_app()
			else:
				AppWindow.no(cb, "Already claimed"))
		h.add_child(cb)
		_goal_btns[id] = cb
	return h


static func sun_text() -> String:
	## What the goal's golden sun gave (as Earn says for a caught sun).
	match Game.last_sun:
		"frenzy":
			return "Golden sun: Frenzy, taps x%d for %d s" % [int(Data.FRENZY_MULT), int(Data.FRENZY_S)]
		"rush":
			return "Golden sun: Rush, more income for %d min" % int(Data.RUSH_S / 60.0)
	return "Golden sun · +%s" % Game.money_short(Game.goal_sun_paid)


static func goal_left_text(g: Dictionary) -> String:
	var id := String(g["id"])
	var n := float(g["now"])
	var goal := float(g["goal"])
	match id:
		"views_day", "views1m":
			return "%s of %s" % [VidKit.count(n), VidKit.count(goal)]
		"streak7":
			return "Best so far %d of %d play days" % [int(n), int(goal)]
		"videos10":
			return "%d of %d" % [int(n), int(goal)]
	return "Not yet"


static func streak_text(st: int) -> String:
	## "3 play days", and the grace day beside it: "1 grace day" (a missed day
	## is forgiven), or "grace back in 4 days" after it was used.
	var t := "%d play day%s" % [st, "" if st == 1 else "s"]
	if st > 0:
		if Game.grace_ready():
			t += "  ·  1 grace day"
		else:
			var b := Game.grace_back_days()
			t += "  ·  grace back in %d day%s" % [b, "" if b == 1 else "s"]
	return t


static func deal_text(sp: Dictionary) -> String:
	var what := PcMail.wants_text(sp)
	if String(sp["state"]) == "up":
		return "%s: its video is uploading." % what
	return "%s within %s." % [what, UI.dur(Game.sponsor_left_s(int(sp["id"])))]


func _tick_overview() -> void:
	_put("Name", Game.channel_name())
	_put("Subs", VidKit.count(float(Game.channel.get("subs", 0.0))))
	var nx := award_next()
	if _nums.has("AwardBar"):
		(_nums["AwardBar"] as VidKit.Bar).set_p(award_progress())
	if nx.is_empty():
		_put("AwardLine", "Every creator award won.")
	else:
		# The count shown is whole subscribers (VidKit.count floors), so the
		# rest is from that same whole number (pt1 8: 99,997 to go at 2.6).
		var need := maxf(0.0, float(nx[1]) - floor(float(Game.channel.get("subs", 0.0))))
		_put("AwardLine", "%s award at %s: %s to go." % [String(nx[0]), VidKit.count(float(nx[1])), VidKit.count(need)])
	_put("ViewsToday", VidKit.count(Game.views_today()))
	_put("PayToday", Game.money_short(Game.pay_days(1)))
	_put("PayWeek", Game.money_short(Game.pay_days(7)))
	_put("Views", VidKit.count(float(Game.channel.get("views", 0.0))))
	_put("Trend", ", ".join(Game.trending_topics().map(func(t): return Game.topic_name(String(t)))))
	var st := Game.streak_days()
	_put("Streak", streak_text(st))
	_put("Viral", str(int(Game.channel.get("viral_n", 0))))
	var best: Dictionary = Game.channel.get("best", {})
	_put("Best", "Best video: %s, %s views" % [String(best.get("title", "")), VidKit.count(float(best.get("views", 0.0)))] if not best.is_empty() else "Your best video shows here.")
	if chart != null:
		chart.set_days(Game.channel_days(Data.VID_DAYS_KEEP))
	for sp in Game.deals_open():
		_put("Deal_%d" % int(sp["id"]), deal_text(sp))
	for g in Game.channel_goals():
		var id := String(g["id"])
		_put("GoalLeft_" + id, goal_left_text(g))
		if _nums.has("GoalBar_" + id):
			(_nums["GoalBar_" + id] as VidKit.Bar).set_p(float(g["now"]) / maxf(1.0, float(g["goal"])))


# ---- Videos -----------------------------------------------------------------------

func _listed() -> Array:
	var out: Array = []
	for i in range(Game.videos.size() - 1, -1, -1):
		var v: Dictionary = Game.videos[i]
		if String(v["state"]) in ["live", "done"]:
			out.append(v)
	match sort_i:
		1:
			out.sort_custom(func(a, b): return Game.video_views(a) > Game.video_views(b))
		2:
			out.sort_custom(func(a, b): return float(a["earned"]) > float(b["earned"]))
	return out


static func badges(v: Dictionary) -> Array:
	## Short words beside a video: Viral, Promoted, New channel boost, Editor.
	var out: Array = []
	if bool(v.get("viral", false)):
		out.append("Going viral" if String(v["state"]) == "live" else "Viral")
	if int(v.get("pr_k", 0)) > 0:
		out.append("Promoted" if Game._promo_on(v) else "Was promoted")
	if float(v.get("sb", 1.0)) > 1.0:
		out.append("New channel boost x%s" % str(snappedf(float(v["sb"]), 0.1)))
	if float(v.get("ed", 0.0)) > 0.0:
		out.append("Edited by your editor")
	return out


func _build_videos() -> void:
	var all := _listed()
	if all.is_empty():
		pane.add_child(AppWindow.line("Your videos show here once one is up. Upload in %s." % Data.TUBE_NAME, UI.sub()))
		return
	var sg := Segmented.new(SORTS, "bare")
	sg.name = "Sort"
	if not Kit.desktop and tabs.look == "tabs":
		# A tablet: the page tabs start at the content edge, so the sort words do too.
		(sg.get_child(0) as HBoxContainer).alignment = BoxContainer.ALIGNMENT_BEGIN
	sg.select(sort_i)
	sg.changed.connect(func(i: int):
		Kit.tick()
		sort_i = i
		refresh_app())
	pane.add_child(sg)
	var box := VBoxContainer.new()
	box.name = "Rows"
	box.add_theme_constant_override("separation", 4)
	pane.add_child(box)
	for v in _shown_vids():
		if box.get_child_count() > 0:
			box.add_child(VidKit.rule())
		box.add_child(_video_row(v))
	if all.size() > SHOW_FEW:
		pane.add_child(_toggle(VidKit.show_btn("ShowVideos", _folds.has("vids")), "vids"))
	if _folds.has("vids") and all.size() > SHOW_MAX:
		pane.add_child(AppWindow.line("And %d more." % (all.size() - SHOW_MAX), UI.sub(), Kit.fs_caption()))


func _video_row(v: Dictionary) -> Control:
	## Title, views and money; a tap opens the rest: subscribers, how it did
	## (viral, promoted, boosted, edited for you) and the chart.
	var id := int(v["id"])
	var col := VBoxContainer.new()
	col.name = "Video_%d" % id
	col.add_theme_constant_override("separation", 6)
	var b := VidKit.fold_row(String(v["title"]), "", id == open_vid)
	b.name = "Open"
	b.tooltip_text = "Show its chart" if id != open_vid else "Hide its chart"
	b.pressed.connect(func():
		Kit.tick()
		open_vid = -1 if open_vid == id else id
		refresh_app())
	col.add_child(b)
	_nums["VNums_%d" % id] = b.find_child("Sub", true, false)
	if id == open_vid:
		var m := MarginContainer.new()
		for k in ["margin_left", "margin_right"]:
			m.add_theme_constant_override(k, 10)   # in line with the title above
		col.add_child(m)
		var fold := VBoxContainer.new()
		fold.add_theme_constant_override("separation", 6)
		m.add_child(fold)
		fold.add_child(_num("VSubs", AppWindow.line("", UI.TEXT)))
		var bd := badges(v)
		if not bd.is_empty():
			fold.add_child(AppWindow.line(", ".join(bd), UI.sub(), Kit.fs_caption()))
		chart = VidKit.Chart.new()
		chart.name = "VideoChart"
		fold.add_child(chart)
		fold.add_child(_num("VMore", AppWindow.line("", UI.sub(), Kit.fs_caption())))
	return col


static func video_nums(v: Dictionary) -> String:
	var earned := float(v["earned"])
	return "%s views · %s" % [VidKit.count(Game.video_views(v)), Game.money_short(earned) + " earned" if earned > 0.0 else "no pay yet"]


func _tick_videos() -> void:
	for v in _shown_vids():
		_put("VNums_%d" % int(v["id"]), video_nums(v))
	if chart != null and open_vid >= 0:
		var c := Game.video_chart(open_vid)
		if not c.is_empty():
			chart.set_video(c)
			_put("VSubs", "%s new subscribers" % VidKit.count(float(Game.video_by_id(open_vid)["subs"])))
			var left := maxf(0.0, float(c["pot"]) - float(c["total"]))
			var t := "%s views in, about %s still to come." % [VidKit.count(float(c["total"])), VidKit.count(left)] if left >= 1.0 else "%s views: all in." % VidKit.count(float(c["total"]))
			_put("VMore", t + (" Bars: views an %s." % c["unit"]))


# ---- Promote ----------------------------------------------------------------------

func _live() -> Array:
	var out: Array = []
	for i in range(Game.videos.size() - 1, -1, -1):
		var v: Dictionary = Game.videos[i]
		if String(v["state"]) == "live":
			out.append(v)
	return out


static func promo_texts(pre: Dictionary) -> Dictionary:
	## The words shown for Game.promo_preview (a test compares them).
	return {
		"price": Game.money_short(float(pre.get("price", 0.0))),
		"views": VidKit.range_text(float(pre.get("lo", 0.0)), float(pre.get("hi", 0.0))),
		"avg": "about " + VidKit.count(float(pre.get("views", 0.0))),
		"subs": "about " + VidKit.count(float(pre.get("subs", 0.0))),
		"pay": "about " + Game.money_short(float(pre.get("pay", 0.0))),
		"pay_range": "%s to %s" % [Game.money_short(float(pre.get("pay_lo", 0.0))), Game.money_short(float(pre.get("pay_hi", 0.0)))],
	}


static func promo_intro() -> String:
	## Promote's first line, from Data (pt2 2: the words must be what is paid).
	# Ad pay is 1 to VID_PROMO_PAY x the price (1.10.5: never more than the views are worth), x luck.
	var a := float(Data.VID_PROMO_LUCK[0])
	var b := (float(Data.VID_PROMO_LUCK[0]) + float(Data.VID_PROMO_LUCK[1])) * Data.VID_PROMO_PAY
	var m := (float(Data.VID_PROMO_LUCK[0]) + float(Data.VID_PROMO_LUCK[1]) / 3.0) * Data.VID_PROMO_PAY   # luck a + b r^2: mean a + b / 3
	return "Pay for extra views over %d hours. Ad pay returns %d%% to %d%% of the price, on average up to about %d%%." % [
		int(round(Data.VID_PROMO_S / 3600.0)), int(round(a * 100.0)), int(round(b * 100.0)), int(round(m * 10.0)) * 10]


static func keep_in(list: Array, chosen: int, most: int) -> Array:
	## The first `most` of a list of videos, the chosen one always among them.
	var out := list.slice(0, most)
	if not out.is_empty() and not out.any(func(v): return int(v["id"]) == chosen):
		for v in list:
			if int(v["id"]) == chosen:
				out[out.size() - 1] = v
	return out


func _shown_vids() -> Array:
	## Videos: the ones listed, the open one never folded away.
	return keep_in(_listed(), open_vid, _few("vids", SHOW_MAX))


func _build_promote() -> void:
	pane.add_child(AppWindow.line(promo_intro(), UI.sub()))
	var running: Array = Game.videos.filter(func(v): return Game._promo_on(v))
	if not running.is_empty():
		pane.add_child(VidKit.caption("Running"))
		for v in running:
			pane.add_child(_num("Run_%d" % int(v["id"]), AppWindow.line("", UI.TEXT, Kit.fs_secondary())))
	var live := _live()
	if live.is_empty():
		pane.add_child(AppWindow.line("Promote a video that still gets views. Upload in %s." % Data.TUBE_NAME, UI.sub()))
		return
	pane.add_child(VidKit.caption("Video"))
	var rows: Array = []
	var box := VBoxContainer.new()   # a phone: whole titles, two lines if need be
	box.add_theme_constant_override("separation", 4)
	for v in keep_in(live, pr_vid, _few("picks", PROMO_SHOW)):
		var vid := int(v["id"])
		var state := "Promoted" if Game._promo_on(v) else VidKit.count(Game.video_views(v))
		var b: Button
		if Kit.desktop:
			b = Kit.list_row(String(v["title"]), state, null, vid == pr_vid)
		else:
			b = VidKit.option_row(String(v["title"]), state if Game._promo_on(v) else state + " views", vid == pr_vid)
			box.add_child(b)
		b.name = "PickVid_%d" % vid
		b.pressed.connect(func():
			Kit.tick()
			pr_vid = vid
			refresh_app())
		rows.append(b)
	pane.add_child(Kit.list_block(rows) if Kit.desktop else box)
	if live.size() > SHOW_FEW:
		pane.add_child(_toggle(VidKit.show_btn("ShowPicks", _folds.has("picks")), "picks"))
	if _folds.has("picks") and live.size() > PROMO_SHOW:
		pane.add_child(AppWindow.line("And %d older." % (live.size() - PROMO_SHOW), UI.sub(), Kit.fs_caption()))
	pane.add_child(VidKit.caption("Size"))
	var sz := Segmented.new(Data.VID_PROMO.map(func(p): return String(p["name"])))
	sz.name = "Size"
	sz.select(pr_size)
	sz.changed.connect(func(i: int):
		Kit.tick()
		pr_size = i
		refresh_app())
	pane.add_child(sz)
	var pc := VidKit.card()
	pc.name = "PromoCard"
	pane.add_child(VidKit.wrap(pc))
	pc.add_child(_pair("Price", "Price"))
	pc.add_child(_pair("PViews", "Extra views"))
	pc.add_child(_pair("PPay", "Ad pay"))
	pc.add_child(_pair("PSubs", "New subscribers"))
	pc.add_child(_num("PNoPay", AppWindow.line("No ad pay before %s subscribers." % Game.group(int(Data.VID_PAY_SUBS_MIN)), UI.sub(), Kit.fs_caption())))
	var more := VBoxContainer.new()
	more.name = "PromoMore"
	more.add_theme_constant_override("separation", 6)
	more.visible = _folds.has("promo")
	pc.add_child(more)
	more.add_child(VidKit.rule())
	more.add_child(_pair("PAvg", "Extra views on average"))
	more.add_child(_pair("PPayRange", "Ad pay, low to high"))
	more.add_child(_pair("PToday", "Promotions this play day"))
	more.add_child(AppWindow.line("Likely results, not a promise.", UI.sub(), Kit.fs_caption()))
	pc.add_child(_toggle(VidKit.details_btn("PromoDetails", _folds.has("promo")), "promo"))
	promo_b = VidKit.act_btn("Promote", true)
	promo_b.name = "Promote"
	promo_b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # a long reason wraps, never widens the window and never "..."
	promo_b.pressed.connect(_promote)
	pane.add_child(promo_b)


func _tick_promote() -> void:
	for v in Game.videos:
		if Game._promo_on(v):
			_put("Run_%d" % int(v["id"]), "%s: %s extra views so far, %s left." % [String(v["title"]), VidKit.count(float(v.get("pv", 0.0))), UI.dur(Game.promo_left_s(int(v["id"])))])
	if promo_b == null or pr_vid < 0:
		return
	var pre := Game.promo_preview(pr_vid, pr_size)
	if pre.is_empty():
		return
	var tx := promo_texts(pre)
	_put("Price", tx["price"])
	_put("PViews", tx["views"])
	_put("PAvg", tx["avg"])
	_put("PSubs", tx["subs"])
	_put("PPay", tx["pay"])
	_put("PPayRange", tx["pay_range"])
	var paid := Game.monetised()
	for k in ["PPay", "PPayRange"]:
		((_nums[k] as Label).get_parent() as Control).visible = paid
	(_nums["PNoPay"] as Control).visible = not paid
	_put("PToday", "%d of %d" % [Game.promos_today(), Data.VID_PROMO_DAY])
	var why := Game.promo_block_reason(pr_vid, pr_size)
	promo_b.text = "Promote for %s" % tx["price"] if why == "" else why
	promo_b.modulate.a = 1.0 if why == "" and Game.cash >= float(pre["price"]) else 0.55


func _promote() -> void:
	if not BusinessPage.once(self):
		return   # one tap, one promotion
	var why := Game.promo_block_reason(pr_vid, pr_size) if pr_vid >= 0 else "Nothing to promote"
	if why != "":
		AppWindow.no(promo_b, why)
		return
	var price := Game.promo_price(pr_size, pr_vid)
	if Game.cash < price:
		AppWindow.no(promo_b, "Need %s more" % Game.money_short(price - Game.cash))
		return
	if Game.promote(pr_vid, pr_size):
		AppWindow.bought()
		Kit.toast("Promotion on: %s extra views coming" % VidKit.count(float(Game.video_by_id(pr_vid).get("pr_v", 0.0))))
		refresh_app()
	else:
		AppWindow.no(promo_b, "Can't promote that now")


# ---- Team -------------------------------------------------------------------------

func _build_team() -> void:
	pane.add_child(AppWindow.line("Edits recordings left %d minutes, one at a time, even away. Slightly weaker than you." % int(Data.VID_ED_WAIT_S / 60.0), UI.sub(), Kit.fs_caption()))
	pane.add_child(_num("Same", AppWindow.line("", UI.TEXT)))
	pane.add_child(_num("Warn", AppWindow.line("", UI.WARN, Kit.fs_caption())))
	# A computer's wide window: the three side by side; a phone: one under another.
	var row: BoxContainer = HBoxContainer.new() if Kit.desktop else VBoxContainer.new()
	row.name = "Editors"
	row.add_theme_constant_override("separation", 10 if Kit.desktop else 12)
	pane.add_child(row)
	for t in Data.VID_EDITORS.size():
		var c := _editor_card(t)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(c)
	if Game.editor_tier() >= 0:
		var fb := VidKit.act_btn("Let %s go" % String(Data.VID_EDITORS[Game.editor_tier()]["who"]))
		fb.name = "Fire"
		fb.pressed.connect(func():
			if not BusinessPage.once(self):
				return
			if Game.fire_editor():
				Kit.tick()
				refresh_app())
		pane.add_child(fb)


func _editor_card(t: int) -> Control:
	var e: Dictionary = Data.VID_EDITORS[t]
	var col := VidKit.card()
	col.name = "Editor_%d" % t
	var head := HBoxContainer.new()
	col.add_child(head)
	var nm := UI.label("%s, %s editor" % [String(e["who"]), String(e["name"]).to_lower()], Kit.fs_body(), UI.TEXT, true)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(nm)
	col.add_child(_pair("Lv_%d" % t, "Skill level"))
	col.add_child(_pair("Sp_%d" % t, "Speed"))
	col.add_child(_pair("Q_%d" % t, "A take of 80 becomes"))
	col.add_child(_pair("Wage_%d" % t, "Wage"))
	var hired := Game.editor_tier() == t
	var b := VidKit.act_btn("Hired" if hired else "Hire")
	b.name = "Hire"
	b.disabled = hired
	b.pressed.connect(func():
		if not BusinessPage.once(self):
			return
		var why := Game.hire_block_reason(t)
		if why != "":
			AppWindow.no(b, why)
			return
		if Game.hire_editor(t):
			AppWindow.bought()
			Kit.toast("%s joins your channel" % String(e["who"]))
			refresh_app())
	col.add_child(b)
	_hire_btns[t] = b
	return VidKit.wrap(col)


static func editor_texts(t: int) -> Dictionary:
	## The words on an editor's card (a test compares them with Game).
	return {"level": str(Game.editor_level(t)), "speed": "%d%% of yours" % int(round(Game.editor_speed(t) * 100.0)),
		"q": str(Game.editor_quality(80, t)), "wage": UI.per_h(Game.editor_wage_h(t))}


static func same_text() -> String:
	## One line for all three when their edits come out alike (their skill is
	## held a little under yours, so at first it is), else "": each card says its own.
	var a := editor_texts(0)
	for t in range(1, Data.VID_EDITORS.size()):
		var b := editor_texts(t)
		if b["level"] != a["level"] or b["q"] != a["q"]:
			return ""
	return "All edit at skill level %s: a take of 80 becomes %s (yours: %d)." % [a["level"], a["q"], Game.final_quality(80)]


func _tick_team() -> void:
	var same := same_text()
	_put("Same", same)
	(_nums["Same"] as Control).visible = same != ""
	for t in Data.VID_EDITORS.size():
		var tx := editor_texts(t)
		_put("Lv_%d" % t, tx["level"])
		_put("Sp_%d" % t, tx["speed"])
		_put("Q_%d" % t, "%s (yours: %d)" % [tx["q"], Game.final_quality(80)])
		for k in ["Lv_%d" % t, "Q_%d" % t]:
			((_nums[k] as Label).get_parent() as Control).visible = same == ""
		_put("Wage_%d" % t, tx["wage"])
	var warn := ""
	if not Game.app_installed("editor"):
		warn = "Needs the Video Editor app."
	elif Game.editor_short():
		warn = "Your videos earn less an hour than the wage: the rest comes from %s." % ("your savings" if Game.banking() and Game.cash < 1.0 else "cash")
	_put("Warn", warn)
	if _nums.has("Warn"):
		(_nums["Warn"] as Label).visible = warn != ""
