class_name PriceChart
extends Control
## A price over the last hour, day or week, in the game's one chart look
## (ChartKit): the line takes UP or DOWN by the move over the range shown (the
## page beside it says the move with ▲ or ▼ and a sign), a soft fill, faint
## value lines with round figures, and the price now on a tag at the right.
## `range_name` is "1H", "1D", "1W" or "1M" (1.7). Press and drag (or hold)
## to read a price; on a computer the mouse reads it, with a small card.
## 1.7: `candles` draws the same prices as candles (CANDLE_PER points each:
## the open, high, low and close of those points, so a candle never shows a
## price the line wouldn't), UP when it closed higher, DOWN when lower.

signal scrub(price: float, index: int, count: int)

var sym := ""
var range_name := "1H"
var interactive := false
var line_col := UI.TEXT   # used only when by_trend is false
var by_trend := true      # the line in UP or DOWN by the range's move
var avg_price := 0.0:   # your average buy price; 0 = none owned, no line
	set(v):
		if v != avg_price:
			avg_price = v
			queue_redraw()
var show_range := false   # value figures and the now tag at the right
var candles := false      # 1.7: candles instead of the line (Game.ui["chart_candles"])
var _cidx: Array = []     # candles: each candle's last point in _vals
var _pts := PackedVector2Array()
var _vals: Array = []
var _plot := Rect2()
var _col := UI.TEXT
var _reader: ChartKit.Reader
var _over: ChartKit.Overlay


func _init(s := "", r := "1H", touch := false) -> void:
	sym = s
	range_name = r
	interactive = touch
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	_over = ChartKit.Overlay.new(_paint_over)
	add_child(_over)
	if touch:
		_reader = ChartKit.Reader.new(self)
		_reader.moved.connect(_on_read)


func set_range(r: String) -> void:
	range_name = r
	if _reader != null:
		_reader.stop()
	queue_redraw()


func set_candles(on: bool) -> void:
	candles = on
	if _reader != null:
		_reader.stop()
	queue_redraw()


const CANDLE_PER := {"1H": 5, "1D": 4, "1W": 6, "1M": 4}   # points a candle: 5 min, 1 h, 6 h, 1 day


static func candles_of(vals: Array, per: int) -> Array:
	## [open, high, low, close, last index] for each run of `per` points,
	## counted back from now (the last candle ends on today's price). A
	## candle opens where the one before closed, so they join up.
	var out: Array = []
	var n := vals.size()
	if n < 2 or per < 1:
		return out
	var end := n - 1
	while end > 0:
		var start := maxi(0, end - per)
		var o := float(vals[start])
		var hi := o
		var lo := o
		for i in range(start + 1, end + 1):
			hi = maxf(hi, float(vals[i]))
			lo = minf(lo, float(vals[i]))
		out.push_front([o, hi, lo, float(vals[end]), end])
		end = start
	return out


func values() -> Array:
	var h: Array = Game.series(sym, range_name).filter(func(v): return float(v) > 0.0)   # a missing (0) sample would draw a spike from the floor
	if range_name == "1H" and h.size() > 61:
		h = h.slice(h.size() - 61)
	if Game.price(sym) > 0.0:
		h.append(Game.price(sym))
	return h


func _gui_input(e: InputEvent) -> void:
	if _reader != null:
		_reader.feed(e)


func _index_at(x: float) -> int:
	## The point under x (the same for the drawing and the read-out). With
	## candles: the last point (the close) of the candle under x.
	if candles and not _cidx.is_empty():
		if _plot.size.x <= 0.0:
			return -1
		var c := clampi(int(floor((x - _plot.position.x) / _plot.size.x * float(_cidx.size()))), 0, _cidx.size() - 1)
		return int(_cidx[c])
	var n := _vals.size()
	if n < 2 or _plot.size.x <= 0.0:
		return -1
	return clampi(int(round((x - _plot.position.x) / _plot.size.x * float(n - 1))), 0, n - 1)


func _on_read() -> void:
	_over.queue_redraw()
	if _reader.x < 0.0:
		scrub.emit(-1.0, -1, 0)
		return
	if _vals.size() < 2 or size.x < 20.0:
		_vals = values()
	var i := _index_at(_reader.x)
	if i >= 0:
		scrub.emit(float(_vals[i]), i, _vals.size())


static func tick_text(v: float) -> String:
	## A value line's figure: short for big prices, exact for small ones.
	return Game.money_short(v) if v >= 1000.0 else AssetDetail.price_text(v)


