class_name PipFace
extends Control
## Pip (1.9 Part B), the trading bot, drawn in code: a small round teal
## robot with one red light for an eye and a little antenna, floating over
## its shadow. Tokens only; the eye is the only red. A mood (Data.PIP_MOODS)
## changes the eye; looks (Data.PIP_LOOKS, from the bot's upgrades) add a hat,
## a scarf, a monocle or a jetpack. Looks only.
## Motion: a gentle float, a sway of the antenna and a blink now and then,
## only while it is on screen and never with Less motion (a still Pip).
## `still = true` keeps it still everywhere (the small Pip on the Shares
## page's link). PipFace.paint() draws it on any canvas (the app icon).

var mood := "idle"
var looks: Array = []
var still := false
var _t := 0.0
var _acc := 0.0
const FPS := 30.0   # the float is slow: 30 redraws a second is plenty


func _init(side := 132.0) -> void:
	custom_minimum_size = Vector2(side, side)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER


func _ready() -> void:
	resized.connect(queue_redraw)
	visibility_changed.connect(sync_motion)
	sync_motion()


func set_state(m: String, lk: Array) -> void:
	if m == mood and lk == looks:
		return
	mood = m
	looks = lk.duplicate()
	queue_redraw()


func sync_motion() -> void:
	## Moves only while it is on screen, and never with Less motion.
	var on := not still and not Motion.reduced() and is_visible_in_tree()
	if not on and _t != 0.0:
		_t = 0.0
		queue_redraw()
	set_process(on)


func _process(dt: float) -> void:
	if Motion.reduced() or not is_visible_in_tree():   # reduced-checked
		sync_motion()
		return
	_t += dt
	_acc += dt
	if _acc >= 1.0 / FPS:
		_acc = 0.0
		queue_redraw()


func _draw() -> void:
	var r := minf(size.x, size.y) * 0.34
	paint(self, Vector2(size.x * 0.5, size.y * 0.52), r, mood, looks, _t)


# ---- drawing ------------------------------------------------------------------

static var _visor: StyleBoxFlat = null


static func _ellipse(ci: CanvasItem, c: Vector2, rx: float, ry: float, col: Color, from := 0.0, to := TAU) -> void:
	var pts := PackedVector2Array()
	var n := 28
	for i in n + 1:
		var a := from + (to - from) * float(i) / float(n)
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	if to - from < TAU - 0.01:
		pts.append(c)
	ci.draw_colored_polygon(pts, col)


