class_name Pen
extends RefCounted
## Draws a still picture's shapes in one go (speed round 2). The engine sends
## the graphics chip one job for every circle, polygon and smooth polyline; a
## picture of 200 shapes is 200 jobs, each frame it moves. A Pen takes the same
## calls, works out the same triangles as Godot 4.4.1 and sends them as one.
##   var p := Pen.new(self)
##   p.draw_circle(...); p.draw_polyline(...)   # as on a CanvasItem
##   p.done()
## Working the triangles out here is slower than in the engine, so it is for
## pictures drawn once and shown many times, never for one that redraws every
## frame. Same picture, pixel for pixel: pen_test. The small shared pictures
## (SunMark.paint, CasinoGame.draw_ball, ...) take a CanvasItem or a Pen.

const FEATHER := 1.25   # the engine's soft edge (FEATHER_SIZE)
const CIRCLE_N := 64

var ci: CanvasItem
var _v := PackedVector2Array()
var _c := PackedColorArray()
var _i := PackedInt32Array()   # three a triangle, into _v
var _xf := Transform2D.IDENTITY
var _from := 0   # the first point the transform has not moved yet
var looks := {}   # stamp()'s shapes (one dictionary can serve several Pens)
static var _rim := PackedVector2Array()    # a circle of radius 1


func _init(item: CanvasItem) -> void:
	ci = item


func done() -> void:
	## Sends what is waiting. Call it before drawing on the item itself (text,
	## pictures), so the order holds, and at the end.
	_turn()
	if _i.is_empty():
		return
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), _i, _v, _c)
	_v = PackedVector2Array()
	_c = PackedColorArray()
	_i = PackedInt32Array()
	_from = 0


func stamp(key, at: Vector2, make: Callable) -> void:
	## A shape drawn many times: `make` gets a Pen once a key, to draw it round
	## (0, 0); every call puts it at `at`.
	var look: Pen = looks.get(key)
	if look == null:
		look = Pen.new(ci)
		make.call(look)
		look._turn()
		looks[key] = look
	var base := _v.size()
	_v.append_array(Transform2D(0.0, at) * look._v)
	_c.append_array(look._c)
	var n := _i.size()
	_i.append_array(look._i)
	for k in range(n, _i.size()):
		_i[k] += base


func draw_set_transform(at: Vector2, rot := 0.0, by := Vector2.ONE) -> void:
	## Moves what is drawn from here on, as on the item.
	_turn()
	_xf = Transform2D(rot, by, 0.0, at)


func _turn() -> void:
	## Puts the points added since the last one through the set transform.
	if _xf != Transform2D.IDENTITY and _from < _v.size():
		var rest := _xf * _v.slice(_from)
		_v.resize(_from)
		_v.append_array(rest)
	_from = _v.size()


func draw_string(f: Font, at: Vector2, text: String, al := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, fs := 16, col := Color.WHITE) -> void:
	## Text goes on the item itself, over what was drawn so far.
	done()
	if _xf != Transform2D.IDENTITY:
		ci.draw_set_transform_matrix(_xf)
	ci.draw_string(f, at, text, al, width, fs, col)
	if _xf != Transform2D.IDENTITY:
		ci.draw_set_transform_matrix(Transform2D.IDENTITY)


func draw_string_outline(f: Font, at: Vector2, text: String, al := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, fs := 16, thick := 1, col := Color.WHITE) -> void:
	done()
	if _xf != Transform2D.IDENTITY:
		ci.draw_set_transform_matrix(_xf)
	ci.draw_string_outline(f, at, text, al, width, fs, thick, col)
	if _xf != Transform2D.IDENTITY:
		ci.draw_set_transform_matrix(Transform2D.IDENTITY)


func tri(pts: PackedVector2Array, col: Color) -> void:
	## A piece a clip made, as Art.tri: a sliver is skipped, a crossed one untangled.
	if pts.size() >= 3 and not Geometry2D.triangulate_polygon(pts).is_empty():
		draw_colored_polygon(pts, col)
		return
	done()
	Art.tri(ci, pts, col)


func draw_polygon(pts: PackedVector2Array, cols: PackedColorArray) -> void:
	if cols.size() == 1:
		draw_colored_polygon(pts, cols[0])
		return
	_c.append_array(cols)
	_shape(pts)


func _shape(pts: PackedVector2Array) -> void:
	_join(pts, Geometry2D.triangulate_polygon(pts))


