class_name Page
extends Control
## Scrolling page with a large title, optional back button and a column of content.
## Pages ask the root to push or pop detail pages.

signal push_page(page: Control)
signal pop_page

var title := ""
var scroll: ScrollContainer
var body: VBoxContainer
var _title_label: Label
## Desktop only (Kit.desktop): a fixed header above the scroll with Back (or
## Close in the inspector), where you came from, the title, and room on the
## right for the page's own actions. Null on phones.
var header: HBoxContainer
var header_right: HBoxContainer   # put page actions here (DeskUI.button, drop-downs)
var _crumb_l: Label
var _back_b: Button
const HEADER_H := 56.0


func _init(t := "", _back := false) -> void:   # _back: pushed pages pass true (rule R10)
	title = t
	set_meta("tap_layer", true)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	scroll = ScrollContainer.new()
	scroll.scroll_deadzone = 10  # a finger wobbling on a tap is not a scroll
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	add_child(scroll)
	if Kit.desktop:
		# A slim scroll bar shows when there is more (the wheel and the bar
		# scroll; nothing is dragged), and the header stays put above it.
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		scroll.offset_top = HEADER_H
		_build_header()
	var bar := scroll.get_v_scroll_bar()
	bar.value_changed.connect(_on_scrolled)
	bar.changed.connect(_on_scroll_range)
	if Kit.desktop:
		_build_fade(bar)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_top", 4)
	scroll.add_child(margin)
	_margin = margin
	_fit_column()
	scroll.resized.connect(func():
		_window_changed()
		_fit_column())
	if Kit.desktop:
		# The page's own width sets the margins (see _scroll_room()): when the window
		# shrinks, the page shrinks first and the margins follow it.
		resized.connect(func():
			_window_changed()
			_fit_column())
	Kit.layout_changed.connect(func(_l: bool):
		_window_changed()
		_fit_column()
		if body != null and is_visible_in_tree():
			refresh())   # texts that depend on the room (Kit.narrow())
	Kit.layout_changed.connect(func(_l: bool):
		_apply_split())
	resized.connect(_unstick_scroll)
	body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	margin.add_child(body)
	# Back lives in the bottom bar now (main.gd), so every page starts with the same gap.
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 4 if Kit.desktop or hosted() else 48)   # room for the cash pill at the top right
	body.add_child(gap)
	_top_gap = gap
	if Kit.desktop or hosted():
		# A computer: the first panel sits 4 under the header on every page
		# (Earn's too), not 4 + the 12 between children further down. A page
		# hosted in a PC window: the window's title bar is its title.
		gap.visible = false
	if hosted() and header != null:
		_title_label.visible = false
	if title != "" and not Kit.desktop and not hosted():
		_title_label = UI.display(title, 40)
		_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(_title_label)
	build()
	if not Kit.desktop and not hosted():
		resized.connect(func(): Kit.layout_soon(_title_band))
		if _title_label != null:
			_title_label.tree_entered.connect(_title_band)   # a page moved it to a side column (or back): the room under the pill follows at once
		Kit.layout_changed.connect(func(_l: bool): Kit.layout_soon(_title_band))   # after a page has moved its title to a side column
	if hosted() and header != null and header_right.get_child_count() == 0:
		header.visible = false   # nothing of its own up there: the window's title bar is enough
		scroll.offset_top = 0.0
	_apply_split()
	_fit_column()   # the title exists now: give it its landscape size
	_title_band()
	Game.changed.connect(_on_changed)
	visibility_changed.connect(func():
		if is_visible_in_tree():
			_title_band()
			refresh())
	refresh()


# ---- the title beside the cash pill (phones, 1.13) ---------------------------
var _top_gap: Control
const BAND_SPARE := 26.0    # the space kept between them: room for a few more digits
const BAND_LINE := 44.0     # the row's height: the title's middle is the pill's


