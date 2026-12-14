class_name PcIcons
extends RefCounted
## Helios OS app icons: small chunky drawings of real objects (a box, a
## monitor, a bin), our own, drawn in code on a 32 x 32 grid with a dark
## outline, the way late-90s desktop icons looked. Tokens only; no red but
## the little sun on Personalise's picture (red is the sun's) and Pip's one
## small eye light (1.9). An id we have
## no drawing for falls back to its Phosphor icon (PC_APPS "icon"), else a
## plain window.

const O := UI.BG       # outline
const F := UI.SUB      # grey face
const L := UI.TEXT     # light
const D := UI.DIM      # shade
const S := UI.HAZE     # a screen, teal


static func paint(ci: CanvasItem, id: String, r: Rect2, fallback_icon := "") -> void:
	var s := minf(r.size.x, r.size.y) / 32.0
	var o := r.position + (r.size - Vector2(32, 32) * s) * 0.5
	var b := func(x: float, y: float, w: float, h: float, c: Color) -> void:
		ci.draw_rect(Rect2(o + Vector2(x, y) * s, Vector2(w, h) * s), c, true)
	var box := func(x: float, y: float, w: float, h: float, c: Color) -> void:
		# A filled block with a 1 unit outline.
		b.call(x, y, w, h, O)
		b.call(x + 1, y + 1, w - 2, h - 2, c)
	var poly := func(pts: Array, c: Color) -> void:
		var pp := PackedVector2Array()
		for p in pts:
			pp.append(o + (p as Vector2) * s)
		ci.draw_colored_polygon(pp, c)
	var line := func(a: Vector2, z: Vector2, c: Color, w := 1.5) -> void:
		ci.draw_line(o + a * s, o + z * s, c, maxf(1.0, w * s), true)
	match id:
		"installer":
			# A parcel with a down arrow: the app box.
			poly.call([Vector2(3, 10), Vector2(16, 4), Vector2(29, 10), Vector2(29, 26), Vector2(16, 30), Vector2(3, 26)], O)
			poly.call([Vector2(4.5, 11), Vector2(16, 15.5), Vector2(16, 28.5), Vector2(4.5, 25)], F)
			poly.call([Vector2(16, 15.5), Vector2(27.5, 11), Vector2(27.5, 25), Vector2(16, 28.5)], D)
			poly.call([Vector2(4.5, 10), Vector2(16, 5.5), Vector2(27.5, 10), Vector2(16, 14.5)], L)
			b.call(14.5, 6, 3, 9, F)
			poly.call([Vector2(7, 16), Vector2(13, 18.5), Vector2(13, 21), Vector2(10, 26), Vector2(7, 19)], S)
			line.call(Vector2(10, 16.5), Vector2(10, 22.5), L, 1.6)
			poly.call([Vector2(7.6, 20.5), Vector2(12.4, 22.4), Vector2(10, 25)], L)
		"computer":
			# A monitor on a little stand, a keyboard in front.
			box.call(4, 3, 24, 19, F)
			b.call(6, 5, 20, 14, O)
			b.call(7, 6, 18, 12, S)
			b.call(8, 7, 7, 1, Color(L, 0.7))
			b.call(8, 9, 4, 1, Color(L, 0.4))
			b.call(5, 4, 22, 1, L)
			b.call(13, 22, 6, 3, O)
			box.call(3, 25, 26, 5, L)
			for k in 6:
				b.call(5 + k * 3.8, 27, 2.4, 1, D)
		"bin":
			# A wire bin with a crumpled page peeking out.
			poly.call([Vector2(6, 9), Vector2(26, 9), Vector2(23.5, 30), Vector2(8.5, 30)], O)
			poly.call([Vector2(7.5, 10.5), Vector2(24.5, 10.5), Vector2(22.3, 28.5), Vector2(9.7, 28.5)], F)
			for k in 4:
				var x := 10.5 + k * 3.7
				line.call(Vector2(x, 12), Vector2(x + (16.0 - x) * 0.12, 27), D, 1.2)
			box.call(4, 6, 24, 4, L)
			poly.call([Vector2(12, 7), Vector2(15, 2), Vector2(20, 4), Vector2(19, 7)], L)
			line.call(Vector2(15, 2), Vector2(17, 6), D, 1.0)
		"notes":
			# A spiral pad with ruled lines and a pencil.
			box.call(6, 4, 20, 26, L)
			for k in 5:
				b.call(9, 11 + k * 3.6, 14, 1, D)
			for k in 5:
				ci.draw_circle(o + Vector2(9.5 + k * 3.3, 5) * s, 1.3 * s, O)
			poly.call([Vector2(20, 26), Vector2(28, 13), Vector2(30, 14.5), Vector2(22, 27.5), Vector2(19.6, 28.4)], O)
			poly.call([Vector2(20.8, 25.8), Vector2(28.2, 14.2), Vector2(29, 14.8), Vector2(21.6, 26.6)], F)
		"speed":
			# A dial with its needle up and to the right.
			var c := o + Vector2(16, 21) * s
			ci.draw_circle(c, 14 * s, O)
			ci.draw_circle(c, 12.8 * s, F)
			ci.draw_circle(c, 9.5 * s, S)
			for k in 7:
				var a := PI + PI * float(k) / 6.0
				ci.draw_line(c + Vector2(cos(a), sin(a)) * 10.5 * s, c + Vector2(cos(a), sin(a)) * 12.3 * s, O, maxf(1.0, s), true)
			var na := PI * 1.72
			ci.draw_line(c, c + Vector2(cos(na), sin(na)) * 9 * s, L, maxf(1.5, 2.0 * s), true)
			ci.draw_circle(c, 2 * s, O)
			box.call(3, 23, 26, 6, F)
			b.call(6, 25, 9, 2, S)
		"pip":
			# Pip, the trading bot (1.9): its own face, outlined like the others.
			PipFace.paint(ci, o + Vector2(16, 18) * s, 10.5 * s, "idle", [], 0.0, true)
		"stocks":
			# A paper chart: a line that climbs.
			box.call(4, 5, 24, 22, L)
			b.call(7, 8, 18, 16, Color(D, 0.35))
			line.call(Vector2(7, 21), Vector2(12, 16), S, 2.0)
			line.call(Vector2(12, 16), Vector2(16, 19), S, 2.0)
			line.call(Vector2(16, 19), Vector2(24, 10), S, 2.0)
			poly.call([Vector2(21, 9), Vector2(25.5, 8.5), Vector2(25, 13)], S)
			box.call(10, 27, 12, 3, F)
		"wallet":
			# A wallet with a coin.
			box.call(3, 10, 26, 18, D)
			b.call(4, 11, 24, 3, F)
			box.call(19, 15, 10, 8, F)
			ci.draw_circle(o + Vector2(23, 19) * s, 1.8 * s, O)
			ci.draw_circle(o + Vector2(12, 7) * s, 6 * s, O)
			ci.draw_circle(o + Vector2(12, 7) * s, 4.8 * s, L)
			b.call(11, 4.5, 2, 5, D)
		"miner":
			# A graphics card with two fans.
			box.call(2, 9, 28, 15, F)
			b.call(3, 22, 26, 1, D)
			for fx in [10.0, 22.0]:
				ci.draw_circle(o + Vector2(fx, 16) * s, 5.6 * s, O)
				ci.draw_circle(o + Vector2(fx, 16) * s, 4.4 * s, D)
				for k in 3:
					var a := TAU * float(k) / 3.0 + 0.4
					ci.draw_line(o + Vector2(fx, 16) * s, o + (Vector2(fx, 16) + Vector2(cos(a), sin(a)) * 4.0) * s, L, maxf(1.0, 1.4 * s), true)
			b.call(6, 24, 20, 3, O)
			for k in 7:
				b.call(7 + k * 2.6, 24.5, 1.4, 2, UI.GOLD.lerp(F, 0.5))
		"camera":
			# A camcorder: body, lens, a little screen flipped out.
			box.call(4, 10, 18, 14, F)
			ci.draw_circle(o + Vector2(13, 17) * s, 5.5 * s, O)
			ci.draw_circle(o + Vector2(13, 17) * s, 4.2 * s, S)
			ci.draw_circle(o + Vector2(11.6, 15.6) * s, 1.3 * s, Color(L, 0.8))
			poly.call([Vector2(22, 12), Vector2(29, 8), Vector2(29, 26), Vector2(22, 22)], O)
			poly.call([Vector2(23, 13), Vector2(28, 10), Vector2(28, 24), Vector2(23, 21)], D)
			b.call(7, 7, 6, 3, O)
		"editor":
			# A strip of film across a clapper.
			box.call(3, 8, 26, 16, O)
			for k in 6:
				b.call(5 + k * 4, 9.5, 2, 2, L)
				b.call(5 + k * 4, 20.5, 2, 2, L)
			b.call(5, 13, 10, 6, S)
			b.call(17, 13, 10, 6, D)
			box.call(6, 24, 20, 5, F)
		"tube":
			# A screen with a play mark.
			box.call(3, 6, 26, 19, F)
			b.call(5, 8, 22, 15, O)
			b.call(6, 9, 20, 13, S)
			poly.call([Vector2(13, 11.5), Vector2(20.5, 15.5), Vector2(13, 19.5)], L)
			b.call(10, 25, 12, 2, O)
			box.call(7, 27, 18, 3, F)
		"mail":
			# An envelope.
			box.call(3, 8, 26, 17, L)
			line.call(Vector2(4, 9), Vector2(16, 18), D, 1.6)
			line.call(Vector2(28, 9), Vector2(16, 18), D, 1.6)
			b.call(22, 11, 4, 4, F)
		"watch":
			# A small window with a ticker line.
			box.call(3, 5, 26, 22, F)
			b.call(4, 6, 24, 4, S)
			b.call(5, 12, 22, 13, O)
			line.call(Vector2(6, 21), Vector2(11, 16), L, 1.5)
			line.call(Vector2(11, 16), Vector2(15, 19), L, 1.5)
			line.call(Vector2(15, 19), Vector2(20, 14), L, 1.5)
			line.call(Vector2(20, 14), Vector2(26, 17), L, 1.5)
		"landfall":
			# A little island with a flag on its hill: Landfall (1.11).
			poly.call([Vector2(2, 24), Vector2(7, 19), Vector2(13, 17), Vector2(18, 12), Vector2(24, 15), Vector2(30, 23), Vector2(27, 27), Vector2(5, 27)], O)
			poly.call([Vector2(4, 24.5), Vector2(8, 20.5), Vector2(13.5, 18.5), Vector2(18, 13.8), Vector2(23.5, 16.4), Vector2(28, 23), Vector2(26, 25.6), Vector2(6, 25.6)], F)
			poly.call([Vector2(18, 13.8), Vector2(23.5, 16.4), Vector2(28, 23), Vector2(26, 25.6), Vector2(19, 25.6), Vector2(21, 19)], D)
			poly.call([Vector2(8, 20.5), Vector2(13.5, 18.5), Vector2(18, 13.8), Vector2(15, 19.5), Vector2(10, 21.5)], L)
			b.call(1, 28, 30, 2, S)
			b.call(5, 30, 22, 1.5, Color(S, 0.6))
			line.call(Vector2(18, 13.5), Vector2(18, 2.5), O, 1.6)
			poly.call([Vector2(18.6, 2.5), Vector2(27, 5), Vector2(18.6, 8)], O)
			poly.call([Vector2(19.4, 3.6), Vector2(24.6, 5), Vector2(19.4, 6.7)], L)
		"personalise":
			# A framed picture on an easel: a little red sun over hills.
			line.call(Vector2(8, 30), Vector2(12, 22), O, 2.0)
			line.call(Vector2(24, 30), Vector2(20, 22), O, 2.0)
			box.call(4, 3, 24, 20, F)
			b.call(6, 5, 20, 16, O)
			b.call(7, 6, 18, 14, S)
			ci.draw_circle(o + Vector2(19, 11) * s, 3.0 * s, UI.RED)
			poly.call([Vector2(7, 20), Vector2(7, 16), Vector2(12, 13), Vector2(17, 17), Vector2(21, 15), Vector2(25, 17), Vector2(25, 20)], D)
			b.call(5, 4, 22, 1, L)
		_:
			var tex := Icon.texture(fallback_icon) if fallback_icon != "" else null
			if tex != null:
				ci.draw_texture_rect(tex, Rect2(o + Vector2(4, 4) * s, Vector2(24, 24) * s), false, L)
				return
			# A plain window.
			box.call(3, 5, 26, 22, F)
			b.call(4, 6, 24, 4, S)
			b.call(5, 12, 22, 13, UI.PANEL)


## A Control that shows one icon (for rows, the Start menu, title bars).
class View:
	extends Control
	var id := ""
	var fallback := ""

	func _init(app_id := "", side := 32.0, fb := "") -> void:
		id = app_id
		fallback = fb
		custom_minimum_size = Vector2(side, side)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_id(app_id: String, fb := "") -> void:
		id = app_id
		fallback = fb
		queue_redraw()

	func _draw() -> void:
		PcIcons.paint(self, id, Rect2(Vector2.ZERO, size), fallback)
