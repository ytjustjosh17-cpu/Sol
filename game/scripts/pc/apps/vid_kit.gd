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
	# A long value (a video's name) wraps beside its label instead of squeezing
	# the label's words apart ("Trending / today" at Extra text on 320).
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h.add_child(b)
	return h


static func set_pair(h: HBoxContainer, right: String) -> void:
	(h.get_node("Value") as Label).text = right
	(h.get_node("Value") as Label).visible = right != ""   # nothing to say: the label takes the whole row


static func option_row(title: String, sub: String, chosen := false) -> Button:
	## An upload option (1.11.4): its name over a short line (its likely
	## views and trade-off). The chosen one sits on a raised fill in bold
	## (the caller colours the best reach's line). The labels ignore the
	## mouse, so the whole row is one tap target (at least 56 units high).
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 48 if Kit.desktop else 56)
	var bg := UI.box(UI.RAISED if chosen else Color(0, 0, 0, 0), 6 if Kit.desktop else 10)
	var down := UI.box(Color(UI.RAISED, 0.6), 6 if Kit.desktop else 10)
	for st in ["normal", "hover", "disabled", "focus"]:
		b.add_theme_stylebox_override(st, bg)
	b.add_theme_stylebox_override("pressed", down)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in ["margin_left", "margin_right"]:
		m.add_theme_constant_override(k, 10)
	for k in ["margin_top", "margin_bottom"]:
		m.add_theme_constant_override(k, 6)
	b.add_child(m)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 0)
	m.add_child(col)
	var t := UI.label(title, Kit.fs_secondary(), UI.TEXT, chosen)
	t.name = "Title"
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(t)
	var s := UI.label(sub, Kit.fs_caption(), UI.sub())
	s.name = "Sub"
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(s)
	# The row grows with its words (a narrow phone wraps a long title).
	m.minimum_size_changed.connect(func(): b.custom_minimum_size.y = maxf(48.0 if Kit.desktop else 56.0, m.get_combined_minimum_size().y))
	return b


static func fold_row(title: String, sub: String, open := false) -> Button:
	## An option_row that opens more under it: the small arrow says which way.
	var b := option_row(title, sub, open)
	(b.get_child(0) as MarginContainer).add_theme_constant_override("margin_right", 36)
	var arrow := Icon.new("up" if open else "down", UI.sub(), 12.0)
	arrow.name = "Arrow"
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	arrow.offset_right = -12.0
	arrow.offset_left = -24.0
	b.add_child(arrow)
	return b


static func show_btn(nm: String, all := false) -> Button:
	## Show more / Show less under a list (centred, plain words).
	var b := UI.text_btn("Show less" if all else "Show more", UI.TEXT)
	b.name = nm
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return b


static func details_btn(nm: String, open := false) -> Button:
	## The small Details / Less button that opens what is only good to know.
	var b := UI.text_btn("Less" if open else "Details")
	b.name = nm
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	return b


static func range_text(lo: float, hi: float) -> String:
	## A likely range of views: "2,140 to 3,020".
	return "%s to %s" % [count(lo), count(hi)]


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


static func axis(v: float) -> String:
	## A chart's axis figure in plain numbers: 0, 500, 1K, 10K, 2.5M.
	var a := maxf(0.0, v)
	if a < 1000.0:
		return str(int(round(a)))
	if a < 1.0e6:
		var k := a / 1000.0
		return ("%dK" % int(round(k))) if k >= 10.0 or is_equal_approx(k, round(k)) else "%.1fK" % k
	return count(a)


