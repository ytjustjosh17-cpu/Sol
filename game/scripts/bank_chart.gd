class_name BankChart
extends DeskBank.GrowthChart
## A computer's Bank: savings over the next days in the game's chart look
## (ChartKit). Your savings as one pale line with a soft fill; "with your cash
## put in too" (or, while a loan runs, what they would earn) as a quiet
## dashed line; the line where the full rate stops; days along the foot and
## round figures at the right. The mouse reads any hour on a small card.
## The lines are worked out by DeskBank.GrowthChart.update().

var _reader: ChartKit.Reader
var _over: ChartKit.Overlay
var _pts := PackedVector2Array()
var _plot := Rect2()


func _init() -> void:
	super()
	_over = ChartKit.Overlay.new(_paint_over)
	add_child(_over)
	_reader = ChartKit.Reader.new(self)
	_reader.moved.connect(_over.queue_redraw)


func _gui_input(e: InputEvent) -> void:
	_reader.feed(e)


static func _tick(v: float) -> String:
	return Game.money_short(v).trim_suffix(".00")


func _draw() -> void:
	_pts = PackedVector2Array()
	if size.x < 60.0 or size.y < 60.0:
		return
	var fs := Kit.fs_caption()
	var f: Font = UI.REG
	var sub := Plain.sub_col()
	_plot = Rect2(Vector2(0, float(fs) + 8.0), Vector2(size.x, size.y - float(fs) * 2.0 - 18.0))
	if _main.size() < 2:
		ChartKit.empty(self, _plot, "Nothing saved yet")
		return
	# The scale starts a little under today's savings, so a week's interest
	# reads as growth (the value lines and the card give the figures).
	var lo := float(_main[0])
	var hi := float(_main.back())
	if not _more.is_empty():
		hi = maxf(hi, float(_more.back()))
	if hi - lo < maxf(1.0, hi * 0.02):
		hi = lo + maxf(1.0, hi * 0.02)
	var room := hi - lo
	lo = maxf(0.0, lo - room * 0.35)
	hi += room * 0.12
	var marks := ChartKit.ticks(lo, hi, 3)
	var axis := ChartKit.label_w(marks, _tick, fs) + 12.0
	_plot.size.x = size.x - axis - 4.0
	var n := _main.size()
	var to_xy := func(i: int, v: float) -> Vector2:
		return Vector2(_plot.size.x * float(i) / float(n - 1), ChartKit.y_of(v, lo, hi, _plot))
	ChartKit.grid(self, _plot, marks, lo, hi, _tick, fs, _plot.end.x + 12.0)
	# Days along the foot, with faint marks up the plot.
	for d in range(days + 1):
		var x := _plot.size.x * float(d) / float(days)
		if d > 0 and d < days:
			draw_line(Vector2(x, _plot.position.y), Vector2(x, _plot.end.y), Color(UI.TEXT, ChartKit.GRID_A * 0.6), 1.0)
		var t := "Now" if d == 0 else UI.dur(float(d) * 86400.0)
		var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, Vector2(clampf(x - tw * 0.5, 0.0, _plot.end.x - tw), size.y - 2.0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, sub)
	# Where the full rate stops: above it the line grows slower.
	if _cap > 0.0 and _cap < hi and _cap > lo:
		var cy := ChartKit.y_of(_cap, lo, hi, _plot)
		draw_dashed_line(Vector2(0, cy), Vector2(_plot.end.x, cy), Color(UI.WARN, 0.55), 1.0, 4.0)
		draw_string(f, Vector2(4.0, cy - 5.0), "Earns on up to " + Plain.money(_cap), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UI.WARN, 0.9))
	# With your cash too (or, under a loan, what it would be): dashed, quieter.
	if not _more.is_empty():
		var mp := PackedVector2Array()
		for i in range(0, n, 2):
			mp.append(to_xy.call(i, float(_more[i])))
		var mc := Color(sub, 0.6) if _paused else sub
		for i in range(mp.size() - 1):
			if i % 2 == 0:
				draw_line(mp[i], mp[i + 1], mc, 1.5, true)
	# Your savings.
	for i in n:
		_pts.append(to_xy.call(i, float(_main[i])))
	ChartKit.fill(self, _pts, _plot.end.y, _plot.position.y, UI.TEXT)
	ChartKit.line(self, _pts, UI.TEXT)
	draw_circle(_pts[0], 3.5, UI.TEXT, true, -1.0, true)
	var ep := _pts[n - 1]
	ChartKit.marker(self, ep, UI.TEXT)
	var et := Plain.money(float(_main.back()))
	var ew := UI.SEMI.get_string_size(et, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var e_at := Vector2(clampf(ep.x - ew - 4.0, 0.0, _plot.end.x - ew), maxf(float(fs) + 2.0, ep.y - 12.0))
	draw_string(UI.SEMI, e_at, et, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.TEXT)
	# "Would be ..." by the ghost line's end, never over the end value: moved
	# above it when they meet, left out when it would say the same figure.
	if _paused and not _more.is_empty() and n > 1:
		var gv := Plain.money(float(_more.back()))
		if gv != et:
			var gt := "Would be " + gv
			var gw := f.get_string_size(gt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var gp: Vector2 = to_xy.call(n - 1, float(_more.back()))
			var g_at := Vector2(clampf(gp.x - gw, 0.0, _plot.end.x - gw), maxf(float(fs), gp.y - 8.0))
			var e_box := Rect2(e_at - Vector2(0.0, float(fs)), Vector2(ew, float(fs) + 4.0)).grow(3.0)
			if Rect2(g_at - Vector2(0.0, float(fs)), Vector2(gw, float(fs) + 4.0)).intersects(e_box):
				g_at.y = e_box.position.y - 4.0
			if g_at.y >= float(fs):
				draw_string(f, g_at, gt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, sub)


func _paint_over(ci: Control) -> void:
	if _reader.x < 0.0 or _pts.size() < 2:
		return
	var n := _main.size()
	var i := clampi(int(round(_reader.x / maxf(1.0, _plot.size.x) * float(n - 1))), 0, n - 1)
	ChartKit.crosshair(ci, _plot, _pts[i], UI.TEXT)
	var sub := Plain.sub_col()
	var gain := float(_main[i]) - float(_main[0])
	var lines: Array = [[Plain.money(float(_main[i])), UI.TEXT],
		["Now" if i == 0 else "In " + UI.dur(float(i) * 3600.0), sub],
		["Interest " + ("+" + Plain.money(gain) if i > 0 and gain >= 0.01 else Game.CUR + "0"), sub]]
	if not _more.is_empty():
		lines.append([("Without the loan: " if _paused else "With your cash: ") + Plain.money(float(_more[i])), sub])
	ChartKit.card(ci, Rect2(Vector2.ZERO, Vector2(_plot.end.x, size.y)), _pts[i], lines)
