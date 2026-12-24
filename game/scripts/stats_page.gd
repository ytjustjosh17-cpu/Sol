class_name StatsPage
extends Page
## Charts and lifetime numbers, pushed from Profile. Net worth and income
## over time (Day, Week, All), where income comes from (all six flows), then
## the totals in two compact columns (four when the screen is wide; the
## charts then pair up).

const RANGES := [86400.0, 604800.0, 0.0]   # Day, Week, All (0 = everything)
const RANGE_WORDS := ["Day", "Week", "All"]   # words, not "1D" (as the price charts)

var _seg: Segmented
var _worth_chart: HistoryChart
var _income_chart: HistoryChart
var _worth_l: Label
var _income_l: Label
var _income_box: Control
var _mix: IncomeMix
var _grid: GridContainer
var _cells := {}
var _starts: Array = []   # the "start" label under each chart

const STATS := [
	["taps", "Taps"],
	["earned", "Earned in total"],
	["played", "Time played"],
	["best", "Best income"],
	["crits", "Big taps"],
	["suns", "Golden suns"],
	["units", "Units bought"],
	["expansions", "Expansions"],
	["deals", "Deals taken"],
	["goals", "Goals done"],
	["achievements", "Achievements"],
	["streak", "Days in a row"],
	["biz_earned", "From companies"],
	["rent_earned", "From rent"],
	["divs", "Dividends"],
	["interest", "Savings interest"],
	["mined", "Mined"],
	["staked", "Locked coins earned"],
	["videos", "From videos"],
	["videos_h", "Videos per hour"],
	["reinvested", "Dividends reinvested"],
	["ups", "Upgrade steps"],
	["services", "Services"],
	["jobs", "Contracts done"],
	["auto_taps", "Auto taps"],
	["loans", "Loans taken"],
	["terms", "Fixed terms"],
	["smart", "Smart spend"],
	["rebirths", "Rebirths"],
	["rbp", "Rebirth points"],
	["casino_bet", "Casino bets"],
	["casino_net", "Casino result"],
]


func _init() -> void:
	super("Stats", true)
	wide = true   # wide screens: charts side by side, totals four across


func build() -> void:
	if Kit.desktop:
		_build_desk()
		HorizonBand.attach(self)   # none when hosted
		return
	_seg = Segmented.new(RANGE_WORDS, "bare")
	_seg.changed.connect(func(_i: int):
		Kit.tick()
		refresh())
	body.add_child(_seg)
	# The charts and the income mix: one under the other on a phone, two
	# across when wide.
	var charts := AdaptiveCols.new(2)
	body.add_child(charts)
	# Net worth over time.
	var wc := _card_in(charts)
	var wp := padded(wc, 16, 6)
	var wh := HBoxContainer.new()
	wp.add_child(wh)
	var wt := UI.label("Net worth", UI.FS_CAPTION, UI.SUB)
	wt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wh.add_child(wt)
	_worth_l = UI.label("", UI.FS_SECONDARY, UI.TEXT, true)
	wh.add_child(_worth_l)
	_worth_chart = StatsChart.new(1)
	_worth_chart.custom_minimum_size = Vector2(0, 120)
	wp.add_child(_worth_chart)
	_axis(wp)
	# Income over time (needs the income saved with each history point).
	var ic := _card_in(charts)
	_income_box = ic.get_parent()
	var ip := padded(ic, 16, 6)
	var ih := HBoxContainer.new()
	ip.add_child(ih)
	var it := UI.label("Income per hour", UI.FS_CAPTION, UI.SUB)
	it.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ih.add_child(it)
	_income_l = UI.label("", UI.FS_SECONDARY, UI.TEXT, true)
	ih.add_child(_income_l)
	_income_chart = StatsChart.new(2)
	_income_chart.custom_minimum_size = Vector2(0, 100)
	ip.add_child(_income_chart)
	_axis(ip)
	# Where income comes from: the full width under the charts (alone in a
	# half it left the other half empty when wide); its legend goes four across.
	var mc := _card_in(body)
	var mp := padded(mc, 16, 8)
	mp.add_child(UI.label("Income from", UI.FS_CAPTION, UI.SUB))
	_mix = IncomeMix.new()
	mp.add_child(_mix)
	# Totals, two columns.
	var tc := card()
	var tp := padded(tc, 16, 0)
	_grid = GridContainer.new()
	_grid.columns = cells_across()
	Kit.layout_changed.connect(func(_l: bool): _grid.columns = cells_across())
	_grid.add_theme_constant_override("h_separation", 16)
	_grid.add_theme_constant_override("v_separation", 12)
	tp.add_child(_grid)
	for s in STATS:
		var cell := VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 0)
		var name_l := UI.label(String(s[1]), UI.FS_CAPTION, UI.SUB)
		var val_l := UI.label("", UI.FS_BODY, UI.TEXT, true)
		val_l.clip_text = true
		val_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		cell.add_child(name_l)
		cell.add_child(val_l)
		_grid.add_child(cell)
		_cells[s[0]] = val_l


