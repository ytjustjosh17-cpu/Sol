class_name HistoryChart
extends Control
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
	out.append([Game.now(), Game.net_worth() if field == 1 else Game.income_shown_h()])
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
	var a := ago(t0)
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


static func ago(t: float) -> String:
	var s := maxf(0.0, Game.now() - t)
	if s < 60.0:
		return "now"
	if s < 3600.0:
		return "%dm" % int(s / 60.0)
	if s < 86400.0:
		return "%dh" % int(s / 3600.0)
	return "%dd" % int(s / 86400.0)
