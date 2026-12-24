class_name EarnDesk
extends RefCounted
## Parts of the desktop Earn dashboard (Kit.desktop only; earn_page.gd lays
## them out): the tiles under the tower (Level, Boost, Auto clicker), a thin
## bar, the Next card, the daily gift panel, today's goals in brief and the
## Recent log with this session's takings. Phones never make these.


static func sub() -> Color:
	## The secondary text colour on these panels. One place to swap for the
	## shell's lighter desktop token (4.5:1 on PANEL) once it lands.
	return UI.sub()


static func key_cap(key: String) -> PanelContainer:
	## A quiet key cap ("Space"): a 1 px DIM outline round the key's name.
	var cap := PanelContainer.new()
	var sb := UI.box(Color(0, 0, 0, 0), 4, 6, 2)
	sb.set_border_width_all(1)
	sb.border_color = UI.DIM
	cap.add_theme_stylebox_override("panel", sb)
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := UI.label(key, Kit.fs_caption(), EarnDesk.sub(), true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.add_child(l)
	return cap


class Bar extends Control:
	## A 3 px progress line: TRACK under, the fill on top.
	var value := 0.0
	var color: Color = UI.TEXT
	var track := Color(0, 0, 0, 0)   # none given: UI.track()

	func _init() -> void:
		custom_minimum_size = Vector2(0, 3)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_value(v: float, c: Color = UI.TEXT, tr := Color(0, 0, 0, 0)) -> void:
		v = clampf(v, 0.0, 1.0)
		if not is_equal_approx(v, value) or c != color or tr != track:
			value = v
			color = c
			track = tr
			queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(0, 0, size.x, 3), track if track.a > 0.0 else UI.track())
		if value > 0.0:
			draw_rect(Rect2(0, 0, roundf(size.x * value), 3), color)


