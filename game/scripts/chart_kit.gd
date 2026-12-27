class_name ChartKit
extends RefCounted
## One look for every line chart in the game (prices, sparklines, net worth,
## income, savings). Calm and clean: one crisp line, a fill
## that fades to nothing, faint value lines with round figures at the right,
## a "now" dot with a halo, and a small card that reads a point.
## Colour rule: a price line takes UP or DOWN by its move over the range shown
## (the page always shows the move with ▲ or ▼ and a sign beside it); a level
## (net worth, income, savings) is one pale TEXT line.
## Charts draw their line once per data change; the crosshair and the card sit
## on an Overlay child, so moving the mouse never redraws the line.

const LINE_W := 2.0
const FILL_A := 0.20      # the fill's strength right under the line
const GRID_A := 0.07      # the value lines
const HOLD_S := 0.3       # a phone: a still press this long reads a point
const WOBBLE := 10.0      # px a finger may move before it is a drag


static func span(lo: float, hi: float, pad := 0.1, floor_zero := false) -> Vector2:
	## A padded value range, always finite and never zero wide, so a flat line
	## sits in the middle and no point touches the edge. floor_zero: a range
	## of values that are never below nothing stops at nothing.
	if not is_finite(lo) or not is_finite(hi):
		return Vector2(0.0, 1.0)
	if hi < lo:
		var t := lo
		lo = hi
		hi = t
	var d := hi - lo
	var mag := maxf(absf(hi), absf(lo))
	if d <= mag * 1e-6 or d <= 1e-12:
		# Flat: a band of 2% either side (or a small fixed one at nothing).
		var p := maxf(mag * 0.02, 1e-9 if mag > 0.0 else 1.0)
		lo -= p
		hi += p
	else:
		lo -= d * pad
		hi += d * pad
	if floor_zero and lo < 0.0:
		lo = 0.0
	return Vector2(lo, hi)


static func ticks(lo: float, hi: float, want := 3) -> Array:
	## About `want` round values inside lo..hi (1, 2, 2.5 or 5 times a power of ten).
	var out: Array = []
	if not (hi > lo) or not is_finite(hi - lo):
		return out
	var raw := (hi - lo) / float(maxi(1, want))
	var mag := pow(10.0, floor(log(raw) / log(10.0) + 1e-9))
	var step := mag
	for m in [1.0, 2.0, 2.5, 5.0, 10.0]:
		step = mag * float(m)
		if step >= raw:
			break
	var k0 := ceilf(lo / step - 1e-9)
	for i in 12:
		var v := (k0 + float(i)) * step
		if v > hi + step * 1e-6:
			break
		out.append(0.0 if absf(v) < step * 1e-6 else clampf(v, lo, hi))
	return out


static func y_of(v: float, lo: float, hi: float, r: Rect2) -> float:
	return r.end.y - clampf((v - lo) / maxf(hi - lo, 1e-30), 0.0, 1.0) * r.size.y


static func trend_col(first: float, last: float) -> Color:
	return UI.change_color(last - first)


static func fill(ci: CanvasItem, pts: PackedVector2Array, base_y: float, top_y: float, col: Color, strength := FILL_A) -> void:
	## A soft wash under the line: strongest where the line is high, fading to
	## nothing at the base. One strip of quads (an even fade; repeated x values
	## and dips can never break it).
	if pts.size() < 2:
		return
	var h := maxf(1.0, base_y - top_y)
	var verts := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var clear := Color(col, 0.0)
	for i in pts.size():
		var p := pts[i]
		var k := clampf((base_y - p.y) / h, 0.0, 1.0)
		verts.append(p)
		cols.append(Color(col, strength * (0.35 + 0.65 * k)))
		verts.append(Vector2(p.x, base_y))
		cols.append(clear)
		if i > 0:
			var a := (i - 1) * 2
			idx.append_array(PackedInt32Array([a, a + 2, a + 1, a + 1, a + 2, a + 3]))
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), idx, verts, cols)


static func line(ci: CanvasItem, pts: PackedVector2Array, col: Color, w := LINE_W) -> void:
	## The line: crisp and smooth. Where it turns back sharply (a sudden drop
	## or jump) it is split, with a round join, because a polyline's mitred
	## corner would shoot out there as a spike.
	if pts.size() < 2:
		return
	var run := PackedVector2Array([pts[0]])
	for i in range(1, pts.size()):
		run.append(pts[i])
		if i < pts.size() - 1:
			var a := pts[i] - pts[i - 1]
			var b := pts[i + 1] - pts[i]
			if a.length_squared() > 0.01 and b.length_squared() > 0.01 and a.normalized().dot(b.normalized()) < 0.2:
				ci.draw_polyline(run, col, w, true)
				ci.draw_circle(pts[i], w * 0.5, col, true, -1.0, true)
				run = PackedVector2Array([pts[i]])
	if run.size() >= 2:
		ci.draw_polyline(run, col, w, true)


