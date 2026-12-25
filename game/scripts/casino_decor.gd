class_name CasinoDecor
extends RefCounted
## The casino's shared look: Monte Carlo tables in a dark room (felt, walnut,
## brass, warm downlights, a vignette) with neon and chase bulbs only on slot
## cabinets and signs. Colours are the UI casino tokens (ui.gd); sounds are
## Kit.sfx (sfx.gd). Phones and computers share it; pages decide how much.
##
## How to use CasinoDecor
## Draw helpers (call from a CanvasItem's _draw; pass `self` as ci):
##   felt(ci, rect, radius)            table cloth: edge-dark felt, fine fibre, a lamp pool
##   wood_rail(ci, rect, radius, width) a walnut rail around rect (grain rings, lit top, dark lip)
##   leather_rail(ci, rect, radius, width) a padded armrest with a stitch line
##   brass_ring(ci, c, ri, ro)         a bevelled brass ring lit from the top left
##   brass_rect(ci, rect, radius, width) a bevelled brass frame round a rounded rect
##   neon_line(ci, pts, col, w, on)    a neon tube: faint wide glow, hot core; on 0..1 dims it
##   neon_text(ci, font, pos, text, size, col, on) neon lettering (glow outlines, then the core)
##   bulbs(ci, rect, spacing, phase, col, radius) chase bulbs round rect (its corners rounded
##                                     by radius); every third lit, moved by phase
##                                     (phase -1 lights all; Reduce Motion lights all)
##   vignette(ci, rect)                the dark room: clear centre to UI.VIGNETTE at the edges
##   light_pool(ci, c, r)              a warm downlight pool on the floor or a table
##   printed_arc_text(ci, c, radius, a0, a1, text, size, col) felt print spread along an arc
##   carpet(ci, rect, phase)           patterned casino carpet (a cached tile; phase scrolls it)
##   marquee(ci, rect, text, phase, size) a lit sign: dark box, brass frame, bulbs, neon title
##   felt_texture()                    the cached fibre tile felt() uses (white, alpha noise)
##   warm()                            makes the textures on a worker thread (the casino opening)
##   tile(ci, tex, rect, offset, modulate) cover rect with copies of a texture
## Nodes:
##   CasinoDecor.Lights.new(spacing, inset, col) a Control that runs chase bulbs round its
##                                     edge at 12 fps; flash(seconds) for a big win
##   CasinoDecor.mute_button()         the speaker button: toggles Game.ui["cas_mute"], all
##                                     buttons stay in step, ambience follows
## Motion (Motion.d(), Reduce Motion jumps straight to the end):
##   flip_card(node, face_fn, sound)   squeeze to the edge, call face_fn, open again
##   deal_to(node, from, to, delay)    slide a card from the shoe to its spot with a tilt
##   chip_slide(node, to, delay, sound) slide a chip in and drop the last 6 px with a click
## Sounds: Kit.sfx.play("chip") etc. (names in Sfx.CASINO); Kit.sfx.ambience(true/false).
## Every sound is a one-shot: "wheel_spin" (1.2 s) and "reel_spin" (0.9 s) don't
## loop and have no stop, so play them again while a wheel or reel runs.

const LIGHT_ANGLE := -PI * 0.75   # every bevel is lit from the top left
const FIBRE_TILE := 128
const CARPET_TILE := 96
const RADIAL_SIZE := 256   # big enough that a stretched glow shows no steps (and dithered)
# The glows the casino draws, made ahead by warm(): [power, invert].
const WARM_RADIALS := [[0.5, false], [0.6, false], [0.7, false], [0.8, false], [1.2, false],
	[1.3, false], [1.4, false], [1.5, false], [1.6, false], [1.8, false], [1.6, true]]

static var _fibre: ImageTexture
static var _radial := {}
static var _carpet: ImageTexture
static var _imgs := {}          # images warm() made, waiting to become textures
static var _warm_task := -1
static var _imgs_lock := Mutex.new()


# ---- textures (made once) -----------------------------------------------------------

static func warm() -> void:
	## Makes the casino's textures (fibre, carpet, glows) on a worker thread,
	## so the first table drawn doesn't wait for them. Safe to call often:
	## once is enough. The textures are still made on the spot if a draw
	## needs one first.
	if _warm_task >= 0 or _fibre != null:
		return
	_warm_task = WorkerThreadPool.add_task(_warm_build)


static func _warm_build() -> void:
	var out := {"fibre": _fibre_image(), "carpet": _carpet_image()}
	for k in WARM_RADIALS:
		out[_rkey(float(k[0]), bool(k[1]))] = _radial_image(float(k[0]), bool(k[1]))
	_imgs_lock.lock()
	_imgs = out
	_imgs_lock.unlock()


static func _take(key: String) -> Image:
	## An image warm() already made (or null). A finished worker is joined here.
	if _warm_task >= 0 and WorkerThreadPool.is_task_completed(_warm_task):
		WorkerThreadPool.wait_for_task_completion(_warm_task)
		_warm_task = -2   # done: never start again
	_imgs_lock.lock()
	var img: Image = _imgs.get(key)
	_imgs.erase(key)
	_imgs_lock.unlock()
	return img


