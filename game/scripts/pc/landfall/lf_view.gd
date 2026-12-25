class_name LfView
extends Control
## Landfall's map. The island is painted once into an Image (one texture),
## and after that only the cells whose owner changed (LfSim.take_dirty())
## and their neighbours are painted again: each cell is a few native
## blit_rect_mask() calls with stamps made once per size (the hex, its six
## edge strips, the hill hatch, the town, a pattern and the five building
## marks). So a frame draws one texture and a few names, never hundreds of
## polygons (1.10.4 and 1.10.5: drawing objects made every frame grew the
## browser's memory).
## Live borders: a cell that changed hands fades from its old colour to the
## new over FADE_S (at once with Reduce motion); only fading cells repaint,
## and the texture uploads at most once a frame (in _draw).
## Over the texture: each player's name and troops (with a team, ally or
## traitor mark), a pill with the troops at every front (yours red-edged,
## ones coming at you in the warning colour), boats gliding between the sim's
## ticks (trade boats drawn hollow in gold), a bombard's shells in flight and
## where they land, your flag at your start, and on a computer the hex under
## the mouse.
## Zoom and pan (1.12): the map zooms 1x to 4x about a point (pinch, the
## wheel, + and -), drags to pan (two fingers, a right or middle drag, one
## finger once zoomed in) and never leaves the stage. The geometry (r,
## origin) is the ON-SCREEN one, so taps map through the zoom by themselves;
## the texture is painted at a radius `_ir` and drawn scaled to r, and only
## when a gesture has settled for SETTLE_S is it painted again at the new
## radius (never every frame).
## The app calls pull() when the sim stepped, tick() every frame and
## labels() a few times a second; each asks for a redraw only on change.
## Taps: the nearest hex to where the finger went down, if the finger moved
## less than TAP_SLOP (a thumb wobbles), reported by `tapped`; once zoomed in a
## drag of DRAG_SLOP pans instead. A mouse with no button down reports `hovered`.

signal tapped(cell: int, at: Vector2)
signal hovered(cell: int, at: Vector2)
signal view_changed         # zoom or pan changed (the Fit button shows while zoomed)

const TAP_SLOP := 24.0       # px a finger may wander and still be a tap
const DRAG_SLOP := 12.0      # zoomed in: a drag this far is a pan, not a tap
const MAX_R := 22.0          # the biggest hex radius a fitted map is painted at
const MAX_IMG_PX := 3600.0   # the texture's longest side, zoomed in
const ZOOM_MAX := 4.0
const SETTLE_S := 0.2        # after a zoom gesture, the texture is painted again at the new radius
const PAD := 6.0             # px around the island
const FADE_S := 0.25         # a changed cell's colour fade
const REACH_PX := 14.0       # a tap reaches at least this far (tiny hexes on the large map)
const GLIDE := 14.0          # how fast fronts and boats catch up with the sim (1/s)
const BOOM_S := 0.6          # a shell's landing ring
const BOAT_TAP_PX := 20.0    # a tap this near a trade boat means the boat

var sim: LfSim = null
var img: Image = null
var tex: ImageTexture = null
var painted := 0             # cells painted since the sim was set (tests read it)
var fade_paints := 0         # of those, repaints of a fading cell
var full_paints := 0         # whole-map paints (a new sim, a new size, a settled zoom)
var uploads := 0             # texture uploads (at most one a frame)
var r := 0.0                 # hex radius in px, on screen
var origin := Vector2.ZERO   # where the map's top-left sits in this control
var zoom := 1.0
var dim := false             # the end card or a tip is over the map: the map steps back
var hover_cell := -1         # a computer: the cell under the mouse (-1 none)
var hover_col := UI.TEXT     # its outline (gold while a build is armed)
var look := {}               # your border, pattern, flag (Game.lf_look)
var strike_mode := false     # a strike is armed: the range rings show
var replay_on := false       # the replay's frames are painted, not the sim

var _base_r := 0.0           # the fitted radius (zoom 1)
var _ir := 0.0               # the radius the image is painted at
var _ir_want := 0.0
var _pan := Vector2.ZERO     # origin less the centred origin, while the map is bigger than the stage
var _settle_t := 0.0
var _bmin := Vector2.ZERO    # the island's top-left in hex units
var _bsize := Vector2.ONE    # its size in hex units
var _nb := PackedInt32Array()   # 6 per cell: the neighbour on each side (-1 none), side k faces k * 60 degrees
var _stamp_key := ""
var _stamp_cache := {}       # stamp key -> the stamps made for it (a zoom back to a size costs nothing)
var _sw := 0
var _sh := 0
var _m_hex: Image
var _m_edge: Array = []
var _m_hatch: Image
var _m_town_ring: Image
var _m_town: Image
var _m_pat: Image
var _m_mark: Array = []      # index kind (1 city, 2 fort, 3 port, 4 factory, 5 bombard): [ring, mark]
var _scratch: Image          # a stamp-sized image filled with one passing colour (fades)
var _solid := {}             # Color -> an Image of the stamp's size in that colour
var _need_full := false
var _need_upload := false
var _labels: Array = []      # [{u (hex units), name, troops, col, me, tag}]
var _shown := PackedByteArray()        # the owner each cell was last painted for
var _fade_from := PackedByteArray()    # a fading cell's old owner
var _fade_t := PackedFloat32Array()    # when its fade began (_clock)
var _fading := {}                      # cell -> true while it fades
var _clock := 0.0
var _fronts := {}            # key -> {at (hex units, shown), goal, troops, from, to}
var _boats := {}             # key -> {at, goal, troops, from, trade, idx, sink}
var _shells: Array = []      # sim.shells() at _shells_at
var _shells_at := 0.0
var _booms: Array = []       # [{cell, t0}]
var _bombards: Array = []    # your bombard cells (the strike rings)
var _capital := -1           # your start: the flag stands here
var _ov := PackedByteArray() # replay: the owner each cell is painted for
var _ov_land := PackedInt32Array()
var _down := false
var _down_at := Vector2.ZERO
var _last_at := Vector2.ZERO
var _panning := false
var _drag_btn := false       # a right or middle drag is panning
var _touches := {}           # screen touch index -> position
var _pinch_d := 0.0
var _pinch_c := Vector2.ZERO


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	resized.connect(func():
		_need_full = true
		queue_redraw())
	mouse_exited.connect(func():
		if hover_cell != -1:
			hover_cell = -1
			queue_redraw())


