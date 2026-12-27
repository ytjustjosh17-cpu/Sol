class_name DeskPanel
extends PanelContainer
## A titled panel for desktop pages (Kit.desktop): PANEL fill, a 1 px DESK_EDGE,
## corners Kit.radius(). The header row holds the title on the left and
## `header_right` for a figure, a drop-down or a small action; `body` holds
## the content. `flush` drops the side padding of the body so a DeskTable
## runs edge to edge (its rows keep their own padding).
##   var p := DeskPanel.new("Companies")
##   p.header_right.add_child(DeskUI.button("New", "secondary"))
##   p.body.add_child(table)
## Stat (below) is one labelled figure for dashboards and the status bar.

var body: VBoxContainer
var header: HBoxContainer
var header_right: HBoxContainer
var title_l: Label
const PAD := 16


func _init(title := "", flush := false) -> void:
	var sb := UI.box(UI.PANEL, Kit.radius())
	sb.set_border_width_all(1)
	sb.border_color = UI.DESK_EDGE
	add_theme_stylebox_override("panel", sb)
	mouse_filter = Control.MOUSE_FILTER_PASS
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	add_child(col)
	var hm := MarginContainer.new()
	for side in ["left", "right"]:
		hm.add_theme_constant_override("margin_" + side, PAD)
	hm.add_theme_constant_override("margin_top", 12)
	hm.add_theme_constant_override("margin_bottom", 8)
	col.add_child(hm)
	header = HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	header.custom_minimum_size.y = 28
	hm.add_child(header)
	title_l = UI.label(title, Kit.fs_section(), UI.TEXT, true)
	title_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_l.clip_text = true
	title_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	header.add_child(title_l)
	header_right = HBoxContainer.new()
	header_right.add_theme_constant_override("separation", 8)
	header_right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(header_right)
	hm.visible = title != ""
	var bm := MarginContainer.new()
	bm.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "right"]:
		bm.add_theme_constant_override("margin_" + side, 0 if flush else PAD)
	bm.add_theme_constant_override("margin_top", 0 if title != "" else 12)
	bm.add_theme_constant_override("margin_bottom", 8 if flush else 14)
	col.add_child(bm)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	bm.add_child(body)


func set_title(t: String) -> void:
	title_l.text = t
	(header.get_parent() as Control).visible = t != ""


class Stat:
	extends VBoxContainer
	## A caption over a value ("Income" / "£12.4K/h"). `big` uses Tanker
	## for the value (digits only; money with small letters falls back to
	## Semibold, see UI.caps_font). The tooltip carries the detail.
	var cap: Label
	var val: Label
	var _big := false
	var _size := 15

	func _init(caption_text: String, tip_text := "", big := false, size := -1) -> void:
		_big = big
		_size = size if size > 0 else (22 if big else Kit.fs_body() + 1)
		add_theme_constant_override("separation", 0)
		alignment = BoxContainer.ALIGNMENT_CENTER
		mouse_filter = Control.MOUSE_FILTER_PASS   # so a tooltip set now or later shows
		tooltip_text = tip_text
		cap = UI.label(caption_text, Kit.fs_caption(), UI.sub())
		add_child(cap)
		val = UI.label("", _size, UI.TEXT, true)
		add_child(val)

	var _font: Font
	var _color := Color(0, 0, 0, 0)

	func set_value(t: String, color: Color = UI.TEXT) -> void:
		## Cheap to call every frame (the status bar's cash glides): only
		## what changed is set again.
		if val.text != t:
			val.text = t
			if _big:
				var f := UI.caps_font(t)
				if f != _font:
					_font = f
					val.add_theme_font_override("font", f)
		if color != _color:
			_color = color
			val.add_theme_color_override("font_color", color)
