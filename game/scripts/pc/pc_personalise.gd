class_name PcPersonalise
extends AppWindow
## Personalise (1.8 part 6, built in): make the PC yours. Wallpapers (a few
## free, more to buy with cash, dearer as they get fancier), the taskbar's
## accent, and Tidy icons, which puts moved desktop icons back in order.
## Cosmetic only: nothing here pays or speeds anything up. Prices come from
## Data.PC_WALLPAPERS through PcStyle.price(): the chip shows what Buy pays.

var _cards := {}       # wallpaper id -> {"box", "wall", "chip", "name"}
var _swatches := {}    # accent id -> Swatch
var grid: GridContainer
var accent_l: Label
var tidy_b: Button
var tidy_l: Label


func _init() -> void:
	super()
	pref_size = Vector2(560, 600)


func build_app() -> void:
	content.add_child(AppWindow.heading("Wallpaper"))
	grid = GridContainer.new()
	grid.name = "Walls"
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 14)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(grid)
	for w in PcStyle.walls():
		grid.add_child(_card(String(w["id"])))
	content.add_child(_gap())
	content.add_child(AppWindow.heading("Taskbar"))
	accent_l = AppWindow.line("", UI.sub())
	content.add_child(accent_l)
	var sw := HFlowContainer.new()
	sw.name = "Accents"
	sw.add_theme_constant_override("h_separation", 8)
	sw.add_theme_constant_override("v_separation", 8)
	content.add_child(sw)
	for a in Data.PC_ACCENTS:
		var id := String(a["id"])
		var b := Swatch.new(id)
		b.name = "Accent_" + id
		b.pressed.connect(func(): _pick_accent(id))
		if Kit.desktop:
			DeskUI.tip(b, String(a["name"]))
		sw.add_child(b)
		_swatches[id] = b
	content.add_child(_gap())
	content.add_child(AppWindow.heading("Desktop icons"))
	tidy_l = AppWindow.line("Drag an icon to move it." if Kit.desktop else "Hold an icon, then drag it to move it.", UI.sub())
	content.add_child(tidy_l)
	tidy_b = UI.secondary_btn("Tidy icons")
	tidy_b.name = "Tidy"
	tidy_b.custom_minimum_size = Vector2(0, 40 if Kit.desktop else 48)
	tidy_b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tidy_b.pressed.connect(_tidy)
	content.add_child(tidy_b)
	content.resized.connect(_fit)
	_fit.call_deferred()


func _gap() -> Control:
	var g := Control.new()
	g.custom_minimum_size.y = 4
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return g


func _card(id: String) -> Control:
	var box := VBoxContainer.new()
	box.name = "Wall_" + id
	box.add_theme_constant_override("separation", 6)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var frame := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.set_border_width_all(2)
	sb.border_color = Color(UI.TEXT, 0.0)
	sb.set_corner_radius_all(3)
	sb.set_content_margin_all(2)
	frame.add_theme_stylebox_override("panel", sb)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(frame)
	var wall := PcStyle.Wall.new(id, true)
	frame.add_child(wall)
	var nm := UI.label(PcStyle.wall_name(id), Kit.fs_secondary(), UI.TEXT, true)
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nm.clip_text = true
	box.add_child(nm)
	var chip := PriceChip.make("")
	chip.name = "Chip"
	chip.clip_text = false   # a long price and wait wraps (never widens the column, never "...")
	chip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chip.pressed.connect(func(): _tap(id, chip))
	box.add_child(chip)
	_cards[id] = {"box": box, "wall": wall, "chip": chip, "name": nm, "frame": sb}
	return box


func _fit() -> void:
	## Columns and picture heights from this window's own width.
	if grid == null:
		return
	var w := content.size.x
	if w < 10.0:
		return
	var least := 150.0 if Kit.desktop else 108.0   # a small phone still shows two wallpapers across
	var sep := 10.0
	var cols := clampi(int(floor((w + sep) / (least + sep))), 1, 4)
	if grid.columns != cols:
		grid.columns = cols
	var cw := floorf((w - sep * float(cols - 1)) / float(cols))
	for id in _cards:
		var wall: Control = _cards[id]["wall"]
		wall.custom_minimum_size = Vector2(0, roundf((cw - 4.0) * 0.6))


func refresh_app() -> void:
	if grid == null:
		return
	var cur := PcStyle.current()
	for id in _cards:
		var c: Dictionary = _cards[id]
		var chip: Button = c["chip"]
		(c["frame"] as StyleBoxFlat).border_color = Color(UI.TEXT, 0.9 if id == cur else 0.0)
		if id == cur:
			chip.text = "In use"
			PriceChip.paint(chip, PriceChip.WAIT, false)   # quiet words: nothing to do
		elif PcStyle.owned(id):
			chip.text = "Use"
			PriceChip.paint(chip, PriceChip.READY)
		else:
			var p := PcStyle.price(id)
			var can := Game.cash >= p
			chip.text = Game.money_short(p) if can else PriceChip.wait_text(Game.money_short(p), p)
			if not Kit.desktop:
				chip.text = chip.text.replace(" · in ", "\nin ")   # a half-width chip: the wait on its own line
			PriceChip.paint(chip, PriceChip.state(can))
	var ac := PcStyle.accent()
	for id in _swatches:
		(_swatches[id] as Swatch).set_on(id == ac)
	for a in Data.PC_ACCENTS:
		if String(a["id"]) == ac:
			accent_l.text = "Accent: %s" % String(a["name"])
	tidy_b.disabled = not PcStyle.icons_moved()


func _tap(id: String, chip: Button) -> void:
	if id == PcStyle.current():
		return
	var why := PcStyle.buy_block(id) if not PcStyle.owned(id) else ""
	if why != "":
		AppWindow.no(chip, why)   # before the guard: a greyed price always says why, however quick the tap
		return
	if not BusinessPage.once(self):
		return   # a fast double tap buys once (the next card's chip may slide under the finger)
	if PcStyle.owned(id):
		Kit.tick()
		PcStyle.use(id)
		refresh_app()
		return
	var price := PcStyle.price(id)
	if PcStyle.buy(id, price):
		AppWindow.bought(price)
		Motion.pop(_cards[id]["box"], 1.04)
		refresh_app()
	else:
		AppWindow.no(chip, "Can't buy that now")


func _pick_accent(id: String) -> void:
	Kit.tick()
	PcStyle.set_accent(id)
	refresh_app()


func _tidy() -> void:
	if not PcStyle.icons_moved():
		return
	Kit.tick()
	PcStyle.tidy_icons()
	Kit.toast("Icons tidied")
	refresh_app()


## One accent: a bevelled square of its colour; the chosen one is ringed.
class Swatch:
	extends Button
	var id := ""
	var on := false

	func _init(accent_id: String) -> void:
		id = accent_id
		flat = true
		focus_mode = Control.FOCUS_NONE
		for s in ["normal", "hover", "pressed", "disabled", "focus"]:
			add_theme_stylebox_override(s, StyleBoxEmpty.new())
		var side := 36.0 if Kit.desktop else 48.0
		custom_minimum_size = Vector2(side, side)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if Kit.desktop else Control.CURSOR_ARROW

	func set_on(v: bool) -> void:
		if v != on:
			on = v
			queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2(4, 4), size - Vector2(8, 8))
		if on:
			draw_rect(Rect2(Vector2.ONE, size - Vector2(2, 2)), UI.TEXT, false, 2.0)
		PcLook.bevel(self, r, not on, PcLook.accent_color(id))