static func cells_across() -> int:
	## Totals: two across on a phone, four when the screen is wide.
	return clampi(2 * Kit.cols, 2, 4)


func _card_in(grid: Control) -> VBoxContainer:
	var c := card(grid)
	c.get_parent().size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


func _axis(parent: Control) -> void:
	## Where the line starts and ends, in plain words, under a chart.
	var h := HBoxContainer.new()
	parent.add_child(h)
	var a := UI.label("", UI.FS_CAPTION, UI.SUB)
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(a)
	h.add_child(UI.label("Now", UI.FS_CAPTION, UI.SUB))
	_starts.append(a)


func refresh() -> void:
	if _grid == null:
		return
	var ri: int = desk_range if Kit.desktop else _seg.index
	var start: String = ["24 hours ago", "7 days ago", "Start"][ri]
	var span: float = RANGES[ri]
	_worth_chart.span = span
	_income_chart.span = span
	for i in range(_starts.size()):
		# A computer: where each line really starts (the history may be shorter).
		var ch: HistoryChart = _worth_chart if i == 0 else _income_chart
		(_starts[i] as Label).text = ch.start_text() if Kit.desktop else start
	_worth_chart.queue_redraw()
	_income_chart.queue_redraw()
	_worth_l.text = Game.money_short(Game.net_worth())
	_income_l.text = UI.per_h(Game.income_shown_h())
	_income_box.visible = HistoryChart.has_income()
	if _mix != null:
		_mix.queue_redraw()
	var c := Game.counters
	var bet := float(c.get("casino_bet", 0.0))
	var won := float(c.get("casino_won", 0.0))
	var net := Plain.signed(won - bet)
	if Kit.desktop and absf(won - bet) < 0.005:
		net = _money(0.0)   # nothing won or lost: no sign and no pennies
	var vals := {
		"taps": Game.group(Game.taps),
		"earned": _money(Game.total_earned),
		"played": _played(float(c.get("play_s", 0.0))),
		"best": UI.per_h(float(c.get("best_income", Game.income_per_hour))),
		"crits": Game.group(int(c.get("crits", 0))),
		"suns": Game.group(int(c.get("suns", 0))),
		"units": Game.group(int(c.get("units_bought", 0))),
		"expansions": Game.group(int(c.get("expansions", 0))),
		"deals": Game.group(int(c.get("deals", 0))),
		"goals": Game.group(int(c.get("goals_done", 0))),
		"achievements": "%d / %d" % [Game.achieved.size(), Game.achievements().size()],
		"streak": str(Game.streak),
		"biz_earned": _money(float(c.get("biz_earned", 0.0))),
		"rent_earned": _money(float(c.get("rent_earned", 0.0))),
		"divs": _money(float(c.get("dividends_earned", 0.0))),
		"interest": _money(float(c.get("interest_earned", 0.0))),
		"mined": _money(float(c.get("mined_value", 0.0))),
		"staked": _money(float(c.get("stake_earned", 0.0))),
		"videos": _money(Game.video_earned()),
		"videos_h": UI.per_h(Game.video_pay_per_hour()),
		"reinvested": _money(float(c.get("div_reinvested", 0.0))),
		"ups": Game.group(int(c.get("biz_ups", 0))),
		"services": Game.group(int(c.get("services", 0))),
		"jobs": Game.group(int(c.get("jobs_done", 0))),
		"auto_taps": Game.group(int(c.get("auto_taps", 0))),
		"loans": Game.group(int(c.get("loans", 0))),
		"terms": Game.group(int(c.get("terms_opened", 0))),
		"smart": Game.group(int(c.get("spend_smart", 0))),
		"rebirths": str(Game.rebirths()),
		"rbp": Game.group(int(Game.rebirth.get("earned", 0))),
		"casino_bet": _money(bet),
		"casino_net": net,
	}
	for k in vals.keys():
		(_cells[k] as Label).text = String(vals[k])
	if Kit.desktop:
		_refresh_desk()


