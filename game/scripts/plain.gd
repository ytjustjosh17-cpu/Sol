class_name Plain
extends RefCounted
## Quiet ways to show a price or a second action, so a screen keeps one
## filled shape (its main action) and everything else reads as text.


static func price(r: Row, text: String, color: Color = UI.TEXT) -> void:
	## A row's value as plain right-aligned text: semibold, no fill. The whole
	## row stays the tap target. TEXT when you can pay, SUB when you can't.
	var l := r.value_l
	l.text = text
	var key := "bold|%s" % color.to_html()
	if l.get_meta("look", "") != key:
		l.set_meta("look", key)
		l.remove_theme_stylebox_override("normal")
		l.add_theme_color_override("font_color", color)
		l.add_theme_font_override("font", UI.SEMI)
		l.add_theme_font_size_override("font_size", UI.FS_SECONDARY)


static func outline(b: Button, radius := 24) -> void:
	## A second action as a 1 px outline with no fill, beside a filled main one.
	UI.paint_outline(b, UI.TEXT, radius)


const TWO_COL_MIN := 660.0   # page content a two-column page needs (about 320 a column)


static func two_cols(min_content := TWO_COL_MIN) -> bool:
	## Two columns for a page whose cards need room: the page area is wide
	## (Kit.wide) and its content, less the side margins, fits both. A 600
	## unit area already counts as wide, but rows with long prices need more.
	return Kit.wide and Kit.page_width() - 2.0 * Kit.margin() >= min_content


# ---- desktop helpers (Kit.desktop) -------------------------------------------
# Small parts the Invest, Bank and Items pages share on a computer. Phones
# never build them.


const DESK_SIDE := 24.0    # the gutter between the sidebar and the content


static func desk_max() -> float:
	## The shared widest content of a desktop page (Kit.content_max()).
	return Kit.content_max()


static func desk_fit(p: Page, most := -1.0) -> void:
	## Desktop section pages lay out from the frame's width (Kit.page_width()
	## gives the narrower side while the inspector is open): every page starts
	## at the same left edge (the sidebar and a 24 gutter) and stops at
	## desk_max(), left-aligned, never centred. The header lines up with it.
	if p._margin == null or p.scroll == null:
		return
	var right := _desk_right(most)
	p._margin.add_theme_constant_override("margin_left", int(DESK_SIDE))
	p._margin.add_theme_constant_override("margin_right", int(right))
	p._margin.add_theme_constant_override("margin_bottom", 32)
	if p.header != null:
		p.header.offset_left = DESK_SIDE
		p.header.offset_right = -right


static func _desk_right(most := -1.0) -> float:
	var m := desk_max() if most <= 0.0 else most
	return maxf(DESK_SIDE, Kit.main_width() - m - DESK_SIDE)


static func desk_width(most := -1.0) -> float:
	## The content width of a desktop section page (desk_fit's margins). Read
	## from the frame, not the page's own size: a ScrollContainer that can't
	## scroll sideways grows to its content, so its size can't decide columns.
	return Kit.main_width() - DESK_SIDE - _desk_right(most)


static func dur(s: float) -> String:
	## A length of time: UI.dur ("1d 18h", "3h 5m", "45m") on a computer,
	## Game.clock on phones (as they always were).
	return UI.dur(s) if Kit.desktop else Game.clock(s)


static func long_wait(s: float) -> String:
	## An estimate of a long wait that still reads: up to about 60 days as a
	## duration ("12d"), then in months ("5 months") and years ("4.5
	## years"), past a century "over 100 years". `s` in seconds. No "~":
	## every wait is an estimate, and the sign is one more thing to read.
	var days := s / 86400.0
	if days < 60.0:
		return dur(s)
	if days < 365.0:
		return "%d months" % int(round(days / 30.44))
	var y := days / 365.25
	if y >= 100.0:
		return "over 100 years"
	if y < 10.0:
		var t := str(snappedf(y, 0.5)).trim_suffix(".0")
		return "1 year" if t == "1" else "%s years" % t
	return "%d years" % int(round(y))


static func wait_fix(wait: String) -> String:
	## A wait from ItemsPage.wait_text() ("1636d", "1636 days") turned into
	## a long-wait phrase when it runs past about 60 days; anything else
	## comes back as is.
	var t := wait.strip_edges().trim_prefix("~")
	var n := t.trim_suffix(" days").trim_suffix("d")
	if n.is_valid_int() and int(n) >= 60:
		return long_wait(float(int(n)) * 86400.0)
	return wait