class Tile extends Button:
	## One action under the tower (Level, Boost, Auto clicker). The whole
	## tile is the button: a glyph, the title and its value on one line, a
	## short line of state under them and a thin bar at the foot. It never
	## takes focus, so Space keeps tapping the tower after a click. The
	## tooltip carries the working.
	## look: "main" (the one action worth taking: the pale fill), "line" (can
	## do it now), "off" (not yet: still clickable, it says why).
	const H := 76
	const H_STACKED := 60   # stacked in a narrow column (a side pane open): one tile a row, shorter
	var glyph: Icon
	var title_l: Label
	var value_l: Label
	var sub_l: Label
	var bar: Bar
	var _look := ""
	var _wants_glyph := true
	var _m: MarginContainer
	var stacked := false

	func _init(kind: String, title: String) -> void:
		focus_mode = Control.FOCUS_NONE   # Space taps the tower, never a tile that kept focus
		custom_minimum_size = Vector2(0, H)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		set_meta("own_hover", true)
		var m := MarginContainer.new()
		m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		m.add_theme_constant_override("margin_left", 16)
		m.add_theme_constant_override("margin_right", 16)
		m.add_theme_constant_override("margin_top", 14)
		m.add_theme_constant_override("margin_bottom", 12)
		add_child(m)
		_m = m
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		m.add_child(v)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(h)
		glyph = Icon.new(kind, UI.TEXT, 22.0)
		glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(glyph)
		var tv := VBoxContainer.new()
		tv.add_theme_constant_override("separation", 0)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.alignment = BoxContainer.ALIGNMENT_CENTER
		tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(tv)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tv.add_child(top)
		title_l = UI.label(title, Kit.fs_body() + 1, UI.TEXT, true)
		title_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_l.clip_text = true
		title_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		top.add_child(title_l)
		value_l = UI.label("", Kit.fs_body() + 1, UI.TEXT, true)
		value_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		top.add_child(value_l)
		sub_l = UI.label("", Kit.fs_caption(), EarnDesk.sub())
		sub_l.clip_text = true
		sub_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tv.add_child(sub_l)
		bar = Bar.new()
		v.add_child(bar)
		_paint("line")
		resized.connect(_fit)

	func set_stacked(on: bool) -> void:
		## A narrow column (a side pane open) stacks the tiles, one a row: each
		## gets the column's width, so its title is never cut to a letter.
		if on == stacked:
			return
		stacked = on
		custom_minimum_size.y = H_STACKED if on else H
		_m.add_theme_constant_override("margin_top", 9 if on else 14)
		_m.add_theme_constant_override("margin_bottom", 8 if on else 12)

	func _fit() -> void:
		## On a narrow window the glyph steps aside before the title would
		## be cut short.
		var f := title_l.get_theme_font("font")
		var fs := title_l.get_theme_font_size("font_size")
		var need := f.get_string_size(title_l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x \
			+ f.get_string_size(value_l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 8.0 + 2.0
		var room := size.x - 32.0
		var want := need + 22.0 + 12.0 <= room
		if want != _wants_glyph:
			_wants_glyph = want
		# The row of tiles keeps or drops its glyphs together.
		var all := true
		var sibs: Array = get_parent().get_children() if get_parent() != null else [self]
		for t in sibs:
			if t is Tile and not (t as Tile)._wants_glyph:
				all = false
		for t in sibs:
			if t is Tile and (t as Tile).glyph.visible != all:
				(t as Tile).glyph.visible = all

	func _paint(look: String) -> void:
		if look == _look:
			return
		_look = look
		var main := look == "main"
		var bg: Color = UI.TEXT if main else UI.PANEL
		var r := Kit.radius()
		for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			var fill := bg
			if st == "hover":
				fill = UI.hover_of(bg)
			elif st == "pressed" or st == "hover_pressed":
				fill = bg.lerp(UI.INK, 0.12) if main else bg.lerp(UI.RAISED, 0.7)
			var sb := UI.box(fill, r)
			if not main:
				sb.set_border_width_all(1)
				sb.border_color = UI.DESK_EDGE.lerp(UI.TEXT, 0.2) if st == "hover" else UI.DESK_EDGE
			add_theme_stylebox_override(st, sb if st != "focus" else StyleBoxEmpty.new())
		var fg: Color = UI.INK if main else UI.TEXT
		title_l.add_theme_color_override("font_color", fg)
		value_l.add_theme_color_override("font_color", fg if look != "off" else EarnDesk.sub())
		sub_l.add_theme_color_override("font_color", Color(UI.INK, 0.72) if main else EarnDesk.sub())
		glyph.set_style(fg)

	func set_state(title: String, value: String, sub: String, prog: float, look: String, tip: String, bar_col: Color = UI.TEXT) -> void:
		## Cheap to call four times a second: only what changed is set.
		if title_l.text != title or value_l.text != value:
			title_l.text = title
			value_l.text = value
			_fit()
		if sub_l.text != sub:
			sub_l.text = sub
		_paint(look)
		bar.visible = look != "main"   # the filled tile is ready: the fill says it
		bar.set_value(prog, bar_col)
		if tooltip_text != tip:
			tooltip_text = tip


class GiftPanel extends DeskPanel:
	## The rewards calendar in brief: seven boxes, today's amount and Claim.
	## The full calendar is on Goals.
	var _boxes: Array = []
	var _amts: Array = []
	var _note: Label
	var _claim: Button
	var _day: Label
	var _line: Label   # the amounts as one line when they don't fit under the boxes
	var _strip: HBoxContainer
	var _sig := ""

	func _init() -> void:
		super("Daily gift")
		_day = DeskUI.caption("")
		header_right.add_child(_day)
		var strip := HBoxContainer.new()
		strip.add_theme_constant_override("separation", 4)
		body.add_child(strip)
		_strip = strip
		strip.resized.connect(func(): _sig = "")
		for i in range(Data.CAL_REWARDS.size()):
			var col := VBoxContainer.new()
			col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			col.add_theme_constant_override("separation", 4)
			col.mouse_filter = Control.MOUSE_FILTER_IGNORE
			strip.add_child(col)
			var bx := GoalsPage.CalBox.new()
			bx.custom_minimum_size.y = 32
			col.add_child(bx)
			_boxes.append(bx)
			var a := UI.label("", Kit.fs_caption(), EarnDesk.sub())
			a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			a.clip_text = true
			col.add_child(a)
			_amts.append(a)
		_line = UI.label("", Kit.fs_caption(), EarnDesk.sub())
		_line.visible = false
		body.add_child(_line)
		var foot := HBoxContainer.new()
		foot.add_theme_constant_override("separation", 12)
		body.add_child(foot)
		_note = UI.label("", Kit.fs_secondary(), EarnDesk.sub())
		_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_note.clip_text = true
		_note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		foot.add_child(_note)
		_claim = DeskUI.button("Claim", "secondary")
		_claim.focus_mode = Control.FOCUS_NONE
		_claim.pressed.connect(_on_claim)
		foot.add_child(_claim)
		tooltip_text = "One box a day you play. Day %d: %s." % [
			Data.CAL_REWARDS.size(), "a Rush (%s)" % Light.rush_text() if String(Data.CAL_REWARDS[Data.CAL_REWARDS.size() - 1][1]) == "rush" else "the biggest"]

	func refresh() -> void:
		var st := Game.calendar_state()
		var wt := _waiting()
		var sig := str(st) + str(wt)
		if sig == _sig:
			return
		_sig = sig
		var rw: Array = st["rewards"]
		var box := int(st["box"])
		for i in range(_boxes.size()):
			var r: Dictionary = rw[i]
			(_boxes[i] as GoalsPage.CalBox).set_look(i + 1, bool(r["done"]), i == box, String(r["kind"]) == "rush")
			var a: Label = _amts[i]
			a.text = String(r["label"])
			a.add_theme_color_override("font_color", UI.TEXT if i == box else EarnDesk.sub())
		_day.text = "Day %d of %d" % [box + 1, rw.size()]
		# Very big amounts don't fit under a box: today's and the next go on one line.
		var col_w := (_strip.size.x - 4.0 * float(_amts.size() - 1)) / float(_amts.size())
		var widest := 0.0
		for a in _amts:
			var l := a as Label
			widest = maxf(widest, l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x)
		var fits := _strip.size.x <= 0.0 or widest + 2.0 <= col_w
		for a in _amts:
			(a as Label).visible = fits
		_line.visible = not fits
		if not fits:
			var nb := (box + 1) % rw.size()
			_line.text = "Day %d: %s · Day %d: %s" % [box + 1, String(rw[box]["label"]), nb + 1, String(rw[nb]["label"])]
		var ready := bool(st["ready"])
		_claim.visible = ready
		if ready:
			var parts: Array = []
			if float(wt[0]) > 0.0:
				parts.append(Game.money_short(float(wt[0])))
			if bool(wt[1]):
				parts.append("Rush")
			_claim.text = "Claim " + " and ".join(parts) if not parts.is_empty() else "Claim"
			_note.text = ""
		else:
			_note.text = "Next box tomorrow" if bool(st["today"]) else "Next box when you play today"

	func _waiting() -> Array:
		var amt := 0.0
		var rush := false
		for r in Game.rewards:
			if String(r.get("key", "")).begins_with("cal:"):
				amt += float(r.get("amount", 0.0))
				if String(r.get("boost", "")) == "rush":
					rush = true
		return [amt, rush]

	func _on_claim() -> void:
		var wt := _waiting()
		var got := Game.claim_calendar()
		if got <= 0.0 and not bool(wt[1]):
			return
		Kit.sound("fanfare")
		if got > 0.0:
			Kit.toast("+" + Game.money_short(got), true)
			Kit.fly_money(_claim.get_global_rect().get_center(), got)
		if bool(wt[1]):
			Kit.toast("Rush on: " + Light.rush_text(), true)
		Game.flush_changes()


class EventLog extends DeskPanel:
	## "Recent": what just happened, newest first. Kept for this session only
	## (nothing is saved). Repeated events merge into one line (a run of
	## taps, a minute of auto taps), and the same line twice in a row counts
	## up ("Big tap · 3 times") instead of filling the list, so it reads at a
	## glance. Its height is set by earn_page.gd (the room the column leaves).
	const KEEP := 60
	const TAP_KINDS := ["tap", "crit", "auto"]   # merge with each other's lines between them
	const ROW_H := 28
	var session: Label
	var _start := -1.0
	var _entries: Array = []   # {kind, fmt, n, amt, t, ms, rep}
	var _rows: Array = []      # [HBox, time, text, amount]
	var _box: VBoxContainer
	var _scroll: ScrollContainer
	var _empty: Label
	var _dirty := false

	func _init() -> void:
		super("Recent", true)
		# What this session earned, in the header: the log is its story.
		session = UI.label("", Kit.fs_caption(), EarnDesk.sub())
		session.name = "ThisSession"
		session.mouse_filter = Control.MOUSE_FILTER_PASS
		session.tooltip_text = "Earned since you opened Sol."
		header_right.add_child(session)
		_scroll = ScrollContainer.new()
		_scroll.scroll_deadzone = 10
		_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		body.add_child(_scroll)
		body.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_box = VBoxContainer.new()
		_box.add_theme_constant_override("separation", 0)
		_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_scroll.add_child(_box)
		_empty = UI.label("Nothing yet", Kit.fs_secondary(), EarnDesk.sub())
		_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var em := MarginContainer.new()
		em.add_theme_constant_override("margin_left", 16)
		em.add_theme_constant_override("margin_right", 16)
		em.add_theme_constant_override("margin_top", 4)
		var ev := VBoxContainer.new()
		ev.add_theme_constant_override("separation", 12)
		em.add_child(ev)
		ev.add_child(_empty)
		# Until something happens, the keys (as many as the room shows).
		_keys = VBoxContainer.new()
		_keys.add_theme_constant_override("separation", KEY_GAP)
		ev.add_child(_keys)
		for k in KEYS:
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 10)
			var c := EarnDesk.key_cap(String(k[0]))
			c.custom_minimum_size.x = 64
			h.add_child(c)
			var l := UI.label(String(k[1]), Kit.fs_secondary(), EarnDesk.sub())
			l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_child(l)
			_keys.add_child(h)
		_box.add_child(em)
		_scroll.resized.connect(_fit_keys)
		_empty.resized.connect(_fit_keys)

	const KEYS := DeskKeys.EARN   # the first lines; F1 shows them all
	const KEY_GAP := 8
	var _keys: VBoxContainer

	func _fit_keys() -> void:
		## Only the key lines that fit show, so the empty log never scrolls.
		var room := _scroll.size.y - _empty.size.y - 4.0 - 12.0   # the line as laid out (its minimum assumes no width yet)
		var each := 22.0 + float(KEY_GAP)
		var n := clampi(int(floorf((room + float(KEY_GAP)) / each)), 0, KEYS.size())
		for i in range(_keys.get_child_count()):
			(_keys.get_child(i) as Control).visible = i < n
		_keys.visible = n > 0

	func add(kind: String, fmt: String, amt := 0.0, merge_ms := 0, count := 1, many_fmt := "") -> void:
		## fmt may hold one %d (the count). With merge_ms, an entry of the same
		## kind that new adds to the top one instead of a new line (then
		## many_fmt, when given, replaces its words: "%d new rewards to claim");
		## merge_ms < 0 merges with a top line of the same kind however old.
		## Otherwise the same words as the top line count up (rep).
		var ms := Time.get_ticks_msec()
		var hm := _clock(ms)
		# Taps, big taps and auto taps come in together while you click: each
		# kind keeps one running line, even with the others in between, so a
		# burst of clicking reads as three lines, not a list of them.
		if kind in TAP_KINDS and merge_ms != 0:
			for i in mini(_entries.size(), TAP_KINDS.size()):
				var e: Dictionary = _entries[i]
				if not String(e["kind"]) in TAP_KINDS:
					break
				if String(e["kind"]) == kind and (merge_ms < 0 or ms - int(e["ms"]) <= merge_ms):
					e["n"] = int(e["n"]) + count
					e["amt"] = float(e["amt"]) + amt
					e["ms"] = ms
					e["t"] = hm
					_dirty = true
					return
		if not _entries.is_empty():
			var top: Dictionary = _entries[0]
			if String(top["kind"]) == kind:
				if merge_ms < 0 or (merge_ms > 0 and ms - int(top["ms"]) <= merge_ms):
					top["n"] = int(top["n"]) + count
					top["amt"] = float(top["amt"]) + amt
					top["ms"] = ms
					top["t"] = hm
					if many_fmt != "":
						top["fmt"] = many_fmt
					_dirty = true
					return
				if merge_ms == 0 and _text({"fmt": fmt, "n": count}) == _text(top) and int(top["n"]) == count:
					top["rep"] = int(top.get("rep", 1)) + 1
					top["amt"] = float(top["amt"]) + amt
					top["ms"] = ms
					top["t"] = hm
					_dirty = true
					return
		_entries.push_front({"kind": kind, "fmt": fmt, "n": count, "amt": amt, "ms": ms, "t": hm, "rep": 1})
		if _entries.size() > KEEP:
			_entries.resize(KEEP)
		_dirty = true

	var _hm := ""
	var _hm_ms := -100000

	func _clock(ms: int) -> String:
		## The time now, "14:05", worked out at most once a second (a tap
		## line can be added 7 times a second).
		if ms - _hm_ms >= 1000 or _hm == "":
			_hm_ms = ms
			var t := Time.get_time_dict_from_system()
			_hm = "%02d:%02d" % [int(t["hour"]), int(t["minute"])]
		return _hm

	func running(kind: String, fmt: String, n: int, to_top := true) -> void:
		## One running line of this kind, wherever it is ("7 rewards to
		## claim"): with to_top it moves to the top with the time now (news),
		## else it only changes in place (a claim lowers the count). n <= 0
		## takes it away. Never two lines of the kind.
		var at := -1
		for i in range(_entries.size()):
			if String(_entries[i]["kind"]) == kind:
				at = i
				break
		if n <= 0:
			if at >= 0:
				_entries.remove_at(at)
				_dirty = true
			return
		if not to_top:
			if at >= 0 and (String(_entries[at]["fmt"]) != fmt or int(_entries[at]["n"]) != n):
				_entries[at]["fmt"] = fmt
				_entries[at]["n"] = n
				_dirty = true
			return
		if at >= 0:
			_entries.remove_at(at)
		var t := Time.get_time_dict_from_system()
		_entries.push_front({"kind": kind, "fmt": fmt, "n": n, "amt": 0.0, "ms": Time.get_ticks_msec(),
			"t": "%02d:%02d" % [int(t["hour"]), int(t["minute"])], "rep": 1})
		if _entries.size() > KEEP:
			_entries.resize(KEEP)
		_dirty = true

	func clear() -> void:
		## Settings > Reset: the old game's lines go with it.
		_entries.clear()
		_dirty = true
		render()

	static func _text(e: Dictionary) -> String:
		var f := String(e["fmt"])
		return f % int(e["n"]) if f.contains("%d") else f

	static func _shown(e: Dictionary) -> String:
		var rep := int(e.get("rep", 1))
		return _text(e) + (" · %d times" % rep if rep > 1 else "")

	var _chrome := 0.0

	func height_for(rows: int) -> float:
		## The height that shows this many rows (the empty line counts as one).
		if _chrome <= 0.0:
			var keep := custom_minimum_size.y
			custom_minimum_size.y = 0.0
			_chrome = get_combined_minimum_size().y - _scroll.get_combined_minimum_size().y
			custom_minimum_size.y = keep
		return _chrome + float(maxi(rows, 1) * ROW_H) + 4.0

	func refresh_session() -> void:
		## "This session +£64.20": total_earned since this session began (a
		## rebirth or a reset starts the count again).
		if _start < 0.0 or Game.total_earned < _start:
			_start = Game.total_earned
		var got := Game.total_earned - _start
		var t := "This session  " + (("+" + Game.money_short(got)) if got >= 0.01 else Game.money_short(0.0))
		if session.text != t:
			session.text = t

	func render() -> void:
		if not _dirty:
			return
		_dirty = false
		_empty.get_parent().visible = _entries.is_empty()
		while _rows.size() < _entries.size():
			_rows.append(_new_row())
		for i in range(_rows.size()):
			var r: Array = _rows[i]
			var row: Control = r[0]
			if i >= _entries.size():
				row.visible = false
				continue
			row.visible = true
			var e: Dictionary = _entries[i]
			(r[1] as Label).text = String(e["t"])
			(r[2] as Label).text = _shown(e)
			var a := float(e["amt"])
			(r[3] as Label).text = ("+" + Game.money_short(a)) if a >= 0.01 else ""

	func _new_row() -> Array:
		var m := MarginContainer.new()
		m.add_theme_constant_override("margin_left", 16)
		m.add_theme_constant_override("margin_right", 16)
		m.custom_minimum_size.y = ROW_H
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		m.add_child(h)
		var tl := UI.label("", Kit.fs_caption(), EarnDesk.sub())
		tl.custom_minimum_size.x = 40
		tl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(tl)
		var xl := UI.label("", Kit.fs_secondary(), UI.TEXT)
		xl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		xl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		xl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # a long name takes a second line, never cut
		h.add_child(xl)
		var al := UI.label("", Kit.fs_secondary(), UI.TEXT, true)
		al.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		al.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(al)
		_box.add_child(m)
		return [m, tl, xl, al]


class NextCard extends Button:
	## The next step at the top of Earn's column: "Next" over one line of
	## what to do, a chevron at the right. The whole card is the button.
	var cap: Label
	var text_l: Label
	var chev: Icon
	var pair: NextPair

	func _init() -> void:
		name = "NextCard"
		focus_mode = Control.FOCUS_NONE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		set_meta("own_hover", true)
		var r := Kit.radius()
		for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			var fill: Color = UI.PANEL
			if st == "hover":
				fill = UI.hover_of(UI.PANEL)
			elif st.contains("pressed"):
				fill = UI.PANEL.lerp(UI.RAISED, 0.7)
			var sb := UI.box(fill, r)
			sb.set_border_width_all(1)
			sb.border_color = UI.DESK_EDGE.lerp(UI.TEXT, 0.2) if st == "hover" else UI.DESK_EDGE
			add_theme_stylebox_override(st, sb)
		add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		var m := MarginContainer.new()
		m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		m.add_theme_constant_override("margin_left", 16)
		m.add_theme_constant_override("margin_right", 14)
		m.add_theme_constant_override("margin_top", 10)
		m.add_theme_constant_override("margin_bottom", 10)
		add_child(m)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		m.add_child(h)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(v)
		cap = UI.label("Next", Kit.fs_caption(), EarnDesk.sub())
		v.add_child(cap)
		text_l = UI.label("", Kit.fs_body() + 1, UI.TEXT, true)
		text_l.clip_text = true
		text_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		v.add_child(text_l)
		chev = Icon.new("chevron", EarnDesk.sub(), 16.0)
		chev.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(chev)
		custom_minimum_size.y = 64
		pair = NextPair.new()
		pair.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(pair)
		pair.visibility_changed.connect(func():
			m.visible = not pair.visible
			self_modulate.a = 0.0 if pair.visible else 1.0)   # two panels of their own, not one behind both

	func set_new(on: bool, t: String) -> bool:
		## C1: "New" over a system's line, two lines where it needs them.
		## True when the card's height changed.
		cap.text = "New" if on else "Next"
		var two := on and text_l.size.x > 0.0 and text_l.get_theme_font("font").get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, text_l.get_theme_font_size("font_size")).x > text_l.size.x
		text_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if two else TextServer.AUTOWRAP_OFF
		text_l.clip_text = not two
		var h := 86.0 if two else 64.0
		if absf(custom_minimum_size.y - h) < 0.5:
			return false
		custom_minimum_size.y = h
		return true

	func set_step(t: String, tip: String, can_go: bool, quiet: bool) -> void:
		if text_l.text != t:
			text_l.text = t
		text_l.add_theme_color_override("font_color", EarnDesk.sub() if quiet else UI.TEXT)
		chev.visible = can_go
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if can_go else Control.CURSOR_ARROW
		if tooltip_text != tip:
			tooltip_text = tip