static func _money(v: float) -> String:
	## A total. A computer shows nothing as "£0", never "£0.00".
	if Kit.desktop and absf(v) < 0.005:
		return Game.CUR + "0"
	return Game.money_short(v)


static func _label(k: String) -> String:
	for s in STATS:
		if s[0] == k:
			return s[1]
	return k


static func _played(sec: float) -> String:
	if Kit.desktop:
		return UI.dur(sec)   # the one duration style: "45m", "3h 59m", "2d 5h"
	var m := int(sec / 60.0)
	if m < 60:
		return "%d min" % m
	if m < 60 * 48:
		return "%dh %02dm" % [m / 60, m % 60]
	return "%dd %dh" % [m / 1440, (m % 1440) / 60]


class HistoryChart extends Control:
	## One clean line from Game.history: field 1 = net worth, 2 = income per
	## hour (only in points saved with it). span: seconds shown (0 = all).
	var field := 1
	var span := 86400.0

	func _init(f := 1) -> void:
		## The drawing and the reading are StatsChart's (stats_chart.gd).
		field = f
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)
		clip_contents = Kit.desktop

	func first_value() -> float:
		## The oldest value in the span (0 when there is none).
		var v := _values()
		return float(v[0]) if v.size() >= 2 else 0.0

	func has_span() -> bool:
		## True when the span holds a saved point besides now.
		return _values().size() >= 2

	static func has_income() -> bool:
		for p in Game.history:
			if (p as Array).size() > 2:
				return true
		return false

	func _values() -> Array:
		var out: Array = []
		for p in _series():
			out.append(p[1])
		return out

	func _series() -> Array:
		## [time, value] pairs in the span, ending with now.
		var cutoff := Game.now() - span if span > 0.0 else -1.0e18
		var out: Array = []
		for p in Game.history:
			var a: Array = p
			if float(a[0]) >= cutoff and a.size() > field:
				out.append([float(a[0]), float(a[field])])
		out.append([Game.now(), Game.net_worth() if field == 1 else Game.income_per_hour])
		# Long histories: thin out to about 160 points (fast to draw).
		if out.size() > 160:
			var step := float(out.size()) / 160.0
			var thin: Array = []
			var i := 0.0
			while int(i) < out.size() - 1:
				thin.append(out[int(i)])
				i += step
			thin.append(out[out.size() - 1])
			out = thin
		return out

	# ---- desktop: a readable chart -------------------------------------
	# Points sit at their real time (not evenly spaced), with value lines and
	# their figures on the right. When the values span a hundred times or
	# more, the scale is in steps of ten so the early part is not a flat line.
	var _log := false
	var _x0 := 0.0   # the time at the left edge
	var _x1 := 0.0   # now, at the right edge

	func start_text() -> String:
		## Where the line starts, in plain words, for the axis under the chart.
		var series := _series()
		if series.size() < 2:
			return "Now"
		var t0 := INF
		for p in series:
			t0 = minf(t0, float(p[0]))
		var s := Game.now() - t0
		if span > 0.0 and s >= span * 0.97:
			return "24 hours ago" if span <= 86400.0 else "7 days ago"
		var a := NewsPage.ago(t0)
		return "A moment ago" if a == "now" else a + " ago"

	func _ticks(lo: float, hi: float) -> Array:
		## The value lines: steps of ten on a log scale, else three or four
		## round figures.
		var out: Array = []
		if _log:
			var k0 := int(ceil(log(lo) / log(10.0) - 1e-9))
			var k1 := int(floor(log(hi) / log(10.0) + 1e-9))
			var every := maxi(1, int(ceil(float(k1 - k0 + 1) / 5.0)))
			var k := k0
			while k <= k1:
				out.append(pow(10.0, float(k)))
				k += every
			return out
		var raw := (hi - lo) / 3.0
		var mag := pow(10.0, floor(log(maxf(raw, 1e-9)) / log(10.0) + 1e-9))
		var step := mag
		for m in [1.0, 2.0, 2.5, 5.0, 10.0]:
			step = mag * m
			if step >= raw:
				break
		var v: float = ceil(lo / step) * step
		while v <= hi + step * 0.001:
			out.append(v)
			v += step
		return out

	func _yv(v: float, lo: float, hi: float, top: float, bot: float) -> float:
		var f := 0.0
		if _log:
			f = (log(maxf(v, lo)) - log(lo)) / maxf(1e-9, log(hi) - log(lo))
		else:
			f = (v - lo) / maxf(1e-9, hi - lo)
		return bot - clampf(f, 0.0, 1.0) * (bot - top)

	func _fmt(v: float) -> String:
		var t := Game.money_short(v).trim_suffix(".00")   # an axis line at nothing reads "£0"
		return t + ("/h" if field == 2 else "")