static func felt_texture() -> ImageTexture:
	## A seamless fibre tile: white with noise in its alpha, so it lightens and
	## darkens any felt colour a hair. The noise is stretched sideways (the
	## nap of real baize). Fixed seed: every run looks the same.
	if _fibre == null:
		var img := _take("fibre")
		_fibre = ImageTexture.create_from_image(img if img != null else _fibre_image())
	return _fibre


static func _fibre_image() -> Image:
	var n := FastNoiseLite.new()
	n.seed = 11
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n.frequency = 0.3
	n.fractal_octaves = 2
	# Few columns, many rows, then widened: long thin threads lying across.
	var src := n.get_seamless_image(FIBRE_TILE / 4, FIBRE_TILE)
	src.resize(FIBRE_TILE, FIBRE_TILE, Image.INTERPOLATE_BILINEAR)
	var fine := FastNoiseLite.new()
	fine.seed = 23
	fine.noise_type = FastNoiseLite.TYPE_SIMPLEX
	fine.frequency = 0.5
	var grain := fine.get_seamless_image(FIBRE_TILE, FIBRE_TILE)
	var img := Image.create(FIBRE_TILE, FIBRE_TILE, false, Image.FORMAT_LA8)
	for y in FIBRE_TILE:
		for x in FIBRE_TILE:
			var v := src.get_pixel(x, y).r * 0.75 + grain.get_pixel(x, y).r * 0.25
			# Light threads above the middle, dark below.
			var w := 1.0 if v > 0.5 else 0.0
			img.set_pixel(x, y, Color(w, w, w, clampf(absf(v - 0.5) * 2.4, 0.0, 1.0)))
	return img


static func _rkey(power: float, invert: bool) -> String:
	return "%s_%s" % [power, invert]


static func radial_texture(power := 1.0, invert := false) -> ImageTexture:
	## A white disc whose alpha fades from the centre (1) to the edge (0), or
	## the other way round with invert. Stretch it over any rect.
	var key := _rkey(power, invert)
	if not _radial.has(key):
		var img := _take(key)
		_radial[key] = ImageTexture.create_from_image(img if img != null else _radial_image(power, invert))
	return _radial[key]


static func _radial_image(power: float, invert: bool) -> Image:
	## Made a quarter at a time (the disc is the same in each), with a hair
	## of fixed dither so a big soft glow shows no rings.
	var s := RADIAL_SIZE
	var h := s / 2
	var data := PackedByteArray()
	data.resize(s * s * 2)
	for y in h:
		for x in h:
			var d := Vector2(x + 0.5 - h, y + 0.5 - h).length() / float(h)
			var a := pow(clampf(1.0 - d, 0.0, 1.0), power)
			if invert:
				a = pow(clampf(d / 1.4142, 0.0, 1.0), power)
			var dith := (float((x * 7 + y * 13) % 8) / 8.0 - 0.4375) / 255.0   # ordered, +-half a step
			var q := clampi(int(roundf((a + dith) * 255.0)), 0, 255)
			var top := y * s
			var bottom := (s - 1 - y) * s
			for i in [(top + x) * 2, (top + s - 1 - x) * 2, (bottom + x) * 2, (bottom + s - 1 - x) * 2]:
				data[i] = 255
				data[i + 1] = q
	return Image.create_from_data(s, s, false, Image.FORMAT_LA8, data)


static func _carpet_texture() -> ImageTexture:
	## The carpet tile: a diamond lattice with a small sun of rays in each
	## diamond, in the carpet's two greens and a brass thread.
	if _carpet == null:
		var img := _take("carpet")
		_carpet = ImageTexture.create_from_image(img if img != null else _carpet_image())
	return _carpet


static func _carpet_image() -> Image:
	var s := CARPET_TILE
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var h := s * 0.5
	for y in s:
		for x in s:
			var px := Vector2(x + 0.5, y + 0.5)
			var col: Color = UI.CARPET
			# Diamond lattice: |dx| + |dy| distance to the tile centre.
			var dd := absf(px.x - h) + absf(px.y - h)
			if dd < h * 0.92:
				col = UI.CARPET_MOTIF
			if absf(dd - h) < 1.2:
				col = UI.CARPET_LINE.darkened(0.35)
			# A small sun in the middle: a disc and eight rays.
			var r := px.distance_to(Vector2(h, h))
			var ang := atan2(px.y - h, px.x - h)
			if r < 4.5:
				col = UI.CARPET_LINE
			elif r < s * 0.22 and absf(sin(ang * 4.0)) < 0.12:
				col = UI.CARPET_LINE.darkened(0.2)
			img.set_pixel(x, y, col)
	return img


static func tile(ci: CanvasItem, tex: Texture2D, rect: Rect2, offset := Vector2.ZERO, modulate := Color.WHITE) -> void:
	## Cover rect with copies of tex (the last row and column cut to fit),
	## shifted by offset. Plain draws, so the item's texture_repeat (and its
	## children's) stays untouched.
	var ts := tex.get_size()
	if ts.x <= 0.0 or ts.y <= 0.0 or rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var o := Vector2(fposmod(offset.x, ts.x), fposmod(offset.y, ts.y))
	var y := rect.position.y - (ts.y - o.y if o.y > 0.0 else 0.0)
	while y < rect.end.y:
		var x := rect.position.x - (ts.x - o.x if o.x > 0.0 else 0.0)
		while x < rect.end.x:
			var cell := Rect2(Vector2(x, y), ts).intersection(rect)
			if cell.size.x > 0.0 and cell.size.y > 0.0:
				ci.draw_texture_rect_region(tex, cell, Rect2(cell.position - Vector2(x, y), cell.size), modulate)
			x += ts.x
		y += ts.y


