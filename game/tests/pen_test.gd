extends SceneTree
## Pen (speed round 2) draws every shape exactly as the engine does.
##   godot --headless --path . -s res://tests/pen_test.gd
##   xvfb-run godot --path . -s res://tests/pen_test.gd -- --screen   # and pixel by pixel
## With a screen each shape is drawn both ways, at its own size and 24 times
## bigger, and the pictures compared. Without one the shapes' triangles are
## compared with sums taken when the pictures matched. check_all and CI run both.

const SUMS := {   # -- sums prints these; only after the pictures match (xvfb-run)
	"circle": [186.0, 78.414, 78.414, 627.31, 627.31],
	"smooth circle": [570.0, 122.521, 39.86, 980.171, 980.171],
	"small smooth circle": [570.0, 10.735, 5.115, 85.879, 85.879],
	"tiny smooth circle": [570.0, 2.541, 1.391, 20.325, 20.325],
	"ring": [702.0, 141.219, 101.991, 1129.751, 1129.751],
	"arc": [210.0, 61.879, 39.625, 488.933, 703.842],
	"thin arc": [210.0, 30.386, 18.709, 240.025, 348.073],
	"closed line": [72.0, 150.418, 43.454, 1259.298, 1173.535],
	"zigzag": [66.0, 94.475, 58.442, 817.111, 682.869],
	"smooth line": [30.0, 51.499, 33.652, 411.994, 360.495],
	"hard line": [6.0, 17.889, 17.889, 143.108, 125.22],
	"dashes": [60.0, 70.038, 41.293, 589.523, 443.603],
	"box": [6.0, 4.62, 4.62, 33.495, 20.79],
	"polygon": [9.0, 60.0, 24.0, 418.5, 466.667],
	"shaded polygon": [3.0, 45.5, 36.4, 424.667, 303.333],
	"turned": [378.0, 39.683, 32.155, 306.775, 318.804],
}

var fails := 0
var _pen: Script


class Art2 extends Node2D:
	var f: Callable
	func _draw() -> void:
		f.call(self)


func _initialize() -> void:
	_run.call_deferred()


func _shapes() -> Dictionary:
	var c := Color(1, 1, 1, 1)
	var veil := Color(1, 1, 1, 0.4)
	var shut := PackedVector2Array([Vector2(4, 4), Vector2(12, 3), Vector2(13, 11), Vector2(5, 13), Vector2(4, 4)])
	var zig := PackedVector2Array([Vector2(3, 3), Vector2(12, 5), Vector2(6, 9), Vector2(13, 13)])
	return {
		"circle": func(k): k.draw_circle(Vector2(8, 8), 5.0, c),
		"smooth circle": func(k): k.draw_circle(Vector2(8, 8), 5.0, veil, true, -1.0, true),
		"small smooth circle": func(k): k.draw_circle(Vector2(8, 8), 0.6, c, true, -1.0, true),
		"tiny smooth circle": func(k): k.draw_circle(Vector2(8, 8), 0.4, c, true, -1.0, true),
		"ring": func(k): k.draw_arc(Vector2(8, 8), 5.0, 0.0, TAU, 40, c, 2.0, true),
		"arc": func(k): k.draw_arc(Vector2(8, 8), 5.0, 0.3, 2.9, 12, c, 1.5, true),
		"thin arc": func(k): k.draw_arc(Vector2(8, 8), 5.0, 0.3, 2.9, 12, c, 0.6, true),
		"closed line": func(k): k.draw_polyline(shut, veil, 2.0, true),
		"zigzag": func(k): k.draw_polyline(zig, c, 1.0, true),
		"smooth line": func(k): k.draw_line(Vector2(4, 5), Vector2(12, 9), c, 2.0, true),
		"hard line": func(k): k.draw_line(Vector2(4, 5), Vector2(12, 9), c, 2.0),
		"dashes": func(k): k.draw_multiline(PackedVector2Array([Vector2(3, 3), Vector2(8, 5), Vector2(12, 4), Vector2(9, 12)]), c, 1.2, true),
		"box": func(k): k.draw_rect(Rect2(3.4, 4.2, 7.7, 0.6), c, true),
		"polygon": func(k): k.draw_colored_polygon(PackedVector2Array([Vector2(3, 3), Vector2(13, 4), Vector2(8, 7), Vector2(12, 13), Vector2(4, 12)]), veil),
		"shaded polygon": func(k): k.draw_polygon(PackedVector2Array([Vector2(3, 3), Vector2(13, 4), Vector2(12, 13)]), PackedColorArray([c, veil, Color(1, 0, 0)])),
		"turned": func(k):
			k.draw_set_transform(Vector2(8, 8), 0.5)
			k.draw_rect(Rect2(-3, -2, 6, 4), c, true)
			k.draw_circle(Vector2(1, 1), 2.0, veil)
			k.draw_set_transform(Vector2.ZERO, 0.0)
			k.draw_circle(Vector2(3, 3), 1.0, c),
	}


