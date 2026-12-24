class_name ItemArt
extends Control
## A drawing of one personal item: each watch, painting, car, jet, yacht,
## island and relic has its own look (index 0-5). `col` is the collection id;
## `idx` is the item number (-1 = the set's emblem, its top item).
##
## 1.4: redrawn in vector at a much finer level. One style for all: flat
## shapes in three tones (light from the top left), one GOLD accent for
## luxury, red only on the "Red Sun" pieces, and smooth (antialiased) edges,
## so a picture is crisp from 24 px in a list to 200 px and more. Small sizes
## drop the finest marks. Items you don't own yet are the same picture in
## quiet teal greys, so each keeps its own shape and owned and not owned read
## apart at a glance.

var col := "watches"
var idx := 0
var owned := true

var _o := Vector2.ZERO   # top-left of the square drawing area
var _s := 48.0           # its side in pixels
var _fine := true        # big enough for the finest details


func _init(c := "watches", i := 0, side := 48.0) -> void:
	col = c
	idx = i
	custom_minimum_size = Vector2(side, side)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func set_owned(o: bool) -> void:
	if o != owned:
		owned = o
		queue_redraw()


# ---- palette -------------------------------------------------------------
# Each role has an owned colour. Not owned, the same picture is drawn in
# quiet teal greys taken from how light each owned colour is, so every item
# keeps its own shape and marks (a diver's bezel, a moon window) and only the
# colour is held back. Opaque, so the smooth edges never double up.

func _c(role: String, a := 1.0) -> Color:
	var c: Color
	match role:
		"metal": c = UI.TEXT.lerp(UI.SUB, 0.18)
		"metal_lt": c = UI.TEXT.lightened(0.35)
		"metal_sh": c = UI.TEXT.lerp(UI.DIM, 0.62)
		"metal_dk": c = UI.DIM.lerp(UI.INK, 0.35)
		"gold": c = UI.GOLD
		"gold_lt": c = UI.GOLD.lerp(UI.TEXT, 0.55)
		"gold_sh": c = UI.GOLD.lerp(UI.INK, 0.42)
		"dark": c = UI.INK
		"glass": c = UI.WINDOW.lerp(UI.HAZE, 0.55)
		"glass_lt": c = UI.HAZE.lerp(UI.TEXT, 0.35)
		"strap": c = UI.RAISED
		"strap_lt": c = UI.RAISED.lerp(UI.SUB, 0.35)
		"red": c = UI.RED
		"red_sh": c = UI.RED.lerp(UI.INK, 0.4)
		"sky": c = UI.SKY
		"sky2": c = UI.HAZE
		"sea": c = UI.FAR.lerp(UI.HAZE, 0.45)
		"sea_lt": c = UI.HAZE.lerp(UI.SUB, 0.45)
		"leaf": c = UI.UP.lerp(UI.HAZE, 0.5)
		"leaf_sh": c = UI.UP.lerp(UI.INK, 0.62)
		"sand": c = UI.GOLD.lerp(UI.SUB, 0.45)
		"stone": c = UI.SUB.lerp(UI.HAZE, 0.25)
		"stone_sh": c = UI.SUB.lerp(UI.INK, 0.5)
		"paint": c = _paint
		"paint_sh": c = _paint.lerp(UI.INK, 0.42)
		"paint_lt": c = _paint.lerp(UI.TEXT, 0.5).lightened(0.15)
		"white": c = UI.TEXT
		"white_sh": c = UI.TEXT.lerp(UI.SUB, 0.55)
		"bronze": c = UI.GOLD.lerp(UI.WARN, 0.5).lerp(UI.INK, 0.25)
		"bronze_sh": c = UI.GOLD.lerp(UI.WARN, 0.5).lerp(UI.INK, 0.55)
		"bronze_lt": c = UI.GOLD.lerp(UI.TEXT, 0.35)
		_: c = UI.TEXT
	if not owned:
		# Light owned colours become light greys, dark ones stay near the panel.
		# Red is dark by luminance but is the picture's subject, so it stays light.
		var l := c.get_luminance()
		if role == "red":
			l = 0.6
		elif role == "red_sh":
			l = 0.4
		c = UI.PANEL.lerp(UI.SUB, 0.1 + 0.68 * clampf(l, 0.0, 1.0))
	return Color(c, a) if a < 1.0 else c


var _paint := UI.TEXT
var _pen: Pen


# ---- drawing helpers (coordinates are shares of the square) --------------

func P(x: float, y: float) -> Vector2:
	return _o + Vector2(x, y) * _s


func _pts(pts: Array) -> PackedVector2Array:
	var p := PackedVector2Array()
	for q in pts:
		p.append(P(q[0], q[1]))
	return p


func fill(pts: Array, role: String) -> void:
	_fill_px(_pts(pts), _c(role))


func _fill_px(p: PackedVector2Array, c: Color) -> void:
	if p.size() < 3:
		return
	_pen.draw_colored_polygon(p, c)
	if c.a >= 1.0:
		# A hairline of the same colour round the edge: smooth, not stepped.
		var q := p.duplicate()
		q.append(p[0])
		_pen.draw_polyline(q, c, 1.0, true)


func circ(x: float, y: float, r: float, role: String, a := 1.0) -> void:
	_pen.draw_circle(P(x, y), r * _s, _c(role, a), true, -1.0, true)


func ring(x: float, y: float, r: float, w: float, role: String, a0 := 0.0, a1 := TAU, a := 1.0) -> void:
	_pen.draw_arc(P(x, y), r * _s, a0, a1, 48, _c(role, a), maxf(1.0, w * _s), true)


func ell(x: float, y: float, rx: float, ry: float, role: String, a := 1.0) -> void:
	var p := PackedVector2Array()
	for i in 32:
		var t := TAU * float(i) / 32.0
		p.append(P(x + cos(t) * rx, y + sin(t) * ry))
	_fill_px(p, _c(role, a))


func box(x: float, y: float, w: float, h: float, role: String, a := 1.0) -> void:
	var r := Rect2(P(x, y), Vector2(w, h) * _s)
	if a >= 1.0 and r.size.x >= 1.0 and r.size.y >= 1.0:
		_fill_px(UI.rect_poly(r), _c(role))
	else:
		_pen.draw_rect(r, _c(role, a), true)


func rbox(x: float, y: float, w: float, h: float, rad: float, role: String) -> void:
	_fill_px(UI.rounded_rect_poly(Rect2(P(x, y), Vector2(w, h) * _s), rad * _s, 4), _c(role))


func line(x1: float, y1: float, x2: float, y2: float, w: float, role: String, a := 1.0) -> void:
	_pen.draw_line(P(x1, y1), P(x2, y2), _c(role, a), maxf(1.0, w * _s), true)


func pline(pts: Array, w: float, role: String, a := 1.0) -> void:
	_pen.draw_polyline(_pts(pts), _c(role, a), maxf(1.0, w * _s), true)


func glint(x: float, y: float, r: float) -> void:
	## A small four-point sparkle where light catches metal (owned only).
	if not owned or not _fine:
		return
	var c := P(x, y)
	var a := r * _s
	var b := a * 0.22
	_pen.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -a), c + Vector2(b, -b), c + Vector2(a, 0), c + Vector2(b, b), c + Vector2(0, a), c + Vector2(-b, b), c + Vector2(-a, 0), c + Vector2(-b, -b)]), Color(UI.TEXT.lightened(0.5), 0.9))