static func top_fade(p: Page) -> void:
	## Desktop: a soft fade under the page header once the page is scrolled,
	## so a table or a figure cut by the header reads as "more above" instead
	## of a hard clip (the bottom one is Page._build_fade). Never takes the mouse.
	if not Kit.desktop or p == null or p.scroll == null or p.has_node("PageTopFade"):
		return
	var f := TextureRect.new()
	f.name = "PageTopFade"
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	f.stretch_mode = TextureRect.STRETCH_SCALE
	f.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	f.anchor_left = 0.0
	f.anchor_right = 1.0
	f.anchor_top = 0.0
	f.anchor_bottom = 0.0
	f.offset_top = p.scroll.offset_top
	f.offset_bottom = p.scroll.offset_top + 24.0
	f.offset_right = -12.0   # clear of the scroll bar
	f.visible = false
	p.add_child(f)
	var bar := p.scroll.get_v_scroll_bar()
	var sync := func(_v = 0.0):
		if not is_instance_valid(f):
			return
		var on := bar.value > 2.0
		if on:
			var bg: Color = UI.DESK_INSPECTOR if p.in_inspector() else UI.BG
			if f.get_meta("bg", Color(0, 0, 0, 0)) != bg:
				f.set_meta("bg", bg)
				var gr := Gradient.new()
				gr.set_color(0, Color(bg, 0.95))
				gr.set_color(1, Color(bg, 0.0))
				var tex := GradientTexture2D.new()
				tex.gradient = gr
				tex.fill_from = Vector2(0, 0)
				tex.fill_to = Vector2(0, 1)
				tex.width = 4
				tex.height = 32
				f.texture = tex
		if f.visible != on:
			f.visible = on
	bar.value_changed.connect(sync)
	bar.changed.connect(sync)


static func hours(h: float) -> String:
	## A set number of hours in a rule ("4h lock", "one every 4h"): UI.dur on
	## phones too, so it matches the countdown beside it ("8h", not "8 h"
	## next to "7h 59m"). Up to two days in hours ("24h lock", not "1d lock").
	if h < 48.0 and is_equal_approx(h, roundf(h)):
		return "%dh" % int(roundf(h))
	return UI.dur(h * 3600.0)


static func signed(v: float) -> String:
	## A result with its sign: "+£1.2K", "-£40", and "£0" (never "+£0")
	## when it rounds to nothing.
	var t := Game.money_short(absf(v))
	if t == Game.money_short(0.0):
		return t
	return ("+" if v > 0.0 else "-") + t


static func change(pct: float) -> String:
	## A price move: "▲ +1.25%" or "▼ −0.50%" (AssetDetail.change_text).
	return "%s%.2f%%" % ["▲ +" if pct > -0.005 else "▼ −", absf(pct)]   # a move under 0.005% is +0.00%, never "▼ −0.00%"


static func money(v: float) -> String:
	## Money in a table or a line beside other money. On a computer, one rule:
	## three figures (money_short) from £1K, whole pounds from £10, pence only
	## under £10 ("+£47" beside "£750", not "+£47.17"). Phones: money_short.
	var a := absf(v)
	if Kit.desktop and a >= 9.995 and a < 999.5:
		return ("-" if v < 0.0 else "") + Game.CUR + "%d" % int(round(a))
	return Game.money_short(v)


static func sub_col() -> Color:
	## Secondary text on a computer (captions, hints, quiet figures): the
	## shell's lighter desktop token when it has one, else SUB.
	return UI.sub()


static func afford_col(can: bool) -> Color:
	## A cost you can pay now reads in TEXT, one you can't in the quiet colour
	## (as Plain.price does on phones). Never red: that is not a warning.
	return UI.TEXT if can else sub_col()


static func desk_enabled(b: Button, on: bool, primary := false) -> void:
	## Page.set_enabled for a computer, with an off look that still reads: no
	## fill, a faint edge and the label in the quiet colour (a grey fill made
	## the words hard to read). Still clickable, so a click can say why not.
	if on or not Kit.desktop:
		Page.set_enabled(b, on, primary)
		return
	b.disabled = false
	b.set_meta("blocked", true)
	# 1.4 fix round: the quietest text that still reads (UI.faint(), 4.5:1)
	# and the faint line colour for the edge, so it never passes for a live
	# outline button beside one.
	UI.paint(b, Color(0, 0, 0, 0), UI.faint(), 8, UI.DESK_LINE.lerp(UI.DIM, 0.25))


static func desk_row(sep := 16) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func desk_col(sep := 16) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return v


static func desk_line(cap: String, val := "", tip := "") -> Array:
	## A caption on the left and its value on the right (an order ticket or a
	## summary line). Returns [row, value label].
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.custom_minimum_size.y = 26
	var c := UI.label(cap, Kit.fs_secondary(), sub_col())
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(c)
	var v := UI.label(val, Kit.fs_body(), UI.TEXT, true)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(v)
	if tip != "":
		DeskUI.tip(h, tip)
	return [h, v]