func _run() -> void:
	await process_frame
	_pen = load("res://scripts/pen.gd")
	var shapes := _shapes()
	for k in shapes:
		var s := _sum(shapes[k])
		if OS.get_cmdline_user_args().has("sums"):
			print("	\"%s\": %s," % [k, s])
			continue
		var want: Array = SUMS.get(k, [])
		var ok := want.size() == s.size()
		for i in want.size():
			ok = ok and absf(float(want[i]) - float(s[i])) < 0.02
		_check(ok, "%s: the triangles are the ones that matched the engine (%s, not %s)" % [k, s, want])
	if OS.get_cmdline_user_args().has("--screen"):
		_check(DisplayServer.get_name() != "headless", "there is a screen to draw on")
	if DisplayServer.get_name() != "headless":
		root.size = Vector2i(400, 400)
		for z in [24.0, 1.0]:
			for k in shapes:
				var a: Image = await _shot(shapes[k], z)
				var b: Image = await _shot(func(ci):
					var p = _pen.new(ci)
					(shapes[k] as Callable).call(p)
					p.done(), z)
				var da := a.get_data()
				var db := b.get_data()
				var worst := 0
				for i in da.size():
					worst = maxi(worst, absi(da[i] - db[i]))
				_check(worst <= 1, "%s at %d times: the same picture (worst pixel %d of 255 apart)" % [k, int(z), worst])
	await _symbols()
	print("Failures: %d" % fails)
	quit(1 if fails > 0 else 0)


func _symbols() -> void:
	## A reel symbol is drawn once a size and put in place every frame
	## (Pen.Picture): as strong, as big and with the same words as drawing it.
	var sm = load("res://scripts/slots_page.gd").get_script_constant_map()["SlotMachine"]
	for sym in ["sun", "crown", "bar", "bell", "cherry", "lemon", "wild", "scatter", "seven"]:
		for al in [1.0, 0.4]:
			# What a fade does: every colour's alpha times it, nothing else.
			var full = _pen.get_script_constant_map()["Picture"].new()
			var part = _pen.get_script_constant_map()["Picture"].new()
			sm._paint_symbol(full, sym, Rect2(-20, -20, 40, 40), 1.0)
			sm._paint_symbol(part, sym, Rect2(-20, -20, 40, 40), al)
			var same: bool = full._v == part._v and full._i == part._i and full._texts.size() == part._texts.size()
			for i in full._c.size():
				var c: Color = full._c[i]
				same = same and Color(c, c.a * al).is_equal_approx(part._c[i])
			for i in full._texts.size():
				var c: Color = full._texts[i][6]
				same = same and Color(c, c.a * al).is_equal_approx(part._texts[i][6]) and full._texts[i].slice(0, 6) == part._texts[i].slice(0, 6)
			_check(same and full._v.size() + full._texts.size() > 0, "symbol %s at %d%%: fading it is only its alpha" % [sym, int(al * 100)])
			if DisplayServer.get_name() == "headless":
				continue
			var a: Image = await _shot(func(ci): sm._paint_symbol(ci, sym, Rect2(5.3, 4.1, 61.7, 74.0), al), 1.0)
			var b: Image = await _shot(func(ci): sm.draw_symbol(ci, sym, Rect2(5.3, 4.1, 61.7, 74.0), al), 1.0)
			var da := a.get_data()
			var db := b.get_data()
			var worst := 0
			for i in da.size():
				worst = maxi(worst, absi(da[i] - db[i]))
			_check(worst <= 1, "symbol %s at %d%%: the same picture (worst pixel %d of 255 apart)" % [sym, int(al * 100), worst])


func _check(ok: bool, what: String) -> void:
	print("%s %s" % ["ok  " if ok else "FAIL ", what])
	if not ok:
		fails += 1


func _sum(f: Callable) -> Array:
	## [points, area, area by alpha, middle x, middle y] of a shape's triangles.
	var n := Node2D.new()
	var p = _pen.new(n)
	f.call(p)
	p._turn()
	var v := PackedVector2Array()
	var c := PackedColorArray()
	for i in p._i:
		v.append(p._v[i])
		c.append(p._c[i])
	var out := [float(v.size()), 0.0, 0.0, 0.0, 0.0]
	for i in range(0, v.size(), 3):
		var a := absf((v[i + 1] - v[i]).cross(v[i + 2] - v[i])) * 0.5
		var mid := (v[i] + v[i + 1] + v[i + 2]) / 3.0
		out[1] += a
		out[2] += a * (c[i].a + c[i + 1].a + c[i + 2].a) / 3.0
		out[3] += a * mid.x
		out[4] += a * mid.y
	n.free()
	for i in out.size():
		out[i] = snappedf(out[i], 0.001)
	return out


func _shot(f: Callable, z: float) -> Image:
	var a := Art2.new()
	a.f = f
	a.scale = Vector2(z, z)
	root.add_child(a)
	await process_frame
	RenderingServer.force_draw()
	var im := root.get_texture().get_image()
	a.free()
	return im