func _title_band() -> void:
	## Phones: the title stands on the cash pill's row, so the page starts a
	## row higher. At 40, or at 28 when 40 is too wide; a longer title keeps a
	## row of its own under the pill, as before. Decided as the page opens or
	## changes size, never as cash ticks (cash_wider() only steps back).
	if Kit.desktop or hosted() or _top_gap == null or _title_label == null:
		return
	var fs := UI.FS_FIGURE if compact_title_land and Kit.short else UI.FS_TITLE
	var on := false
	if _title_label.get_parent() == body and _title_label.visible and _title_label.text != "" and not (Kit.rail and Kit.top_line):
		for f in ([fs] if fs == UI.FS_FIGURE else [fs, UI.FS_FIGURE]):
			if _band_need(f) + BAND_SPARE <= _band_room():
				on = true
				fs = f
				break
	_set_band(on, fs)


func _band_need(fs: int) -> float:
	var f: Font = _title_label.get_theme_font("font")
	return f.get_string_size(_title_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


func _band_room() -> float:
	## From the title's left edge to the cash pill (always taken as over this
	## page, so nothing jumps when a page opens beside it).
	var w := size.x if size.x > 1.0 else Kit.page_width()
	return w - float(_margin.get_theme_constant("margin_left")) - 16.0 - Kit.cash_pill_w()


var _banded := false


func _set_band(on: bool, fs: int) -> void:
	if not on and not _banded:
		return   # nothing of ours to undo: a casino game places its own title and gap
	_banded = on
	_top_gap.visible = not on
	_title_label.custom_minimum_size.y = BAND_LINE if on else 0.0
	_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER if on else VERTICAL_ALIGNMENT_TOP
	if _title_label.get_theme_font_size("font_size") != fs:
		_title_label.add_theme_font_size_override("font_size", fs)


func title_in_band() -> bool:
	## The title shares the cash pill's row now (main.gd's top strip shows sooner then).
	return _banded


func cash_wider() -> void:
	## The pill grew as cash did (main.gd): only if it would touch the title
	## does the title go back to its own row.
	if title_in_band() and _title_label != null and _title_label.get_parent() == body and _title_label.visible \
			and _band_need(_title_label.get_theme_font_size("font_size")) + 4.0 > _band_room():
		_set_band(false, UI.FS_FIGURE if compact_title_land and Kit.short else UI.FS_TITLE)


const REFRESH_MS := 250   # pages redraw at most 4 times a second (battery)
var _last_refresh_ms := -100000
var _refresh_queued := false


func _on_changed() -> void:
	if not is_visible_in_tree():
		return
	var t := Time.get_ticks_msec()
	if t - _last_refresh_ms >= REFRESH_MS:
		_last_refresh_ms = t
		refresh()
	elif not _refresh_queued:
		# Catch the last change too, a moment later.
		_refresh_queued = true
		get_tree().create_timer(float(REFRESH_MS - (t - _last_refresh_ms)) / 1000.0).timeout.connect(func():
			_refresh_queued = false
			if is_instance_valid(self) and is_visible_in_tree():
				_last_refresh_ms = Time.get_ticks_msec()
				refresh())


# Speed round 2: what is below the fold is made over the next frames, a few
# ms of it each, so a page opens in the time its first screen takes. The
# finished page is the same one (tests/speed_same_test.gd compares them).
const LATER_MS := 4.0
static var all_at_once := false   # tests: make everything before the first frame
var _later: Array = []            # Callables; each makes one row


func later(make: Callable) -> void:
	## Runs `make` in one of the next frames (now with all_at_once).
	if all_at_once:
		make.call()
		return
	_later.append(make)
	var tree := Engine.get_main_loop() as SceneTree   # (a page off the tree still finishes)
	if not tree.process_frame.is_connected(_run_later):
		tree.process_frame.connect(_run_later)


func _run_later() -> void:
	var t0 := Time.get_ticks_usec()
	while not _later.is_empty():
		(_later.pop_front() as Callable).call()
		if float(Time.get_ticks_usec() - t0) >= LATER_MS * 1000.0:
			break
	if _later.is_empty():
		(Engine.get_main_loop() as SceneTree).process_frame.disconnect(_run_later)


func finish_later() -> void:
	## The rest now: something needs a row that has not been made yet.
	while not _later.is_empty():
		(_later.pop_front() as Callable).call()


func first_rows(row_h: float, above := 0.0) -> int:
	## Rows of `row_h` that can show before any scroll, with at least `above`
	## px over them; one spare. Twice as many when the page is still unsized.
	var h := size.y if size.y > 1.0 else Kit.screen().y * 2.0
	return maxi(1, ceili((h - above) / row_h)) + 1


func build() -> void:
	pass


func hosted() -> bool:
	## Shown inside a Helios OS app window (AppWindow.host_page): the window
	## carries the title and the chrome, so the page drops its own top gap,
	## big title and the room kept for the bottom bar.
	return has_meta("hosted")


var _margin: MarginContainer
var foot_room := 0   # more room at the end while the guide's line stands there (guide.gd)
var wide := false   # opt-in: use the page's full width instead of the reading column (e.g. the rebirth tree)
## Opt-in (phones and tablets): a short list page caps its column at this
## many units, centred, so a tablet doesn't stretch a row's title and its
## price hundreds apart (Mastery). 0 = Kit.column_max(). Phones are narrower.
var reading_max := 0.0
## Opt-in: a smaller 28 px title when the window is short (a phone held
## sideways), so the first card shows sooner.
var compact_title_land := false
## Opt-in two columns when the page area is wide (Kit.wide): nodes passed to
## pin_left() (and the title) stand in a fixed column on the left while the
## rest scrolls on the right. One column: they go back to their places.
const LAND_LEFT_W := 250.0    # the left column on a phone held sideways
const WIDE_LEFT_W := 320.0    # and on bigger screens
var _left_nodes: Array = []   # [Control, index in body]
var _left_box: VBoxContainer


static func left_width() -> float:
	return LAND_LEFT_W if Kit.short else WIDE_LEFT_W


func _fit_column() -> void:
	## Side margins from Kit.margin(); on a wide page area the column is
	## centred and at most Kit.column_max() wide. With the bottom bar the
	## content keeps room for it at the end; with the rail it needs little.
	if _margin == null:
		return
	if Kit.desktop:
		_fit_desk()
		return
	var side := 10.0 if hosted() else Kit.margin()   # hosted: the window's frame is already a margin
	if scroll != null and not _split_on():
		# A `wide` page still stops at the widest content for its columns
		# (1040 for two, 1400 for three), except on a phone held sideways.
		var most := Kit.column_max()
		if wide:
			most = INF if Kit.short else float(Kit.COLS_MAX[clampi(Kit.cols, 1, 3) - 1])
		elif reading_max > 0.0:
			most = minf(most, reading_max)
		side = maxf(side, (_scroll_room() - most) * 0.5)
	_margin.add_theme_constant_override("margin_left", int(side))
	_margin.add_theme_constant_override("margin_right", int(side))
	_margin.add_theme_constant_override("margin_bottom", 32 if Kit.desktop else (16 if hosted() else (24 if Kit.rail else 104 + foot_room)))
	if header != null:
		header.offset_left = side
		header.offset_right = -side
	if _title_label != null and compact_title_land and not Kit.desktop and not title_in_band():   # opt-in only: other pages size their own titles (_title_band sizes one beside the cash)
		_title_label.add_theme_font_size_override("font_size", UI.FS_FIGURE if Kit.short else UI.FS_TITLE)
	if _left_box != null and _left_box.visible:
		_left_box.size = Vector2(left_width(), maxf(0.0, size.y - 16.0))


func _fit_desk() -> void:
	## A computer: one content rule for every page (Kit.desk_sides()). The
	## content starts at the gutter, the same left edge on every section
	## (16 in the inspector), and fills the room up to Kit.DESK_CONTENT_MAX; the
	## header lines up with it. No page centres itself or keeps a narrow
	## column. `wide` changes nothing here.
	var sides := Kit.desk_sides(_scroll_room() if scroll != null else size.x, in_inspector())
	_margin.add_theme_constant_override("margin_left", int(sides.x))
	_margin.add_theme_constant_override("margin_right", int(sides.y))
	_margin.add_theme_constant_override("margin_bottom", 32)
	if header != null:
		header.offset_left = sides.x
		header.offset_right = -sides.y
	if _left_box != null and _left_box.visible:
		_left_box.size = Vector2(left_width(), maxf(0.0, size.y - 16.0))


func desk_content_width() -> float:
	## Desktop: the width this page's content gets now (its room less the
	## gutters, at most Kit.DESK_CONTENT_MAX). Lay panels out from this.
	return Kit.desk_content_width(_scroll_room() if scroll != null else size.x, in_inspector())


func in_inspector() -> bool:
	## Desktop: this page sits in the inspector beside a section page.
	var p := get_parent()
	return p != null and p.name == "DetailPane" and Kit.pane_open


func fade_bg() -> Color:
	## What the page's edge fades melt into: a My PC window's face, the
	## inspector, or the page's own background.
	if hosted():
		return UI.PANEL
	return UI.DESK_INSPECTOR if in_inspector() else UI.BG


func _scroll_room() -> float:
	## The width the scroll gets from the page. Phones read the scroll's own
	## size. A computer works it out from the page's size and the scroll's
	## offsets: the scroll can't shrink below its content's minimum, and that
	## minimum holds the margins worked out from the last, wider size, so
	## reading the scroll would keep a shrinking window's page too wide.
	if not Kit.desktop or size.x <= 0.0:
		return scroll.size.x
	return maxf(0.0, size.x - scroll.offset_left + scroll.offset_right)


var _turns := 0


func _unstick_scroll() -> void:
	## A turn or a fold while this page was wider (the Bank's columns in the
	## side pane) can leave the scroll wider than the page: Godot clamped it to
	## its content's old minimum and never sizes it down again, so buttons sat
	## off the screen. A frame later, when the content has settled, size it back.
	await get_tree().process_frame
	if scroll == null or not is_inside_tree():
		return
	var w := size.x - scroll.offset_left + scroll.offset_right
	if scroll.size.x > w + 0.5 and w > 0.0:
		# A nudge and back works the rect out again from the offsets. (Setting
		# .size would write a still-wide minimum into the offsets for good.)
		var r := scroll.offset_right
		scroll.offset_right = r - 1.0
		scroll.offset_right = r
	# Turned and back, the scroll kept the sideways content's range (Records
	# and Head office wouldn't scroll at all): sort it once more, settled.
	_turns += 1
	var turn := _turns
	await get_tree().create_timer(0.3).timeout
	if turn == _turns and is_instance_valid(scroll):
		scroll.queue_sort()


func _split_on() -> bool:
	return _left_box != null and _left_box.visible


func pin_left(n: Control) -> void:
	## Opt-in two columns when wide (call from build()). The title joins
	## the left column automatically.
	if _title_label != null and _left_nodes.is_empty():
		_left_nodes.append([_title_label, -1])
	_left_nodes.append([n, -1])


func _apply_split() -> void:
	if _left_nodes.is_empty() or body == null:
		return
	var split: bool = Kit.wide
	if split and _left_box == null:
		_left_box = VBoxContainer.new()
		_left_box.add_theme_constant_override("separation", 12)
		_left_box.clip_contents = true
		add_child(_left_box)
	if split:
		for it in _left_nodes:
			var n: Control = it[0]
			if n.get_parent() == body:
				it[1] = n.get_index()
				body.remove_child(n)
				_left_box.add_child(n)
		_left_box.visible = true
		_left_box.position = Vector2(Kit.margin(), 8)
		_left_box.size = Vector2(left_width(), size.y - 16.0)
		scroll.offset_left = left_width() + Kit.margin() + 8.0
	else:
		# Back into the one column, each at its old place (lowest first).
		var back: Array = _left_nodes.duplicate()
		back.sort_custom(func(a, b): return int(a[1]) < int(b[1]))
		for it in back:
			var n: Control = it[0]
			if _left_box != null and n.get_parent() == _left_box:
				_left_box.remove_child(n)
				body.add_child(n)
				if int(it[1]) >= 0:
					body.move_child(n, mini(int(it[1]), body.get_child_count() - 1))
		if _left_box != null:
			_left_box.visible = false
		scroll.offset_left = 0.0
	_fit_column()


func back_first() -> bool:
	## Back (the phone's button or swipe) asks the page on top first: true when
	## it closed something small (a card) and the page itself stays.
	return false


func refresh() -> void:
	pass


# ---- desktop header (Kit.desktop) --------------------------------------------

func _build_header() -> void:
	header = HBoxContainer.new()
	header.name = "DeskHeader"
	header.anchor_right = 1.0
	header.offset_left = 24
	header.offset_right = -24
	header.offset_bottom = HEADER_H
	header.add_theme_constant_override("separation", 10)
	header.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(header)
	_back_b = DeskUI.icon_button("back", "Back (Esc)")
	_back_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_back_b.visible = false
	_back_b.pressed.connect(func(): pop_page.emit())
	header.add_child(_back_b)
	_crumb_l = UI.label("", Kit.fs_secondary(), UI.sub())
	_crumb_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_crumb_l.visible = false
	header.add_child(_crumb_l)
	_title_label = UI.display(title, Kit.fs_title())
	_title_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.clip_text = true
	_title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	header.add_child(_title_label)
	header_right = HBoxContainer.new()
	header_right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header_right.add_theme_constant_override("separation", 8)
	header.add_child(header_right)


var _fade: TextureRect
const FADE_H := 28.0


func _build_fade(bar: VScrollBar) -> void:
	## Desktop: a soft fade over the last 28 units of the page while more
	## lies below, so a list cut by the window's edge reads as "scroll for
	## more" (it clears at the end). It never takes the mouse.
	_fade = TextureRect.new()
	_fade.name = "PageFade"
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.stretch_mode = TextureRect.STRETCH_SCALE
	_fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_fade.anchor_left = 0.0
	_fade.anchor_right = 1.0
	_fade.anchor_top = 1.0
	_fade.anchor_bottom = 1.0
	_fade.offset_top = -FADE_H
	_fade.offset_right = -12.0   # clear of the scroll bar
	_fade.visible = false
	add_child(_fade)
	bar.value_changed.connect(func(_v: float): _sync_fade())
	bar.changed.connect(_sync_fade)
	_paint_fade()


func _paint_fade() -> void:
	var bg: Color = fade_bg()
	if _fade.get_meta("bg", Color(0, 0, 0, 0)) == bg:
		return
	_fade.set_meta("bg", bg)
	var gr := Gradient.new()
	gr.set_color(0, Color(bg, 0.0))
	gr.set_color(1, Color(bg, 0.92))
	var tex := GradientTexture2D.new()
	tex.gradient = gr
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(0, 1)
	tex.width = 4
	tex.height = 32
	_fade.texture = tex


func _sync_fade() -> void:
	if _fade == null:
		return
	var bar := scroll.get_v_scroll_bar()
	var more := bar.max_value - bar.page - bar.value > 2.0
	if more:
		_paint_fade()
	if _fade.visible != more:
		_fade.visible = more


func set_crumb(from: String, back := "none") -> void:
	## Desktop header (main.gd calls this): `from` is where you came from
	## ("Business"), shown before the title; `back` is "back" (an arrow),
	## "close" (an X, the first page in the inspector) or "none" (a section).
	if header == null:
		return
	_crumb_l.text = (from + ("  /" if title != "" else "")) if from != "" else ""
	_crumb_l.visible = from != ""
	_back_b.visible = back != "none"
	var ic := _back_b.get_node_or_null("Icon") as Icon
	if ic != null:
		ic.kind = "close" if back == "close" else "back"
		ic.queue_redraw()
	_back_b.tooltip_text = "Close (Esc)" if back == "close" else "Back (Esc)"


func set_title(t: String) -> void:
	## Change the page title (both layouts).
	title = t
	if _title_label != null:
		_title_label.text = t
		_title_label.add_theme_font_override("font", UI.caps_font(t))
		_title_band()


# ---- keeping the scroll position across window changes ------------------------
# A window change (turn, fold, split screen, moving into the detail pane) can
# shrink the scroll range so far that the position is clamped, even to 0
# when the page fits. The page remembers where the player had it and goes
# back there when the range grows again.
var _scroll_wish := 0.0
var _resized_ms := -100000   # when the window (not the content) last changed
const KEEP_MS := 1500        # how long after a window change a clamp is not the player's doing


func _window_changed() -> void:
	_resized_ms = Time.get_ticks_msec()


func _just_resized() -> bool:
	return Time.get_ticks_msec() - _resized_ms < KEEP_MS


func _scroll_end() -> float:
	var bar := scroll.get_v_scroll_bar()
	return maxf(0.0, bar.max_value - bar.page)


func _on_scrolled(v: float) -> void:
	# Pushed to the end and below the wish: the range shrank, not the player.
	if _just_resized() and v < _scroll_wish and v >= _scroll_end() - 1.0:
		return
	_scroll_wish = v


func _on_scroll_range() -> void:
	if not _just_resized():
		return
	var v := scroll.get_v_scroll_bar().value
	if _scroll_wish > v + 0.5 and _scroll_end() > v + 0.5:
		scroll.scroll_vertical = int(minf(_scroll_wish, _scroll_end()))


func scroll_wish() -> int:
	## Where the player last scrolled to (main.gd restores it after a move).
	return int(_scroll_wish)


# ---- helpers for subclasses ------------------------------------------------

func card(parent: Control = null, radius := 16) -> VBoxContainer:
	var pc := PanelContainer.new()
	var sb := UI.box(UI.PANEL, radius)
	if Kit.desktop:
		# A computer: tighter corners and a 1 px edge, like DeskPanel.
		sb = UI.box(UI.PANEL, mini(radius, Kit.radius()))
		sb.set_border_width_all(1)
		sb.border_color = UI.DESK_EDGE
	pc.add_theme_stylebox_override("panel", sb)
	pc.mouse_filter = Control.MOUSE_FILTER_PASS
	(parent if parent else body).add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	pc.add_child(v)
	return v


func padded(parent: Control, pad := 16, gap := 8) -> VBoxContainer:
	var m := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, pad)
	parent.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	m.add_child(v)
	return v