class IncomeMix extends Control:
	## A single stacked bar of all seven flows (companies, rent, dividends,
	## mining, locked coins, savings interest, videos), with a legend in two
	## columns (four when there is room, a wide screen).
	func _init() -> void:
		custom_minimum_size = Vector2(0, 122)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(func():
			var rows := ceili(7.0 / float(_across()))
			custom_minimum_size.y = 34.0 + 22.0 * float(rows)
			queue_redraw())

	func _across() -> int:
		return 4 if size.x >= 560.0 else 2

	func _parts() -> Array:
		return parts()

	static func parts() -> Array:
		## [name, per hour, colour] for each source of income.
		var p: Dictionary = Game._income_parts
		return [
			["Companies", float(p.get("biz", 0.0)), UI.TEXT],
			["Rent", float(p.get("rent", 0.0)), UI.SUB],
			["Dividends", float(p.get("div", 0.0)), UI.FLASH],
			["Mining", Game.mining_value_per_hour(), UI.UP],
			["Locked coins", Game.staking_per_hour(), Color(UI.UP, 0.5)],
			["Interest", Game.savings_per_hour(), Color(UI.TEXT, 0.5)],
			["Videos", Game.video_pay_per_hour(), UI.WARN],   # V2: views pay and merch an hour (sponsors are one-off)
		]

	func _draw() -> void:
		var parts := _parts()
		var total := 0.0
		for pt in parts:
			total += float(pt[1])
		var w := size.x
		var bar := Rect2(0, 4, w, 12)
		draw_rect(bar, UI.track())
		if total > 0.0:
			var x := 0.0
			for pt in parts:
				var pw := w * float(pt[1]) / total
				if pw > 0.5:
					draw_rect(Rect2(x, 4, pw, 12), pt[2])
				x += pw
		# Legend in two columns (four when wide).
		var f: Font = UI.REG
		var n := _across()
		var cw := w / float(n)
		for i in range(parts.size()):
			var pt: Array = parts[i]
			var cx := cw * float(i % n)
			var cy := 34.0 + 22.0 * float(i / n)
			draw_circle(Vector2(cx + 5.0, cy - 4.0), 4.0, pt[2], true, -1.0, true)
			var pct := 0 if total <= 0.0 else int(round(float(pt[1]) / total * 100.0))
			draw_string(f, Vector2(cx + 14.0, cy), "%s %d%%" % [pt[0], pct], HORIZONTAL_ALIGNMENT_LEFT, cw - 16.0, 13, UI.SUB)


# ---- desktop (Kit.desktop) ----------------------------------------------------
# Two charts side by side (point at a line to read it), where income comes
# from as a small table, and the totals in four panels of figures.

