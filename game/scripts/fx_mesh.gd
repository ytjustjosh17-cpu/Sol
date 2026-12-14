class_name FxMesh
extends RefCounted
## The PC's moving scene shapes (SceneFx: clouds, birds, dust, cars), built
## once as meshes and moved with a transform (1.10.5). Every draw_polygon,
## draw_circle or wide draw_line makes new GPU buffers each time it is drawn,
## so a layer redrawn every frame made about 4,800 of them a second on the PC
## (a phone about 180). A mesh is made once and only moved and tinted.
## Shapes are white; draw_mesh's modulate gives the colour.
## Nothing here names the Game or Kit autoloads (tests load Art and SceneFx
## before autoloads exist).

const FEATHER := 1.0   # the soft edge of a smooth circle or line, in pixels
const MAX := 600       # cached shapes; more (a long run of resizes) starts over

static var _cache := {}


static func size() -> int:
	return _cache.size()


static func has(key: String) -> bool:
	return _cache.has(key)


static func cached(key: String) -> ArrayMesh:
	return _cache.get(key)


static func _keep(key: String, m: ArrayMesh) -> ArrayMesh:
	if _cache.size() >= MAX:
		_cache.clear()
	_cache[key] = m
	return m


static func _mesh(pts: PackedVector2Array, cols: PackedColorArray, idx: PackedInt32Array) -> ArrayMesh:
	if idx.is_empty():
		return null
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = pts
	a[Mesh.ARRAY_COLOR] = cols
	a[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


static func poly(key: String, pts: PackedVector2Array) -> ArrayMesh:
	## A filled shape, as draw_colored_polygon fills it (no soft edge).
	## null when it can't be filled (draw nothing, as the engine would).
	if _cache.has(key):
		return _cache[key]
	var cols := PackedColorArray()
	cols.resize(pts.size())
	cols.fill(Color.WHITE)
	return _keep(key, _mesh(pts, cols, Geometry2D.triangulate_polygon(pts)))


static func circle(r: float, smooth := true) -> ArrayMesh:
	## A disc centred on (0, 0), as draw_circle(..., smooth) draws it.
	var key := ("c%.3f" if smooth else "h%.3f") % r
	if _cache.has(key):
		return _cache[key]
	var n := clampi(int(r * 4.0) + 12, 16, 64)
	if not smooth:
		var hp := PackedVector2Array()
		for i in n:
			hp.append(Vector2.from_angle(TAU * float(i) / float(n)) * r)
		return poly(key, hp)
	var pts := PackedVector2Array([Vector2.ZERO])
	var cols := PackedColorArray([Color.WHITE])
	var idx := PackedInt32Array()
	for i in n:
		var d := Vector2.from_angle(TAU * float(i) / float(n))
		pts.append(d * r)
		cols.append(Color.WHITE)
		pts.append(d * (r + FEATHER))
		cols.append(Color(1, 1, 1, 0))
	for i in n:
		var a := 1 + i * 2
		var b := 1 + ((i + 1) % n) * 2
		idx.append_array([0, a, b, a, a + 1, b + 1, a, b + 1, b])
	return _keep(key, _mesh(pts, cols, idx))


static func line(key: String, pts: PackedVector2Array, width: float) -> ArrayMesh:
	## A smooth open polyline, as draw_polyline(..., true) draws it: mitred
	## joins, a solid core `width` wide and a soft edge each side.
	if _cache.has(key):
		return _cache[key]
	var n := pts.size()
	if n < 2:
		return null
	var v := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var half := width * 0.5
	for i in n:
		var d_in := (pts[i] - pts[i - 1]).normalized() if i > 0 else (pts[1] - pts[0]).normalized()
		var d_out := (pts[i + 1] - pts[i]).normalized() if i < n - 1 else d_in
		var nrm := Vector2(-(d_in + d_out).y, (d_in + d_out).x).normalized()
		var k := 1.0 / maxf(0.35, nrm.dot(Vector2(-d_in.y, d_in.x)))   # a mitre, capped on a sharp turn
		v.append_array([pts[i] - nrm * (half + FEATHER) * k, pts[i] - nrm * half * k, pts[i] + nrm * half * k, pts[i] + nrm * (half + FEATHER) * k])
		cols.append_array([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	for i in n - 1:
		var a := i * 4
		var b := a + 4
		for s in 3:
			idx.append_array([a + s, a + s + 1, b + s + 1, a + s, b + s + 1, b + s])
	return _keep(key, _mesh(v, cols, idx))


static func at(ci: CanvasItem, m: ArrayMesh, pos: Vector2, c: Color, sc := 1.0) -> void:
	## Draws a cached shape at pos (optionally scaled), tinted c.
	if m != null:
		ci.draw_mesh(m, null, Transform2D(0.0, Vector2(sc, sc), 0.0, pos), c)