func _join(pts: PackedVector2Array, ind: PackedInt32Array) -> void:
	var base := _v.size()
	_v.append_array(pts)
	var k := _i.size()
	_i.append_array(ind)
	for i in range(k, _i.size()):
		_i[i] += base


func shape(pts: PackedVector2Array, ind: PackedInt32Array, col: Color) -> void:
	## A polygon already cut into triangles.
	_join(pts, ind)
	_fill(col)


func disc(at: Vector2, r: float, n: int, col: Color) -> void:
	## A filled circle of n sides (Art.disc: small ones need few).
	var base := _v.size()
	for i in n:
		var a := TAU * float(i) / float(n)
		_v.append(at + Vector2(cos(a), sin(a)) * r)
	_fill(col)
	_fan(base, n)


func _fill(col: Color) -> void:
	## Colours for the points added since the last one.
	var more := PackedColorArray()
	more.resize(_v.size() - _c.size())
	more.fill(col)
	_c.append_array(more)


func _fan(base: int, n: int) -> void:
	## Triangles from point `base` round the next n - 1.
	var k := _i.size()
	_i.resize(k + (n - 2) * 3)
	for i in range(base + 1, base + n - 1):
		_i[k] = base
		_i[k + 1] = i
		_i[k + 2] = i + 1
		k += 3


func draw_circle(at: Vector2, r: float, col: Color, _filled := true, _w := -1.0, aa := false) -> void:
	if _rim.is_empty():
		var p := PackedVector2Array()
		for i in CIRCLE_N:
			var a := float(i) * (TAU / CIRCLE_N)
			p.append(Vector2(cos(a), sin(a)))
		_rim = p
	var base := _v.size()
	_v.append_array(Transform2D(0.0, Vector2(r, r), 0.0, at) * _rim)
	_fill(col)
	_fan(base, CIRCLE_N)
	if not aa:
		return
	var o := r + FEATHER * (r if r < 0.5 else 1.0)
	_v.append_array(Transform2D(0.0, Vector2(o, o), 0.0, at) * _rim)
	_fill(Color(col, 0.0))
	var k := _i.size()
	_i.resize(k + CIRCLE_N * 6)
	for i in CIRCLE_N:
		var u := base + i
		var v := base + (i + 1) % CIRCLE_N
		_i[k] = u
		_i[k + 1] = u + CIRCLE_N
		_i[k + 2] = v
		_i[k + 3] = u + CIRCLE_N
		_i[k + 4] = v + CIRCLE_N
		_i[k + 5] = v
		k += 6


func draw_line(a: Vector2, b: Vector2, col: Color, w := 1.0, aa := false) -> void:
	if aa:
		draw_polyline(PackedVector2Array([a, b]), col, w)
		return
	var s := (a - b).orthogonal().normalized() * w * 0.5
	_four(a + s, b + s, b - s, a - s, col)


func draw_multiline(pts: PackedVector2Array, col: Color, w := 1.0, aa := false) -> void:
	for i in range(0, pts.size() - 1, 2):
		draw_line(pts[i], pts[i + 1], col, w, aa)


func draw_rect(r: Rect2, col: Color, _filled := true) -> void:
	var b := r.end
	_four(r.position, Vector2(b.x, r.position.y), b, Vector2(r.position.x, b.y), col)


func _four(a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color) -> void:
	var base := _v.size()
	_v.append(a)
	_v.append(b)
	_v.append(c)
	_v.append(d)
	_fill(col)
	_fan(base, 4)


func draw_colored_polygon(pts: PackedVector2Array, col: Color) -> void:
	_shape(pts)
	_fill(col)


func draw_arc(at: Vector2, r: float, a0: float, a1: float, n: int, col: Color, w: float, _aa := true) -> void:
	var pts := PackedVector2Array()
	pts.resize(n)
	var d := clampf(a1 - a0, -TAU, TAU)
	for i in n:
		var a := (float(i) / (n - 1.0)) * d + a0
		pts[i] = at + Vector2(cos(a), sin(a)) * r
	draw_polyline(pts, col, w)