static func tile_clipped(ci: CanvasItem, tex: Texture2D, rect: Rect2, poly: PackedVector2Array, modulate := Color.WHITE) -> void:
	## Like tile(), but cut to a convex outline (a rounded rect): whole tiles
	## inside it draw plainly, the few on its edge as clipped polygons.
	var ts := tex.get_size()
	if ts.x <= 0.0 or ts.y <= 0.0 or rect.size.x <= 0.0 or rect.size.y <= 0.0 or poly.size() < 3:
		return
	var y := rect.position.y
	while y < rect.end.y:
		var x := rect.position.x
		while x < rect.end.x:
			var cell := Rect2(Vector2(x, y), ts).intersection(rect)
			var inside := true
			for c in [cell.position, Vector2(cell.end.x, cell.position.y), cell.end, Vector2(cell.position.x, cell.end.y)]:
				if not Geometry2D.is_point_in_polygon(c, poly):
					inside = false
					break
			if inside:
				ci.draw_texture_rect_region(tex, cell, Rect2(cell.position - Vector2(x, y), cell.size), modulate)
			else:
				for part in Geometry2D.intersect_polygons(UI.rect_poly(cell), poly):
					var pts: PackedVector2Array = part
					# (a sliver at a corner can't be drawn as a polygon: skipped)
					if pts.size() >= 3 and not Geometry2D.triangulate_polygon(pts).is_empty():
						ci.draw_colored_polygon(pts, modulate, _uvs(pts, Vector2(x, y), ts), tex)
			x += ts.x
		y += ts.y


static func _uvs(pts: PackedVector2Array, origin: Vector2, scale: Vector2) -> PackedVector2Array:
	var uv := PackedVector2Array()
	uv.resize(pts.size())
	for i in pts.size():
		uv[i] = (pts[i] - origin) / scale
	return uv


static func _ok(rect: Rect2, radius: float) -> bool:
	## Not laid out yet (a first frame): nothing to draw.
	return rect.size.x > radius * 2.0 + 2.0 and rect.size.y > radius * 2.0 + 2.0


# ---- cloth, wood, leather, brass ---------------------------------------------------------

static func felt(ci: CanvasItem, rect: Rect2, radius := 16.0) -> void:
	## Table felt: the dark edge colour, a warm lamp pool lifting the middle,
	## fine fibre over it and a soft shadow just inside the edge.
	radius = maxf(1.0, radius)   # square corners still need distinct points
	if not _ok(rect, radius):
		return
	var poly := UI.rounded_rect_poly(rect, radius)
	ci.draw_colored_polygon(poly, UI.FELT_EDGE)
	var uv := _uvs(poly, rect.position, rect.size)
	ci.draw_colored_polygon(poly, UI.FELT_MID, uv, radial_texture(0.6))
	ci.draw_colored_polygon(poly, Color(UI.FELT_LAMP, 0.55), uv, radial_texture(1.6))
	# Fibre over the whole cloth, cut to its rounded edge.
	tile_clipped(ci, felt_texture(), rect, poly, Color(1, 1, 1, 0.12))
	# Shadow under the rail: two thin dark rings just inside.
	ci.draw_polyline(closed(UI.rounded_rect_poly(rect.grow(-1.0), maxf(0.0, radius - 1.0))), Color(UI.INK, 0.45), 2.0, true)
	ci.draw_polyline(closed(UI.rounded_rect_poly(rect.grow(-3.0), maxf(0.0, radius - 3.0))), Color(UI.INK, 0.18), 3.0, true)