const DESK_GROUPS := [
	["Play", ["taps", "crits", "auto_taps", "suns", "played", "streak"]],
	["Money", ["earned", "best", "biz_earned", "rent_earned", "divs", "interest", "mined", "staked", "videos", "videos_h", "reinvested", "loans", "terms"]],
	["Business", ["units", "expansions", "ups", "services", "jobs", "deals", "goals", "smart", "achievements"]],
	["Rebirth and casino", ["rebirths", "rbp", "casino_bet", "casino_net"]],
]
const DESK_TIPS := {
	"taps": "Tower taps, all runs", "crits": "Taps that paid many times over",
	"suns": "Golden suns caught", "played": "Time with the game open",
	"streak": "Days in a row played", "earned": "All money earned, all runs",
	"best": "Your highest income per hour", "mined": "Mined in Crypto Miner, at the price then",
	"staked": "Coins earned by locking coins",
	"videos": "Views, sponsors and merch, all runs", "videos_h": "What your videos pay an hour now", "units": "Units bought across every company",
	"expansions": "Company expansions finished", "deals": "Deals taken", "goals": "Goals finished",
	"achievements": "Medal tiers reached of all", "rebirths": "Times you rebirthed",
	"rbp": "Rebirth points earned in total", "casino_bet": "Chips bet in total",
	"casino_net": "Won less bet, all games",
	"biz_earned": "Paid by your companies, all runs", "rent_earned": "Paid by your properties, all runs",
	"divs": "Dividends paid, all runs", "interest": "Savings and fixed term interest, all runs",
	"reinvested": "Dividends put back into shares", "ups": "Company upgrade steps bought",
	"services": "Companies serviced", "jobs": "Contracts and projects finished",
	"auto_taps": "Taps by the auto clicker", "loans": "Bank loans taken", "terms": "Fixed terms opened",
	"smart": "Smart spend presses that bought something",
}
static var desk_range := 1

var _d_tabs: ProfilePage.DeskTabs
var _d_charts: BoxContainer
var _d_lower: BoxContainer
var _d_groups: GridContainer
var _d_mix: DeskTable
var _d_inc_panel: DeskPanel
var _d_worth_v: Label
var _d_inc_v: Label
const CHART_CHROME := 140.0   # a chart panel's title, axis and padding, the gaps and the foot


func _build_desk() -> void:
	_d_tabs = ProfilePage.DeskTabs.new(RANGE_WORDS, desk_range, ["The past 24 hours", "The past 7 days", "Since this run began"])
	_d_tabs.changed.connect(func(i: int):
		desk_range = i
		refresh())
	header_right.add_child(_d_tabs)
	_d_charts = BoxContainer.new()
	_d_charts.add_theme_constant_override("separation", 16)
	body.add_child(_d_charts)
	var wp := DeskPanel.new("Net worth")
	wp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_d_charts.add_child(wp)
	_d_worth_v = DeskUI.value("")
	_worth_l = _d_worth_v
	wp.header_right.add_child(_d_worth_v)
	_worth_chart = StatsChart.new(1)
	_worth_chart.custom_minimum_size = Vector2(0, 220)
	wp.body.add_child(_worth_chart)
	_axis(wp.body)
	_d_inc_panel = DeskPanel.new("Income per hour")
	_income_box = _d_inc_panel
	_d_inc_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_d_charts.add_child(_d_inc_panel)
	_d_inc_v = DeskUI.value("")
	_income_l = _d_inc_v
	_d_inc_panel.header_right.add_child(_d_inc_v)
	_income_chart = StatsChart.new(2)
	_income_chart.custom_minimum_size = Vector2(0, 220)
	_d_inc_panel.body.add_child(_income_chart)
	_axis(_d_inc_panel.body)
	for a in _starts:
		(a as Label).add_theme_font_size_override("font_size", Kit.fs_caption())
	# Income sources beside the totals.
	_d_lower = BoxContainer.new()
	_d_lower.add_theme_constant_override("separation", 16)
	body.add_child(_d_lower)
	var mp := DeskPanel.new("Income from", true)
	mp.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_d_lower.add_child(mp)
	_d_mix = DeskTable.new([
		{"key": "src", "title": "Source", "min": 100},
		{"key": "rate", "title": "Income/h", "width": 104, "align": "right", "semibold": true},
		{"key": "share", "title": "Share", "width": 60, "align": "right"},
	], "rate", false)
	_d_mix.selectable = false
	_d_mix.row_height = 36
	mp.body.add_child(_d_mix)
	_d_groups = GridContainer.new()
	_d_groups.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_d_groups.add_theme_constant_override("h_separation", 16)
	_d_groups.add_theme_constant_override("v_separation", 16)
	_d_lower.add_child(_d_groups)
	for grp in DESK_GROUPS:
		var gp := DeskPanel.new(String(grp[0]))
		gp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_d_groups.add_child(gp)
		var g := GridContainer.new()
		g.columns = 2
		g.add_theme_constant_override("h_separation", 16)
		g.add_theme_constant_override("v_separation", 10)
		gp.body.add_child(g)
		for k in grp[1]:
			var st := DeskPanel.Stat.new(_label(String(k)), String(DESK_TIPS.get(k, "")))
			st.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			st.val.clip_text = true
			st.val.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			g.add_child(st)
			_cells[k] = st.val
	_grid = _d_groups   # the phone's refresh fills _cells; this marks the page built
	resized.connect(_desk_fit)
	_desk_fit()


