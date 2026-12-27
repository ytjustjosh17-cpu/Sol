class_name DeskUI
extends RefCounted
## Small building blocks for the desktop look (Kit.desktop). Sizes come from
## Kit's tokens (Kit.ctrl_h(), Kit.row_h(), Kit.fs_body() ...); colours from
## UI. Every control here has a hover, a pressed and a focus look, a pointer
## cursor (Kit adds it) and, where it helps, a tooltip.
## See docs/LAYOUT.md "Desktop" for the whole frame.


static func button(text: String, style := "secondary", tip := "") -> Button:
	## "primary" (TEXT fill, 40 high, one per view), "secondary" (1 px edge,
	## 36), "plain" (words only, 36). Width follows the words.
	var b: Button
	match style:
		"primary":
			b = UI.pill(text, UI.TEXT, UI.INK, Kit.fs_body(), 8)
			b.custom_minimum_size = Vector2(0, Kit.primary_h())
		"plain":
			b = UI.pill(text, Color(0, 0, 0, 0), UI.sub(), Kit.fs_body(), 8)
			b.custom_minimum_size = Vector2(0, Kit.ctrl_h())
		_:
			b = UI.pill(text, Color(0, 0, 0, 0), UI.TEXT, Kit.fs_body(), 8)
			UI.paint_outline(b, UI.TEXT, 8)
			b.custom_minimum_size = Vector2(0, Kit.ctrl_h())
	b.tooltip_text = tip
	return b


static func icon_button(icon: String, tip := "", side := -1.0, color: Color = UI.SUB) -> Button:
	## A square icon-only button (Back, Close, a table action). The tooltip
	## names it, since there are no words. The side is a control's height
	## (Kit.ctrl_h()) unless given.
	if side < 0.0:
		side = float(Kit.ctrl_h())
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(side, side)
	b.tooltip_text = tip
	b.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("hover", UI.box(UI.HOVER, 8))
	b.add_theme_stylebox_override("pressed", UI.box(UI.SELECTED, 8))
	b.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("focus", UI.focus_ring(8))
	b.set_meta("own_hover", true)
	var ic := Icon.new(icon, color, roundf(side * 0.56))
	ic.name = "Icon"
	b.add_child(ic)
	var fit := func(): ic.position = ((b.size - ic.size) * 0.5).round()
	b.resized.connect(fit)
	b.mouse_entered.connect(func(): ic.set_style(UI.TEXT))
	b.mouse_exited.connect(func(): ic.set_style(color))
	return b


static func caption(text: String) -> Label:
	## A quiet label over a value or a table column (14, SUB).
	return UI.label(text, Kit.fs_caption(), UI.sub())


static func value(text: String, size := -1, semibold := true) -> Label:
	## A number or short value (body size, Semibold unless asked).
	return UI.label(text, Kit.fs_body() if size < 0 else size, UI.TEXT, semibold)


static func hairline(vertical := false) -> ColorRect:
	## A 1 px DESK_LINE divider.
	var r := ColorRect.new()
	r.color = UI.DESK_LINE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.custom_minimum_size = Vector2(1, 0) if vertical else Vector2(0, 1)
	return r


static func tip(c: Control, text: String) -> Control:
	## Adds a tooltip to any control; labels and boxes start catching the
	## mouse so it shows (clicks still pass through).
	c.tooltip_text = text
	if c.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		c.mouse_filter = Control.MOUSE_FILTER_PASS
	return c


static func theme_into(th: Theme) -> void:
	## The desktop look for Godot's own parts: tooltips (a solid card with a
	## 1 px edge) and slim scroll bars. main.gd adds this to the root theme.
	var tp := UI.box(UI.PANEL, 8, 10, 6)
	tp.set_border_width_all(1)
	tp.border_color = UI.DESK_LINE
	th.set_stylebox("panel", "TooltipPanel", tp)
	th.set_color("font_color", "TooltipLabel", UI.TEXT)
	th.set_font_size("font_size", "TooltipLabel", Kit.fs_secondary())
	th.set_font("font", "TooltipLabel", UI.REG)
	for bar in ["VScrollBar", "HScrollBar"]:
		var track := StyleBoxEmpty.new()
		track.content_margin_left = 3
		track.content_margin_right = 3
		track.content_margin_top = 3
		track.content_margin_bottom = 3
		th.set_stylebox("scroll", bar, track)
		th.set_stylebox("scroll_focus", bar, track)
		# DIM, not RAISED: a slim bar still has to be seen on a laptop.
		var grab := UI.box(UI.DIM, 3)
		var grab_hi := UI.box(UI.SUB, 3)
		for sb in [grab, grab_hi]:
			(sb as StyleBoxFlat).content_margin_left = 3
			(sb as StyleBoxFlat).content_margin_right = 3
			(sb as StyleBoxFlat).content_margin_top = 3
			(sb as StyleBoxFlat).content_margin_bottom = 3
		th.set_stylebox("grabber", bar, grab)
		th.set_stylebox("grabber_highlight", bar, grab_hi)
		th.set_stylebox("grabber_pressed", bar, grab_hi)
	# LineEdit (amount boxes) on a computer: a caret and a focus edge.
	var le := UI.box(UI.PANEL, 8, 10, 6)
	le.set_border_width_all(1)
	le.border_color = UI.DESK_EDGE
	var lf := le.duplicate() as StyleBoxFlat
	lf.border_color = UI.SUB
	th.set_stylebox("normal", "LineEdit", le)
	th.set_stylebox("focus", "LineEdit", lf)
	th.set_color("caret_color", "LineEdit", UI.TEXT)
	th.set_color("selection_color", "LineEdit", UI.SELECTED)