func shadow(x: float, y: float, rx: float, ry: float) -> void:
	var p := PackedVector2Array()
	for i in 28:
		var t := TAU * float(i) / 28.0
		p.append(P(x + cos(t) * rx, y + sin(t) * ry))
	_pen.draw_colored_polygon(p, Color(UI.INK, 0.42 if owned else 0.25))


# ---- the picture ---------------------------------------------------------

func _draw() -> void:
	_s = minf(size.x, size.y)
	if _s < 4.0:
		return
	_o = (size - Vector2(_s, _s)) * 0.5
	_fine = _s >= 40.0
	var k := clampi(idx if idx >= 0 else 5, 0, 5)
	_pen = Pen.new(self)   # one job for the graphics chip, not one a shape
	match col:
		"watches": _watch(k)
		"art": _painting(k)
		"cars": _car(k)
		"jets": _jet(k)
		"yachts": _yacht(k)
		"islands": _island(k)
		"relics": _relic(k)
	_pen.done()
	_pen = null


# ---- watches ---------------------------------------------------------------

func _watch(k: int) -> void:
	# Field, Pilot, Diver, Moonphase, Tourbillon, Red Sun No. 1.
	var gold_case := k == 3 or k == 5
	var case_r := "gold" if gold_case else "metal"
	var case_sh := "gold_sh" if gold_case else "metal_sh"
	var case_lt := "gold_lt" if gold_case else "metal_lt"
	var bracelet := k == 2 or k == 4
	shadow(0.5, 0.95, 0.2, 0.03)
	# Strap or bracelet, top and bottom, narrowing away from the case.
	for top in [true, false]:
		var y0 := 0.02 if top else 0.72
		var y1 := 0.28 if top else 0.98
		# Strap width follows the case: broad on the pilot, slim on the moonphase.
		var sw: float = [0.15, 0.18, 0.15, 0.11, 0.15, 0.14][k]
		var wide0 := sw if top else sw + 0.02
		var wide1 := sw + 0.02 if top else sw
		if bracelet:
			fill([[0.5 - wide0, y0], [0.5 + wide0, y0], [0.5 + wide1, y1], [0.5 - wide1, y1]], "metal_sh")
			var n := 4
			for i in n:
				var yy := lerpf(y0, y1, (float(i) + 0.12) / float(n))
				var hh := (y1 - y0) / float(n) * 0.76
				box(0.5 - 0.15, yy, 0.3, hh, "metal")
				box(0.5 - 0.05, yy, 0.1, hh, "metal_lt" if _fine else "metal")
		else:
			fill([[0.5 - wide0, y0], [0.5 + wide0, y0], [0.5 + wide1, y1], [0.5 - wide1, y1]], "strap")
			box(0.5 - wide0 + 0.015, y0, 0.03, y1 - y0, "strap_lt")
			if _fine:
				for i in 5:
					var yy := lerpf(y0 + 0.02, y1 - 0.04, float(i) / 4.0)
					box(0.37, yy, 0.012, 0.025, "strap_lt")
					box(0.618, yy, 0.012, 0.025, "strap_lt")
				if not top:
					box(0.43, 0.86, 0.14, 0.025, "dark")   # the strap's holes
					for hx in [0.45, 0.5, 0.55]:
						circ(hx, 0.92, 0.012, "dark")
	# Lugs.
	for lx in [0.33, 0.6]:
		box(lx, 0.22, 0.07, 0.1, case_sh)
		box(lx, 0.68, 0.07, 0.1, case_sh)
	# The case: a shaded rim, then the lit face of the metal.
	var cx := 0.5
	var cy := 0.5
	var r: float = [0.28, 0.34, 0.31, 0.25, 0.3, 0.3][k]   # case size: each its own
	if k == 4:
		rbox(cx - r, cy - r, r * 2.0, r * 2.0, 0.1, case_sh)
		rbox(cx - r + 0.012, cy - r, r * 2.0 - 0.03, r * 2.0 - 0.025, 0.1, case_r)
	else:
		circ(cx + 0.008, cy + 0.01, r, case_sh)
		circ(cx - 0.004, cy - 0.006, r - 0.012, case_r)
	# Crown on the right (a big onion crown on the pilot's watch).
	var cw := 0.07 if k == 1 else 0.05
	box(cx + r - 0.01, cy - cw * 0.6, cw, cw * 1.2, case_sh)
	if _fine:
		for i in 3:
			box(cx + r + 0.005, cy - cw * 0.5 + float(i) * cw * 0.4, cw - 0.02, 0.01, case_lt)
	# Bezel.
	var dial_r := r * 0.8
	if k == 2:
		# Diver: a gold timing bezel with marks, a lume pip at twelve.
		circ(cx, cy, r * 0.93, "gold_sh")
		circ(cx, cy, r * 0.9, "gold")
		if _fine:
			for m in 12:
				var a := TAU * float(m) / 12.0 - PI / 2.0
				var d := Vector2(cos(a), sin(a))
				line(cx + d.x * r * 0.8, cy + d.y * r * 0.8, cx + d.x * r * 0.88, cy + d.y * r * 0.88, 0.014, "gold_sh")
		fill([[cx - 0.025, cy - r * 0.86], [cx + 0.025, cy - r * 0.86], [cx, cy - r * 0.76]], "dark")
		dial_r = r * 0.74
	elif k == 5:
		ring(cx, cy, r * 0.86, 0.02, "gold_lt")
	# The dial.
	# The field watch has a pale dial, so it reads apart from the rest at a glance.
	var dial := "white_sh" if k == 0 else "dark"
	if k == 4:
		rbox(cx - dial_r, cy - dial_r, dial_r * 2.0, dial_r * 2.0, 0.07, "dark")
	else:
		circ(cx, cy, dial_r, dial)
	if k == 5:
		# Red Sun No. 1: a red sun rising over a gold horizon at six.
		var sy := cy + dial_r * 0.38
		_pen.draw_circle(P(cx, sy), dial_r * 0.42 * _s, _c("red" if owned else "gold_sh"), true, -1.0, true)
		box(cx - dial_r * 0.5, sy, dial_r * 1.0, dial_r * 0.45, "dark")
		box(cx - dial_r * 0.5, sy, dial_r * 1.0, 0.014, "gold")
	# Hour marks: bold at 12, 3, 6, 9; fine ones between on big pictures.
	var mark := "dark" if k == 0 else ("gold_lt" if gold_case or k == 2 else "metal_lt")
	for m in 12:
		var a := TAU * float(m) / 12.0 - PI / 2.0
		var d := Vector2(cos(a), sin(a))
		var big := m % 3 == 0
		if not big and not _fine:
			continue
		var r0 := dial_r * (0.7 if big else 0.8)
		line(cx + d.x * r0, cy + d.y * r0, cx + d.x * dial_r * 0.92, cy + d.y * dial_r * 0.92, 0.035 if big else 0.015, mark)
	if k == 1:
		# Pilot: the triangle at twelve.
		fill([[cx - 0.04, cy - dial_r * 0.9], [cx + 0.04, cy - dial_r * 0.9], [cx, cy - dial_r * 0.62]], "metal_lt")
	if k == 3:
		# Moonphase: a window with a gold moon over a starry dark sky.
		var mx := cx
		var my := cy + dial_r * 0.42
		ell(mx, my, dial_r * 0.38, dial_r * 0.22, "glass")
		circ(mx + dial_r * 0.08, my - dial_r * 0.02, dial_r * 0.14, "gold")
		box(mx - dial_r * 0.4, my + dial_r * 0.04, dial_r * 0.8, dial_r * 0.2, "gold_sh")
	if k == 4:
		# Tourbillon: an open cage turning at six.
		var tx := cx
		var ty := cy + dial_r * 0.42
		circ(tx, ty, dial_r * 0.3, "glass")
		ring(tx, ty, dial_r * 0.3, 0.018, "gold")
		for m in 3:
			var a := TAU * float(m) / 3.0 + 0.4
			line(tx, ty, tx + cos(a) * dial_r * 0.28, ty + sin(a) * dial_r * 0.28, 0.016, "gold_lt")
		circ(tx, ty, dial_r * 0.07, "gold_lt")
	if k == 0 and _fine:
		# Field: a small seconds dial at six.
		ring(cx, cy + dial_r * 0.45, dial_r * 0.2, 0.012, "metal_sh")
	# Hands.
	var hand := "dark" if k == 0 else ("gold_lt" if gold_case else "metal_lt")
	var ah := TAU * float(k * 2 + 10) / 12.0 - PI / 2.0
	var am := TAU * float(k * 7 + 2) / 12.0 - PI / 2.0
	_hand(cx, cy, ah, dial_r * 0.5, 0.05, hand)
	_hand(cx, cy, am, dial_r * 0.78, 0.035, hand)
	if _fine:
		var asec := TAU * float(k * 3 + 7) / 12.0 - PI / 2.0
		line(cx - cos(asec) * dial_r * 0.2, cy - sin(asec) * dial_r * 0.2, cx + cos(asec) * dial_r * 0.85, cy + sin(asec) * dial_r * 0.85, 0.012, "gold")
	circ(cx, cy, 0.025, "gold")
	# Light across the glass.
	if owned:
		ring(cx, cy, dial_r * 0.86, 0.03, "white", PI * 1.1, PI * 1.42, 0.35)
	glint(cx - r * 0.62, cy - r * 0.62, 0.07)


