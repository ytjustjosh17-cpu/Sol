class_name StatsChart
extends StatsPage.HistoryChart
## Stats' two charts (net worth, income per hour) in the game's chart look
## (ChartKit): one pale line at its real times with a soft fill, faint value
## lines with round figures at the right, the "now" dot. When the values span
## a hundred times or more the scale is in steps of ten (said in a caption),
## so the early part is not a flat line. Point at it (a computer) or press
## and hold, or drag sideways (a phone) to read a value and when it was.
## The data and the scale maths are StatsPage.HistoryChart's.

var _reader: ChartKit.Reader
var _over: ChartKit.Overlay
var _pts := PackedVector2Array()
var _ser: Array = []
var _plot := Rect2()


func _init(f := 1) -> void:
	super(f)
	_over = ChartKit.Overlay.new(_paint_over)
	add_child(_over)
	_reader = ChartKit.Reader.new(self)
	_reader.moved.connect(_over.queue_redraw)


func _gui_input(e: InputEvent) -> void:
	_reader.feed(e)


func _draw() -> void:
	_pts = PackedVector2Array()
	var w := size.x
	var h := size.y
	if w < 20.0 or h < 20.0:
		return
	_ser = _series()
	_ser.sort_custom(func(a, b): return float(a[0]) < float(b[0]))   # in time order, whatever the clock did
	var fs := Kit.fs_caption() if Kit.desktop else 13
	_plot = Rect2(Vector2(0, 8), Vector2(w, h - 14.0))
	if _ser.size() < 2:
		ChartKit.empty(self, _plot, "Not enough history yet")
		return
	var lo := INF
	var hi := -INF
	var pmin := INF   # the smallest value above zero
	for p in _ser:
		var v := float(p[1])
		lo = minf(lo, v)
		hi = maxf(hi, v)
		if v > 0.0:
			pmin = minf(pmin, v)
	_log = lo >= 0.0 and pmin < INF and hi / pmin >= 100.0
	var marks: Array
	if _log:
		lo = pmin   # a zero (the very start) sits on the bottom line
		marks = _ticks(lo, hi)
	else:
		var rng := ChartKit.span(lo, hi, 0.08, lo >= 0.0)
		lo = rng.x
		hi = rng.y
		marks = ChartKit.ticks(lo, hi, 3)
	var axis := ChartKit.label_w(marks, _fmt, fs) + 12.0
	var head := float(fs) + 6.0 if _log else 0.0   # D11: the log caption gets its own band above the plot
	_plot = Rect2(Vector2(0, 8.0 + head), Vector2(w - axis - 4.0, h - 14.0 - head))
	if _log:
		draw_string(UI.REG, Vector2(0, float(fs) + 2.0), log_note(marks), HORIZONTAL_ALIGNMENT_LEFT, _plot.size.x - 8.0, fs, Plain.sub_col() if Kit.desktop else UI.SUB)
	# Time across: the oldest point on the left, now on the right.
	_x0 = float(_ser[0][0])
	_x1 = float(_ser[_ser.size() - 1][0])
	var by_time := _x1 - _x0 >= 60.0
	for i in _ser.size():
		var fx := clampf((float(_ser[i][0]) - _x0) / (_x1 - _x0), 0.0, 1.0) if by_time else float(i) / float(_ser.size() - 1)
		_pts.append(Vector2(_plot.position.x + fx * _plot.size.x, _yv(float(_ser[i][1]), lo, hi, _plot.position.y, _plot.end.y)))
	var col := Plain.sub_col() if Kit.desktop else UI.SUB
	for t in marks:
		var y := _yv(float(t), lo, hi, _plot.position.y, _plot.end.y)
		draw_line(Vector2(0, y), Vector2(_plot.end.x, y), Color(UI.TEXT, ChartKit.GRID_A), 1.0)
		draw_string(UI.REG, Vector2(_plot.end.x + 12.0, y + float(fs) * 0.36), _fmt(float(t)), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	ChartKit.fill(self, _pts, h, _plot.position.y, UI.TEXT)
	ChartKit.line(self, _pts, UI.TEXT)
	ChartKit.marker(self, _pts[_pts.size() - 1], UI.TEXT)


static func log_note(marks: Array) -> String:
	## The log scale's caption, true to the lines drawn: _ticks() spaces
	## them ×10, ×100 or more apart when the span is wide (£10M, £10B, £10T).
	var step := 1
	if marks.size() >= 2 and float(marks[0]) > 0.0:
		step = maxi(1, roundi(log(float(marks[1]) / float(marks[0])) / log(10.0)))
	return "Each line is ×%s" % Game.group(int(pow(10.0, float(mini(step, 15)))))


func _paint_over(ci: Control) -> void:
	if _reader.x < 0.0 or _pts.size() < 2:
		return
	var i := ChartKit.nearest(_pts, _reader.x)
	if i < 0 or i >= _ser.size():
		return
	ChartKit.crosshair(ci, _plot, _pts[i], UI.TEXT)
	var ago := NewsPage.ago(float(_ser[i][0]))
	ChartKit.card(ci, Rect2(Vector2.ZERO, Vector2(_plot.end.x, size.y)), _pts[i],
		[[_fmt(float(_ser[i][1])), UI.TEXT], ["Now" if ago == "now" else ago + " ago", Plain.sub_col() if Kit.desktop else UI.SUB]])