func draw_polyline(pts: PackedVector2Array, col: Color, w: float, _aa := true) -> void:
	## The engine's smooth polyline: the line, and a soft edge on each side
	## (and past each end of an open one).
	var n := pts.size()
	if n < 2:
		return
	var loop := pts[0].is_equal_approx(pts[n - 1])
	var first := Vector2.ZERO
	var last := Vector2.ZERO
	for i in range(1, n):
		first = (pts[i] - pts[i - 1]).normalized()
		if not first.is_zero_approx():
			break
	for i in range(n - 1, 0, -1):
		last = (pts[i] - pts[i - 1]).normalized()
		if not last.is_zero_approx():
			break
	var b := FEATHER * w if w >= 0.0 and w < 1.0 else FEATHER
	var h := w * 0.5
	var prev := last if loop else first
	# Four lines of points: the line's two sides, then the soft edge's.
	var base := _v.size()
	var e := base + n * 2
	_v.resize(base + n * 4)
	for i in n:
		var p := pts[i]
		var dir := prev
		if i == n - 1:
			dir = first if loop else last
		else:
			var dd := (pts[i + 1] - p).normalized()
			if not dd.is_zero_approx():
				dir = dd
		var off := _edge(dir, prev)
		var side := off * h
		var soft := off * (h + b)
		var past := Vector2.ZERO   # an open end: the soft edge goes round it
		if not loop:
			if i == 0:
				past = -first * b
			elif i == n - 1:
				past = last * b
		_v[base + i] = p + side
		_v[base + n + i] = p - side
		_v[e + i] = p + soft + past
		_v[e + n + i] = p - soft + past
		prev = dir
	var more := PackedColorArray()
	more.resize(n * 2)
	more.fill(col)
	_c.append_array(more)
	more.fill(Color(col, 0.0))
	_c.append_array(more)
	var k := _i.size()
	var m := k + (n - 1) * 12   # the soft edges first, then the line
	if not loop:
		m += 12
	_i.resize(m + (n - 1) * 6)
	if not loop:
		for i in [0, n - 1]:
			var a: int = base + i
			var ao: int = e + i
			_i[k] = a
			_i[k + 1] = ao
			_i[k + 2] = a + n
			_i[k + 3] = ao
			_i[k + 4] = ao + n
			_i[k + 5] = a + n
			k += 6
	for i in range(1, n):
		var a := base + i
		var c := a + n
		var ao := e + i
		var co := ao + n
		_i[k] = a - 1
		_i[k + 1] = ao - 1
		_i[k + 2] = a
		_i[k + 3] = ao - 1
		_i[k + 4] = ao
		_i[k + 5] = a
		_i[k + 6] = c - 1
		_i[k + 7] = co - 1
		_i[k + 8] = c
		_i[k + 9] = co - 1
		_i[k + 10] = co
		_i[k + 11] = c
		k += 12
		_i[m] = a - 1
		_i[m + 1] = c - 1
		_i[m + 2] = a
		_i[m + 3] = c - 1
		_i[m + 4] = c
		_i[m + 5] = a
		m += 6


static func _edge(dir: Vector2, prev: Vector2) -> Vector2:
	## Where the line's side sits at a corner, one half-width out.
	var s := dir.cross(prev)
	if is_zero_approx(s) or dir.is_equal_approx(prev):
		return -dir.orthogonal()
	var bis := (prev - dir).normalized() if s > 0.0 else (dir - prev).normalized()
	var x := bis.cross(dir)
	return bis * minf(1.0 / absf(x), 3.0) * 1.0


class Picture extends Pen:
	## A small picture kept as one mesh, for what moves every frame (reel
	## symbols): draw on it once as on a Pen, round (0, 0), then put() it where
	## it goes. Its text goes over its shapes.
	var _mesh: ArrayMesh
	var _texts: Array = []

	func _init() -> void:
		super(null)

	func done() -> void:
		pass

	func draw_string(f: Font, at: Vector2, text: String, al := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, fs := 16, col := Color.WHITE) -> void:
		_texts.append([f, at, text, al, width, fs, col])

	func put(on: CanvasItem, at: Vector2, alpha := 1.0) -> void:
		if _mesh == null:
			_turn()
			var a := []
			a.resize(Mesh.ARRAY_MAX)
			a[Mesh.ARRAY_VERTEX] = _v
			a[Mesh.ARRAY_COLOR] = _c
			a[Mesh.ARRAY_INDEX] = _i
			_mesh = ArrayMesh.new()
			_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		on.draw_mesh(_mesh, null, Transform2D(0.0, at), Color(1, 1, 1, alpha))
		for s in _texts:
			on.draw_string(s[0], at + s[1], s[2], s[3], s[4], s[5], Color(s[6], s[6].a * alpha))