func _hand(cx: float, cy: float, a: float, length: float, w: float, role: String) -> void:
	var d := Vector2(cos(a), sin(a))
	var n := Vector2(-d.y, d.x) * w * 0.5
	var tail := -d * length * 0.15
	fill([[cx + tail.x + n.x * 0.6, cy + tail.y + n.y * 0.6], [cx + n.x, cy + n.y], [cx + d.x * length, cy + d.y * length], [cx - n.x, cy - n.y], [cx + tail.x - n.x * 0.6, cy + tail.y - n.y * 0.6]], role)


# ---- paintings ---------------------------------------------------------------

func _painting(k: int) -> void:
	# A gilt frame with a bevel and a mount, then a small poster scene.
	shadow(0.5, 0.92, 0.42, 0.03)
	var fx := 0.04
	var fy := 0.1
	var fw := 0.92
	var fh := 0.76
	box(fx, fy, fw, fh, "gold_sh")
	box(fx, fy, fw - 0.015, fh - 0.015, "gold")
	if _fine:
		# Bevel: light top and left, a fine inner line, corner ornaments.
		box(fx, fy, fw, 0.018, "gold_lt")
		box(fx, fy, 0.018, fh, "gold_lt")
		var b := 0.045
		box(fx + b, fy + b, fw - b * 2.0, fh - b * 2.0, "gold_sh")
		for c in [[fx + 0.02, fy + 0.02], [fx + fw - 0.05, fy + 0.02], [fx + 0.02, fy + fh - 0.05], [fx + fw - 0.05, fy + fh - 0.05]]:
			box(c[0], c[1], 0.03, 0.03, "gold_lt")
	var inset := 0.075 if _fine else 0.06
	var cx0 := fx + inset
	var cy0 := fy + inset
	var cw := fw - inset * 2.0
	var ch := fh - inset * 2.0
	box(cx0, cy0, cw, ch, "sky")
	var X := func(t: float) -> float: return cx0 + cw * t
	var Y := func(t: float) -> float: return cy0 + ch * t
	match k:
		0:  # Harbour at Dusk: sky bands, a low sun, masts and a quay
			box(cx0, Y.call(0.0), cw, ch * 0.25, "sky2")
			circ(X.call(0.66), Y.call(0.55), ch * 0.2, "gold_lt")
			box(cx0, Y.call(0.62), cw, ch * 0.38, "sea")
			for i in 4:
				var hw := 0.16 - 0.03 * float(i)
				box(X.call(0.66 - hw), Y.call(0.67 + 0.08 * float(i)), cw * hw * 2.0, ch * 0.025, "gold")
			for bx in [0.18, 0.34]:
				fill([[X.call(bx - 0.09), Y.call(0.6)], [X.call(bx + 0.09), Y.call(0.6)], [X.call(bx + 0.06), Y.call(0.68)], [X.call(bx - 0.06), Y.call(0.68)]], "dark")
				line(X.call(bx), Y.call(0.2), X.call(bx), Y.call(0.6), 0.012, "dark")
			box(X.call(0.78), Y.call(0.52), cw * 0.22, ch * 0.48, "dark")
		1:  # Two Cranes over the docks
			box(cx0, Y.call(0.5), cw, ch * 0.5, "sky2")
			circ(X.call(0.84), Y.call(0.52), ch * 0.14, "gold_lt")
			box(cx0, Y.call(0.8), cw, ch * 0.2, "dark")
			for c in [[0.28, 1.0], [0.7, -1.0]]:
				var x: float = c[0]
				var dir: float = c[1]
				box(X.call(x - 0.025), Y.call(0.18), cw * 0.05, ch * 0.62, "dark")
				box(X.call(x - 0.22 if dir > 0.0 else x - 0.1), Y.call(0.18), cw * 0.32, ch * 0.05, "dark")
				line(X.call(x), Y.call(0.1), X.call(x + 0.2 * dir), Y.call(0.2), 0.008, "dark")
				line(X.call(x + 0.18 * dir), Y.call(0.23), X.call(x + 0.18 * dir), Y.call(0.5), 0.006, "dark")
			fill([[X.call(0.1), Y.call(0.8)], [X.call(0.9), Y.call(0.8)], [X.call(0.82), Y.call(0.9)], [X.call(0.16), Y.call(0.9)]], "metal_sh")
		2:  # Ironmere Smoke: a works, chimneys and smoke
			box(cx0, Y.call(0.45), cw, ch * 0.55, "sky2")
			for i in 3:
				var sx := 0.22 + 0.22 * float(i)
				box(X.call(sx), Y.call(0.3 + 0.05 * float(i)), cw * 0.07, ch * 0.5, "dark")
				for p in 3:
					circ(X.call(sx + 0.035 + 0.06 * float(p)), Y.call(0.24 - 0.07 * float(p) + 0.05 * float(i)), ch * (0.07 + 0.025 * float(p)), "metal_sh", 0.85)
			var saw: Array = [[cx0, Y.call(1.0)], [cx0, Y.call(0.7)]]
			for t in 5:
				saw.append([X.call(0.2 * float(t) + 0.1), Y.call(0.58)])
				saw.append([X.call(0.2 * float(t) + 0.2), Y.call(0.7)])
			saw.append([cx0 + cw, Y.call(1.0)])
			fill(saw, "dark")
		3:  # The Long Quay: a pier to the horizon, lamps along it
			box(cx0, Y.call(0.2), cw, ch * 0.25, "sky2")
			box(cx0, Y.call(0.45), cw, ch * 0.55, "sea")
			box(cx0, Y.call(0.43), cw, ch * 0.03, "gold_lt")
			fill([[X.call(0.2), Y.call(1.0)], [X.call(0.47), Y.call(0.45)], [X.call(0.53), Y.call(0.45)], [X.call(0.8), Y.call(1.0)]], "dark")
			for i in 4:
				var t := float(i) / 4.0
				var py := lerpf(0.95, 0.5, t)
				var ph := lerpf(0.3, 0.06, t)
				for side in [-1.0, 1.0]:
					var px := 0.5 + float(side) * lerpf(0.28, 0.035, t)
					line(X.call(px), Y.call(py), X.call(px), Y.call(py - ph), 0.01, "dark")
					circ(X.call(px), Y.call(py - ph), ch * lerpf(0.03, 0.012, t), "gold")
		4:  # Red Sun Rising: the set's one red, bars of cloud across it
			box(cx0, Y.call(0.0), cw, ch * 0.3, "sky2")
			circ(X.call(0.5), Y.call(0.66), ch * 0.36, "red")
			for i in 3:
				box(X.call(0.1 + 0.06 * float(i)), Y.call(0.4 + 0.09 * float(i)), cw * (0.7 - 0.08 * float(i)), ch * 0.035, "sky")
			box(cx0, Y.call(0.72), cw, ch * 0.28, "dark")
			for i in 3:
				box(X.call(0.5 - 0.2 + 0.05 * float(i)), Y.call(0.78 + 0.07 * float(i)), cw * (0.4 - 0.1 * float(i)), ch * 0.025, "red_sh")
		_:  # Portrait in Teal: a sitter in three-quarter view
			box(cx0, cy0, cw * 0.55, ch, "sky2")
			fill([[X.call(0.14), Y.call(1.0)], [X.call(0.26), Y.call(0.7)], [X.call(0.5), Y.call(0.62)], [X.call(0.74), Y.call(0.7)], [X.call(0.86), Y.call(1.0)]], "dark")
			fill([[X.call(0.42), Y.call(0.66)], [X.call(0.5), Y.call(0.8)], [X.call(0.58), Y.call(0.66)]], "metal")
			box(X.call(0.45), Y.call(0.5), cw * 0.1, ch * 0.16, "metal_sh")
			ell(X.call(0.5), Y.call(0.38), cw * 0.13, ch * 0.2, "metal")
			ell(X.call(0.53), Y.call(0.4), cw * 0.08, ch * 0.15, "metal_lt")
			fill([[X.call(0.36), Y.call(0.42)], [X.call(0.37), Y.call(0.2)], [X.call(0.52), Y.call(0.14)], [X.call(0.65), Y.call(0.24)], [X.call(0.6), Y.call(0.3)], [X.call(0.44), Y.call(0.3)], [X.call(0.42), Y.call(0.5)]], "dark")
			ring(X.call(0.5), Y.call(0.66), cw * 0.09, 0.012, "gold", 0.2, PI - 0.2)
	# Inner shadow of the frame on the canvas.
	box(cx0, cy0, cw, 0.012, "dark", 0.55)
	box(cx0, cy0, 0.012, ch, "dark", 0.55)
	if _fine:
		box(0.46, fy + fh - 0.035, 0.08, 0.018, "gold_lt")   # the name plate


