class_name LfChart
extends Control
## The end card's story of the match: every player's share of the land over
## time, one line each in their colour (LfLook), yours drawn last and
## thicker so the red sun reads on top. A faint line marks the share that
## wins. Drawing only: the numbers are LfSim.history()'s.

var series: Array = []     # index p: PackedFloat32Array of land share (0..1), 0 unused
var win_share := 0.7


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_history(h: Array, win := 0.7) -> void:
	series = h
	win_share = win
	queue_redraw()


func lines() -> int:
	## How many players have a line (tests).
	var n := 0
	for p in range(1, series.size()):
		if (series[p] as PackedFloat32Array).size() >= 2:
			n += 1
	return n


func _draw() -> void:
	var s := size
	if s.x < 8.0 or s.y < 8.0:
		return
	draw_rect(Rect2(Vector2.ZERO, s), Color(UI.INK, 0.35), true)
	var top := 0.0
	for p in range(1, series.size()):
		var a: PackedFloat32Array = series[p]
		for v in a:
			top = maxf(top, v)
	top = clampf(maxf(top, win_share) * 1.08, 0.1, 1.0)
	var y_of := func(v: float) -> float: return s.y - 2.0 - (s.y - 4.0) * clampf(v / top, 0.0, 1.0)
	# The winning share, faint.
	var wy: float = y_of.call(win_share)
	draw_dashed_line(Vector2(0, wy), Vector2(s.x, wy), Color(UI.TEXT, 0.18), 1.0, 4.0)
	var order: Array = []
	for p in range(2, series.size()):
		order.append(p)
	order.append(1)
	for p in order:
		if p >= series.size():
			continue
		var a: PackedFloat32Array = series[p]
		if a.size() < 2:
			continue
		var pts := PackedVector2Array()
		var n := a.size()
		for i in n:
			pts.append(Vector2(s.x * float(i) / float(n - 1), y_of.call(a[i])))
		var col := LfLook.color(p)
		draw_polyline(pts, col if p == 1 else Color(col, 0.8), 2.5 if p == 1 else 1.5, true)