static func wood_rail(ci: CanvasItem, rect: Rect2, radius := 20.0, width := 14.0) -> void:
	## A polished walnut rail inside rect, `width` deep (a ring: draw the felt
	## inside it afterwards): rings 1 px apart in grain tones, long grain
	## streaks, varnish along the top, a dark lip on the inside.
	if not _ok(rect, radius):
		return
	ci.draw_colored_polygon(UI.rounded_rect_poly(rect.grow(1.0), radius + 1.0), Color(UI.INK, 0.55))   # drop shadow
	var n := int(maxf(2.0, width))
	for i in n:
		var g := float(i)
		var t := 0.5 + 0.5 * sin(g * 0.9 + sin(g * 0.23) * 3.0)
		# Rounded: lighter in the middle of the rail's profile, darker at its edges.
		# The crown sits a little outside the middle, where the light lands.
		var prof := sin(PI * pow((g + 0.5) / float(n), 0.85))
		var col := UI.WALNUT_DARK.lerp(UI.WALNUT, minf(1.0, prof * 1.25)).lerp(UI.WALNUT_GRAIN, t * 0.55 * prof)
		var rr := rect.grow(-g - 0.5)
		ci.draw_polyline(closed(UI.rounded_rect_poly(rr, maxf(1.0, radius - g - 0.5))), col, 1.6, true)
	# Grain: faint long streaks along the straight runs, the same every time.
	var h := absi(int(rect.size.x * 7.0 + rect.size.y * 13.0))
	for k in 14:
		h = (h * 1103515245 + 12345) & 0x7fffffff
		var side := k % 4
		var depth := 2.0 + float(h % 100) / 100.0 * maxf(1.0, width - 4.0)
		var along := float((h >> 8) % 1000) / 1000.0
		var span := 0.12 + float((h >> 4) % 100) / 400.0
		var gc := Color(UI.WALNUT_GRAIN.lightened(0.1), 0.22) if k % 3 != 0 else Color(UI.WALNUT_DARK, 0.5)
		var a: Vector2
		var b: Vector2
		var run_x := maxf(0.0, rect.size.x - radius * 2.0)
		var run_y := maxf(0.0, rect.size.y - radius * 2.0)
		match side:
			0:
				a = Vector2(rect.position.x + radius + run_x * along * (1.0 - span), rect.position.y + depth)
				b = a + Vector2(run_x * span, 0)
			1:
				a = Vector2(rect.position.x + radius + run_x * along * (1.0 - span), rect.end.y - depth)
				b = a + Vector2(run_x * span, 0)
			2:
				a = Vector2(rect.position.x + depth, rect.position.y + radius + run_y * along * (1.0 - span))
				b = a + Vector2(0, run_y * span)
			_:
				a = Vector2(rect.end.x - depth, rect.position.y + radius + run_y * along * (1.0 - span))
				b = a + Vector2(0, run_y * span)
		ci.draw_line(a, b, gc, 1.0, true)
	# Varnish: a bright line on the outer top edge and a soft sheen on the crown.
	ci.draw_polyline(CasinoGame._top_edge(rect.grow(-1.5), maxf(1.0, radius - 1.5)), Color(UI.BRASS_GLINT, 0.3), 1.2, true)
	ci.draw_polyline(CasinoGame._top_edge(rect.grow(-width * 0.35), maxf(1.0, radius - width * 0.35)), Color(UI.BRASS_GLINT, 0.12), maxf(1.0, width * 0.18), true)
	var inner := rect.grow(-width)
	if _ok(inner, maxf(0.0, radius - width)):
		ci.draw_polyline(closed(UI.rounded_rect_poly(inner.grow(0.5), maxf(0.0, radius - width + 0.5))), UI.WALNUT_DARK.darkened(0.5), 1.5, true)


static func leather_rail(ci: CanvasItem, rect: Rect2, radius := 20.0, width := 12.0) -> void:
	## A padded leather armrest `width` wide just inside rect (a ring: draw
	## what sits inside it afterwards): a soft round crown, a sheen along the
	## top and a stitch line of short dashes down the middle.
	if not _ok(rect, radius):
		return
	ci.draw_colored_polygon(UI.rounded_rect_poly(rect.grow(1.0), radius + 1.0), Color(UI.INK, 0.55))   # drop shadow
	var n := int(maxf(2.0, width))
	for i in n:
		var g := float(i)
		var prof := sin(PI * pow((g + 0.5) / float(n), 0.85))   # padded: a soft round crown
		var col := UI.LEATHER.darkened(0.35).lerp(UI.LEATHER.lerp(UI.STITCH, 0.4), prof)
		ci.draw_polyline(closed(UI.rounded_rect_poly(rect.grow(-g - 0.5), maxf(1.0, radius - g - 0.5))), col, 1.6, true)
	var mid := rect.grow(-width * 0.5)
	ci.draw_polyline(CasinoGame._top_edge(rect.grow(-width * 0.3), maxf(1.0, radius - width * 0.3)), Color(UI.STITCH.lightened(0.3), 0.25), maxf(1.0, width * 0.2), true)
	var pts := closed(UI.rounded_rect_poly(mid, maxf(1.0, radius - width * 0.5), 10))
	_dashes(ci, pts, 4.0, 3.0, Color(UI.STITCH, 0.9), 1.0)
	var inner := rect.grow(-width)
	if _ok(inner, maxf(0.0, radius - width)):
		ci.draw_polyline(closed(UI.rounded_rect_poly(inner, maxf(0.0, radius - width))), Color(UI.INK, 0.7), 1.5, true)


static func brass_ring(ci, c: Vector2, ri: float, ro: float) -> void:
	## A bevelled brass ring from radius ri to ro, lit from the top left, with
	## a sharp glint where the light hits.
	var seg := clampi(int(ro * 0.8), 24, 96)
	for i in seg:
		var a0 := TAU * float(i) / float(seg)
		var a1 := TAU * float(i + 1) / float(seg)
		var c0 := UI.BRASS_LO.lerp(UI.BRASS_HI, 0.5 + 0.5 * cos(a0 - LIGHT_ANGLE))
		var c1 := UI.BRASS_LO.lerp(UI.BRASS_HI, 0.5 + 0.5 * cos(a1 - LIGHT_ANGLE))
		var d0 := Vector2.from_angle(a0)
		var d1 := Vector2.from_angle(a1)
		ci.draw_polygon(PackedVector2Array([c + d0 * ri, c + d0 * ro, c + d1 * ro, c + d1 * ri]),
			PackedColorArray([c0, c0, c1, c1]))
	var w := maxf(1.0, (ro - ri) * 0.3)
	ci.draw_arc(c, (ri + ro) * 0.5, LIGHT_ANGLE - 0.35, LIGHT_ANGLE + 0.35, 10, Color(UI.BRASS_GLINT, 0.8), w, true)
	ci.draw_arc(c, ro, 0.0, TAU, seg, Color(UI.BRASS_LO.darkened(0.4), 0.8), 1.0, true)


