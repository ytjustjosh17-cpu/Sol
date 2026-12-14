class_name LfView
extends Control
## Landfall's map. The island is painted once into an Image (one texture),
## and after that only the cells whose owner changed (LfSim.take_dirty())
## and their neighbours are painted again: each cell is a few native
## blit_rect_mask() calls with stamps made once per size (the hex, its six
## edge strips, the hill hatch, the town mark). So a frame draws one texture
## and a few names, never hundreds of polygons (1.10.4 and 1.10.5: drawing
## objects made every frame grew the browser's memory).
## Nothing here moves on its own: the app calls pull() when the sim stepped
## and labels() a few times a second; both ask for a redraw only on change.
## Taps: the nearest hex to where the finger went down, if the finger moved
## less than TAP_SLOP (a thumb wobbles), reported by `tapped`.

signal tapped(cell: int, at: Vector2)

const TAP_SLOP := 24.0       # px a finger may wander and still be a tap
const MAX_R := 22.0          # the biggest hex radius we paint at (a big window draws it no larger)
const PAD := 6.0             # px around the island

var sim: LfSim = null
var img: Image = null
var tex: ImageTexture = null
var painted := 0             # cells painted since the sim was set (tests read it)
var full_paints := 0         # whole-map paints (a new sim or a new size)
var r := 0.0                 # hex radius in px
var origin := Vector2.ZERO   # where the image's top-left sits in this control
var dim := false             # the end card or a tip is over the map: the map steps back

var _bmin := Vector2.ZERO    # the island's top-left in hex units
var _bsize := Vector2.ONE    # its size in hex units
var _nb := PackedInt32Array()   # 6 per cell: the neighbour on each side (-1 none), side k faces k * 60 degrees
var _stamp_r := -1.0
var _sw := 0
var _sh := 0
var _m_hex: Image
var _m_edge: Array = []
var _m_hatch: Image
var _m_town_ring: Image
var _m_town: Image
var _solid := {}             # Color -> an Image of the stamp's size in that colour
var _need_full := false
var _labels: Array = []      # [{pos, name, troops, col}]
var _down := false
var _down_at := Vector2.ZERO


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	resized.connect(func():
		_need_full = true
		queue_redraw())


func set_sim(s: LfSim) -> void:
	sim = s
	painted = 0
	full_paints = 0
	_labels = []
	dim = false
	_nb = PackedInt32Array()
	if sim == null:
		img = null
		tex = null
		queue_redraw()
		return
	# The island's extent (land cells only, so a ring of sea costs no room).
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var n := sim.w * sim.h
	for i in n:
		if sim.terrain[i] == LfSim.SEA:
			continue
		var c := LfSim.hex_center(i, sim.w)
		lo = lo.min(c)
		hi = hi.max(c)
	if lo.x == INF:
		lo = Vector2.ZERO
		hi = Vector2.ONE
	_bmin = lo - Vector2(1.0, 1.1)
	_bsize = hi - lo + Vector2(2.0, 2.2)
	# Which neighbour sits on which side, from the centres (the engine's
	# neighbour order doesn't matter).
	_nb.resize(n * 6)
	_nb.fill(-1)
	for i in n:
		var c := LfSim.hex_center(i, sim.w)
		for j in sim.neighbours(i):
			var d := LfSim.hex_center(j, sim.w) - c
			var k := posmod(int(round(atan2(d.y, d.x) / (PI / 3.0))), 6)
			_nb[i * 6 + k] = j
	_need_full = true
	queue_redraw()


# ---- geometry -------------------------------------------------------------------

func cell_pos(i: int) -> Vector2:
	## A cell's centre in this control's coordinates.
	return origin + (LfSim.hex_center(i, sim.w) - _bmin) * r


func cell_at(p: Vector2, reach := 1.0) -> int:
	## The cell whose centre is nearest `p`, if within `reach` hex radii, else -1.
	var near := cells_near(p, reach)
	return int(near[0]) if not near.is_empty() else -1


func cells_near(p: Vector2, reach: float) -> Array:
	## Every cell whose centre lies within `reach` radii of `p`, nearest first.
	if sim == null or r <= 0.0:
		return []
	var u := (p - origin) / r + _bmin   # hex units
	var c0 := LfSim.hex_center(0, sim.w)   # rows 1.5 apart, columns sqrt(3), odd rows half a column right
	var row := int(round((u.y - c0.y) / 1.5))
	var out: Array = []
	var span := int(ceil(reach)) + 1
	for y in range(row - span, row + span + 1):
		if y < 0 or y >= sim.h:
			continue
		var cx := int(round((u.x - c0.x) / sqrt(3.0) - 0.5 * float(y & 1)))
		for x in range(cx - span, cx + span + 1):
			if x < 0 or x >= sim.w:
				continue
			var i := y * sim.w + x
			var d := LfSim.hex_center(i, sim.w).distance_to(u)
			if d <= reach:
				out.append([d, i])
	out.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	var cells: Array = []
	for e in out:
		cells.append(int(e[1]))
	return cells