func set_sim(s) -> void:
	sim = s
	painted = 0
	fade_paints = 0
	full_paints = 0
	uploads = 0
	_labels = []
	_fronts = {}
	_boats = {}
	_fading = {}
	_shells = []
	_booms = []
	_bombards = []
	_capital = -1
	replay_on = false
	strike_mode = false
	hover_cell = -1
	dim = false
	zoom = 1.0
	_pan = Vector2.ZERO
	_touches = {}
	_nb = PackedInt32Array()
	if sim == null:
		img = null
		tex = null
		queue_redraw()
		return
	LfLook.set_human(look)
	# The island's extent (land cells only, so a ring of sea costs no room).
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var n: int = sim.w * sim.h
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
	_shown = sim.owner.duplicate()
	_fade_from = PackedByteArray()
	_fade_from.resize(n)
	_fade_t = PackedFloat32Array()
	_fade_t.resize(n)
	_find_capital()
	_need_full = true
	queue_redraw()


func set_look(l: Dictionary) -> void:
	## Your border colour, pattern and flag. A change repaints the map once.
	if l == look:
		return
	look = l.duplicate()
	LfLook.set_human(look)
	if sim != null:
		_need_full = true
		queue_redraw()


# ---- geometry -------------------------------------------------------------------

func cell_pos(i: int) -> Vector2:
	## A cell's centre in this control's coordinates.
	return origin + (LfSim.hex_center(i, sim.w) - _bmin) * r


func hex_pos(u: Vector2) -> Vector2:
	## A point in hex units (LfSim.hex_center space) in this control's coordinates.
	return origin + (u - _bmin) * r


func reach(k: float) -> float:
	## A tap's reach in hex radii: k, or more when the hexes are tiny.
	return maxf(k, REACH_PX / maxf(r, 1.0))


func cell_at(p: Vector2, reach_r := 1.0) -> int:
	## The cell whose centre is nearest `p`, if within `reach_r` hex radii, else -1.
	var near := cells_near(p, reach_r)
	return int(near[0]) if not near.is_empty() else -1


func cells_near(p: Vector2, reach_r: float) -> Array:
	## Every cell whose centre lies within `reach_r` radii of `p`, nearest first.
	if sim == null or r <= 0.0:
		return []
	var u := (p - origin) / r + _bmin   # hex units
	var c0 := LfSim.hex_center(0, sim.w)   # rows 1.5 apart, columns sqrt(3), odd rows half a column right
	var row := int(round((u.y - c0.y) / 1.5))
	var out: Array = []
	var span := int(ceil(reach_r)) + 1
	for y in range(row - span, row + span + 1):
		if y < 0 or y >= sim.h:
			continue
		var cx := int(round((u.x - c0.x) / sqrt(3.0) - 0.5 * float(y & 1)))
		for x in range(cx - span, cx + span + 1):
			if x < 0 or x >= sim.w:
				continue
			var i: int = y * sim.w + x
			var d := LfSim.hex_center(i, sim.w).distance_to(u)
			if d <= reach_r:
				out.append([d, i])
	out.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	var cells: Array = []
	for e in out:
		cells.append(int(e[1]))
	return cells


func zoomed() -> bool:
	return zoom > 1.001


func map_rect() -> Rect2:
	## Where the map sits on screen now.
	return Rect2(origin, _bsize * r)


func _centred() -> Vector2:
	return ((size - _bsize * r) * 0.5).floor()


func _layout() -> void:
	## r and origin from the fitted radius, the zoom and the pan; the map
	## stays inside the stage (centred while it is smaller than it).
	r = _base_r * zoom if zoom > 1.001 else _base_r
	var msz := _bsize * r
	var cen := _centred()
	var o := cen
	for a in 2:
		if msz[a] + PAD * 2.0 > size[a]:
			o[a] = clampf(cen[a] + _pan[a], size[a] - msz[a] - PAD, PAD)
	_pan = o - cen
	origin = o


func _view_changed() -> void:
	_layout()
	_settle_t = SETTLE_S
	queue_redraw()
	view_changed.emit()


func zoom_at(z: float, at: Vector2) -> void:
	## Zoom to z (1 to ZOOM_MAX) keeping the map point under `at` where it is.
	if sim == null or _base_r <= 0.0:
		return
	z = clampf(z, 1.0, ZOOM_MAX)
	if is_equal_approx(z, zoom):
		return
	var u := (at - origin) / maxf(r, 0.01)
	zoom = z
	var r2 := _base_r * zoom if zoom > 1.001 else _base_r
	var want := at - u * r2
	_pan = want - ((size - _bsize * r2) * 0.5).floor()
	_view_changed()


func zoom_step(k: float) -> void:
	## A key or a button: zoom by k about the middle of the stage.
	zoom_at(zoom * k, size * 0.5)


func pan_by(d: Vector2) -> void:
	if not zoomed() or d == Vector2.ZERO:
		return
	var o0 := origin
	_pan += d
	_layout()
	if origin != o0:
		_view_changed()


func fit_view() -> void:
	## The Fit button: the whole map again.
	if is_equal_approx(zoom, 1.0) and _pan == Vector2.ZERO:
		return
	zoom = 1.0
	_pan = Vector2.ZERO
	_view_changed()


func _fit() -> bool:
	## The radius and image for this size. True when the image changed (all cells repaint).
	if sim == null or size.x < 8.0 or size.y < 8.0:
		return false
	var want := minf((size.x - PAD * 2.0) / _bsize.x, (size.y - PAD * 2.0) / _bsize.y)
	_base_r = clampf(floorf(want * 4.0) / 4.0, 2.0, MAX_R)
	_layout()
	_ir_want = r
	var ir := minf(_ir_want, MAX_IMG_PX / maxf(_bsize.x, _bsize.y))
	var px := Vector2i(int(ceil(_bsize.x * ir)), int(ceil(_bsize.y * ir)))
	if img != null and ir == _ir and img.get_size() == px:
		_stamps(_ir)   # a new pattern needs new stamps
		return false
	_ir = ir
	img = Image.create(px.x, px.y, false, Image.FORMAT_RGBA8)
	img.fill(Color(LfLook.SEA, 0.0))
	tex = null
	_stamps(_ir)
	return true