func _fit_column() -> void:
	super()
	if Kit.desktop and has_meta("hosted"):
		ProfilePage.desk_fit(self)   # under Profile's header; as a section (1.4) the one content rule


func _desk_fit() -> void:
	if _d_charts == null:
		return
	var w := size.x
	_d_charts.vertical = w < 900.0
	_d_lower.vertical = w < 1100.0
	var mp := _d_lower.get_child(0) as Control
	mp.custom_minimum_size.x = 0.0 if w < 1100.0 else 340.0
	_d_groups.columns = 1 if w < 640.0 else (2 if w < 1500.0 else 4)
	# A tall window: the charts take the height the totals leave, so the
	# page ends near the window's foot instead of with an empty third.
	var ch := roundf(clampf(size.y * 0.32, 220.0, 440.0)) if size.y > 0.0 else 220.0
	if size.y > 0.0 and not _d_charts.vertical:
		var top := scroll.offset_top if scroll != null else HEADER_H
		var room := size.y - top - _d_lower.get_combined_minimum_size().y - CHART_CHROME
		ch = roundf(clampf(room, 220.0, 520.0))
		_trim.call_deferred()
	_worth_chart.custom_minimum_size.y = ch
	_income_chart.custom_minimum_size.y = ch


func _trim() -> void:
	## The charts gave back what still runs past the window's foot (the
	## totals' real height is only known once laid out).
	if not is_inside_tree() or _d_charts.vertical:
		return
	await get_tree().process_frame
	if not is_instance_valid(scroll):
		return
	var bar := scroll.get_v_scroll_bar()
	var over := bar.max_value - bar.page
	if over > 1.0 and _worth_chart.custom_minimum_size.y > 220.0:
		var ch := maxf(220.0, _worth_chart.custom_minimum_size.y - ceilf(over))
		_worth_chart.custom_minimum_size.y = ch
		_income_chart.custom_minimum_size.y = ch


func _refresh_desk() -> void:
	var parts: Array = IncomeMix.parts()
	var total := 0.0
	for pt in parts:
		total += maxf(0.0, float(pt[1]))
	var vals: Array = []
	for pt in parts:
		vals.append(maxf(0.0, float(pt[1])))
	var dcols := ProfilePage.ramp_cols(vals)
	var rows: Array = []
	for i in range(parts.size()):
		var pt: Array = parts[i]
		var v := maxf(0.0, float(pt[1]))
		rows.append({"id": "m%d" % i, "lead": key_dot(_dots, i, dcols[i]), "dim": v <= 0.0,
			"cells": {"src": String(pt[0]), "rate": UI.per_h(v) if v > 0.0 else "None", "share": "%d%%" % roundi(v / total * 100.0) if total > 0.0 else "0%"},
			"sort": {"src": i, "rate": v, "share": v}})
	_d_mix.set_rows(rows)


var _dots := {}


static func key_dot(dots: Dictionary, i: int, c: Color) -> Control:
	## The colour key before each kind of money in a table (Stats, Profile):
	## made once per place `i` and kept in `dots`, its shade set to `c`.
	if not dots.has(i):
		var holder := CenterContainer.new()
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(10, 10)
		holder.add_child(dot)
		dots[i] = holder
	var d := (dots[i] as Control).get_child(0) as Panel
	if d.get_meta("c", Color.TRANSPARENT) != c:
		d.set_meta("c", c)
		d.add_theme_stylebox_override("panel", UI.box(c, 5))
	return dots[i]