static func desk_stats(parent: Control, specs: Array, cols := 0) -> Array:
	## A row (or a grid of `cols`) of DeskPanel.Stat figures. specs: [[caption,
	## tip, big], ...]. Returns the Stats in order.
	var box: Container
	if cols > 0:
		var g := GridContainer.new()
		g.columns = cols
		g.add_theme_constant_override("h_separation", 16)
		g.add_theme_constant_override("v_separation", 14)
		box = g
	else:
		box = desk_row(24)
	parent.add_child(box)
	var out: Array = []
	for s in specs:
		var st := DeskPanel.Stat.new(String(s[0]), String(s[1]) if s.size() > 1 else "", bool(s[2]) if s.size() > 2 else false)
		st.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(st)
		out.append(st)
	return out


static func desk_bar(h := 6.0) -> ProgressBar:
	## A thin progress bar (a set, a loan): TRACK under a TEXT fill.
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(0, h)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_theme_stylebox_override("background", UI.box(UI.track(), int(h * 0.5)))
	b.add_theme_stylebox_override("fill", UI.box(UI.TEXT, int(h * 0.5)))
	return b


class DeskTabs extends PanelContainer:
	## Desktop: a compact switch (Shares / Property / Crypto, 1H / 1D / 1W),
	## the chosen one on a lighter fill. The same `index`, `select()` and
	## `changed` as Segmented, so page code reads one API.
	signal changed(index: int)
	var index := 0
	var _btns: Array = []

	func _init(labels: Array, small := false) -> void:
		var sb := UI.box(Color(0, 0, 0, 0), 8, 2, 2)
		sb.set_border_width_all(1)
		sb.border_color = UI.DESK_LINE
		add_theme_stylebox_override("panel", sb)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 2)
		add_child(h)
		for i in labels.size():
			var b := Button.new()
			b.text = String(labels[i])
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(40 if small else 0, 28)
			b.add_theme_font_size_override("font_size", Kit.fs_caption() if small else Kit.fs_secondary())
			b.set_meta("own_hover", true)
			var k: int = i
			b.pressed.connect(func():
				if k != index:
					select(k, true))
			h.add_child(b)
			_btns.append(b)
		select(0)

	func select(i: int, emit := false) -> void:
		index = clampi(i, 0, _btns.size() - 1)
		for k in _btns.size():
			var b: Button = _btns[k]
			var on := k == index
			var base := UI.box(UI.SELECTED if on else Color(0, 0, 0, 0), 6, 12, 0)
			for st in ["normal", "focus", "disabled"]:
				b.add_theme_stylebox_override(st, base)
			b.add_theme_stylebox_override("hover", UI.box(Color(UI.SELECTED, UI.SELECTED.a + UI.HOVER.a * 0.5) if on else UI.HOVER, 6, 12, 0))
			b.add_theme_stylebox_override("pressed", UI.box(UI.SELECTED, 6, 12, 0))
			b.add_theme_font_override("font", UI.SEMI if on else UI.REG)
			for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
				b.add_theme_color_override(c, UI.TEXT if on or c == "font_hover_color" else UI.SUB)
		if emit:
			Kit.tick(5)
			changed.emit(index)



class PinTable extends DeskTable:
	## A DeskTable whose rows marked "pin": true stay on top in any sort (your
	## holdings in a market), each group in the chosen order.
	func _init(cols: Array, sort_by := "", ascending := true) -> void:
		super(cols, sort_by, ascending)

	func _sorted(rows: Array) -> Array:
		var all: Array = super(rows)
		var top: Array = []
		var rest: Array = []
		for r in all:
			(top if bool((r as Dictionary).get("pin", false)) else rest).append(r)
		return top + rest


static func icon_quiet(kind: String, call: Callable) -> Button:
	## A 48 px quiet button with a drawn icon (minus, plus): never an ASCII
	## dash. The casino's own (CasinoGame.icon_quiet) for pages that start the
	## app: naming CasinoGame there would compile the whole casino at start.
	var b := UI.pill("", UI.RAISED, UI.TEXT, 15, 8 if Kit.desktop else 24)
	b.custom_minimum_size = Vector2(48, 48)
	var ic := Icon.new(kind, UI.TEXT, 22.0 if not Kit.desktop else 18.0)
	ic.position = Vector2(13, 13)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(ic)
	if Kit.desktop:
		b.resized.connect(func(): ic.position = ((b.size - ic.size) * 0.5).round())
	if call.is_valid():
		b.pressed.connect(call)
	Kit.press_fx(b)
	return b
