class_name VidKit
extends RefCounted
## Small shared pieces for the video apps (Camera, Video Editor, VidTube,
## Mail): counts in words, a card, a section caption, a timeline bar, the
## thumbnail styles and the small views curve. Tokens only, no red.


static func count(v: float) -> String:
	## Views, likes and subscribers: 950, 12,400, then 1.2M (no pound sign).
	var a := maxf(0.0, v)
	if a < 100000.0:
		return Game.group(int(floor(a)))
	return Game.money_short(a).substr(Game.CUR.length())


static func card() -> VBoxContainer:
	## A raised block inside a window (the look of My Computer's part card).
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UI.box(UI.RAISED, 6 if Kit.desktop else 10, 14, 12))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	p.add_child(col)
	return col


static func wrap(c: VBoxContainer) -> Control:
	## The panel around a card() column.
	return c.get_parent() as Control


static func caption(text: String) -> Label:
	## A section's small caption over a group ("Recordings").
	var l := UI.label(text, Kit.fs_caption(), UI.sub(), true)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func rule() -> ColorRect:
	var r := ColorRect.new()
	r.color = UI.RAISED
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func pair(left: String, right: String, semi := true) -> HBoxContainer:
	## A label and its value on one line; the value's Label is named "Value".
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var a := UI.label(left, Kit.fs_secondary(), UI.sub())
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	a.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h.add_child(a)
	var b := UI.label(right, Kit.fs_secondary(), UI.TEXT, semi)
	b.name = "Value"
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(b)
	return h


static func set_pair(h: HBoxContainer, right: String) -> void:
	(h.get_node("Value") as Label).text = right


static func act_btn(text: String, primary := false) -> Button:
	var b := UI.primary_btn(text) if primary else UI.secondary_btn(text)
	b.focus_mode = Control.FOCUS_NONE
	return b


## A timeline filling with clips (editing) or a plain bar (skill): a sunken
## track, TEXT blocks up to the share done.
class Bar:
	extends Control
	var p := 0.0
	var clips := false

	func _init(as_clips := false) -> void:
		clips = as_clips
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0, 18 if clips else 8)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

	func set_p(v: float) -> void:
		var n := clampf(v, 0.0, 1.0)
		if absf(n - p) > 0.0005:
			p = n
			queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if not clips:
			draw_rect(r, UI.track(), true)
			draw_rect(Rect2(0, 0, size.x * p, size.y), UI.TEXT, true)
			return
		PcLook.sunken(self, r, UI.BG)
		var inner := r.grow(-3.0)
		# Clips of three lengths, laid end to end; the done part is lit.
		var x := inner.position.x
		var widths := [0.11, 0.07, 0.15, 0.09, 0.13, 0.06, 0.12, 0.1, 0.17]
		var i := 0
		var done_x := inner.position.x + inner.size.x * p
		while x < inner.end.x - 0.5:
			var w := minf(inner.size.x * float(widths[i % widths.size()]), inner.end.x - x)
			var clip := Rect2(x, inner.position.y, maxf(0.0, w - 2.0), inner.size.y)
			draw_rect(clip, UI.RAISED, true)
			if done_x > x:
				draw_rect(Rect2(clip.position, Vector2(minf(clip.size.x, done_x - x), clip.size.y)), UI.TEXT, true)
			x += w
			i += 1
		if p > 0.0 and p < 1.0:
			draw_rect(Rect2(done_x - 1.0, 0, 2.0, size.y), UI.SUB, true)   # the playhead


## A thumbnail style drawn in tokens (Data.VID_THUMBS: Shocked face, Big
## text, Clean). A Button: the chosen one sinks in with a TEXT edge.
class Thumb:
	extends Button
	var style := 0
	var chosen := false

	func _init(i := 0) -> void:
		style = i
		flat = true
		focus_mode = Control.FOCUS_NONE
		for s in ["normal", "hover", "pressed", "disabled", "focus"]:
			add_theme_stylebox_override(s, StyleBoxEmpty.new())
		custom_minimum_size = Vector2(0, 64 if Kit.desktop else 72)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name = "Thumb%d" % i
		tooltip_text = String(Data.VID_THUMBS[clampi(i, 0, 2)])

	func set_chosen(on: bool) -> void:
		if on != chosen:
			chosen = on
			queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if chosen:
			draw_rect(r, UI.TEXT, true)
		var pic := r.grow(-3.0)
		draw_rect(pic, UI.HAZE, true)
		VidKit.paint_thumb(self, pic, style)