# ---- cars ------------------------------------------------------------------

func _car(k: int) -> void:
	# Side view: open roadster, fastback GT, notchback sport, roofless spyder,
	# long-bonnet coupe and a long limousine. One paint each.
	_paint = [UI.TEXT.lerp(UI.SUB, 0.1), UI.SUB.lerp(UI.HAZE, 0.2), UI.TEXT.lerp(UI.GOLD, 0.15), UI.HAZE.lerp(UI.SUB, 0.35), UI.SUB.lerp(UI.TEXT, 0.4), UI.GOLD][k]
	var roof: float = [0.46, 0.38, 0.39, 0.5, 0.37, 0.35][k]
	var rs: float = [0.4, 0.22, 0.32, 0.4, 0.42, 0.24][k]
	var re: float = [0.56, 0.55, 0.58, 0.56, 0.62, 0.68][k]
	var tail: float = [0.07, 0.05, 0.06, 0.06, 0.04, 0.02][k]
	var nose: float = [0.94, 0.95, 0.94, 0.95, 0.97, 0.98][k]
	var belt := 0.54
	var sill := 0.7
	var open := k == 0 or k == 3
	shadow(0.5, 0.8, 0.44, 0.035)
	# Body: a darker lower half, the paint above, a lit shoulder line.
	var body: Array
	if open:
		body = [[tail, sill], [tail, belt + 0.02], [tail + 0.04, belt - 0.01], [nose - 0.1, belt - 0.01], [nose, belt + 0.04], [nose + 0.01, sill - 0.02], [nose - 0.02, sill]]
	else:
		body = [[tail, sill], [tail, belt + 0.03], [rs - 0.07, belt], [rs, roof], [re, roof], [re + 0.11, belt], [nose - 0.04, belt + 0.02], [nose, belt + 0.05], [nose + 0.01, sill - 0.02], [nose - 0.02, sill]]
	fill(body, "paint_sh")
	var upper: Array = []
	for q in body:
		upper.append([q[0], minf(q[1], 0.615)])
	fill(upper, "paint")
	box(tail + 0.03, belt + 0.015, (nose - tail) * 0.75, 0.014, "paint_lt")
	if open and k == 3:
		# The Spyder: a racer. A low screen, a roll hoop, a long fairing
		# behind the driver and a white roundel on the door.
		fill([[re + 0.03, belt - 0.01], [re - 0.01, belt - 0.07], [re + 0.01, belt - 0.07], [re + 0.05, belt - 0.01]], "glass_lt")
		fill([[tail + 0.04, belt - 0.01], [rs - 0.06, belt - 0.09], [rs, belt - 0.1], [rs + 0.02, belt - 0.01]], "paint")
		ring(rs + 0.015, belt - 0.01, 0.05, 0.02, "metal_lt", PI, TAU)
		circ(0.5, belt + 0.06, 0.05, "white")
		circ(0.5, belt + 0.06, 0.03, "paint_sh")
	elif open:
		# Windscreen, a seat back and the driver's headrest.
		fill([[re + 0.02, belt - 0.01], [re - 0.04, belt - 0.15], [re - 0.025, belt - 0.15], [re + 0.04, belt - 0.01]], "glass_lt")
		rbox(rs - 0.03, belt - 0.11, 0.07, 0.1, 0.025, "dark")
		box(rs + 0.06, belt - 0.03, 0.12, 0.03, "dark")
	else:
		# Glasshouse with a pillar and a reflection.
		var g := [[rs + 0.025, roof + 0.03], [re - 0.01, roof + 0.03], [re + 0.075, belt - 0.005], [rs - 0.035, belt - 0.005]]
		fill(g, "glass")
		var mid := (rs + re) * 0.5 + 0.01
		line(mid, roof + 0.03, mid + 0.01, belt - 0.005, 0.02, "paint")
		if owned:
			fill([[rs + 0.06, roof + 0.03], [rs + 0.1, roof + 0.03], [rs + 0.05, belt - 0.005], [rs + 0.01, belt - 0.005]], "glass_lt")
	# Door line and handle, chrome bumpers, lamps.
	if _fine:
		line(0.48, belt + 0.01, 0.48, sill - 0.03, 0.008, "paint_sh")
		box(0.42, belt + 0.035, 0.04, 0.012, "metal_lt")
		box(nose - 0.06, sill - 0.035, 0.08, 0.018, "metal_lt")
		box(tail - 0.01, sill - 0.035, 0.07, 0.018, "metal_lt")
	box(tail + 0.035, 0.6, nose - tail - 0.07, 0.018, "gold")   # the gold pin stripe
	box(nose - 0.025, belt + 0.06, 0.03, 0.04, "white" if owned else "metal")
	box(tail - 0.005, belt + 0.06, 0.025, 0.035, "red" if owned else "metal_sh")
	if k == 5 and _fine:
		# The Lamplight: a long limousine, so a second side window and a mascot.
		line(re + 0.11, belt, re + 0.12, belt - 0.03, 0.01, "metal_lt")
	# Wheels: arch, tyre, gold rim and spokes, a hub.
	for wx in [0.24, 0.76]:
		circ(wx, sill, 0.12, "dark")
		circ(wx, sill, 0.105, "metal_dk")
		circ(wx, sill, 0.078, "gold" if k >= 4 else "metal")
		circ(wx, sill, 0.062, "metal_sh")
		if _fine:
			for sp in 8:
				var a := TAU * float(sp) / 8.0 + float(k) * 0.2
				line(wx, sill, wx + cos(a) * 0.065, sill + sin(a) * 0.065, 0.01, "metal_lt" if k < 4 else "gold_lt")
		circ(wx, sill, 0.022, "gold")
	glint(nose - 0.16, belt + 0.02, 0.05)


