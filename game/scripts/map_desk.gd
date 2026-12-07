class_name MapDesk
extends RefCounted
## The town map on a computer (Kit.desktop): the map fills the section, the
## filter chips sit in the header beside the zoom buttons, and a pin's card
## shows in the panel on the right, so the map is never covered. Hover a pin
## for its name and price; the wheel zooms at the pointer, a drag pans, the
## arrow keys pan, + and - zoom, Home re-centres, F steps the filter and Esc
## closes the card (map_view.gd and MapPage._unhandled_key_input).
## The words and the buys are MapPage's own (card_text(), buy()), so the
## phone and the computer always agree.

const SIDE_W := 340.0

var p: MapPage
var chips := {}
var first: Control
var loading: Control
var offline: Control
var _root: HBoxContainer
var _card: DeskPanel
var _help: DeskPanel
var _st_owned: DeskPanel.Stat
var _st_buy: DeskPanel.Stat
var _st_lock: DeskPanel.Stat


func _init(page: MapPage) -> void:
	p = page


func build() -> void:
	p.scroll.visible = false   # the map moves, not the page
	# Header: the four filters, then zoom out, zoom in and re-centre.
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 6)
	p.header_right.add_child(ch)
	for fl in MapPage.FILTERS:
		var c := MapPage.Chip.new(String(fl[1]))
		c.name = "chip_" + String(fl[0])
		c.custom_minimum_size.y = Kit.ctrl_h() + 4
		var f := String(fl[0])
		c.pressed.connect(func(): p.set_filter(f))
		ch.add_child(c)
		chips[f] = c
	var sep := DeskUI.hairline(true)
	sep.custom_minimum_size.y = 24
	sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.header_right.add_child(sep)
	var zo := DeskUI.icon_button("zoom_out", "Zoom out (-)")
	zo.pressed.connect(func(): p.view.zoom_step(0.8))
	p.header_right.add_child(zo)
	var zi := DeskUI.icon_button("zoom_in", "Zoom in (+)")
	zi.pressed.connect(func(): p.view.zoom_step(1.25))
	p.header_right.add_child(zi)
	var rc := DeskUI.icon_button("recentre", "Back to home (Home)")
	rc.pressed.connect(func(): p.view.recentre())
	p.header_right.add_child(rc)
	# The map and its panel.
	_root = HBoxContainer.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.offset_top = Page.HEADER_H
	_root.add_theme_constant_override("separation", 0)
	p.add_child(_root)
	p.view.show_controls(false)   # zoom and re-centre sit in the header here
	p.view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root.add_child(p.view)
	_root.add_child(DeskUI.hairline(true))
	var sm := MarginContainer.new()
	for side in ["left", "top", "bottom", "right"]:
		sm.add_theme_constant_override("margin_" + side, 16)
	sm.custom_minimum_size = Vector2(SIDE_W, 0)
	_root.add_child(sm)
	var ss := ScrollContainer.new()
	ss.scroll_deadzone = 10   # (rule R2)
	ss.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sm.add_child(ss)
	var side_v := VBoxContainer.new()
	side_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_v.add_theme_constant_override("separation", 16)
	ss.add_child(side_v)
	# The picked pin.
	_card = DeskPanel.new("Company")
	_card.name = "PinCard"
	side_v.add_child(_card)
	var close := DeskUI.icon_button("close", "Close (Esc)", 28.0)
	close.pressed.connect(p.close_card)
	_card.header_right.add_child(close)
	p._fill_card(_card.body)
	_card.visible = false
	# Nothing picked: the counts and how it works.
	_help = DeskPanel.new("Your companies")
	side_v.add_child(_help)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_help.body.add_child(row)
	_st_owned = DeskPanel.Stat.new("Owned")
	_st_buy = DeskPanel.Stat.new("Buyable", "Not owned yet, and you can pay now")
	_st_lock = DeskPanel.Stat.new("Save up", "Not owned yet, and not enough cash")
	for st in [_st_owned, _st_buy, _st_lock]:
		(st as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(st)
	var how := UI.label("Click a pin to see a company and buy it.\nDrag to move, wheel to zoom, F to change the filter.", Kit.fs_secondary(), UI.sub())
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_help.body.add_child(how)
	# Over the map: the first-time choice, the spinner and the offline line.
	var fc := PanelContainer.new()
	fc.name = "FirstCard"
	var sb := UI.box(UI.PANEL, Kit.radius(), 20, 20)
	sb.set_border_width_all(1)
	sb.border_color = UI.DESK_EDGE
	fc.add_theme_stylebox_override("panel", sb)
	fc.mouse_filter = Control.MOUSE_FILTER_STOP
	fc.visible = false
	p.add_child(fc)
	p._fill_first(fc)
	first = fc
	loading = MapPage.Spinner.new()
	loading.name = "Loading"
	loading.visible = false
	p.add_child(loading)
	offline = p._make_offline()
	p.add_child(offline)
	p.view.resized.connect(place)
	refresh()


func show_card(on: bool) -> void:
	_card.visible = on
	_help.visible = not on
	if on:
		_card.set_title(p._c_name.text)
		p._c_name.visible = false   # the panel's title carries the name


func place() -> void:
	## The first-time card, the spinner and the offline line over the map.
	var v := p.view
	if v == null or not v.is_inside_tree():
		return
	var vr := Rect2(v.global_position - p.global_position, v.size)
	if first.visible:
		var fw := minf(440.0, vr.size.x - 32.0)
		first.size = Vector2(fw, 0)
		first.size = Vector2(fw, first.get_combined_minimum_size().y)
		first.position = vr.position + (vr.size - first.size) * 0.5
	loading.position = vr.position
	loading.size = vr.size
	if offline.visible:
		var ow := minf(520.0, vr.size.x - 32.0)
		offline.size = Vector2(ow, 0)
		offline.size = Vector2(ow, offline.get_combined_minimum_size().y)
		offline.position = vr.position + Vector2((vr.size.x - ow) * 0.5, 12.0)


func refresh() -> void:
	_st_owned.set_value(str(MapPage.map_count("owned")))
	_st_buy.set_value(str(MapPage.map_count("buyable")))
	_st_lock.set_value(str(MapPage.map_count("locked")))
	if _card.visible:
		_card.set_title(p._c_name.text)