static func brass_rect(ci: CanvasItem, rect: Rect2, radius := 12.0, width := 3.0) -> void:
	## A bevelled brass frame `width` wide just inside rect, each side lit by
	## how much it faces the top-left light.
	radius = maxf(radius, width + 1.0)   # the inner edge keeps a real curve
	if not _ok(rect, radius):
		return
	var seg := 6
	var outer := UI.rounded_rect_poly(rect, radius, seg)
	var inner := UI.rounded_rect_poly(rect.grow(-width), maxf(0.0, radius - width), seg)
	var n := outer.size()
	var angles := PackedFloat32Array()
	for k in 4:   # the corner order rounded_rect_poly uses
		var base := [-PI / 2.0, 0.0, PI / 2.0, PI][k] as float
		for i in seg + 1:
			angles.append(base + (PI / 2.0) * float(i) / float(seg))
	for i in n:
		var j := (i + 1) % n
		# The outward normal of this point: its corner angle.
		var ca := UI.BRASS_LO.lerp(UI.BRASS_HI, 0.5 + 0.5 * cos(angles[i] - LIGHT_ANGLE))
		var cb := UI.BRASS_LO.lerp(UI.BRASS_HI, 0.5 + 0.5 * cos(angles[j] - LIGHT_ANGLE))
		ci.draw_polygon(PackedVector2Array([outer[i], outer[j], inner[j], inner[i]]), PackedColorArray([ca, cb, cb, ca]))
	ci.draw_polyline(CasinoGame._top_edge(rect.grow(-width * 0.5), maxf(1.0, radius - width * 0.5)), Color(UI.BRASS_GLINT, 0.35), maxf(1.0, width * 0.3), true)


# ---- light: neon, bulbs, room ---------------------------------------------------------

static func neon_line(ci, pts: PackedVector2Array, col: Color = UI.NEON, w := 3.0, on := 1.0) -> void:
	## A neon tube along pts: four wide faint strokes, then a hot pale core.
	## `on` 0..1 dims the whole tube (a flicker is on = 0.4 for 60 ms).
	if pts.size() < 2:
		return
	for i in 4:
		ci.draw_polyline(pts, Color(col, 0.07 * float(i + 1) * on), w + float(4 - i) * 5.0, true)
	ci.draw_polyline(pts, Color(col, 0.9 * on), w, true)
	ci.draw_polyline(pts, Color(_core(col), on), maxf(1.0, w * 0.45), true)


static func neon_text(ci: CanvasItem, font: Font, pos: Vector2, text: String, size: int, col: Color = UI.NEON, on := 1.0, width := -1.0) -> void:
	## Neon lettering with its baseline at pos (centred in `width` if given):
	## three glow outlines, then the coloured letter and a pale core.
	var f: Font = font if font != null else UI.DISPLAY
	var al := HORIZONTAL_ALIGNMENT_CENTER if width > 0.0 else HORIZONTAL_ALIGNMENT_LEFT
	# A computer: more, thinner, fainter halos (a soft bloom, no banding);
	# phones keep three passes.
	var glow := [[22, 0.035], [17, 0.05], [13, 0.07], [9, 0.1], [6, 0.14], [3, 0.2]] if Kit.desktop else [[20, 0.08], [12, 0.16], [5, 0.32]]
	for g in glow:
		ci.draw_string_outline(f, pos, text, al, width, size, int(g[0]), Color(col, float(g[1]) * on))
	ci.draw_string_outline(f, pos, text, al, width, size, 2, Color(col, 0.95 * on))
	ci.draw_string(f, pos, text, al, width, size, Color(_core(col), on))


static func bulbs(ci: CanvasItem, rect: Rect2, spacing := 18.0, phase := 0, col: Color = UI.BULB_ON, radius := 0.0) -> int:
	## Chase bulbs every `spacing` px round rect (clockwise from the top left),
	## round its corners when radius > 0. Every third bulb is lit and the
	## pattern moves with phase; phase -1 (a big win) or Reduce Motion lights
	## them all, -2 puts them all out. Returns the bulb count.
	var per := 2.0 * (rect.size.x + rect.size.y)
	if per <= 0.0:
		return 0
	var n := maxi(4, int(per / maxf(6.0, spacing)))
	radius = clampf(radius, 0.0, minf(rect.size.x, rect.size.y) * 0.5)
	var run := per - (8.0 - TAU) * radius   # the rounded edge's real length
	var step := run / float(n)
	var r := clampf(spacing * 0.17, 2.0, 4.0)
	var all := phase == -1 or (phase >= 0 and Motion.reduced())
	for i in n:
		var p := _perimeter_point(rect, float(i) * step) if radius <= 0.0 else _rounded_point(rect, radius, float(i) * step)
		var lit := phase != -2 and (all or (i + phase) % 3 == 0)
		if lit:
			ci.draw_circle(p, r * 2.4, Color(col, 0.18))
			ci.draw_circle(p, r * 1.5, Color(col, 0.35))
			ci.draw_circle(p, r, col)
			ci.draw_circle(p + Vector2(-r * 0.3, -r * 0.3), r * 0.4, Color(UI.BRASS_GLINT, 0.9))
		else:
			ci.draw_circle(p, r, UI.BULB_OFF)
			ci.draw_circle(p + Vector2(-r * 0.3, -r * 0.3), r * 0.35, Color(UI.BRASS_GLINT, 0.15))
	return n