class GoalsPanel extends DeskPanel:
	## Today's goals in brief: up to three rows, each its words, how far
	## ("2 / 5") and a thin bar. A click opens Goals. On a short window it
	## shows fewer rows (earn_page.gd sets how many).
	var _rows: Array = []   # [Button, text, count, Bar]
	var _cap: Label
	var _sig := ""
	var shown := 3

	func _init() -> void:
		super("Goals")
		name = "GoalsPanel"
		_cap = DeskUI.caption("")
		header_right.add_child(_cap)
		body.add_theme_constant_override("separation", 0)
		for i in 3:
			var b := Button.new()
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size.y = 44
			b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			b.set_meta("own_hover", true)
			b.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
			b.add_theme_stylebox_override("hover", UI.box(UI.HOVER, 6))
			b.add_theme_stylebox_override("pressed", UI.box(UI.SELECTED, 6))
			b.add_theme_stylebox_override("hover_pressed", UI.box(UI.SELECTED, 6))
			b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
			b.pressed.connect(_on_row)
			body.add_child(b)
			var v := VBoxContainer.new()
			v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			v.add_theme_constant_override("separation", 6)
			v.alignment = BoxContainer.ALIGNMENT_CENTER
			v.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(v)
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 8)
			h.mouse_filter = Control.MOUSE_FILTER_IGNORE
			v.add_child(h)
			var t := UI.label("", Kit.fs_secondary(), UI.TEXT)
			t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			t.clip_text = true
			t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			h.add_child(t)
			var c := UI.label("", Kit.fs_caption(), EarnDesk.sub())
			c.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			h.add_child(c)
			var bar := Bar.new()
			v.add_child(bar)
			_rows.append([b, t, c, bar])

	func set_shown(n: int) -> void:
		if n != shown:
			shown = n
			_sig = ""
			refresh()

	func refresh() -> void:
		var tasks: Array = Game.daily_tasks()
		var sig := str(shown) + str(tasks) + str(Game.daily_reward())
		if sig == _sig:
			return
		_sig = sig
		var done := 0
		for t in tasks:
			if bool(t.get("done", false)):
				done += 1
		_cap.text = "%d of %d · %s each" % [done, tasks.size(), Game.money_short(Game.daily_reward())]
		tooltip_text = "Each goal pays %s, in To claim.\nClick for Goals" % Game.money_short(Game.daily_reward())
		for i in _rows.size():
			var r: Array = _rows[i]
			var b: Button = r[0]
			if i >= tasks.size() or i >= shown:
				b.visible = false
				continue
			b.visible = true
			var t: Dictionary = tasks[i]
			var g := float(t["goal"])
			var have := minf(float(t["progress"]), g)
			var money := bool(t.get("money", false))
			var fin := bool(t.get("done", false))
			(r[1] as Label).text = String(t["text"])
			(r[1] as Label).add_theme_color_override("font_color", EarnDesk.sub() if fin else UI.TEXT)
			(r[2] as Label).text = "Done" if fin else "%s / %s" % [GoalsPage.GoalRow._n(have, money), GoalsPage.GoalRow._n(g, money)]
			(r[3] as Bar).set_value(1.0 if fin else (clampf(have / g, 0.0, 1.0) if g > 0.0 else 0.0))
			b.tooltip_text = tooltip_text

	func _on_row() -> void:
		var main := get_tree().root.get_node_or_null("Main")
		if main != null and main.has_method("_open_target"):
			Kit.tick()
			main.call("_open_target", "goals")