# ---- jets ------------------------------------------------------------------

func _jet(k: int) -> void:
	# From above, nose to the right. Each has its own build, so they read
	# apart even small: Tern 4 a straight-winged twin prop, Highline 7 a light
	# jet with a T-tail, Kestrel Lark with gold winglets, Meridian 9 a trijet,
	# Red Sun One long and sharp with a red sun on the tail, Long Range X a
	# wide four-engined airliner.
	var len: float = [0.62, 0.7, 0.74, 0.8, 0.86, 0.9][k]
	var sweep: float = [0.0, 0.1, 0.15, 0.17, 0.24, 0.2][k]
	var half: float = [0.045, 0.05, 0.055, 0.058, 0.055, 0.075][k]   # fuselage half-width
	var span: float = [0.42, 0.38, 0.39, 0.41, 0.42, 0.45][k]       # wing reach from the centre line
	var chord: float = [0.12, 0.15, 0.16, 0.17, 0.17, 0.2][k]
	var x0 := 0.5 - len * 0.5
	var x1 := 0.5 + len * 0.5
	var lead := 0.56 + 0.012 * float(k)   # the wing root's leading edge
	var wr := lead - chord                 # and its trailing edge
	var tipc := chord * (0.75 if k == 0 else 0.5)
	var tip := lead - sweep                # leading edge at the tip (swept back)
	# Wings: the near one lit, the far one in shade, a flap line.
	for side in [-1.0, 1.0]:
		var role := "metal" if side < 0.0 else "metal_sh"
		var yr: float = 0.5 + float(side) * half
		var yt: float = 0.5 + float(side) * span
		fill([[lead, yr], [tip, yt], [tip - tipc, yt], [wr, yr]], role)
		if _fine:
			line(wr + chord * 0.3, yr + float(side) * 0.02, tip - tipc * 0.75, yt - float(side) * 0.03, 0.008, "metal_sh" if side < 0.0 else "metal_dk")
		if k == 2:
			# Winglets: gold, turned up at the tips.
			box(tip - tipc - 0.01, yt - (0.03 if side < 0.0 else 0.0), tipc + 0.02, 0.03, "gold" if side < 0.0 else "gold_sh")
		elif k >= 3:
			box(tip - tipc, yt - (0.018 if side < 0.0 else 0.0), tipc, 0.018, "gold" if side < 0.0 else "gold_sh")
	# Engines on the wings: two propellers on the Tern, four pods on the Long Range.
	if k == 0:
		for side in [-1.0, 1.0]:
			var ey: float = 0.5 + float(side) * 0.17
			var nx := lead - sweep * 0.4
			rbox(nx - 0.14, ey - 0.03, 0.2, 0.06, 0.025, "metal_sh" if side > 0.0 else "metal")
			circ(nx + 0.07, ey, 0.065, "dark", 0.3)
			line(nx + 0.07, ey - 0.075, nx + 0.07, ey + 0.075, 0.016, "dark")
			circ(nx + 0.065, ey, 0.02, "gold")
	elif k == 5:
		for side in [-1.0, 1.0]:
			for j in 2:
				var t := 0.4 + 0.35 * float(j)
				var ey: float = 0.5 + float(side) * lerpf(half, span, t)
				var ex: float = lead - sweep * t - 0.06
				rbox(ex, ey - 0.028, 0.14, 0.056, 0.026, "metal_sh")
				box(ex + 0.12, ey - 0.018, 0.02, 0.036, "dark")
	# Tail planes (a T-tail on the Highline sits right at the back, with a cap).
	var tp: float = [0.17, 0.15, 0.19, 0.2, 0.2, 0.24][k]
	var tx := x0 + (0.0 if k == 1 else 0.03)
	fill([[tx + 0.03, 0.5 - half], [tx - 0.02, 0.5 - tp], [tx + 0.06, 0.5 - tp], [tx + 0.13, 0.5 - half]], "metal")
	fill([[tx + 0.03, 0.5 + half], [tx - 0.02, 0.5 + tp], [tx + 0.06, 0.5 + tp], [tx + 0.13, 0.5 + half]], "metal_sh")
	# Fuselage: shaded lower half, lit spine.
	var nose := 0.06 + half * 0.6
	fill([[x0, 0.5], [x0 + 0.06, 0.5 - half], [x1 - nose, 0.5 - half], [x1 - 0.015, 0.5 - half * 0.45], [x1, 0.5], [x1 - 0.015, 0.5 + half * 0.45], [x1 - nose, 0.5 + half], [x0 + 0.06, 0.5 + half]], "metal_sh")
	fill([[x0, 0.5], [x0 + 0.06, 0.5 - half], [x1 - nose, 0.5 - half], [x1 - 0.015, 0.5 - half * 0.45], [x1, 0.5]], "metal")
	box(x0 + 0.08, 0.5 - half * 0.75, len - 0.2, 0.012, "metal_lt")
	if k == 1:
		rbox(x0 - 0.01, 0.47, 0.08, 0.06, 0.02, "dark")   # the T-tail's cap, seen from above
	# Engines at the tail (not on the prop or the four-engined one).
	if k >= 1 and k <= 4:
		for side in [-1.0, 1.0]:
			var ey: float = 0.5 + float(side) * (half + 0.03) - 0.025
			rbox(x0 + 0.1, ey, 0.14, 0.05, 0.022, "metal_sh")
			box(x0 + 0.1, ey + 0.012, 0.02, 0.026, "dark")
		if k == 3:
			rbox(x0 + 0.04, 0.475, 0.12, 0.05, 0.022, "metal_lt")   # the third engine on the spine
			box(x0 + 0.04, 0.487, 0.02, 0.026, "dark")
	# Livery: a gold cheat line (red on Red Sun One), windows, cockpit glass.
	box(x0 + 0.1, 0.5 - 0.011, len - 0.22, 0.022, "red_sh" if k == 4 else "gold")
	if _fine:
		var wn := 4 + k
		for i in wn:
			circ(x0 + 0.22 + float(i) * (len - 0.4) / float(wn), 0.5 - half * 0.5, 0.009, "dark")
	fill([[x1 - nose - 0.04, 0.5 - half * 0.7], [x1 - 0.04, 0.5 - half * 0.45], [x1 - 0.025, 0.5], [x1 - 0.04, 0.5 + half * 0.45], [x1 - nose - 0.04, 0.5 + half * 0.7]], "glass")
	if k == 4:
		circ(x0 + 0.05, 0.5, 0.035, "red")   # Red Sun One: the sun on the tail
	glint(x1 - 0.15, 0.5 - half, 0.05)