# ---- stamps (made once per radius) ------------------------------------------------

static func _in_mark(kind: int, p: Vector2, m: float, g: float) -> bool:
	## Is p (px from the cell's middle) inside building mark `kind`, grown by g?
	var bw := maxf(1.0, m * 0.34)
	match kind:
		1:   # a city: two blocks, a tall one and a low one
			var gap := maxf(0.6, m * 0.18)
			var a := p.x >= -m - g and p.x <= -gap + g and p.y >= -m * 0.95 - g and p.y <= m + g
			var b := p.x >= gap - g and p.x <= m + g and p.y >= -m * 0.1 - g and p.y <= m + g
			return a or b
		2:   # a fort: a ring
			var d := p.length()
			return d <= m + g and (g > 0.0 or d >= m - maxf(1.4, m * 0.42))
		3:   # a port: an anchor
			var stem := absf(p.x) <= bw * 0.5 + g and p.y >= -m - g and p.y <= m * 0.9 + g
			var bar := absf(p.x) <= m * 0.65 + g and p.y >= -m * 0.45 - g and p.y <= -m * 0.45 + bw + g
			var d2 := (p - Vector2(0.0, m * 0.05)).length()
			var arc := p.y >= m * 0.05 and d2 <= m * 0.85 + g and d2 >= m * 0.85 - bw - g
			return stem or bar or arc
		4:   # a factory: a block with a chimney
			var body := absf(p.x) <= m + g and p.y >= -m * 0.05 - g and p.y <= m + g
			var chim := p.x >= -m - g and p.x <= -m * 0.25 + g and p.y >= -m - g and p.y <= 0.0
			return body or chim
		5:   # a bombard: a diamond
			return absf(p.x) + absf(p.y) <= m * 1.2 + g
	return false


func _stamps(rad: float) -> void:
	var pat := String(look.get("pattern", "none"))
	var key := "%f|%s" % [rad, pat]
	if key == _stamp_key:
		return
	_stamp_key = key
	_solid.clear()
	if _stamp_cache.has(key):
		var c: Array = _stamp_cache[key]
		_sw = c[0]
		_sh = c[1]
		_m_hex = c[2]
		_m_hatch = c[3]
		_m_town_ring = c[4]
		_m_town = c[5]
		_m_pat = c[6]
		_m_mark = c[7]
		_m_edge = c[8]
		_scratch = _blank()
		return
	_build_stamps(rad, pat)
	if _stamp_cache.size() >= 6:
		_stamp_cache.clear()
	_stamp_cache[key] = [_sw, _sh, _m_hex, _m_hatch, _m_town_ring, _m_town, _m_pat, _m_mark, _m_edge]


func _build_stamps(rad: float, pat: String) -> void:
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
	_m_pat = _blank()
	_scratch = _blank()
	_m_mark = [null]
	for k in 5:
		_m_mark.append([_blank(), _blank()])
	_m_edge = []
	for k in 6:
		_m_edge.append(_blank())
	var on := Color(1, 1, 1, 1)
	var c := Vector2(_sw, _sh) * 0.5
	var town := maxf(1.5, rad * 0.26)
	var mark := maxf(2.0, rad * 0.42)        # a building mark's half size
	var per := maxi(3, int(rad * 0.9))
	var chk := maxi(2, int(rad * 0.38))
	for y in _sh:
		for x in _sw:
			var p := Vector2(x + 0.5, y + 0.5) - c
			var inside := true
			for k in 6:
				if ap + 0.5 - p.dot(normals[k]) < 0.0:   # 0.5 px over: no seams between neighbours
					inside = false
					break
			if not inside:
				continue
			_m_hex.set_pixel(x, y, on)
			for k in 6:
				if ap + 0.5 - p.dot(normals[k]) < bw + 0.5:
					(_m_edge[k] as Image).set_pixel(x, y, on)
			if (x + y) % 4 == 0 and p.length() < ap * 0.8:
				_m_hatch.set_pixel(x, y, on)
			if absf(p.x) <= town + 1.0 and absf(p.y) <= town + 1.0:
				_m_town_ring.set_pixel(x, y, on)
			if absf(p.x) <= town and absf(p.y) <= town:
				_m_town.set_pixel(x, y, on)
			# Your pattern, drawn faintly over your land (not near the edge).
			if p.length() < ap * 0.9:
				var hit := false
				match pat:
					"stripes":
						hit = (x + y) % per < maxi(1, per / 4)
					"dots":
						hit = x % per == per / 2 and y % per == per / 2
						if rad >= 9.0 and not hit:
							hit = x % per == per / 2 + 1 and y % per == per / 2 or x % per == per / 2 and y % per == per / 2 + 1
					"checks":
						hit = ((x / chk) + (y / chk)) % 2 == 0
				if hit:
					_m_pat.set_pixel(x, y, on)
	# The building marks: only the box round the middle is looked at.
	var half := int(ceil(mark * 1.5)) + 2
	for y in range(maxi(0, _sh / 2 - half), mini(_sh, _sh / 2 + half + 1)):
		for x in range(maxi(0, _sw / 2 - half), mini(_sw, _sw / 2 + half + 1)):
			var p := Vector2(x + 0.5, y + 0.5) - c
			for kind in range(1, 6):
				var pair: Array = _m_mark[kind]
				if _in_mark(kind, p, mark, 1.2):
					(pair[0] as Image).set_pixel(x, y, on)
				if _in_mark(kind, p, mark, 0.0):
					(pair[1] as Image).set_pixel(x, y, on)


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


func _passing(col: Color) -> Image:
	## A colour on its way (a fade): one image, filled for this one blit.
	_scratch.fill(col)
	return _scratch


# ---- painting ---------------------------------------------------------------------

func _o(i: int) -> int:
	## Who owns cell i as painted: the sim's owner, or the replay frame's.
	return int(_ov[i]) if replay_on else int(sim.owner[i])