static func paint_thumb(ci: CanvasItem, r: Rect2, style: int) -> void:
	## The three styles, simply: a wide-eyed face, a block of big words, a
	## quiet horizon with one figure.
	var c := r.get_center()
	var h := r.size.y
	match style:
		0:
			ci.draw_rect(Rect2(r.position, Vector2(r.size.x, h * 0.3)), UI.FAR, true)
			var fr := h * 0.3
			var fc := c + Vector2(-r.size.x * 0.12, h * 0.06)
			ci.draw_circle(fc, fr, UI.TEXT)
			ci.draw_circle(fc + Vector2(-fr * 0.38, -fr * 0.22), fr * 0.17, UI.INK)
			ci.draw_circle(fc + Vector2(fr * 0.38, -fr * 0.22), fr * 0.17, UI.INK)
			ci.draw_circle(fc + Vector2(0, fr * 0.42), fr * 0.24, UI.INK)
			# Big words beside it: two bars.
			var tx := fc.x + fr + 6.0
			ci.draw_rect(Rect2(tx, c.y - h * 0.2, r.end.x - tx - 6.0, h * 0.14), UI.TEXT, true)
			ci.draw_rect(Rect2(tx, c.y + h * 0.02, (r.end.x - tx - 6.0) * 0.6, h * 0.14), UI.SUB, true)
		1:
			var pad := r.size.x * 0.1
			ci.draw_rect(Rect2(r.position.x + pad, r.position.y + h * 0.16, r.size.x - pad * 2.0, h * 0.26), UI.TEXT, true)
			ci.draw_rect(Rect2(r.position.x + pad, r.position.y + h * 0.5, (r.size.x - pad * 2.0) * 0.75, h * 0.26), UI.TEXT, true)
			ci.draw_rect(Rect2(r.position.x + pad, r.position.y + h * 0.82, (r.size.x - pad * 2.0) * 0.4, h * 0.06), UI.SUB, true)
		_:
			var ground := r.position.y + h * 0.68
			ci.draw_rect(Rect2(r.position.x, ground, r.size.x, r.end.y - ground), UI.FAR, true)
			ci.draw_line(Vector2(r.position.x, ground), Vector2(r.end.x, ground), UI.SUB, 1.0)
			var px := r.position.x + r.size.x * 0.68
			ci.draw_circle(Vector2(px, ground - h * 0.3), h * 0.08, UI.TEXT)
			ci.draw_rect(Rect2(px - h * 0.06, ground - h * 0.21, h * 0.12, h * 0.21), UI.TEXT, true)


## The small views curve: views so far at evenly spaced ages (Game.video_curve).
class Spark:
	extends Control
	var pts: Array = []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(72, 32)

	func set_points(a: Array) -> void:
		if a != pts:
			pts = a
			queue_redraw()

	func _draw() -> void:
		if pts.size() < 2:
			return
		var hi := 0.0
		for v in pts:
			hi = maxf(hi, float(v))
		var r := Rect2(Vector2(2, 3), size - Vector2(4, 6))
		var line := PackedVector2Array()
		for i in pts.size():
			var x := r.position.x + r.size.x * float(i) / float(pts.size() - 1)
			var y := ChartKit.y_of(float(pts[i]), 0.0, maxf(hi, 1.0), r)
			line.append(Vector2(x, y))
		ChartKit.fill(self, line, r.end.y, r.position.y, UI.TEXT)
		ChartKit.line(self, line, UI.TEXT)
		ChartKit.marker(self, line[line.size() - 1], UI.TEXT, 2.5)