# ---- yachts ----------------------------------------------------------------

func _yacht(k: int) -> void:
	# Sailing yachts first, then motor yachts with more decks as they grow.
	var wl := 0.72   # the waterline
	# Sea: a calm strip with the hull's reflection and a wake.
	ell(0.5, wl + 0.05, 0.5, 0.09, "sea")
	if _fine:
		for i in 4:
			box(0.12 + 0.2 * float(i), wl + 0.07 + 0.035 * float(i % 2), 0.1, 0.012, "sea_lt")
	# Hull: bow on the right, a shaded lower hull, a gold boot stripe.
	# Black Tern and the Lantern have dark hulls; the rest are white.
	var dark_hull := k == 1 or k == 3
	var hull := [[0.06, wl - 0.13], [0.97, wl - 0.15], [0.86, wl + 0.02], [0.14, wl + 0.02]]
	fill(hull, "strap" if dark_hull else "white_sh")
	fill([[0.06, wl - 0.13], [0.97, wl - 0.15], [0.93, wl - 0.07], [0.1, wl - 0.06]], "strap_lt" if dark_hull else "white")
	fill([[0.12, wl - 0.015], [0.88, wl - 0.015], [0.86, wl + 0.02], [0.14, wl + 0.02]], "dark")
	box(0.1, wl - 0.045, 0.8, 0.02, "gold")
	if k == 5 and owned:
		circ(0.82, wl - 0.09, 0.025, "red")   # the Red Sun's badge on the bow
	var decks: int = [0, 0, 1, 2, 2, 3][k]
	if k <= 1:
		# Mast, a big mainsail and a jib, a boom; a small cabin top.
		var mx := 0.48
		var top := 0.06 if k == 1 else 0.1
		rbox(0.3, wl - 0.2, 0.28, 0.07, 0.02, "white_sh")
		box(0.34, wl - 0.18, 0.18, 0.025, "dark")
		line(mx, top, mx, wl - 0.18, 0.018, "metal_sh")
		fill([[mx - 0.02, top + 0.04], [mx - 0.02, wl - 0.22], [0.12, wl - 0.22]], "white")
		fill([[mx - 0.02, top + 0.04], [mx - 0.02, wl - 0.22], [0.3, wl - 0.22]], "white_sh")
		fill([[mx + 0.02, top + 0.05], [0.9, wl - 0.17], [mx + 0.02, wl - 0.2]], "white")
		line(0.12, wl - 0.21, mx, wl - 0.21, 0.014, "metal_sh")
		if _fine:
			for i in 3:
				line(mx - 0.02, lerpf(top + 0.15, wl - 0.25, float(i) / 3.0), lerpf(0.4, 0.2, float(i) / 3.0), lerpf(top + 0.17, wl - 0.24, float(i) / 3.0), 0.006, "white_sh")
		if k == 1:
			box(mx - 0.01, top - 0.02, 0.04, 0.025, "gold")   # a pennant
	elif k == 4:
		# Harbour Light: a low, fast sports yacht, one long raked cabin.
		fill([[0.16, wl - 0.13], [0.74, wl - 0.14], [0.6, wl - 0.25], [0.3, wl - 0.25], [0.22, wl - 0.2]], "white")
		fill([[0.2, wl - 0.135], [0.74, wl - 0.14], [0.7, wl - 0.16], [0.2, wl - 0.155]], "white_sh")
		fill([[0.26, wl - 0.17], [0.66, wl - 0.17], [0.58, wl - 0.225], [0.31, wl - 0.225]], "glass")
		if owned and _fine:
			box(0.33, wl - 0.215, 0.18, 0.01, "glass_lt")
		# A swept radar arch and a gold pennant.
		pline([[0.38, wl - 0.25], [0.42, wl - 0.33], [0.5, wl - 0.33], [0.52, wl - 0.25]], 0.018, "metal_sh")
		fill([[0.1, wl - 0.24], [0.04, wl - 0.22], [0.1, wl - 0.2]], "gold")
		line(0.1, wl - 0.13, 0.1, wl - 0.24, 0.01, "metal_sh")
	else:
		for d in decks:
			var w := 0.6 - 0.13 * float(d)
			var x0 := 0.42 - w * 0.5
			var y1 := wl - 0.13 - 0.1 * float(d)
			var y0 := y1 - 0.1
			fill([[x0, y1], [x0 + w + 0.08, y1], [x0 + w, y0], [x0 + 0.05, y0]], "white")
			box(x0, y1 - 0.012, w + 0.07, 0.012, "white_sh")
			# A dark glazing band with a lit edge.
			fill([[x0 + 0.05, y1 - 0.025], [x0 + w + 0.03, y1 - 0.025], [x0 + w - 0.01, y0 + 0.025], [x0 + 0.07, y0 + 0.025]], "glass")
			if owned and _fine:
				box(x0 + 0.08, y0 + 0.03, (w - 0.1) * 0.5, 0.01, "glass_lt")
		# Radar mast and a flag.
		var ty := wl - 0.23 - 0.1 * float(decks - 1)
		line(0.4, ty, 0.42, ty - 0.12, 0.016, "metal_sh")
		box(0.36, ty - 0.1, 0.1, 0.014, "metal")
		circ(0.42, ty - 0.13, 0.028 if k == 3 else 0.02, "gold" if k == 3 else "metal")   # the Lantern's lamp
		line(0.1, wl - 0.13, 0.08, wl - 0.24, 0.01, "metal_sh")
		fill([[0.08, wl - 0.24], [0.02, wl - 0.22], [0.08, wl - 0.2]], "gold")
	# Reflection under the hull.
	box(0.16, wl + 0.035, 0.68, 0.018, "white_sh", 0.35)
	glint(0.78, wl - 0.12, 0.05)