func _paint_cell(i: int) -> void:
	if sim.terrain[i] == LfSim.SEA:
		return
	painted += 1
	var o := _o(i)
	var at := Vector2i(((LfSim.hex_center(i, sim.w) - _bmin) * _ir - Vector2(_sw, _sh) * 0.5).round())
	var rect := Rect2i(0, 0, _sw, _sh)
	var k := 1.0
	if _fading.has(i):
		fade_paints += 1
		k = clampf((_clock - _fade_t[i]) / FADE_S, 0.0, 1.0)
		k = 1.0 - (1.0 - k) * (1.0 - k)   # ease out
	if k >= 1.0:
		img.blit_rect_mask(_src(LfLook.fill(o)), _m_hex, rect, at)
		if o == 1 and String(look.get("pattern", "none")) != "none":
			img.blit_rect_mask(_src(LfLook.fill(o).lerp(UI.TEXT, 0.2)), _m_pat, rect, at)
		if sim.terrain[i] == LfSim.HILL:
			img.blit_rect_mask(_src(LfLook.hill(o)), _m_hatch, rect, at)
	else:
		var f0 := int(_fade_from[i])
		img.blit_rect_mask(_passing(LfLook.fill(f0).lerp(LfLook.fill(o), k)), _m_hex, rect, at)
		if sim.terrain[i] == LfSim.HILL:
			img.blit_rect_mask(_passing(LfLook.hill(f0).lerp(LfLook.hill(o), k)), _m_hatch, rect, at)
	var edge := _src(LfLook.edge(o))
	for s in 6:
		var j := _nb[i * 6 + s]
		var sea: bool = j < 0 or sim.terrain[j] == LfSim.SEA
		# Every coast gets an edge; a player's land also against anyone else.
		if sea or (o > 0 and _o(j) != o):
			img.blit_rect_mask(edge, _m_edge[s], rect, at)
	if sim.terrain[i] == LfSim.TOWN:
		img.blit_rect_mask(_src(LfLook.TOWN_RING), _m_town_ring, rect, at)
		img.blit_rect_mask(_src(LfLook.TOWN), _m_town, rect, at)
	if not replay_on:
		var b: int = sim.building(i)
		if b >= 1 and b <= 5:
			var pair: Array = _m_mark[b]
			img.blit_rect_mask(_src(LfLook.MARK_RING), pair[0], rect, at)
			img.blit_rect_mask(_src(LfLook.MARK), pair[1], rect, at)


func _paint_all() -> void:
	full_paints += 1
	img.fill(Color(LfLook.SEA, 0.0))
	for i in sim.w * sim.h:
		_paint_cell(i)
	_need_upload = true


func _upload() -> void:
	uploads += 1
	if tex == null or Vector2i(tex.get_size()) != img.get_size():
		tex = ImageTexture.create_from_image(img)
	else:
		tex.update(img)


func flush() -> void:
	## The texture catches up with the image: once a frame at most (_draw).
	if _need_upload and img != null:
		_need_upload = false
		_upload()


func _find_capital() -> void:
	## Your start: the cell of yours nearest the middle of your land.
	_capital = -1
	if sim == null:
		return
	var sum := Vector2.ZERO
	var cnt := 0
	for i in sim.w * sim.h:
		if int(sim.owner[i]) == 1:
			sum += LfSim.hex_center(i, sim.w)
			cnt += 1
	if cnt == 0:
		return
	var mid := sum / float(cnt)
	var bd := INF
	for i in sim.w * sim.h:
		if int(sim.owner[i]) == 1:
			var d := LfSim.hex_center(i, sim.w).distance_squared_to(mid)
			if d < bd:
				bd = d
				_capital = i


func capital() -> int:
	return _capital


func pull() -> int:
	## Paints the cells that changed hands since the last call (and the
	## cells round them, whose edges depend on them), starting each one's
	## fade. Returns how many changed. The upload waits for _draw.
	if replay_on and _need_full and sim != null:
		# r8: the space changed (a turn, a resize): the replay's map fits it too.
		_need_full = false
		_fit()
		if img != null:
			_paint_all()
			queue_redraw()
	if sim == null or replay_on:
		return 0
	var dirty: PackedInt32Array = sim.take_dirty()
	var fades := not Motion.reduced()
	for i in dirty:
		var o: int = sim.owner[i]
		if o != _shown[i]:
			if fades:
				_fade_from[i] = _shown[i]
				_fade_t[i] = _clock
				_fading[i] = true
			_shown[i] = o
	if not dirty.is_empty() and (sim.picking() or _capital < 0):
		_find_capital()   # the spawn pick moves your land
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
	_need_upload = true
	queue_redraw()
	return dirty.size()


# ---- replay -----------------------------------------------------------------------

func replay_begin(land: PackedInt32Array) -> void:
	## Paint from replay frames instead of the sim (lf_replay.gd). `land` lists
	## the land cells a frame has an owner byte for.
	if sim == null:
		return
	replay_on = true
	_ov_land = land
	_ov = PackedByteArray()
	_ov.resize(sim.w * sim.h)
	_fading = {}
	fit_view()
	if img == null:
		_fit()
	if img != null:
		_paint_all()
	queue_redraw()


func replay_frame(frame: PackedByteArray) -> void:
	## Show one frame: only the cells that differ repaint (with their neighbours).
	if not replay_on or img == null:
		return
	var seen := {}
	for k in mini(_ov_land.size(), frame.size()):
		var i := _ov_land[k]
		if _ov[i] != frame[k]:
			_ov[i] = frame[k]
			seen[i] = true
			for s in 6:
				var j := _nb[i * 6 + s]
				if j >= 0:
					seen[j] = true
	for i in seen:
		_paint_cell(int(i))
	if not seen.is_empty():
		_need_upload = true
		queue_redraw()


func replay_end() -> void:
	## Back to the sim as it stands (the final frame).
	if not replay_on:
		return
	replay_on = false
	_shown = sim.owner.duplicate()
	_need_full = true
	pull()
	queue_redraw()


func fading() -> int:
	return _fading.size()