static func vignette(ci: CanvasItem, rect: Rect2, strength := 0.75) -> void:
	## The dark room: clear in the middle, UI.VIGNETTE at the edges.
	## A strength over 0.75 lays a second, fainter pass on (alpha can't pass 1).
	var k := clampf(strength / 0.75, 0.0, 2.0)
	ci.draw_texture_rect(radial_texture(1.6, true), rect, false, Color(UI.VIGNETTE, minf(k, 1.0)))
	if k > 1.0:
		ci.draw_texture_rect(radial_texture(1.6, true), rect, false, Color(UI.VIGNETTE, k - 1.0))


static func light_pool(ci: CanvasItem, c: Vector2, r: float, strength := 0.1) -> void:
	## A warm downlight's pool, a soft ellipse a little wider than tall.
	var rr := Rect2(c - Vector2(r, r * 0.8), Vector2(r * 2.0, r * 1.6))
	ci.draw_texture_rect(radial_texture(1.4), rr, false, Color(UI.LAMP_WARM, strength))


static func printed_arc_text(ci: CanvasItem, c: Vector2, radius: float, a0: float, a1: float, text: String, size := 14, col: Color = UI.FELT_INK) -> void:
	## Felt print along an arc from angle a0 to a1 (radians, clockwise),
	## letter-spaced to fill it (up to a third of the size), smaller if it
	## would not fit. On the lower half (a smile) it still reads left to right.
	var f: Font = UI.DISPLAY
	var span := absf(a1 - a0) * radius
	if span <= 0.0 or text == "":
		return
	var fs := size
	var widths: Array = []
	var total := 0.0
	for attempt in 4:
		widths.clear()
		total = 0.0
		for ch in text:
			var w := f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			widths.append(w)
			total += w
		if total <= span or fs <= 8:
			break
		fs = maxi(8, int(float(fs) * span / total))
	var gap := 0.0
	if text.length() > 1:
		gap = clampf((span - total) / float(text.length() - 1), 0.0, float(fs) * 0.33)
	var full := total + gap * float(text.length() - 1)
	var a_mid := (a0 + a1) * 0.5
	var lower := sin(a_mid) > 0.0
	var dir := -1.0 if lower else 1.0
	var a := a_mid - dir * full * 0.5 / radius
	for i in text.length():
		var w: float = widths[i]
		var am := a + dir * w * 0.5 / radius
		var p := c + Vector2(cos(am), sin(am)) * radius
		ci.draw_set_transform(p, am - PI / 2.0 if lower else am + PI / 2.0)
		ci.draw_string(f, Vector2(-w * 0.5, float(fs) * 0.35), text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		a += dir * (w + gap) / radius
	ci.draw_set_transform(Vector2.ZERO, 0.0)


static func carpet(ci: CanvasItem, rect: Rect2, phase := 0.0) -> void:
	## Casino carpet over rect: the cached diamond-and-sun tile, scrolled
	## down by phase px (a slow walk-in), darker towards the top (far away).
	tile(ci, _carpet_texture(), rect, Vector2(0, phase))
	# Distance: the far half fades into the dark.
	var top := Rect2(rect.position, Vector2(rect.size.x, rect.size.y * 0.6))
	var cols := PackedColorArray([Color(UI.VIGNETTE, 0.7), Color(UI.VIGNETTE, 0.7), Color(UI.VIGNETTE, 0.0), Color(UI.VIGNETTE, 0.0)])
	ci.draw_polygon(UI.rect_poly(top), cols)


static func marquee(ci: CanvasItem, rect: Rect2, text: String, phase := 0, size := 0, col: Color = UI.NEON) -> void:
	## A lit sign: a dark box in a brass frame, chase bulbs inside the frame
	## and the title in neon. size 0 fits the title to the box.
	if not _ok(rect, 8.0):
		return
	ci.draw_colored_polygon(UI.rounded_rect_poly(rect, 10.0), UI.WALNUT_DARK.darkened(0.4))
	brass_rect(ci, rect, 10.0, 3.0)
	var inner := rect.grow(-10.0)
	bulbs(ci, inner, 16.0, phase)
	var fs := size if size > 0 else int(clampf(inner.size.y * 0.5, 14.0, 72.0))
	var f: Font = UI.DISPLAY
	var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var room := inner.size.x - 28.0
	if tw > room and room > 0.0:
		fs = maxi(10, int(float(fs) * room / tw))
	var base := inner.position.y + inner.size.y * 0.5 + float(fs) * 0.36
	neon_text(ci, f, Vector2(inner.position.x, base), text, fs, col, 1.0, inner.size.x)


# ---- small drawing tools -------------------------------------------------------------

static func _core(col: Color) -> Color:
	## A neon tube's hot centre: the colour run most of the way to white.
	return UI.NEON_CORE if col == UI.NEON else col.lerp(Color.WHITE, 0.6)


static func closed(pts: PackedVector2Array) -> PackedVector2Array:
	var p := pts.duplicate()
	if p.size() > 0:
		p.append(p[0])
	return p


static func _dashes(ci: CanvasItem, pts: PackedVector2Array, dash: float, gap: float, col: Color, w: float) -> void:
	## A dashed line along a polyline (stitching, printed rings).
	var on := true
	var left := dash
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var seg := a.distance_to(b)
		var pos := 0.0
		while pos < seg:
			var step := minf(left, seg - pos)
			if on:
				ci.draw_line(a.lerp(b, pos / seg), a.lerp(b, (pos + step) / seg), col, w, true)
			pos += step
			left -= step
			if left <= 0.0:
				on = not on
				left = dash if on else gap


static func _rounded_point(r: Rect2, rad: float, d: float) -> Vector2:
	## The point d px along a rounded rect's edge, clockwise from the top
	## left (where the top's straight run starts).
	var w := r.size.x - 2.0 * rad
	var h := r.size.y - 2.0 * rad
	var arc := PI * 0.5 * rad
	d = fposmod(d, 2.0 * (w + h) + 4.0 * arc)
	# [length, start, direction or corner centre, start angle]
	var p := r.position
	var e := r.end
	var parts := [
		[w, Vector2(p.x + rad, p.y), Vector2.RIGHT],
		[arc, Vector2(e.x - rad, p.y + rad), -PI * 0.5],
		[h, Vector2(e.x, p.y + rad), Vector2.DOWN],
		[arc, Vector2(e.x - rad, e.y - rad), 0.0],
		[w, Vector2(e.x - rad, e.y), Vector2.LEFT],
		[arc, Vector2(p.x + rad, e.y - rad), PI * 0.5],
		[h, Vector2(p.x, e.y - rad), Vector2.UP],
		[arc, Vector2(p.x + rad, p.y + rad), PI],
	]
	for part in parts:
		var L: float = part[0]
		if d <= L or part == parts[parts.size() - 1]:
			if part[2] is Vector2:
				return (part[1] as Vector2) + (part[2] as Vector2) * d
			var a: float = float(part[2]) + d / maxf(0.001, rad)
			return (part[1] as Vector2) + Vector2(cos(a), sin(a)) * rad
		d -= L
	return p


static func _perimeter_point(r: Rect2, d: float) -> Vector2:
	## The point d px along rect's edge, clockwise from the top left.
	var w := r.size.x
	var h := r.size.y
	d = fposmod(d, 2.0 * (w + h))
	if d < w:
		return r.position + Vector2(d, 0)
	d -= w
	if d < h:
		return r.position + Vector2(w, d)
	d -= h
	if d < w:
		return r.position + Vector2(w - d, h)
	d -= w
	return r.position + Vector2(0, h - d)


# ---- motion -------------------------------------------------------------------------

static func flip_card(node: Control, face_fn: Callable, sound := true) -> void:
	## Turn a card over: squeeze it to its edge, call face_fn (show the face),
	## open it again. Reduce Motion: the face just appears.
	if sound:
		Kit.sound("card_flip")
	if Motion.reduced():
		face_fn.call()
		return
	node.pivot_offset = node.size * 0.5
	var t := Motion.tween(node, "flip").set_trans(Tween.TRANS_QUAD)
	t.tween_property(node, "scale:x", 0.0, Motion.d(0.11)).set_ease(Tween.EASE_IN)
	t.tween_callback(face_fn)
	t.tween_property(node, "scale:x", 1.0, Motion.d(0.13)).set_ease(Tween.EASE_OUT)


static func deal_to(node: Control, from: Vector2, to: Vector2, delay := 0.0) -> void:
	## Deal a card: it leaves `from` (the shoe) after `delay` s, slides to
	## `to` (quint out, 0.32 s) and settles with a tiny random tilt. Positions
	## are in the parent's space. Reduce Motion: it is simply there.
	if Motion.reduced():
		node.position = to
		node.rotation = 0.0
		Kit.sound("card_deal")
		return
	node.pivot_offset = node.size * 0.5
	node.position = from
	node.rotation = -0.3
	var tilt := randf_range(-0.03, 0.03)
	var t := Motion.tween(node, "deal").set_parallel(false)
	if delay > 0.0:
		t.tween_interval(delay)
	t.tween_callback(func(): Kit.sound("card_deal"))
	t.tween_property(node, "position", to, Motion.d(0.32)).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(node, "rotation", tilt, Motion.d(0.32)).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)