# ---- islands ---------------------------------------------------------------

func _island(k: int) -> void:
	# A small round world: sky, sea, an island with its own shape and story.
	var cx := 0.5
	var cy := 0.5
	var r := 0.47
	# The disc: sky above, sea below.
	_pen.draw_circle(P(cx, cy), r * _s, _c("sky"), true, -1.0, true)
	var horizon := 0.6
	var sea := PackedVector2Array()
	var ang := asin((horizon - cy) / r)
	for i in 33:
		var a := lerpf(ang, PI - ang, float(i) / 32.0)
		sea.append(P(cx + cos(a) * r, cy + sin(a) * r))
	_fill_px(sea, _c("sea"))
	if k != 4:
		circ(0.7 if k % 2 == 0 else 0.3, 0.3, 0.09, "gold_lt" if owned else "sky2")
	var wid := 0.5 + 0.06 * float(k % 3)
	var hgt := 0.16 + 0.03 * float(k % 2)
	var left := 0.5 - wid * 0.5
	var right := 0.5 + wid * 0.5
	# Sand rim, the island in two tones (sunlit left), rocks.
	ell(0.5, horizon + 0.01, wid * 0.52, 0.04, "sand")
	if k == 0:
		# Gull Rock: a bare stack and gulls.
		fill([[left + 0.08, horizon], [left + 0.14, horizon - 0.24], [0.48, horizon - 0.3], [0.58, horizon - 0.2], [right - 0.06, horizon]], "stone")
		fill([[0.48, horizon - 0.3], [0.58, horizon - 0.2], [right - 0.06, horizon], [0.5, horizon]], "stone_sh")
		for g in [[0.3, 0.22], [0.42, 0.16], [0.62, 0.24]]:
			pline([[g[0] - 0.035, g[1] - 0.012], [g[0], g[1]], [g[0] + 0.035, g[1] - 0.012]], 0.012, "white")
	else:
		fill([[left, horizon], [left + wid * 0.25, horizon - hgt], [right - wid * 0.25, horizon - hgt * 1.1], [right, horizon]], "leaf")
		fill([[0.5, horizon - hgt * 1.05], [right - wid * 0.25, horizon - hgt * 1.1], [right, horizon], [0.55, horizon]], "leaf_sh")
	# Palms with curved fronds.
	var palms: Array = [[], [[0.4, 1.0]], [[0.34, 1.0], [0.46, 0.8]], [[0.3, 0.9]], [[0.3, 0.9], [0.68, 0.75]], [[0.28, 0.9], [0.72, 0.8]]][k]
	for pm in palms:
		_palm(pm[0], horizon - hgt * 0.9, float(pm[1]))
	match k:
		2:  # Ash Key: a jetty out to sea
			box(0.62, horizon + 0.02, 0.24, 0.025, "bronze")
			for px in [0.66, 0.74, 0.82]:
				box(px, horizon + 0.02, 0.012, 0.06, "bronze_sh")
		3:  # Lantern Isle: a lighthouse with a gold lamp and its beam
			box(0.56, horizon - hgt - 0.24, 0.07, 0.26, "white")
			box(0.6, horizon - hgt - 0.24, 0.03, 0.26, "white_sh")
			for b in 2:
				box(0.56, horizon - hgt - 0.17 + 0.09 * float(b), 0.07, 0.025, "white_sh")
			box(0.55, horizon - hgt - 0.29, 0.09, 0.05, "dark")
			circ(0.595, horizon - hgt - 0.265, 0.02, "gold")
			if owned:
				fill([[0.6, horizon - hgt - 0.265], [0.86, horizon - hgt - 0.32], [0.86, horizon - hgt - 0.22]], "gold_lt" if _fine else "gold")
		4:  # Sunken Garden: round trees and a glasshouse
			for t in [[0.38, 0.06], [0.48, 0.08], [0.6, 0.05]]:
				circ(t[0], horizon - hgt - t[1] * 0.5, t[1], "leaf")
				circ(t[0] + t[1] * 0.3, horizon - hgt - t[1] * 0.35, t[1] * 0.6, "leaf_sh")
			fill([[0.55, horizon - hgt + 0.02], [0.55, horizon - hgt - 0.04], [0.62, horizon - hgt - 0.09], [0.69, horizon - hgt - 0.04], [0.69, horizon - hgt + 0.02]], "glass_lt")
			circ(0.5, 0.26, 0.09, "gold_lt" if owned else "sky2")
		5:  # Crown Isle: a palace with a gold dome
			box(0.4, horizon - hgt - 0.1, 0.24, 0.12, "white")
			box(0.52, horizon - hgt - 0.1, 0.12, 0.12, "white_sh")
			_pen.draw_circle(P(0.52, horizon - hgt - 0.1), 0.07 * _s, _c("gold"), true, -1.0, true)
			box(0.44, horizon - hgt - 0.1, 0.16, 0.05, "white")
			line(0.52, horizon - hgt - 0.17, 0.52, horizon - hgt - 0.22, 0.012, "gold")
			for wx in [0.43, 0.48, 0.55, 0.6]:
				box(wx, horizon - hgt - 0.04, 0.025, 0.035, "gold_sh" if owned else "dark")
	if k == 1 or k == 3:
		# A villa with lit windows.
		var vx := 0.62 if k == 1 else 0.36
		box(vx, horizon - hgt - 0.05, 0.12, 0.07, "white")
		box(vx - 0.01, horizon - hgt - 0.06, 0.14, 0.015, "gold")
		box(vx + 0.02, horizon - hgt - 0.03, 0.03, 0.03, "gold_sh" if owned else "dark")
		box(vx + 0.07, horizon - hgt - 0.03, 0.03, 0.03, "gold_sh" if owned else "dark")
	# Glints on the sea and a rim round the disc.
	if _fine:
		for g2 in 4:
			box(0.16 + g2 * 0.18, 0.78 + (g2 % 2) * 0.07, 0.08, 0.012, "sea_lt")
	ring(cx, cy, r, 0.02, "gold" if owned else "metal_sh")


func _palm(x: float, base: float, h: float) -> void:
	var top := Vector2(x + 0.05 * h, base - 0.26 * h)
	pline([[x, base], [x + 0.03 * h, base - 0.13 * h], [top.x, top.y]], 0.028, "bronze_sh")
	for f in 5:
		var a := -PI + PI * float(f) / 4.0
		var tip := top + Vector2(cos(a) * 0.13, sin(a) * 0.05 + 0.06) * h
		var mid := top + Vector2(cos(a) * 0.07, -0.03 * h)
		fill([[top.x, top.y], [mid.x, mid.y - 0.015], [tip.x, tip.y], [mid.x, mid.y + 0.012]], "leaf" if f < 3 else "leaf_sh")


# ---- relics ----------------------------------------------------------------