## A real views chart (1.8, PLAN_1.8.md Part 2 section 3): views as bars,
## the running total as a line (dashed for what is still to come), an
## optional pay line (Studio's 30 days), a promotion's window shaded. Tap or
## hover a bar to read it. Every number is handed in from Game
## (Game.video_chart, Game.channel_days): set_video() and set_days().
class Chart:
	extends Control
	var bars: Array = []        # views a bar
	var pays: Array = []        # pay a bar (days only), [] for none
	var names: Array = []       # what each bar is ("Hour 3", "Yesterday")
	var past := 0               # bars already in (the rest still to come)
	var promo: Array = []       # [first bar, last bar] or []
	var show_total := true
	var pick := -1

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		custom_minimum_size = Vector2(0, 168 if not Kit.desktop else 190)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL

	func set_video(c: Dictionary) -> void:
		## Game.video_chart(id).
		var b: Array = []
		var nm: Array = []
		var unit := String(c.get("unit", "hour"))
		var list: Array = c.get("bars", [])
		for i in list.size():
			b.append(float(list[i]["views"]))
			nm.append(("Hour %d" % (i + 1)) if unit == "hour" else ("Day %d" % (i + 1)))
		_load_bars(b, [], nm, int(c.get("now", 0)), c.get("promo", []), true)

	func set_days(days: Array) -> void:
		## Game.channel_days(): oldest first, the last is today.
		var b: Array = []
		var p: Array = []
		var nm: Array = []
		for d in days:
			b.append(float(d["views"]))
			p.append(float(d["pay"]))
			var k := -int(d["day"])
			nm.append("Today" if k == 0 else ("Yesterday" if k == 1 else "%d days ago" % k))
		_load_bars(b, p, nm, days.size(), [], false)

	func _load_bars(b: Array, p: Array, nm: Array, n_past: int, pr: Array, total: bool) -> void:
		if b == bars and p == pays and n_past == past and pr == promo:
			return
		bars = b
		pays = p
		names = nm
		past = n_past
		promo = pr
		show_total = total
		if pick >= bars.size():
			pick = -1
		queue_redraw()

	func _fs() -> int:
		return Kit.fs_caption()

	func _plot() -> Rect2:
		var lw := ChartKit.label_w(_ticks(), func(v): return VidKit.axis(v), _fs())
		var bottom := float(_fs()) + 8.0
		return Rect2(Vector2(lw + 8.0, 6.0), Vector2(maxf(10.0, size.x - lw - 10.0), maxf(10.0, size.y - bottom - 8.0)))

	func _hi() -> float:
		var hi := 1.0
		for v in bars:
			hi = maxf(hi, float(v))
		return hi

	func _tot() -> float:
		var t := 0.0
		for v in bars:
			t += float(v)
		return maxf(t, 1.0)

	func _ticks() -> Array:
		return ChartKit.ticks(0.0, _hi(), 3)

	func total_at(i: int) -> float:
		## Views in by the end of bar i (the line's value there).
		var t := 0.0
		for k in mini(i + 1, bars.size()):
			t += float(bars[k])
		return t

	func _bar_rect(r: Rect2, i: int) -> Rect2:
		var w := r.size.x / float(maxi(1, bars.size()))
		var h := r.size.y * float(bars[i]) / _hi()
		var gap := minf(2.0, w * 0.25)
		return Rect2(r.position.x + w * float(i) + gap * 0.5, r.end.y - h, maxf(1.0, w - gap), h)

	func _draw() -> void:
		var r := _plot()
		if bars.is_empty() or _tot() <= 1.0 and past == 0:
			ChartKit.empty(self, r, "No views yet")
			return
		var w := r.size.x / float(maxi(1, bars.size()))
		# The promotion's window, shaded behind the bars.
		if promo.size() == 2:
			draw_rect(Rect2(r.position.x + w * float(promo[0]), r.position.y, w * float(int(promo[1]) - int(promo[0]) + 1), r.size.y), UI.HAZE, true)
		ChartKit.grid(self, r, _ticks(), 0.0, _hi(), func(v): return VidKit.axis(v), _fs(), 0.0)
		for i in bars.size():
			var br := _bar_rect(r, i)
			var col := Color(UI.TEXT, 0.8) if i < past else Color(UI.TEXT, 0.16)
			if i == pick:
				col = UI.TEXT
			draw_rect(br, col, true)
		# The running total (its own scale: 0 to everything the chart holds).
		if show_total:
			var pts := PackedVector2Array()
			var t := 0.0
			var top := _tot()
			pts.append(Vector2(r.position.x, r.end.y))
			for i in bars.size():
				t += float(bars[i])
				pts.append(Vector2(r.position.x + w * float(i + 1), ChartKit.y_of(t, 0.0, top, r)))
			var cut := clampi(past, 0, bars.size())
			var done := pts.slice(0, cut + 1)
			if done.size() >= 2:
				ChartKit.line(self, done, UI.SUB)
			for i in range(cut, bars.size()):
				draw_dashed_line(pts[i], pts[i + 1], Color(UI.SUB, 0.7), 1.5, 4.0)
		# Pay as a line (Studio's 30 days), on its own scale.
		if not pays.is_empty():
			var ph := 0.0
			for p in pays:
				ph = maxf(ph, float(p))
			if ph > 0.0:
				# From the first day with views or pay (no flat line along the axis before the channel began).
				var from := 0
				while from < pays.size() - 1 and float(pays[from]) <= 0.0 and float(bars[from]) <= 0.0:
					from += 1
				var pl := PackedVector2Array()
				for i in range(from, pays.size()):
					pl.append(Vector2(r.position.x + w * (float(i) + 0.5), ChartKit.y_of(float(pays[i]), 0.0, ph * 1.1, r)))
				if pl.size() >= 2:
					ChartKit.line(self, pl, UI.WARN)
		# The time axis: first and last.
		var fs := _fs()
		var col2: Color = Plain.sub_col() if Kit.desktop else UI.SUB
		if not names.is_empty():
			draw_string(UI.REG, Vector2(r.position.x, r.end.y + fs + 4.0), String(names[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col2)
			var last := String(names[-1])
			var lw := UI.REG.get_string_size(last, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(UI.REG, Vector2(r.end.x - lw, r.end.y + fs + 4.0), last, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col2)
		if pick >= 0 and pick < bars.size():
			var br2 := _bar_rect(r, pick)
			ChartKit.card(self, Rect2(Vector2.ZERO, size), Vector2(br2.get_center().x, br2.position.y), readout(pick))

	func readout(i: int) -> Array:
		## The card's lines for bar i: [text, colour].
		var lines: Array = [["%s views" % VidKit.count(float(bars[i])), UI.TEXT], [String(names[i]) + ("" if i < past else ", still to come"), UI.SUB]]
		if not pays.is_empty():
			lines.append(["%s pay" % Game.money_short(float(pays[i])), UI.WARN])
		if show_total:
			lines.append(["%s in all by then" % VidKit.count(total_at(i)), UI.SUB])
		if promo.size() == 2 and i >= int(promo[0]) and i <= int(promo[1]):
			lines.append(["Promoted", UI.SUB])
		return lines

	func bar_at(x: float) -> int:
		var r := _plot()
		if bars.is_empty() or x < r.position.x or x > r.end.x:
			return -1
		return clampi(int((x - r.position.x) / (r.size.x / float(bars.size()))), 0, bars.size() - 1)

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseMotion and Kit.desktop:
			_pick(bar_at((e as InputEventMouseMotion).position.x))
		elif e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and (e as InputEventMouseButton).pressed:
			var b := bar_at((e as InputEventMouseButton).position.x)
			_pick(-1 if b == pick and not Kit.desktop else b)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_EXIT and Kit.desktop:
			_pick(-1)

	func _pick(i: int) -> void:
		if i != pick:
			pick = i
			queue_redraw()