func tick(dt: float) -> void:
	## Every frame of a match: fades go on (only fading cells repaint), and
	## fronts and boats glide towards where the sim has them.
	_clock += dt
	if _settle_t > 0.0:
		_settle_t -= dt
		if _settle_t <= 0.0 and img != null and absf(r / maxf(_ir, 0.01) - 1.0) > 0.08:
			_need_full = true   # the gesture is over: paint the texture at this radius once
			pull()
	if not _fading.is_empty() and img != null:
		var done: Array = []
		for i in _fading:
			if _clock - _fade_t[i] >= FADE_S:
				done.append(i)
		for i in done:
			_fading.erase(i)
		for i in _fading:
			_paint_cell(int(i))
		for i in done:
			_paint_cell(int(i))   # its last paint, in its own colour
		_need_upload = true
		queue_redraw()
	if sim == null:
		return
	var moved := _glide_boats(dt)
	moved = _glide_fronts(dt) or moved
	moved = _tick_shells() or moved
	if not _booms.is_empty():
		var keep: Array = []
		for b in _booms:
			if _clock - float(b["t0"]) < BOOM_S:
				keep.append(b)
		_booms = keep
		moved = true
	if moved:
		queue_redraw()


func _glide(d: Dictionary, dt: float) -> bool:
	var moved := false
	var k := 1.0 if Motion.reduced() else 1.0 - exp(-GLIDE * dt)
	for key in d:
		var e: Dictionary = d[key]
		var a: Vector2 = e["at"]
		var g: Vector2 = e["goal"]
		if a.distance_squared_to(g) > 0.0001:
			e["at"] = a.lerp(g, k)
			moved = true
	return moved


func _glide_boats(dt: float) -> bool:
	if _boats.is_empty() and sim._boats.is_empty():
		return false        # nothing at sea: no new arrays, no redraw
	var now := {}
	var idx := 0
	for b in sim.boats():
		var trade := bool(b.get("trade", false))
		var key := int(b.get("from", 0)) * 100000 + int(b.get("cell", 0)) + (50000 if trade else 0)
		var goal: Vector2 = b.get("at", Vector2.ZERO)
		var e: Dictionary = _boats.get(key, {"at": goal})
		e["goal"] = goal
		e["troops"] = float(b.get("troops", 0.0))
		e["from"] = int(b.get("from", 0))
		e["trade"] = trade
		e["idx"] = idx
		e["sink"] = trade and int(b.get("from", 0)) != 1 and bool(sim.can_sink(1, idx))
		now[key] = e
		idx += 1
	var changed := now.size() != _boats.size()
	_boats = now
	return _glide(_boats, dt) or changed


func _glide_fronts(dt: float) -> bool:
	return _glide(_fronts, dt)


func _tick_shells() -> bool:
	var s: Array = sim.shells()
	if s.is_empty() and _shells.is_empty():
		return false
	_shells = s
	_shells_at = _clock
	return true


func boom(cell: int) -> void:
	## A shell landed on `cell`: a ring grows there for BOOM_S.
	_booms.append({"cell": cell, "t0": _clock})
	queue_redraw()


func fronts() -> Array:
	## The fronts as drawn (tests): [{from, to, troops, at}].
	var out: Array = []
	for key in _fronts:
		out.append(_fronts[key])
	return out


func boat_marks() -> int:
	return _boats.size()


func boat_index_at(p: Vector2, only_sinkable := true) -> int:
	## The sim's index of a trade boat near the screen point (one you could
	## sink, or any enemy one), -1 none.
	var best := -1
	var bd := maxf(BOAT_TAP_PX, r * 1.2)
	for key in _boats:
		var e: Dictionary = _boats[key]
		if not bool(e.get("trade", false)) or int(e["from"]) == 1:
			continue
		if only_sinkable and not bool(e.get("sink", false)):
			continue
		var d := hex_pos(e["at"]).distance_to(p)
		if d < bd:
			bd = d
			best = int(e["idx"])
	return best


func shell_marks() -> int:
	return _shells.size()


func set_strike(on: bool) -> void:
	## A strike is armed (or not): the range rings round your bombards show.
	strike_mode = on
	_bombards = []
	if on and sim != null:
		for i in sim.w * sim.h:
			if int(sim.owner[i]) == 1 and sim.building(i) == 5:
				_bombards.append(i)
	queue_redraw()


func labels() -> void:
	## Each player's name and troops at the middle of their land: the owned
	## cell nearest the centre of their cells, and the fronts' pills. A few
	## times a second at most.
	if sim == null or r <= 0.0:
		return
	var sum := {}
	var cnt := {}
	var n: int = sim.w * sim.h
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
	var teamed: bool = int(sim.teams()) > 0
	for p in range(1, sim.players.size()):
		var pl: Dictionary = sim.players[p]
		if not bool(pl.get("alive", false)) or not best.has(p):
			continue
		var tag := ""
		var tm := 0
		if p > 1 and float(sim.traitor_left(p)) > 0.0:
			tag = "traitor"
		elif teamed:
			tm = int(sim.team_of(p))
			tag = "team"
		elif p > 1 and bool(sim.allied(1, p)):
			tag = "ally"
		elif p == 1 and int(sim.ally_with(1)) > 0:
			tag = "ally"
		out.append({"u": LfSim.hex_center(int(best[p]), sim.w), "name": String(pl.get("name", "")), "troops": PcLandfall.short(sim.troops(p)), "col": LfLook.color(p), "me": p == 1, "tag": tag, "team": tm})
	if out != _labels:
		_labels = out
		queue_redraw()
	if strike_mode:
		set_strike(true)
	# The fronts: where each attack's wave is now (they glide there in tick()).
	var now := {}
	for a in sim.attacks():
		var key := int(a.get("from", 0)) * 64 + int(a.get("to", 0))
		var goal: Vector2 = a.get("at", Vector2.ZERO)
		var e: Dictionary = _fronts.get(key, {"at": goal})
		e["goal"] = goal
		e["troops"] = float(a.get("troops", 0.0))
		e["from"] = int(a.get("from", 0))
		e["to"] = int(a.get("to", 0))
		now[key] = e
	if now.size() != _fronts.size() or not now.is_empty():
		queue_redraw()
	_fronts = now