static func paint(ci: CanvasItem, c: Vector2, u: float, m := "idle", lk: Array = [], t := 0.0, outline := false) -> void:
	## Pip with its body radius u, centred on c. t: seconds of idle motion
	## (0 = still). outline: a dark rim, for the small desktop icon.
	var bob := sin(t * 1.8) * u * 0.06 if t > 0.0 else 0.0
	var b := c + Vector2(0, bob)
	var w := maxf(1.0, u * 0.07)
	# The shadow it floats over: smaller when it rises.
	var sh := 1.0 - bob / u * 0.8
	_ellipse(ci, c + Vector2(0, u * 1.32), u * 0.62 * sh, u * 0.11 * sh, Color(UI.BG, 0.55))
	# Behind the body: the jetpack, its tanks and two soft puffs.
	if lk.has("jetpack"):
		for sx in [-1.0, 1.0]:
			# A round-ended tank peeking out from behind each side.
			var tx: float = b.x + sx * u * 0.86
			var top := b.y - u * 0.42
			var bot := b.y + u * 0.3
			var tr := u * 0.2
			_disc(ci, Vector2(tx, top), tr, UI.SUB)
			ci.draw_rect(Rect2(Vector2(tx - tr, top), Vector2(tr * 2.0, bot - top)), UI.SUB)
			_disc(ci, Vector2(tx, bot), tr, UI.SUB)
			ci.draw_rect(Rect2(Vector2(tx - tr, top + u * 0.12), Vector2(tr * 2.0, u * 0.07)), UI.DIM)
			_disc(ci, Vector2(tx - tr * 0.35, top - tr * 0.3), tr * 0.25, Color(UI.TEXT, 0.35))
			var nz := Vector2(tx, bot + tr * 0.8)
			ci.draw_rect(Rect2(nz - Vector2(u * 0.09, u * 0.06), Vector2(u * 0.18, u * 0.1)), UI.DIM)
			for k in 2:
				var ph := fmod(t * 0.9 + float(k) * 0.5, 1.0) if t > 0.0 else 0.3 + float(k) * 0.35
				_disc(ci, nz + Vector2(0, u * (0.2 + ph * 0.35)), u * (0.07 + ph * 0.06), Color(UI.TEXT, 0.35 * (1.0 - ph)))
	# Little hands, low at the sides.
	for sx in [-1.0, 1.0]:
		var ap := b + Vector2(sx * u * 0.95, u * 0.45 + (sin(t * 1.8 + sx) * u * 0.03 if t > 0.0 else 0.0))
		if outline:
			_disc(ci, ap, u * 0.19 + w, UI.BG)
		_disc(ci, ap, u * 0.17, UI.FELT_LAMP)
	# The body: a darker rim at the bottom, a soft light at the top left.
	if outline:
		_disc(ci, b, u + w * 1.4, UI.BG)
	_disc(ci, b, u, UI.FELT_LAMP)
	_disc(ci, b + Vector2(0, -u * 0.07), u * 0.93, UI.FELT_LINE)
	_ellipse(ci, b + Vector2(-u * 0.42, -u * 0.58), u * 0.2, u * 0.12, Color(UI.TEXT, 0.22))
	var hat := ""
	for h in Data.PIP_HATS:
		if lk.has(h):
			hat = h
	# Antenna (none under a top hat).
	var sway := sin(t * 1.3) * 0.14 if t > 0.0 else 0.0
	var base := b + Vector2(0, -u * 0.98)
	var tip := base + Vector2(sin(sway), -cos(sway)) * u * 0.42
	var ball := UI.SUB
	if m == "thinking":
		ball = UI.TEXT.lerp(UI.SUB, 0.5 + 0.5 * sin(t * 6.0)) if t > 0.0 else UI.TEXT
	if hat != "tophat":
		ci.draw_line(base, tip, UI.SUB, maxf(1.0, u * 0.07), true)
		_disc(ci, tip, u * 0.11, ball)
	# The face: a dark visor with the one red light.
	if _visor == null:
		_visor = StyleBoxFlat.new()
		_visor.bg_color = UI.BG
		_visor.anti_aliasing = true
		_visor.corner_detail = 12
	_visor.set_corner_radius_all(int(maxf(2.0, u * 0.36)))
	var vr := Rect2(b + Vector2(-u * 0.68, -u * 0.46), Vector2(u * 1.36, u * 0.8))
	ci.draw_style_box(_visor, vr)
	# A faint glass sheen in the top left corner.
	ci.draw_arc(vr.position + Vector2(u * 0.4, u * 0.4), u * 0.26, PI * 1.08, PI * 1.42, 8, Color(UI.TEXT, 0.14), maxf(1.0, u * 0.05), true)
	var e := vr.get_center()
	var blink := t > 0.0 and fmod(t, 4.3) > 4.15 and m in ["idle", "happy", "thinking"]
	match m:
		"happy":
			_glow(ci, e, u)
			ci.draw_arc(e + Vector2(0, u * 0.1), u * 0.17, PI * 1.12, PI * 1.88, 12, UI.RED, maxf(1.5, u * 0.09), true)
		"thinking":
			var ep := e + Vector2(u * 0.2, -u * 0.08)
			_glow(ci, ep, u)
			if blink:
				ci.draw_line(ep - Vector2(u * 0.12, 0), ep + Vector2(u * 0.12, 0), UI.RED, maxf(1.0, u * 0.06), true)
			else:
				_light(ci, ep, u * 0.12)
		"oops":
			var ep := e + Vector2(0, u * 0.05)
			_glow(ci, ep, u, 0.6)
			_ellipse(ci, ep, u * 0.13, u * 0.08, UI.RED)
			# A small worried drop, pale, beside the visor.
			var d := b + Vector2(u * 0.78, -u * 0.62)
			_disc(ci, d, u * 0.09, Color(UI.TEXT, 0.75))
			ci.draw_colored_polygon(PackedVector2Array([d + Vector2(-u * 0.085, -u * 0.03), d + Vector2(0, -u * 0.22), d + Vector2(u * 0.085, -u * 0.03)]), Color(UI.TEXT, 0.75))
		"sleepy":
			ci.draw_line(e - Vector2(u * 0.15, 0), e + Vector2(u * 0.15, 0), Color(UI.RED, 0.7), maxf(1.0, u * 0.07), true)
			# Two small z's drifting up from the antenna.
			for k in 2:
				var zs := u * (0.16 - float(k) * 0.04)
				var zp := b + Vector2(u * (0.62 + float(k) * 0.3), -u * (1.1 + float(k) * 0.32))
				var zc := Color(UI.SUB, 0.9 - float(k) * 0.3)
				var zw := maxf(1.0, u * 0.05)
				ci.draw_line(zp, zp + Vector2(zs, 0), zc, zw, true)
				ci.draw_line(zp + Vector2(zs, 0), zp + Vector2(0, zs), zc, zw, true)
				ci.draw_line(zp + Vector2(0, zs), zp + Vector2(zs, zs), zc, zw, true)
		_:
			_glow(ci, e, u)
			if blink:
				ci.draw_line(e - Vector2(u * 0.13, 0), e + Vector2(u * 0.13, 0), UI.RED, maxf(1.0, u * 0.06), true)
			else:
				_light(ci, e, u * 0.13)
	# Looks, from the bot's upgrades.
	if lk.has("monocle"):
		var mc := e + (Vector2(u * 0.2, -u * 0.08) if m == "thinking" else Vector2.ZERO)
		ci.draw_arc(mc, u * 0.27, 0.0, TAU, 32, Color(UI.TEXT, 0.85), maxf(1.0, u * 0.05), true)
		ci.draw_line(mc + Vector2(u * 0.19, u * 0.19), b + Vector2(u * 0.55, u * 0.62), Color(UI.TEXT, 0.5), maxf(1.0, u * 0.03), true)
	if lk.has("scarf"):
		# A soft band round its middle, sagging a little, and one loose end.
		var sc := UI.SECTOR_COL["Finance"] as Color
		var half := u * 0.86
		var band := PackedVector2Array()
		var n := 14
		for i in n + 1:
			var x := -half + half * 2.0 * float(i) / float(n)
			band.append(b + Vector2(x, u * 0.42 + u * 0.1 * (1.0 - pow(x / half, 2.0))))
		for i in range(n, -1, -1):
			var x := -half + half * 2.0 * float(i) / float(n)
			band.append(b + Vector2(x * 0.96, u * 0.62 + u * 0.1 * (1.0 - pow(x / half, 2.0))))
		ci.draw_colored_polygon(band, sc)
		var ends := PackedVector2Array([b + Vector2(u * 0.26, u * 0.6), b + Vector2(u * 0.5, u * 0.56),
			b + Vector2(u * 0.56, u * 1.0), b + Vector2(u * 0.34, u * 1.04)])
		ci.draw_colored_polygon(ends, sc.darkened(0.12))
		for k in 3:
			var fx := 0.36 + float(k) * 0.07
			ci.draw_line(b + Vector2(u * fx, u * 1.02), b + Vector2(u * fx, u * 1.1), sc.darkened(0.12), maxf(1.0, u * 0.03), true)
	match hat:
		"cap":
			_ellipse(ci, b + Vector2(0, -u * 0.78), u * 0.6, u * 0.36, UI.SUB, PI, TAU)
			ci.draw_rect(Rect2(b + Vector2(-u * 0.6, -u * 0.8), Vector2(u * 1.05, u * 0.1)), UI.SUB)
			ci.draw_rect(Rect2(b + Vector2(0.0, -u * 0.8), Vector2(u * 0.95, u * 0.1)), UI.DIM)
			_disc(ci, b + Vector2(0, -u * 1.13), u * 0.07, UI.DIM)
		"tophat":
			var brim := Rect2(b + Vector2(-u * 0.68, -u * 0.92), Vector2(u * 1.36, u * 0.12))
			var crown := Rect2(b + Vector2(-u * 0.42, -u * 1.62), Vector2(u * 0.84, u * 0.72))
			for rr in [crown, brim]:
				ci.draw_rect((rr as Rect2).grow(w * 0.7), UI.DIM)
			for rr in [crown, brim]:
				ci.draw_rect(rr, UI.SIDE)
			ci.draw_rect(Rect2(crown.position + Vector2(0, crown.size.y - u * 0.2), Vector2(crown.size.x, u * 0.12)), UI.SUB)
		"crown":
			var cy := b.y - u * 0.86
			var pts := PackedVector2Array([Vector2(b.x - u * 0.5, cy), Vector2(b.x - u * 0.5, cy - u * 0.34), Vector2(b.x - u * 0.25, cy - u * 0.14),
				Vector2(b.x, cy - u * 0.44), Vector2(b.x + u * 0.25, cy - u * 0.14), Vector2(b.x + u * 0.5, cy - u * 0.34), Vector2(b.x + u * 0.5, cy)])
			ci.draw_colored_polygon(pts, UI.GOLD)
			for k in 3:
				_disc(ci, Vector2(b.x + u * (-0.25 + float(k) * 0.25), cy - u * 0.07), u * 0.045, UI.BG)


static func _glow(ci: CanvasItem, p: Vector2, u: float, k := 1.0) -> void:
	## The light's soft halo on the visor.
	_disc(ci, p, u * 0.32, Color(UI.RED, 0.05 * k))
	_disc(ci, p, u * 0.21, Color(UI.RED, 0.1 * k))


static func _light(ci: CanvasItem, p: Vector2, r: float) -> void:
	## The eye: a round red light with a tiny glint.
	_disc(ci, p, r, UI.RED)
	_disc(ci, p + Vector2(-r * 0.35, -r * 0.35), r * 0.28, Color(UI.FLASH, 0.85))


static func _disc(ci: CanvasItem, p: Vector2, r: float, c: Color) -> void:
	## A filled circle with smooth edges.
	ci.draw_circle(p, r, c, true, -1.0, true)