func _fit() -> bool:
	## The radius and image for this size. True when it changed (all cells repaint).
	if sim == null or size.x < 8.0 or size.y < 8.0:
		return false
	var want := minf((size.x - PAD * 2.0) / _bsize.x, (size.y - PAD * 2.0) / _bsize.y)
	want = clampf(floorf(want * 4.0) / 4.0, 2.0, MAX_R)
	var px := Vector2i(int(ceil(_bsize.x * want)), int(ceil(_bsize.y * want)))
	origin = ((size - Vector2(px)) * 0.5).floor()
	if img != null and want == r and img.get_size() == px:
		return false
	r = want
	img = Image.create(px.x, px.y, false, Image.FORMAT_RGBA8)
	img.fill(Color(LfLook.SEA, 0.0))
	tex = null
	_stamps(r)
	return true


# ---- stamps (made once per radius) ------------------------------------------------

func _stamps(rad: float) -> void:
	if rad == _stamp_r:
		return
	_stamp_r = rad
	_solid.clear()
	_sw = int(ceil(sqrt(3.0) * rad)) + 3
	_sh = int(ceil(2.0 * rad)) + 3
	var ap := rad * sqrt(3.0) * 0.5          # apothem
	var bw := maxf(1.0, rad * 0.14)          # an edge strip's width
	var normals: Array = []
	for k in 6:
		normals.append(Vector2(cos(k * PI / 3.0), sin(k * PI / 3.0)))
	_m_hex = _blank()
	_m_hatch = _blank()
	_m_town_ring = _blank()
	_m_town = _blank()
	_m_edge = []
	for k in 6:
		_m_edge.append(_blank())
	var on := Color(1, 1, 1, 1)
	var c := Vector2(_sw, _sh) * 0.5
	var town := maxf(1.5, rad * 0.26)
	for y in _sh:
		for x in _sw:
			var p := Vector2(x + 0.5, y + 0.5) - c
			var inside := true
			var gaps: Array = []
			for k in 6:
				var g := ap + 0.5 - p.dot(normals[k])   # 0.5 px over: no seams between neighbours
				gaps.append(g)
				if g < 0.0:
					inside = false
			if not inside:
				continue
			_m_hex.set_pixel(x, y, on)
			for k in 6:
				if float(gaps[k]) < bw + 0.5:
					(_m_edge[k] as Image).set_pixel(x, y, on)
			if (x + y) % 4 == 0 and p.length() < ap * 0.8:
				_m_hatch.set_pixel(x, y, on)
			if absf(p.x) <= town + 1.0 and absf(p.y) <= town + 1.0:
				_m_town_ring.set_pixel(x, y, on)
			if absf(p.x) <= town and absf(p.y) <= town:
				_m_town.set_pixel(x, y, on)


func _blank() -> Image:
	var m := Image.create(_sw, _sh, false, Image.FORMAT_RGBA8)
	m.fill(Color(0, 0, 0, 0))
	return m


func _src(col: Color) -> Image:
	if not _solid.has(col):
		var s := Image.create(_sw, _sh, false, Image.FORMAT_RGBA8)
		s.fill(col)
		_solid[col] = s
	return _solid[col]


# ---- painting ---------------------------------------------------------------------

func _paint_cell(i: int) -> void:
	if sim.terrain[i] == LfSim.SEA:
		return
	painted += 1
	var o := int(sim.owner[i])
	var at := Vector2i(((LfSim.hex_center(i, sim.w) - _bmin) * r - Vector2(_sw, _sh) * 0.5).round())
	var rect := Rect2i(0, 0, _sw, _sh)
	img.blit_rect_mask(_src(LfLook.fill(o)), _m_hex, rect, at)
	if sim.terrain[i] == LfSim.HILL:
		img.blit_rect_mask(_src(LfLook.hill(o)), _m_hatch, rect, at)
	var edge := _src(LfLook.edge(o))
	for k in 6:
		var j := _nb[i * 6 + k]
		var sea := j < 0 or sim.terrain[j] == LfSim.SEA
		# Every coast gets an edge; a player's land also against anyone else.
		if sea or (o > 0 and int(sim.owner[j]) != o):
			img.blit_rect_mask(edge, _m_edge[k], rect, at)
	if sim.terrain[i] == LfSim.TOWN:
		img.blit_rect_mask(_src(LfLook.TOWN_RING), _m_town_ring, rect, at)
		img.blit_rect_mask(_src(LfLook.TOWN), _m_town, rect, at)


func _paint_all() -> void:
	full_paints += 1
	img.fill(Color(LfLook.SEA, 0.0))
	for i in sim.w * sim.h:
		_paint_cell(i)
	_upload()


func _upload() -> void:
	if tex == null or Vector2i(tex.get_size()) != img.get_size():
		tex = ImageTexture.create_from_image(img)
	else:
		tex.update(img)