static func grid(ci: CanvasItem, r: Rect2, values: Array, lo: float, hi: float, fmt: Callable, fs: int, label_x: float, skip_y := INF) -> void:
	## Faint value lines across the plot with their figures right of it.
	## A figure within a line's height of skip_y (the "now" tag) is left out.
	## Figures that would read the same (tiny prices) are all left out.
	var texts: Array = []
	for v in values:
		texts.append(String(fmt.call(float(v))))
	var same := false
	for i in range(1, texts.size()):
		if texts[i] == texts[i - 1]:
			same = true
	var f: Font = UI.REG
	var col: Color = Plain.sub_col() if Kit.desktop else UI.SUB
	for i in values.size():
		var y := y_of(float(values[i]), lo, hi, r)
		if y < r.position.y - 0.5 or y > r.end.y + 0.5:
			continue
		ci.draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(UI.TEXT, GRID_A), 1.0)
		if same or label_x < 0.0 or absf(y - skip_y) < float(fs) + 4.0:
			continue
		ci.draw_string(f, Vector2(label_x, y + float(fs) * 0.36), String(texts[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


static func label_w(values: Array, fmt: Callable, fs: int, extra := "") -> float:
	## The widest figure among the value lines (and an extra text, the now tag).
	var w := 0.0
	for v in values:
		w = maxf(w, UI.REG.get_string_size(String(fmt.call(float(v))), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	if extra != "":
		w = maxf(w, UI.SEMI.get_string_size(extra, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 12.0)
	return ceil(w)


static func marker(ci: CanvasItem, p: Vector2, col: Color, r := 4.0) -> void:
	## The "now" point: a soft halo, a dark ring and the dot.
	ci.draw_circle(p, r * 2.6, Color(col, 0.16), true, -1.0, true)
	ci.draw_circle(p, r + 2.0, UI.BG, true, -1.0, true)
	ci.draw_circle(p, r, col, true, -1.0, true)


static func now_tag(ci: CanvasItem, x: float, y: float, text: String, col: Color, fs: int, max_y: float) -> void:
	## The latest value on the value axis: a small filled tag in the line's
	## colour, so the "now" figure lines up with its point.
	var f: Font = UI.SEMI
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 12.0
	var h := float(fs) + 8.0
	var r := Rect2(Vector2(x, clampf(y - h * 0.5, 0.0, maxf(0.0, max_y - h))), Vector2(w, h))
	ci.draw_colored_polygon(UI.rounded_rect_poly(r, 5.0), col)
	ci.draw_string(f, Vector2(r.position.x + 6.0, r.get_center().y + float(fs) * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.INK)


static func guide(ci: CanvasItem, from: Vector2, to_x: float, col: Color) -> void:
	## A faint dotted line from the now point to its tag.
	if to_x - from.x > 4.0:
		ci.draw_dashed_line(from, Vector2(to_x, from.y), Color(col, 0.45), 1.0, 2.0)


static func crosshair(ci: CanvasItem, r: Rect2, p: Vector2, col: Color) -> void:
	## Reading a point: a guide down the plot, a faint one across, the point.
	ci.draw_line(Vector2(p.x, r.position.y), Vector2(p.x, r.end.y), Color(UI.TEXT, 0.28), 1.0)
	ci.draw_dashed_line(Vector2(r.position.x, p.y), Vector2(r.end.x, p.y), Color(UI.TEXT, 0.16), 1.0, 3.0)
	ci.draw_circle(p, 9.0, Color(col, 0.18), true, -1.0, true)
	ci.draw_circle(p, 5.5, UI.BG, true, -1.0, true)
	ci.draw_circle(p, 4.0, col, true, -1.0, true)


static func card(ci: CanvasItem, bounds: Rect2, p: Vector2, lines: Array) -> void:
	## A small card by the point: lines are [text, colour]; the first is the
	## value (semibold), the rest quieter. Kept inside bounds, beside the point.
	if lines.is_empty():
		return
	var fs1 := Kit.fs_secondary() if Kit.desktop else 15
	var fs2 := Kit.fs_caption() if Kit.desktop else 13
	var w := 0.0
	for k in lines.size():
		var f: Font = UI.SEMI if k == 0 else UI.REG
		w = maxf(w, f.get_string_size(String(lines[k][0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs1 if k == 0 else fs2).x)
	w += 20.0
	var h := 12.0 + float(fs1) + 4.0 + float(lines.size() - 1) * (float(fs2) + 5.0)
	var x := p.x + 12.0
	if x + w > bounds.end.x:
		x = p.x - 12.0 - w
	x = clampf(x, bounds.position.x, maxf(bounds.position.x, bounds.end.x - w))
	var y := clampf(p.y - h - 10.0, bounds.position.y, maxf(bounds.position.y, bounds.end.y - h))
	if y + h > p.y - 6.0 and y < p.y + 6.0:
		y = clampf(p.y + 12.0, bounds.position.y, maxf(bounds.position.y, bounds.end.y - h))   # below the point when there is no room above
	var r := Rect2(x, y, w, h)
	ci.draw_colored_polygon(UI.rounded_rect_poly(Rect2(r.position + Vector2(0, 2), r.size), 8.0), Color(UI.SHADOW, 0.6))
	ci.draw_colored_polygon(UI.rounded_rect_poly(r, 8.0), UI.RAISED)
	var cy := r.position.y + 6.0 + float(fs1)
	ci.draw_string(UI.SEMI, Vector2(r.position.x + 10.0, cy), String(lines[0][0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs1, lines[0][1])
	for k in range(1, lines.size()):
		cy += float(fs2) + 5.0
		ci.draw_string(UI.REG, Vector2(r.position.x + 10.0, cy), String(lines[k][0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, lines[k][1])


static func empty(ci: CanvasItem, r: Rect2, text: String) -> void:
	## No line to draw yet: a faint dashed base and a quiet line of text.
	var y := r.position.y + r.size.y * 0.62
	ci.draw_dashed_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(UI.TEXT, 0.16), 1.0, 4.0)
	if text != "":
		var fs := Kit.fs_caption() if Kit.desktop else 13
		ci.draw_string(UI.REG, Vector2(r.position.x, y - 10.0), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, Plain.sub_col() if Kit.desktop else UI.SUB)


static func nearest(pts: PackedVector2Array, x: float) -> int:
	## The point nearest x (points may sit at their own time, not evenly).
	var best := INF
	var at := -1
	for k in pts.size():
		var d := absf(pts[k].x - x)
		if d < best:
			best = d
			at = k
	return at


class Overlay extends Control:
	## The top layer of a chart: the crosshair and the card. Redraws on its
	## own (the line under it does not). `paint` is called with this control.
	var paint: Callable

	func _init(p: Callable) -> void:
		paint = p
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		if paint.is_valid():
			paint.call(self)


class Reader extends RefCounted:
	## Where a chart is being read: the mouse on a computer; on a phone a
	## sideways drag, or a still press held for HOLD_S. An up-and-down drag is
	## left to the page, so the page still scrolls over a chart.
	## x is -1 when nothing is read. `moved` fires when x changes.
	signal moved
	var x := -1.0
	var _host: Control
	var _start := Vector2(-1, -1)
	var _press_id := 0

	func _init(host: Control) -> void:
		_host = host
		host.mouse_filter = Control.MOUSE_FILTER_PASS
		if Kit.desktop:
			host.mouse_default_cursor_shape = Control.CURSOR_CROSS
			host.mouse_exited.connect(func(): _put(-1.0))

	func _put(v: float) -> void:
		if v != x:
			x = v
			moved.emit()

	func stop() -> void:
		_start = Vector2(-1, -1)
		_press_id += 1
		_put(-1.0)

	func feed(e: InputEvent) -> void:
		if Kit.desktop:
			if e is InputEventMouseMotion:
				_put(clampf((e as InputEventMouseMotion).position.x, 0.0, _host.size.x))
			return
		if e is InputEventScreenTouch or e is InputEventMouseButton:
			if e is InputEventMouseButton and (e as InputEventMouseButton).button_index != MOUSE_BUTTON_LEFT:
				return
			if e.pressed:
				_start = e.position
				_press_id += 1
				var id := _press_id
				var at: Vector2 = e.position
				if _host.is_inside_tree():
					_host.get_tree().create_timer(HOLD_S).timeout.connect(func():
						if is_instance_valid(_host) and id == _press_id and _start.x >= 0.0 and x < 0.0:   # the page may have closed under the finger
							Kit.haptic("selection")
							_put(clampf(at.x, 0.0, _host.size.x)))
			else:
				stop()
		elif (e is InputEventScreenDrag or e is InputEventMouseMotion) and _start.x >= 0.0:
			if x < 0.0:
				var d: Vector2 = e.position - _start
				if d.length() < WOBBLE:
					return
				if absf(d.x) < absf(d.y):
					_start = Vector2(-1, -1)   # up or down: the page scrolls
					_press_id += 1
					return
				Kit.haptic("selection")
			_host.accept_event()
			_put(clampf(e.position.x, 0.0, _host.size.x))