func _draw() -> void:
	_vals = values()
	_pts = PackedVector2Array()
	_cidx = []
	var h := _vals
	_plot = Rect2(Vector2.ZERO, size)
	if size.x < 20.0 or size.y < 20.0:
		return
	if h.size() < 2:
		ChartKit.empty(self, _plot, "No price history yet" if show_range else "")
		return
	var lo: float = h.min()
	var hi: float = h.max()
	_col = ChartKit.trend_col(float(h[0]), float(h[h.size() - 1])) if by_trend else line_col
	var fs := Kit.fs_caption() if Kit.desktop else 13   # 13: the smallest text anywhere in the game
	var pad_y := 10.0
	var rng := ChartKit.span(lo, hi, 0.08)
	var marks := ChartKit.ticks(rng.x, rng.y, 3) if show_range else []
	var now_t := AssetDetail.price_text(float(h[h.size() - 1]))
	var axis := 0.0
	if show_range:
		axis = ChartKit.label_w(marks, tick_text, fs, now_t) + 10.0
	_plot = Rect2(Vector2(0, pad_y), Vector2(size.x - axis - 6.0, size.y - pad_y * 2.0))
	var n := h.size()
	if candles:
		_draw_candles(h, rng, marks, fs, now_t)
		return
	for i in n:
		_pts.append(Vector2(_plot.position.x + _plot.size.x * float(i) / float(n - 1), ChartKit.y_of(float(h[i]), rng.x, rng.y, _plot)))
	var end := _pts[n - 1]
	if show_range:
		ChartKit.grid(self, _plot, marks, rng.x, rng.y, tick_text, fs, _plot.end.x + 10.0, end.y)
	ChartKit.fill(self, _pts, size.y, _plot.position.y, _col)
	ChartKit.line(self, _pts, _col)   # under the avg tag, so the line can't cover it
	if avg_price > 0.0 and avg_price >= rng.x and avg_price <= rng.y:
		# The one reference line: your average buy, labelled with its price.
		var ay := ChartKit.y_of(avg_price, rng.x, rng.y, _plot)
		draw_dashed_line(Vector2(0, ay), Vector2(_plot.end.x, ay), Color(UI.SUB, 0.7), 1.0, 2.0)
		var at := "avg " + AssetDetail.price_text(avg_price)
		var aw := UI.REG.get_string_size(at, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var ty := clampf(ay, float(fs) * 0.5 + 4.0, size.y - float(fs) * 0.5 - 4.0)
		draw_colored_polygon(UI.rounded_rect_poly(Rect2(0, ty - float(fs) * 0.5 - 4.0, aw + 12.0, float(fs) + 8.0), 5.0), UI.BG)
		draw_string(UI.REG, Vector2(6.0, ty + float(fs) * 0.36), at, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.SUB)
	if show_range:
		ChartKit.guide(self, end + Vector2(6, 0), _plot.end.x + 6.0, _col)
		ChartKit.now_tag(self, _plot.end.x + 6.0, end.y, now_t, _col, fs, size.y)
	ChartKit.marker(self, end, _col)


func _draw_candles(h: Array, rng: Vector2, marks: Array, fs: int, now_t: String) -> void:
	## The same prices as candles: a thin wick from low to high, a body from
	## open to close, UP (closed higher) or DOWN (lower). The now tag and the
	## page's ▲ or ▼ say the move too, so colour is never the only sign.
	var cs := candles_of(h, int(CANDLE_PER.get(range_name, 4)))
	var n := cs.size()
	if n < 1:
		return
	var slot := _plot.size.x / float(n)
	var bw := clampf(slot * 0.62, 2.0, 18.0)
	var last_y := ChartKit.y_of(float(h[h.size() - 1]), rng.x, rng.y, _plot)
	if show_range:
		ChartKit.grid(self, _plot, marks, rng.x, rng.y, tick_text, fs, _plot.end.x + 10.0, last_y)
	for i in n:
		var c: Array = cs[i]
		var x := _plot.position.x + slot * (float(i) + 0.5)
		var col := UI.change_color(1.0 if float(c[3]) >= float(c[0]) else -1.0)
		var yo := ChartKit.y_of(float(c[0]), rng.x, rng.y, _plot)
		var yc := ChartKit.y_of(float(c[3]), rng.x, rng.y, _plot)
		draw_line(Vector2(x, ChartKit.y_of(float(c[1]), rng.x, rng.y, _plot)), Vector2(x, ChartKit.y_of(float(c[2]), rng.x, rng.y, _plot)), Color(col, 0.85), 1.0, true)
		draw_rect(Rect2(x - bw * 0.5, minf(yo, yc), bw, maxf(1.5, absf(yc - yo))), col)
		_pts.append(Vector2(x, yc))
		_cidx.append(int(c[4]))
	if avg_price > 0.0 and avg_price >= rng.x and avg_price <= rng.y:
		var ay := ChartKit.y_of(avg_price, rng.x, rng.y, _plot)
		draw_dashed_line(Vector2(0, ay), Vector2(_plot.end.x, ay), Color(UI.SUB, 0.7), 1.0, 2.0)
	if show_range:
		ChartKit.guide(self, Vector2(_pts[n - 1].x + bw * 0.5 + 4.0, last_y), _plot.end.x + 6.0, _col)
		ChartKit.now_tag(self, _plot.end.x + 6.0, last_y, now_t, _col, fs, size.y)


const STEP_MIN := {"1H": 1, "1D": 15, "1W": 60, "1M": 360}   # minutes between points


func _paint_over(ci: Control) -> void:
	## The read-out: crosshair, the point, and (a computer) a card with the
	## price and how long ago. A phone shows the price in the page's header.
	if _reader == null or _reader.x < 0.0 or _pts.size() < 2:
		return
	var i := _index_at(_reader.x)
	if i < 0 or i >= _vals.size():
		return
	var pi := _cidx.find(i) if candles else i
	if pi < 0 or pi >= _pts.size():
		return
	var p := _pts[pi]
	ChartKit.crosshair(ci, _plot, p, _col)
	if Kit.desktop:
		var steps := _vals.size() - 1 - i
		var ago := "Now" if steps == 0 else Plain.dur(float(steps * int(STEP_MIN.get(range_name, 1)) * 60)) + " ago"
		var lines: Array = [[AssetDetail.price_text(float(_vals[i])), UI.TEXT], [ago, Plain.sub_col()]]
		ChartKit.card(ci, Rect2(Vector2.ZERO, Vector2(_plot.end.x, size.y)), p, lines)


static func change_pct(s: String, back := 60) -> float:
	return Game.change_pct(s, back)


class Spark extends Control:
	## A computer's market tables: a share's or coin's last 7 days as one thin
	## line (the hourly history the game already keeps, Game.series "1W") in
	## the chart look (ChartKit), up or down by the week's move with a small
	## ▲ or ▼ at its end. No text: the row carries the numbers. Redraws only
	## when the price or the history moves.
	var sym := ""
	var _sig := ""

	func _init(s: String) -> void:
		sym = s
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(72, 22)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		resized.connect(queue_redraw)

	static func week(s: String) -> Array:
		var h: Array = Game.series(s, "1W").filter(func(v): return float(v) > 0.0)
		if Game.price(s) > 0.0:
			h.append(Game.price(s))
		return h

	static func week_change(s: String) -> float:
		## The move over those 7 days, in %, for sorting the column.
		var h := week(s)
		if h.size() < 2:
			return 0.0
		return (float(h[h.size() - 1]) / maxf(float(h[0]), 1e-12) - 1.0) * 100.0

	func poke() -> void:
		var sig := "%d:%s" % [Game.series(sym, "1W").size(), str(Game.price(sym))]
		if sig != _sig:
			_sig = sig
			queue_redraw()

	func _draw() -> void:
		## The line in UP or DOWN by the week's move, a faint wash under it,
		## and a small ▲ or ▼ at the end (the move never by colour alone).
		var h := week(sym)
		if size.x < 24.0:
			return
		var r := Rect2(Vector2(0, 3), Vector2(size.x - 10.0, size.y - 6.0))   # room for the end mark
		if h.size() < 2:
			ChartKit.empty(self, r, "")
			return
		var rng := ChartKit.span(h.min(), h.max(), 0.04)
		var pts := PackedVector2Array()
		for i in h.size():
			pts.append(Vector2(r.position.x + r.size.x * i / float(h.size() - 1), ChartKit.y_of(float(h[i]), rng.x, rng.y, r)))
		var up := float(h[h.size() - 1]) >= float(h[0])
		var col := UI.change_color(1.0 if up else -1.0)
		ChartKit.fill(self, pts, size.y, r.position.y, col, 0.14)
		ChartKit.line(self, pts, Color(col, 0.9), 1.5)
		var e := pts[pts.size() - 1]
		var tri := PackedVector2Array([e + Vector2(5, -3.5), e + Vector2(9, 2.5), e + Vector2(1, 2.5)]) if up \
			else PackedVector2Array([e + Vector2(5, 3.5), e + Vector2(9, -2.5), e + Vector2(1, -2.5)])
		draw_colored_polygon(tri, col)