func pull() -> int:
	## Paints the cells that changed hands since the last call (and the
	## cells round them, whose edges depend on them). Returns how many changed.
	if sim == null:
		return 0
	var dirty := sim.take_dirty()
	if _need_full or img == null:
		_need_full = false
		_fit()
		if img != null:
			_paint_all()
			queue_redraw()
		return dirty.size()
	if dirty.is_empty():
		return 0
	var seen := {}
	for i in dirty:
		seen[i] = true
		for k in 6:
			var j := _nb[i * 6 + k]
			if j >= 0:
				seen[j] = true
	for i in seen:
		_paint_cell(int(i))
	_upload()
	queue_redraw()
	return dirty.size()


func labels() -> void:
	## Each player's name and troops at the middle of their land: the owned
	## cell nearest the centre of their cells. A few times a second at most.
	if sim == null or r <= 0.0:
		return
	var sum := {}
	var cnt := {}
	var n := sim.w * sim.h
	for i in n:
		var o := int(sim.owner[i])
		if o <= 0:
			continue
		sum[o] = Vector2(sum.get(o, Vector2.ZERO)) + LfSim.hex_center(i, sim.w)
		cnt[o] = int(cnt.get(o, 0)) + 1
	var best := {}
	var bestd := {}
	for i in n:
		var o := int(sim.owner[i])
		if o <= 0:
			continue
		var d := LfSim.hex_center(i, sim.w).distance_squared_to(Vector2(sum[o]) / float(cnt[o]))
		if not bestd.has(o) or d < float(bestd[o]):
			bestd[o] = d
			best[o] = i
	var out: Array = []
	var taken: Array = []   # label boxes so far: one that would overlap moves down a line pair
	var lh := float(Kit.fs_caption()) * 2.1
	var lw := float(Kit.fs_caption()) * 4.5
	for p in range(1, sim.players.size()):
		var pl: Dictionary = sim.players[p]
		if not bool(pl.get("alive", false)) or not best.has(p):
			continue
		var at := cell_pos(int(best[p])).clamp(Vector2(lw, lh) * 0.5, (size - Vector2(lw, lh) * 0.5).max(Vector2(lw, lh) * 0.5))
		for k in 4:
			var box := Rect2(at - Vector2(lw * 0.5, lh * 0.5), Vector2(lw, lh))
			var hit := false
			for t in taken:
				hit = hit or (t as Rect2).intersects(box)
			if not hit:
				break
			at.y += lh * (1.0 if k % 2 == 0 else -2.0)
		taken.append(Rect2(at - Vector2(lw * 0.5, lh * 0.5), Vector2(lw, lh)))
		out.append({"pos": at, "name": String(pl.get("name", "")), "troops": PcLandfall.short(sim.troops(p)), "col": LfLook.color(p), "me": p == 1})
	if out != _labels:
		_labels = out
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), LfLook.SEA, true)
	if sim == null:
		return
	if _need_full:
		pull()   # a new size: repaint before this frame shows it (taps need the new radius too)
	if tex == null:
		return
	draw_texture(tex, origin, Color(1, 1, 1, 0.55) if dim else Color(1, 1, 1, 1))
	if dim:
		return
	var f := UI.SEMI
	var fs := Kit.fs_caption()
	var outline := maxi(3, int(fs * 0.3))
	for l in _labels:
		var p: Vector2 = l["pos"]
		var name := String(l["name"])
		var tr := String(l["troops"])
		var nw := f.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var tw := f.get_string_size(tr, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var y0 := p.y - 2.0
		var y1 := p.y + float(fs) - 1.0
		draw_string_outline(f, Vector2(p.x - nw * 0.5, y0), name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, outline, UI.BG)
		draw_string(f, Vector2(p.x - nw * 0.5, y0), name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.TEXT)
		# The troops on a dark pill so they read on every land colour (1.11.1:
		# your own red number vanished on your red land); yours in white.
		var pill := Rect2(Vector2(p.x - tw * 0.5 - 6.0, y1 - float(fs) * 0.86), Vector2(tw + 12.0, float(fs) * 1.18))
		draw_colored_polygon(UI.rounded_rect_poly(pill, pill.size.y * 0.5), Color(UI.INK, 0.82))
		var tc: Color = UI.TEXT if bool(l.get("me", false)) else (l["col"] as Color).lightened(0.25)
		draw_string(UI.REG, Vector2(p.x - tw * 0.5, y1), tr, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tc)


# ---- taps ---------------------------------------------------------------------------

func _gui_input(e: InputEvent) -> void:
	## Mouse only: a phone's touch arrives as the mouse.
	var b := e as InputEventMouseButton
	if b != null:
		accept_event()   # nothing falls through to the window behind
		if b.button_index != MOUSE_BUTTON_LEFT:
			return
		if b.pressed:
			_down = true
			_down_at = b.position
		elif _down:
			_down = false
			if b.position.distance_to(_down_at) <= TAP_SLOP:
				tapped.emit(cell_at(_down_at, 1.15), _down_at)
		return
	if e is InputEventMouseMotion and _down:
		accept_event()