func label_marks() -> Array:
	## What each name carries (tests): [{name, tag, team}].
	var out: Array = []
	for l in _labels:
		out.append({"name": l["name"], "tag": l["tag"], "team": l["team"]})
	return out


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), LfLook.SEA, true)
	if sim == null:
		return
	if _need_full:
		pull()   # a new size: repaint before this frame shows it (taps need the new radius too)
	flush()
	if tex == null:
		return
	var scale := r / maxf(_ir, 0.01)
	var rect := Rect2(origin, Vector2(img.get_size()) * scale)
	draw_texture_rect(tex, rect, false, Color(1, 1, 1, 0.55) if dim else Color(1, 1, 1, 1))
	if dim or replay_on:
		return
	if hover_cell >= 0:
		_draw_hex_outline(hover_cell, hover_col)
	var fs := Kit.fs_caption()
	if strike_mode:
		_draw_rings()
	_draw_start()
	_draw_boats(fs)
	_draw_shells()
	_draw_labels(fs)
	_draw_fronts(fs)


func _draw_hex_outline(i: int, col: Color) -> void:
	var c := cell_pos(i)
	var pts := PackedVector2Array()
	for k in 7:
		var a := PI / 6.0 + float(k) * PI / 3.0
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	draw_polyline(pts, col, maxf(1.5, r * 0.16), true)


func ring_points(cell: int) -> PackedVector2Array:
	## Reach is counted in steps, so its true shape is a hexagon (a circle took
	## in land a strike refuses). Half a cell out, to hold the last ring of cells.
	var rad := (float(LfSim.STRIKE_R) * sqrt(3.0) + 1.0 / sqrt(3.0)) * r
	var pts := PackedVector2Array()
	for k in 7:
		var a := float(k) * PI / 3.0
		pts.append(cell_pos(cell) + Vector2(cos(a), sin(a)) * rad)
	return pts


func _draw_rings() -> void:
	## The strike's reach: a gold ring round each of your bombards.
	for i in _bombards:
		var c := cell_pos(int(i))
		draw_polyline(ring_points(int(i)), Color(LfLook.GOLD, 0.75), 1.5, true)
		draw_circle(c, maxf(3.0, r * 0.5), Color(LfLook.GOLD, 0.35))


func _draw_start() -> void:
	## Your flag at your start, and while you pick it a soft ring round it.
	if _capital < 0 or int(sim.owner[_capital]) != 1:
		return
	var c := cell_pos(_capital)
	if sim.picking():
		var k := 0.5 if Motion.reduced() else 0.5 + 0.5 * sin(_clock * 4.0)
		draw_arc(c, r * (1.6 + 0.4 * k), 0.0, TAU, 36, Color(LfLook.GOLD, 0.9 - 0.4 * k), 2.0, true)
	var id := String(look.get("flag", "none"))
	if id == "none" or id == "":
		return
	var h := maxf(11.0, r * 1.8)
	var f := maxf(5.0, r * 0.8)
	var base := c + Vector2(0, r * 0.2)
	var top := base - Vector2(0, h)
	draw_line(base, top, Color(UI.BG, 0.9), 3.0, true)
	draw_line(base, top, UI.TEXT, 1.5, true)
	var pts := PackedVector2Array()
	match id:
		"pennant":
			pts = PackedVector2Array([top, top + Vector2(f * 1.5, f * 0.5), top + Vector2(0, f)])
		"banner":
			pts = PackedVector2Array([top, top + Vector2(f * 1.5, 0), top + Vector2(f * 1.1, f * 0.5), top + Vector2(f * 1.5, f), top + Vector2(0, f)])
		"star":
			var m := top + Vector2(f * 0.9, f * 0.5)
			for k in 8:
				var a := float(k) * PI / 4.0
				pts.append(m + Vector2(cos(a), sin(a)) * (f * 0.7 if k % 2 == 0 else f * 0.28))
		"chevron":
			pts = PackedVector2Array([top, top + Vector2(f * 1.5, 0), top + Vector2(f * 0.8, f * 0.55), top + Vector2(f * 1.5, f), top + Vector2(0, f), top + Vector2(f * 0.7, f * 0.55)])
	if id == "ring":
		var m2 := top + Vector2(f * 0.8, f * 0.5)
		draw_circle(m2, f * 0.62, Color(UI.BG, 0.9))
		draw_arc(m2, f * 0.42, 0.0, TAU, 20, LfLook.human, maxf(1.5, f * 0.22), true)
		return
	if pts.size() >= 3:
		var ring := pts.duplicate()
		ring.append(pts[0])
		draw_colored_polygon(pts, LfLook.human)
		draw_polyline(ring, Color(UI.BG, 0.9), 1.5, true)