static func chip_slide(node: Control, to: Vector2, delay := 0.0, sound := "chip_stack") -> void:
	## Slide a chip (or a stack) to `to` in the parent's space: quint out over
	## 0.25 s to just above, then the last 6 px drop in 0.06 s with `sound`
	## ("" for none). Payout fans: call it per chip with delay i * 0.04.
	## Reduce Motion: it is simply there.
	if Motion.reduced():
		node.position = to
		if sound != "":
			Kit.sound(sound)
		return
	var t := Motion.tween(node, "chip")
	if delay > 0.0:
		t.tween_interval(delay)
	t.tween_property(node, "position", to - Vector2(0, 6), Motion.d(0.25)).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	if sound != "":
		t.tween_callback(func(): Kit.sound(sound))
	t.tween_property(node, "position", to, Motion.d(0.06)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


# ---- nodes --------------------------------------------------------------------------

class Lights extends Control:
	## Chase bulbs round this control's edge, redrawn at 12 fps (only the
	## bulbs, so put it over static art). Reduce Motion: all lit, still.
	## flash(seconds): every bulb flashes (about 3 Hz), for a big win.
	var spacing := 18.0
	var inset := 6.0
	var col: Color = UI.BULB_ON
	var radius := 0.0   # round the corners (a table's rounded edge)
	var phase := 0
	var _flash_left := 0.0
	var _timer: Timer

	func _init(sp := 18.0, ins := 6.0, c: Color = UI.BULB_ON) -> void:
		spacing = sp
		inset = ins
		col = c
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _ready() -> void:
		_timer = Timer.new()
		_timer.wait_time = 1.0 / 12.0
		_timer.timeout.connect(_tick)
		add_child(_timer)
		visibility_changed.connect(_run)
		_run()

	func _run() -> void:
		if _timer == null or not _timer.is_inside_tree():
			return
		if is_visible_in_tree() and (not Motion.reduced() or _flash_left > 0.0):
			_timer.start()
		else:
			_timer.stop()
		queue_redraw()

	func flash(seconds := 1.5) -> void:
		## Reduce Motion: no flashing (the bulbs just stay lit).
		if Motion.reduced():
			return
		_flash_left = seconds
		_run()

	func _tick() -> void:
		if _flash_left > 0.0:
			_flash_left -= _timer.wait_time
			if _flash_left <= 0.0:
				_run()
		phase += 1
		queue_redraw()

	func _draw() -> void:
		var p := phase
		if _flash_left > 0.0:
			# About 3 Hz: two ticks lit, two dark.
			if (phase / 2) % 2 == 1:
				p = -2
			else:
				p = -1
		CasinoDecor.bulbs(self, Rect2(Vector2.ZERO, size).grow(-inset), spacing, p, col, maxf(0.0, radius - inset))


class MuteButton extends Button:
	## The casino's speaker: one click mutes every casino sound and the room
	## murmur (Game.ui["cas_mute"], saved with the settings). Every copy on
	## screen follows (group "cas_mute"). `boxed`: a bordered box like Rules
	## (a computer) or a raised pill like the "i" (a phone game's header);
	## muted, the box fills and the slashed speaker shows bright, never dim.
	var _icon: Icon
	var boxed := false

	func _init(side: float, box := false, h := -1.0) -> void:
		boxed = box
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(side, side if h <= 0.0 else h)
		size = custom_minimum_size
		set_meta("own_hover", true)
		_icon = Icon.new("sound", UI.TEXT, roundf(minf(side, 40.0) * 0.6))
		add_child(_icon)
		# Centre the icon whenever either size settles (a fixed-size button
		# never sends resized, so also on ready and on item_rect_changed).
		resized.connect(_center)
		item_rect_changed.connect(_center)
		_icon.resized.connect(_center)
		ready.connect(_center.call_deferred)
		add_to_group("cas_mute")
		pressed.connect(_toggle)
		tree_entered.connect(_join_screen)
		refresh()

	func _join_screen() -> void:
		## The page this speaker sits on (the lobby, a game) joins the group
		## CasinoGame.sync_ambience looks at, so the murmur knows a casino
		## page is showing without walking the whole tree.
		var n := get_parent()
		while n != null:
			if n is CasinoGame or n is CasinoPage:
				n.add_to_group(CasinoGame.SCREEN_GROUP)
				return
			n = n.get_parent()

	func _center() -> void:
		var cs := _icon.size if _icon.size.x > 0.5 else _icon.get_combined_minimum_size()
		_icon.position = ((size - cs) * 0.5).round()

	func _toggle() -> void:
		Game.ui["cas_mute"] = not Sfx.casino_muted()
		if not Sfx.casino_muted():
			Kit.sound("click")
		if Kit.sfx != null:
			Kit.sfx.ambience(Kit.sfx.ambience_on())   # follow at once
		get_tree().call_group("cas_mute", "refresh")

	func refresh() -> void:
		var off := Sfx.casino_muted()
		var r := 8 if Kit.desktop else 24
		if boxed:
			if off:
				UI.paint(self, UI.RAISED, UI.TEXT, r, UI.TEXT)   # filled, a bright edge
			elif Kit.desktop:
				UI.paint_outline(self, UI.TEXT, r)               # Rules' own look
			else:
				UI.paint(self, UI.RAISED, UI.TEXT, r)            # the "i" beside it
		else:
			# Over art (the phone lobby's sign): bare, a filled disc when muted.
			for st in ["normal", "disabled"]:
				add_theme_stylebox_override(st, UI.box(UI.RAISED, r) if off else StyleBoxEmpty.new())
			add_theme_stylebox_override("hover", UI.box(UI.RAISED if off else UI.HOVER, r))
			add_theme_stylebox_override("pressed", UI.box(UI.SELECTED, r))
			add_theme_stylebox_override("focus", UI.focus_ring(r) if Kit.desktop else StyleBoxEmpty.new())
		_icon.kind = "speaker-slash" if off else "sound"
		_icon.set_style(UI.TEXT)
		var key := "  (M)" if Kit.desktop else ""
		tooltip_text = ("Unmute" if off else "Mute casino sounds") + key


static func mute_button(boxed := false) -> Button:
	## The speaker button for the top right of the lobby and each game page:
	## 34 px wide and as tall as Rules on a computer (boxed like it), 48 px (a
	## thumb) on a phone. Making one also starts the textures (warm()): the
	## lobby makes it as the casino opens.
	CasinoDecor.warm()
	if Kit.desktop:
		return MuteButton.new(34.0, true, float(Kit.ctrl_h()))
	return MuteButton.new(48.0, boxed)
