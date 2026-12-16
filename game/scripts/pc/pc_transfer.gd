class_name PcTransfer
extends VBoxContainer
## A download or upload in progress, for any app to reuse (App Installer,
## VidTube's uploads): a chunky block bar, little file pages flying between
## the PC and a cloud, and "Time left: 2 min".
##   var t := PcTransfer.new("up")        # "down": cloud to PC, "up": PC to cloud
##   t.set_progress(0.4, 95.0)            # share done, seconds left
## `compact` (the Installer's rows): just the bar with pages dropping into it.
## With Less motion nothing flies; the bar and the words still move on.

var mode := "down"
var compact := false
var p := 0.0
var left_s := 0.0
var art: Art2
var left_l: Label
var pct_l: Label


func _init(m := "down", small := false) -> void:
	mode = m
	compact = small
	add_theme_constant_override("separation", 6)
	art = Art2.new()
	art.owner_t = self
	art.custom_minimum_size = Vector2(0, 30 if compact else 118)
	art.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(art)
	var row := HBoxContainer.new()
	add_child(row)
	left_l = UI.label("", Kit.fs_caption() if compact else Kit.fs_secondary(), UI.sub())
	left_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left_l)
	pct_l = UI.label("", Kit.fs_caption() if compact else Kit.fs_secondary(), UI.TEXT, true)
	row.add_child(pct_l)
	set_progress(0.0, 0.0)


func set_progress(share: float, secs_left: float) -> void:
	p = clampf(share, 0.0, 1.0)
	left_s = maxf(0.0, secs_left)
	left_l.text = left_text(left_s)
	pct_l.text = "%d%%" % int(floor(p * 100.0))
	art.queue_redraw()


static func faster_hint(in_installer := false) -> String:
	## Where a faster line comes from, while there is a faster one to have:
	## Speed Test (from App Installer when you haven't got it). "" at the top.
	## Inside App Installer it never says "in App Installer".
	if PcApi.net_level() >= PcApi.net_levels().size() - 1:
		return ""
	if not PcApi.installed("speed"):
		return "Faster with Speed Test, below." if in_installer else "Faster with Speed Test (in App Installer)."
	return "Faster with a Speed Test upgrade." if Kit.desktop else "Upgrade in Speed Test."   # a phone: one line


static func left_text(s: float) -> String:
	## The same words as everywhere else a time is shown (UI.dur: "1h 35m"),
	## so the bar and "Upload takes ..." never disagree.
	if s <= 0.5:
		return "Almost done"
	return "Time left: " + UI.dur(s)