func section(text: String, right := "") -> Label:
	var h := HBoxContainer.new()
	body.add_child(h)
	var l := UI.label(text, Kit.fs_section(), UI.TEXT, true)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	var r := UI.label(right, Kit.fs_caption(), UI.sub())
	h.add_child(r)
	return r


func separator(parent: Control, indent := 16) -> void:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", indent)
	parent.add_child(m)
	var line := ColorRect.new()
	line.color = UI.RAISED
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(line)


func button(text: String, primary := true, call: Callable = Callable()) -> Button:
	var r := 8 if Kit.desktop else 24
	var b := UI.pill(text, UI.TEXT if primary else Color(0, 0, 0, 0), UI.INK if primary else UI.TEXT, Kit.fs_body(), r)
	if not primary:
		UI.paint_outline(b, UI.TEXT, r)
	b.custom_minimum_size = Vector2(0, (Kit.primary_h() if primary else Kit.ctrl_h()) if Kit.desktop else 48)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if call.is_valid():
		b.pressed.connect(func():
			if b.get_meta("blocked", false):
				Motion.shake(b)
				say_why(b)
				return
			Kit.tick()
			call.call())
	Kit.press_fx(b)
	return b


static func say_why(b: Button) -> void:
	## A greyed button's tap says why in a toast (with Less motion and Buzz
	## off a shake alone says nothing, 1.12.x). The page sets meta "why": a
	## Callable that returns the words (or shows them itself and returns "").
	if b.has_meta("why"):
		var w = b.get_meta("why")
		var t: String = String(w.call()) if w is Callable else String(w)
		if t != "":
			Kit.toast(t)
		return
	Kit.toast("Not enough cash yet" if b.text.contains(Game.CUR) else "Not yet")


static func set_enabled(b: Button, on: bool, primary := true) -> void:
	## Greyed out but still tappable, so a tap can say "not yet" with a shake.
	b.disabled = false
	b.set_meta("blocked", not on)
	var r := 8 if Kit.desktop else 24
	if on and primary:
		UI.paint(b, UI.TEXT, UI.INK, r)
	elif on:
		UI.paint_outline(b, UI.TEXT, r)
	else:
		UI.paint_off(b, r)


func entered() -> void:
	## Called when this page slides in; content arrives in order.
	Motion.enter_stagger(body.get_children())