func _draw_labels(fs: int) -> void:
	var f := UI.SEMI
	var outline := maxi(3, int(fs * 0.3))
	var lh := float(fs) * 2.1
	var lw := float(fs) * 4.5
	var taken: Array = []   # label boxes so far: one that would overlap moves up or down a line or two, or waits
	var vis := Rect2(Vector2.ZERO, size).grow(-2.0)
	for l in _labels:
		var p := hex_pos(l["u"])
		if zoomed():
			if not vis.grow(lw).has_point(p):
				continue
		else:
			p = p.clamp(Vector2(lw, lh) * 0.5, (size - Vector2(lw, lh) * 0.5).max(Vector2(lw, lh) * 0.5))
		var home := p
		var placed := false
		for off in [0.0, 1.0, -1.0, 2.0, -2.0, 3.0, -3.0]:
			p = home + Vector2(0.0, lh * off)
			var box := Rect2(p - Vector2(lw * 0.5, lh * 0.5), Vector2(lw, lh))
			var hit := false
			for t in taken:
				hit = hit or (t as Rect2).intersects(box)
			if not hit:
				placed = true
				break
		if not placed and not bool(l.get("me", false)):
			continue   # a crowded continent: a name that has no room waits for a zoom
		if not placed:
			p = home
		taken.append(Rect2(p - Vector2(lw * 0.5, lh * 0.5), Vector2(lw, lh)))
		var name := String(l["name"])
		var tr := String(l["troops"])
		var nw := f.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var tw := f.get_string_size(tr, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var y0 := p.y - 2.0
		var y1 := p.y + float(fs) - 1.0
		draw_string_outline(f, Vector2(p.x - nw * 0.5, y0), name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, outline, UI.BG)
		draw_string(f, Vector2(p.x - nw * 0.5, y0), name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.TEXT)
		var tag := String(l.get("tag", ""))
		if tag != "":
			draw_mark(self, tag, int(l.get("team", 0)), Vector2(p.x - nw * 0.5 - float(fs) * 0.7, y0 - float(fs) * 0.32), float(fs) * 0.42, l["col"])
		# The troops on a dark pill so they read on every land colour (1.11.1:
		# your own red number vanished on your red land); yours in white.
		var pill := Rect2(Vector2(p.x - tw * 0.5 - 6.0, y1 - float(fs) * 0.86), Vector2(tw + 12.0, float(fs) * 1.18))
		draw_colored_polygon(UI.rounded_rect_poly(pill, pill.size.y * 0.5), Color(UI.INK, 0.82))
		var tc: Color = UI.TEXT if bool(l.get("me", false)) else (l["col"] as Color).lightened(0.25)
		draw_string(UI.REG, Vector2(p.x - tw * 0.5, y1), tr, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tc)


static func draw_mark(ci: CanvasItem, tag: String, team: int, c: Vector2, s: float, col: Color) -> void:
	## A small mark beside a name: team 1, 2, 3 are a disc, a diamond and a
	## triangle (shapes, so a colour-blind player reads them too), an ally a
	## ring, a traitor a warning triangle. Shared with the end card's names.
	match tag:
		"team":
			match team:
				1:
					ci.draw_circle(c, s, Color(UI.INK, 0.85))
					ci.draw_circle(c, s * 0.72, UI.TEXT)
				2:
					var d := PackedVector2Array([c + Vector2(0, -s * 1.15), c + Vector2(s * 1.15, 0), c + Vector2(0, s * 1.15), c + Vector2(-s * 1.15, 0)])
					ci.draw_colored_polygon(d, UI.TEXT)
					d.append(d[0])
					ci.draw_polyline(d, Color(UI.INK, 0.85), 1.2, true)
				_:
					var t := PackedVector2Array([c + Vector2(0, -s * 1.1), c + Vector2(s * 1.1, s * 0.9), c + Vector2(-s * 1.1, s * 0.9)])
					ci.draw_colored_polygon(t, UI.TEXT)
					t.append(t[0])
					ci.draw_polyline(t, Color(UI.INK, 0.85), 1.2, true)
		"ally":
			ci.draw_circle(c, s, Color(UI.INK, 0.85))
			ci.draw_arc(c, s * 0.7, 0.0, TAU, 16, UI.TEXT, maxf(1.5, s * 0.4), true)
		"traitor":
			var w := PackedVector2Array([c + Vector2(0, -s * 1.15), c + Vector2(s * 1.15, s * 0.95), c + Vector2(-s * 1.15, s * 0.95)])
			ci.draw_colored_polygon(w, UI.WARN)
			w.append(w[0])
			ci.draw_polyline(w, Color(UI.INK, 0.85), 1.2, true)
			ci.draw_line(c + Vector2(0, -s * 0.35), c + Vector2(0, s * 0.3), UI.INK, maxf(1.2, s * 0.28), true)


func _draw_fronts(fs: int) -> void:
	## A small dark pill at each front with the troops still in it: yours
	## with a red edge, one coming at you with a warning edge, the rest quiet.
	var small := maxi(fs - 2, 9)   # size-ok: a map mark, a step under the caption
	for key in _fronts:
		var e: Dictionary = _fronts[key]
		var from := int(e["from"])
		var to := int(e["to"])
		var p := hex_pos(e["at"])
		var tr := PcLandfall.short(float(e["troops"]))
		var tw := UI.REG.get_string_size(tr, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
		var pill := Rect2(p - Vector2(tw * 0.5 + 5.0, float(small) * 0.66), Vector2(tw + 10.0, float(small) * 1.32))
		var poly := UI.rounded_rect_poly(pill, pill.size.y * 0.5)
		var mine := from == 1
		var at_me := to == 1
		draw_colored_polygon(poly, Color(UI.INK, 0.86 if mine or at_me else 0.66))
		if mine or at_me:
			var ring := poly.duplicate()
			ring.append(poly[0])
			draw_polyline(ring, LfLook.color(1) if mine else UI.WARN, 1.5, true)
		var tc: Color = UI.TEXT if mine else (UI.WARN if at_me else LfLook.color(from).lightened(0.2))
		draw_string(UI.REG, Vector2(p.x - tw * 0.5, p.y + float(small) * 0.36), tr, HORIZONTAL_ALIGNMENT_LEFT, -1, small, tc)


func _draw_boats(fs: int) -> void:
	## An attack boat: a small hull in its owner's colour on a dark ring, with
	## its troops. A trade boat: a hollow gold hull with a crate, no troops
	## (and a ring when you could sink it).
	var s := maxf(3.5, r * 0.55)
	var small := maxi(fs - 2, 9)   # size-ok: a map mark, a step under the caption
	for key in _boats:
		var e: Dictionary = _boats[key]
		var p := hex_pos(e["at"])
		var d: Vector2 = Vector2(e["goal"]) - Vector2(e["at"])
		var ang := d.angle() if d.length_squared() > 0.0001 else 0.0
		var hull := PackedVector2Array([Vector2(s * 1.3, 0), Vector2(-s * 0.9, -s * 0.7), Vector2(-s * 0.6, 0), Vector2(-s * 0.9, s * 0.7)])
		var pts := PackedVector2Array()
		for q in hull:
			pts.append(p + q.rotated(ang))
		draw_circle(p, s * 1.45, Color(UI.INK, 0.8))
		if bool(e.get("trade", false)):
			var ring := pts.duplicate()
			ring.append(pts[0])
			draw_polyline(ring, LfLook.GOLD, maxf(1.5, s * 0.3), true)
			draw_rect(Rect2(p - Vector2(s * 0.28, s * 0.28), Vector2(s * 0.56, s * 0.56)), LfLook.GOLD, true)
			if bool(e.get("sink", false)):
				draw_arc(p, s * 2.1, 0.0, TAU, 20, UI.WARN, 1.5, true)
			continue
		draw_colored_polygon(pts, LfLook.color(int(e["from"])))
		if int(e["from"]) == 1:
			var tr := PcLandfall.short(float(e["troops"]))
			var tw := UI.REG.get_string_size(tr, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
			draw_string_outline(UI.REG, Vector2(p.x - tw * 0.5, p.y - s * 1.6), tr, HORIZONTAL_ALIGNMENT_LEFT, -1, small, 3, UI.BG)
			draw_string(UI.REG, Vector2(p.x - tw * 0.5, p.y - s * 1.6), tr, HORIZONTAL_ALIGNMENT_LEFT, -1, small, UI.TEXT)


func _draw_shells() -> void:
	## A shell in flight: a dark dot on an arc from the bombard to the target,
	## a faint ring where it will land. A landing ring grows for BOOM_S.
	var fly := float(LfSim.STRIKE_FLY_S)
	for sh in _shells:
		var a := cell_pos(int(sh.get("from", 0)))
		var b := cell_pos(int(sh.get("to", 0)))
		var t := clampf(float(sh.get("t", 0.0)) + (0.0 if Motion.reduced() else (_clock - _shells_at) / fly), 0.0, 1.0)
		var lift := a.distance_to(b) * 0.22
		var at := a.lerp(b, t) - Vector2(0, sin(t * PI) * lift)
		draw_arc(b, maxf(4.0, r * 1.2), 0.0, TAU, 20, Color(UI.WARN, 0.6), 1.5, true)
		for k in 4:
			var tt := maxf(0.0, t - float(k + 1) * 0.04)
			var tp := a.lerp(b, tt) - Vector2(0, sin(tt * PI) * lift)
			draw_circle(tp, maxf(1.5, r * 0.28) * (1.0 - float(k) * 0.18), Color(UI.TEXT, 0.35 - float(k) * 0.07))
		draw_circle(at, maxf(3.0, r * 0.45) + 1.5, Color(UI.INK, 0.9))
		draw_circle(at, maxf(3.0, r * 0.45), UI.TEXT)
	for bm in _booms:
		var k := clampf((_clock - float(bm["t0"])) / BOOM_S, 0.0, 1.0)
		var c := cell_pos(int(bm["cell"]))
		if Motion.reduced():
			draw_arc(c, r * 2.2, 0.0, TAU, 24, Color(UI.WARN, 0.8), 2.0, true)
		else:
			draw_arc(c, r * (0.6 + 2.2 * k), 0.0, TAU, 24, Color(UI.WARN, 0.9 * (1.0 - k)), 2.5, true)
			draw_circle(c, r * 1.2 * (1.0 - k), Color(UI.WARN, 0.35 * (1.0 - k)))


# ---- taps, zoom and pan ---------------------------------------------------------------

func _gui_input(e: InputEvent) -> void:
	## A phone's one finger arrives as the mouse; two fingers as screen touches
	## (and a pinch also as a magnify gesture where the platform sends one).
	var st := e as InputEventScreenTouch
	if st != null:
		_touch(st)
		return
	var sd := e as InputEventScreenDrag
	if sd != null:
		_touch_drag(sd)
		return
	var mg := e as InputEventMagnifyGesture
	if mg != null:
		accept_event()
		zoom_at(zoom * mg.factor, mg.position)
		return
	var pg := e as InputEventPanGesture
	if pg != null:
		accept_event()
		pan_by(-pg.delta * 12.0)
		return
	var b := e as InputEventMouseButton
	if b != null:
		accept_event()   # nothing falls through to the window behind
		_mouse_button(b)
		return
	var m := e as InputEventMouseMotion
	if m == null:
		return
	if Kit.desktop and m.button_mask == 0:   # a release that never came (Kit.let_go)
		_drag_btn = false
		_down = false
		_panning = false
	if _drag_btn:
		accept_event()
		pan_by(m.relative)
	elif _down:
		accept_event()
		if not _panning and zoomed() and m.position.distance_to(_down_at) > DRAG_SLOP:
			_panning = true       # a drag, not a tap: the map follows the finger
			_last_at = _down_at
		if _panning:
			pan_by(m.position - _last_at)
			_last_at = m.position
	elif Kit.desktop and m.button_mask == 0:
		var c := cell_at(m.position, 1.0)
		if c >= 0 and sim != null and sim.terrain[c] == LfSim.SEA:
			c = -1
		if c != hover_cell:
			hover_cell = c
			queue_redraw()
			hovered.emit(c, m.position)


func _mouse_button(b: InputEventMouseButton) -> void:
	if b.button_index == MOUSE_BUTTON_WHEEL_UP or b.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		if b.pressed:
			zoom_at(zoom * (1.18 if b.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.18), b.position)
		return
	if b.button_index == MOUSE_BUTTON_RIGHT or b.button_index == MOUSE_BUTTON_MIDDLE:
		_drag_btn = b.pressed
		return
	if b.button_index != MOUSE_BUTTON_LEFT:
		return
	if b.pressed:
		_down = _touches.size() < 2
		_panning = false
		_down_at = b.position
	elif _down:
		_down = false
		if not _panning and b.position.distance_to(_down_at) <= TAP_SLOP:
			tapped.emit(cell_at(_down_at, reach(1.15)), _down_at)
		_panning = false


func _touch(t: InputEventScreenTouch) -> void:
	accept_event()
	if t.pressed:
		_touches[t.index] = t.position
		if _touches.size() == 2:
			_start_pinch()
	else:
		_touches.erase(t.index)   # (_down is left alone: a mouse release may come before or after this)
		if _touches.size() < 2:
			_pinch_d = 0.0


func _start_pinch() -> void:
	## The second finger is down: any tap or pan the first one began is off.
	_down = false
	_panning = false
	var ps: Array = _touches.values()
	_pinch_d = maxf(1.0, (ps[0] as Vector2).distance_to(ps[1]))
	_pinch_c = ((ps[0] as Vector2) + (ps[1] as Vector2)) * 0.5


func _touch_drag(d: InputEventScreenDrag) -> void:
	accept_event()
	if not _touches.has(d.index):
		return
	_touches[d.index] = d.position
	if _touches.size() != 2:
		return
	var ps: Array = _touches.values()
	var dist := maxf(1.0, (ps[0] as Vector2).distance_to(ps[1]))
	var c := ((ps[0] as Vector2) + (ps[1] as Vector2)) * 0.5
	if _pinch_d > 0.0:
		zoom_at(zoom * dist / _pinch_d, c)
		pan_by(c - _pinch_c)
	_pinch_d = dist
	_pinch_c = c