## The moving part: the bar, and (full size) the PC, the cloud and the pages
## flying between them.
class Art2:
	extends Control
	var owner_t: PcTransfer
	var t := 0.0
	const BLOCKS := 16

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true

	func _process(delta: float) -> void:
		if not is_visible_in_tree() or Motion.reduced():
			return
		t += delta
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var bar_h := 20.0 if owner_t.compact else 22.0
		var bar := Rect2(0, size.y - bar_h, w, bar_h)
		PcLook.sunken(self, bar, UI.BG)
		var inner := bar.grow(-4.0)
		var gap := 3.0
		var bk := (inner.size.x - gap * float(BLOCKS - 1)) / float(BLOCKS)
		var lit := int(floor(owner_t.p * float(BLOCKS) + 0.001))
		for i in lit:
			draw_rect(Rect2(inner.position.x + i * (bk + gap), inner.position.y, bk, inner.size.y), UI.TEXT, true)
		if owner_t.compact:
			# Pages dropping into the bar's front edge.
			if Motion.reduced():
				return
			var fx := inner.position.x + float(lit) * (bk + gap) + bk * 0.5
			for k in 3:
				var ph := fmod(t * 1.4 + float(k) / 3.0, 1.0)
				var y := lerpf(-8.0, bar.position.y - 2.0, ph)
				var x := fx + sin(ph * 5.0 + float(k)) * 3.0
				_page(Vector2(x, y), 6.0, 1.0 - ph * 0.6)
			return
		# Full size: the PC on one side, the cloud on the other.
		var top := 0.0
		var foot := bar.position.y - 10.0
		var pc_c := Vector2(w * 0.22, foot - 22.0)
		var cl_c := Vector2(w * 0.78, top + 34.0)
		_pc(pc_c)
		_cloud(cl_c)
		var a := pc_c + Vector2(0, -26) if owner_t.mode == "up" else cl_c + Vector2(0, 14)
		var b := cl_c + Vector2(0, 12) if owner_t.mode == "up" else pc_c + Vector2(0, -26)
		var mid := (a + b) * 0.5 + Vector2(0, -26)
		if Motion.reduced():
			_page(mid, 9.0, 1.0)
			return
		for k in 4:
			var ph := fmod(t * 0.7 + float(k) / 4.0, 1.0)
			var q := a.lerp(mid, ph).lerp(mid.lerp(b, ph), ph)
			_page(q, 8.0, sin(ph * PI))

	func _page(c: Vector2, s: float, alpha: float) -> void:
		## A little file page with a folded corner.
		var r := Rect2(c - Vector2(s * 0.75, s), Vector2(s * 1.5, s * 2.0))
		draw_rect(r.grow(1.0), Color(UI.BG, alpha), true)
		draw_rect(r, Color(UI.TEXT, alpha), true)
		draw_colored_polygon(PackedVector2Array([r.position + Vector2(r.size.x - s * 0.6, 0), Vector2(r.end.x, r.position.y + s * 0.6), r.position + Vector2(r.size.x, 0)]), Color(UI.BG, alpha))
		for k in 2:
			draw_rect(Rect2(r.position.x + 2.0, r.position.y + s * 0.8 + k * s * 0.5, r.size.x - 4.0, 1.0), Color(UI.DIM, alpha), true)

	func _pc(c: Vector2) -> void:
		var mon := Rect2(c - Vector2(26, 22), Vector2(52, 38))
		PcLook.bevel(self, mon, true)
		draw_rect(mon.grow(-5.0), UI.HAZE, true)
		draw_rect(Rect2(c.x - 8.0, mon.end.y, 16.0, 6.0), UI.DIM, true)
		draw_rect(Rect2(c.x - 18.0, mon.end.y + 6.0, 36.0, 4.0), UI.SUB, true)

	func _cloud(c: Vector2) -> void:
		for d in [[Vector2(-18, 6), 13.0], [Vector2(0, -4), 17.0], [Vector2(18, 4), 13.0], [Vector2(0, 8), 14.0]]:
			draw_circle(c + (d[0] as Vector2), float(d[1]) + 1.5, UI.DIM)
		for d in [[Vector2(-18, 6), 13.0], [Vector2(0, -4), 17.0], [Vector2(18, 4), 13.0], [Vector2(0, 8), 14.0]]:
			draw_circle(c + (d[0] as Vector2), float(d[1]), UI.TEXT)
		draw_rect(Rect2(c.x - 30.0, c.y + 8.0, 60.0, 14.0), UI.TEXT, true)
		draw_rect(Rect2(c.x - 30.0, c.y + 21.0, 60.0, 1.5), UI.DIM, true)


## A small window that shows one transfer (any app can open it on a
## computer through PcShell, or push it on a phone in a PcAppPage):
##   var w := PcTransfer.App.new("Uploading", "up", func() -> Vector2: return Vector2(share, secs_left))
class App:
	extends AppWindow
	var mode := "up"
	var source: Callable
	var what := ""
	var bar: PcTransfer

	func _init(t := "Uploading", m := "up", src := Callable(), file := "") -> void:
		super()
		app_title = t
		mode = m
		source = src
		what = file
		pref_size = Vector2(380, 240)

	func build_app() -> void:
		if what != "":
			content.add_child(AppWindow.line(what, UI.TEXT))
		bar = PcTransfer.new(mode)
		content.add_child(bar)

	func _process(_d: float) -> void:
		if bar == null or not source.is_valid() or not is_visible_in_tree():
			return
		var v: Vector2 = source.call()
		bar.set_progress(v.x, v.y)