func _relic(k: int) -> void:
	# Six finds from the old coast, in old gold and bronze.
	shadow(0.5, 0.92, 0.32, 0.035)
	match k:
		0:  # Iron Compass: a heavy ring, a compass rose and a needle
			circ(0.51, 0.52, 0.38, "bronze_sh")
			circ(0.5, 0.5, 0.37, "bronze")
			box(0.46, 0.08, 0.08, 0.06, "bronze_sh")
			circ(0.5, 0.08, 0.04, "bronze")
			circ(0.5, 0.5, 0.3, "dark")
			if _fine:
				for m in 16:
					var a := TAU * float(m) / 16.0
					var big := m % 4 == 0
					line(0.5 + cos(a) * 0.24, 0.5 + sin(a) * 0.24, 0.5 + cos(a) * 0.29, 0.5 + sin(a) * 0.29, 0.016 if big else 0.008, "bronze_lt")
			fill([[0.5, 0.3], [0.53, 0.47], [0.7, 0.5], [0.53, 0.53], [0.5, 0.7], [0.47, 0.53], [0.3, 0.5], [0.47, 0.47]], "bronze_sh")
			fill([[0.5, 0.2], [0.55, 0.5], [0.45, 0.5]], "gold")
			fill([[0.5, 0.8], [0.55, 0.5], [0.45, 0.5]], "metal")
			circ(0.5, 0.5, 0.035, "gold")
		1:  # Salt Crown: a band set with stones, five points tipped with pearls
			# The back of the crown shows between the points, a step darker.
			fill([[0.16, 0.66], [0.2, 0.42], [0.3, 0.5], [0.5, 0.36], [0.7, 0.5], [0.8, 0.42], [0.84, 0.66]], "gold_sh")
			fill([[0.12, 0.7], [0.1, 0.32], [0.28, 0.54], [0.38, 0.24], [0.5, 0.5], [0.62, 0.24], [0.72, 0.54], [0.9, 0.32], [0.88, 0.7]], "gold")
			if _fine:
				# Light down the left edge of each point.
				for p2 in [[0.1, 0.32, 0.12, 0.6], [0.38, 0.24, 0.35, 0.44], [0.62, 0.24, 0.59, 0.44]]:
					line(p2[0] + 0.012, p2[1] + 0.03, p2[2] + 0.012, p2[3], 0.014, "gold_lt")
			rbox(0.08, 0.62, 0.84, 0.14, 0.02, "gold_sh")
			rbox(0.08, 0.6, 0.84, 0.13, 0.02, "gold")
			box(0.1, 0.605, 0.8, 0.02, "gold_lt")
			for p in [[0.1, 0.3], [0.38, 0.22], [0.62, 0.22], [0.9, 0.3]]:
				circ(p[0], p[1], 0.04, "white")
			circ(0.5, 0.47, 0.034, "white")
			for x in [0.26, 0.5, 0.74]:
				circ(x, 0.665, 0.042, "glass")
				circ(x - 0.01, 0.655, 0.016, "glass_lt")
		2:  # Tern Idol: a carved standing bird on a plinth
			box(0.3, 0.8, 0.4, 0.1, "stone_sh")
			box(0.3, 0.8, 0.4, 0.025, "stone")
			fill([[0.4, 0.8], [0.38, 0.5], [0.34, 0.34], [0.44, 0.16], [0.56, 0.16], [0.64, 0.3], [0.6, 0.5], [0.6, 0.8]], "bronze")
			fill([[0.5, 0.16], [0.56, 0.16], [0.64, 0.3], [0.6, 0.5], [0.6, 0.8], [0.52, 0.8]], "bronze_sh")
			fill([[0.62, 0.24], [0.88, 0.2], [0.64, 0.32]], "gold")
			fill([[0.38, 0.42], [0.26, 0.62], [0.44, 0.6]], "bronze_sh")
			circ(0.53, 0.25, 0.03, "dark")
			if _fine:
				for i in 3:
					line(0.43, 0.56 + 0.06 * float(i), 0.57, 0.53 + 0.06 * float(i), 0.012, "bronze_lt")
		3:  # Sun Lens: a brass ring of glass on a stand, catching a red sun
			line(0.5, 0.62, 0.5, 0.86, 0.05, "bronze_sh")
			fill([[0.3, 0.9], [0.7, 0.9], [0.62, 0.82], [0.38, 0.82]], "bronze")
			circ(0.51, 0.42, 0.34, "bronze_sh")
			circ(0.5, 0.41, 0.33, "bronze")
			circ(0.5, 0.41, 0.26, "glass")
			circ(0.56, 0.47, 0.11, "red" if owned else "sky2")
			if owned:
				ring(0.5, 0.41, 0.2, 0.03, "white", PI * 1.05, PI * 1.45, 0.45)
			for a in [0.0, PI * 0.5, PI, PI * 1.5]:
				circ(0.5 + cos(a) * 0.3, 0.41 + sin(a) * 0.3, 0.018, "gold_lt")
		4:  # Drowned Bell: green-gold bronze, weed on the rim
			box(0.47, 0.08, 0.06, 0.08, "bronze_sh")
			fill([[0.26, 0.74], [0.3, 0.44], [0.38, 0.22], [0.5, 0.15], [0.62, 0.22], [0.7, 0.44], [0.74, 0.74]], "bronze")
			fill([[0.5, 0.15], [0.62, 0.22], [0.7, 0.44], [0.74, 0.74], [0.56, 0.74], [0.56, 0.2]], "bronze_sh")
			box(0.2, 0.72, 0.6, 0.08, "bronze")
			box(0.2, 0.72, 0.6, 0.02, "bronze_lt")
			circ(0.5, 0.86, 0.05, "bronze_sh")
			if _fine:
				for b in 2:
					box(0.31, 0.42 + 0.08 * float(b), 0.38, 0.015, "bronze_lt")
				pline([[0.4, 0.3], [0.43, 0.4], [0.41, 0.48]], 0.01, "dark")
			# Weed draped over the lip and a few barnacles: it lay on the sea bed.
			for x in [0.27, 0.4, 0.63]:
				pline([[x, 0.71], [x + 0.025, 0.76], [x + 0.005, 0.81]], 0.022, "leaf")
			for b2 in [[0.34, 0.6], [0.62, 0.5], [0.66, 0.64]]:
				circ(b2[0], b2[1], 0.016, "stone")
		_:  # First Ingot: a gold bar in three faces with a stamp
			fill([[0.12, 0.76], [0.24, 0.44], [0.8, 0.44], [0.9, 0.76]], "gold")
			fill([[0.8, 0.44], [0.9, 0.76], [0.92, 0.72], [0.84, 0.42]], "gold_sh")
			fill([[0.24, 0.44], [0.3, 0.32], [0.86, 0.32], [0.8, 0.44]], "gold_lt")
			fill([[0.8, 0.44], [0.86, 0.32], [0.92, 0.72], [0.9, 0.76]], "gold_sh")
			rbox(0.38, 0.52, 0.28, 0.14, 0.02, "gold_sh")
			circ(0.52, 0.59, 0.045, "gold_lt")
			if _fine:
				box(0.42, 0.68, 0.2, 0.012, "gold_sh")
	glint(0.33, 0.32, 0.06)
