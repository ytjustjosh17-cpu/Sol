class_name PcTaskbar
extends Control
## The bar along the foot of the Helios OS desktop (dark teal), Start (Sol's sun mark),
## a button for each open window (a computer only: a phone shows one window
## at a time), and a sunken tray with the heat thermometer and the clock.

signal start_pressed
signal window_pressed(w: PcWindow)

var start_b: PcLook.BevelButton
var heat_b: Button
var clock_l: Label
var _wins: HBoxContainer
var _tray: Control
var _buttons := {}   # PcWindow -> BevelButton
var _clock_t := 0.0
var _drawn_accent := ""   # the accent last drawn (Personalise changes it)


func _init() -> void:
	name = "Taskbar"
	add_to_group("pc_taskbar")   # Kit's corner toasts sit above it (a computer)
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size.y = PcLook.taskbar_h()
	start_b = PcLook.BevelButton.new("Start")
	start_b.name = "Start"
	start_b.set_lead(func(ci: CanvasItem, r: Rect2):
		SunMark.paint(ci, r.get_center(), r.size.y * 0.34), 40.0 if not Kit.desktop else 34.0)
	start_b.pressed.connect(func():
		Kit.tick()
		start_pressed.emit())
	add_child(start_b)
	_wins = HBoxContainer.new()
	_wins.add_theme_constant_override("separation", 4)
	_wins.clip_contents = true
	add_child(_wins)
	_tray = Control.new()
	_tray.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tray.draw.connect(func(): PcLook.sunken(_tray, Rect2(Vector2.ZERO, _tray.size), Color(PcLook.FACE, 1.0)))
	add_child(_tray)
	heat_b = Thermo.new()
	heat_b.name = "Heat"
	heat_b.pressed.connect(func():
		Kit.tick()
		Kit.toast(PcTaskbar.heat_words()))
	add_child(heat_b)
	clock_l = UI.label("00:00", PcLook.font_size(), UI.INK, true)
	clock_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	clock_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(clock_l)
	resized.connect(_layout)


func _ready() -> void:
	_tick_clock()
	_layout()


static func heat_words() -> String:
	var h := roundi(PcApi.heat() * 100.0)
	if PcApi.hot():
		return "Heat %d%%. Too hot: slowing down." % h
	return "Heat %d%%. Hot PCs slow down." % h


static func clock_text() -> String:
	## The game's clock (the hour the sky shows).
	var hr := fmod(SkyTime.hour(), 24.0)
	return "%02d:%02d" % [int(hr), int(fmod(hr * 60.0, 60.0))]


func _process(delta: float) -> void:
	_clock_t += delta
	if _clock_t >= 1.0 and is_visible_in_tree():   # hidden: no work; the clock catches up within a second of showing
		_clock_t = 0.0
		_tick_clock()


func _tick_clock() -> void:
	clock_l.text = clock_text()
	if _drawn_accent != PcStyle.accent():
		queue_redraw()
	heat_b.queue_redraw()
	if Kit.desktop:
		DeskUI.tip(heat_b, heat_words())


func _layout() -> void:
	var h := size.y
	var pad := 3.0 if Kit.desktop else 4.0
	var bh := h - pad * 2.0
	var f: Font = UI.SEMI
	var sw := f.get_string_size("Start", HORIZONTAL_ALIGNMENT_LEFT, -1, PcLook.font_size()).x + (34.0 if Kit.desktop else 40.0) + 14.0
	start_b.position = Vector2(pad, pad)
	start_b.size = Vector2(maxf(sw, 48.0), bh)
	var cw := f.get_string_size("00:00", HORIZONTAL_ALIGNMENT_LEFT, -1, PcLook.font_size()).x + 16.0
	var tw := (28.0 if Kit.desktop else 48.0) + cw + 8.0
	_tray.position = Vector2(size.x - pad - tw, pad)
	_tray.size = Vector2(tw, bh)
	heat_b.position = _tray.position + Vector2(2, (bh - (28.0 if Kit.desktop else 48.0)) * 0.5)
	heat_b.size = Vector2(28.0, 28.0) if Kit.desktop else Vector2(48.0, 48.0)
	clock_l.position = Vector2(heat_b.position.x + heat_b.size.x, pad)
	clock_l.size = Vector2(cw, bh)
	var wx := start_b.position.x + start_b.size.x + 6.0
	_wins.position = Vector2(wx, pad)
	_wins.size = Vector2(maxf(0.0, _tray.position.x - 6.0 - wx), bh)
	layout_windows()
	queue_redraw()


const WIN_BTN_W := 150.0   # a window's button, while there is room
const LEAD_W := 30.0      # its icon, before the words
const WIN_BTN_MIN := 30.0  # the least: its icon alone (at 40, sixteen apps at big text ran under the clock, r18)


func win_btn_w(n: int) -> float:
	## Each window's button: WIN_BTN_W while they fit, else all shrink evenly
	## (to their icon alone at the least), so six or more never spill over.
	if n <= 0:
		return WIN_BTN_W
	var sep := float(_wins.get_theme_constant("separation"))
	var room := _wins.size.x - sep * float(n - 1)
	return floorf(clampf(room / float(n), WIN_BTN_MIN, WIN_BTN_W))


func layout_windows() -> void:
	var bs := _wins.get_children().filter(func(c): return not c.is_queued_for_deletion())
	var w := win_btn_w(bs.size())
	for b in bs:
		var bb := b as PcLook.BevelButton
		bb.custom_minimum_size.x = w
		bb.size.x = w
		# Too narrow for words: the icon alone, centred (the tooltip names it).
		var narrow := w < 96.0
		# The room kept for its words would hold it at 40 wide.
		bb.get_theme_stylebox("normal").content_margin_left = 4.0 if narrow else LEAD_W
		bb.text = "" if narrow else String(bb.get_meta("title", ""))


func _draw() -> void:
	# Sol's own: a dark teal bar (not an old system's grey) with a lit top
	# edge; the buttons and the tray keep their chunky grey bevels.
	_drawn_accent = PcStyle.accent()
	draw_rect(Rect2(Vector2.ZERO, size), PcLook.accent_color(_drawn_accent), true)
	draw_rect(Rect2(0, 0, size.x, 1), Color(PcLook.HI, 0.55), true)
	draw_rect(Rect2(0, 1, size.x, 1), Color(PcLook.HI, 0.15), true)


func sync_windows(wins: Array, focused: PcWindow) -> void:
	## One button per open window, in the order they opened; the focused one
	## sits pressed in. A phone has none.
	if not Kit.desktop:
		return
	for w in _buttons.keys():
		if not wins.has(w) or not is_instance_valid(w):
			(_buttons[w] as Control).queue_free()
			_buttons.erase(w)
	for w in wins:
		if not _buttons.has(w):
			var b := PcLook.BevelButton.new((w as PcWindow).app.title())
			b.set_meta("title", (w as PcWindow).app.title())
			b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			b.clip_text = true
			b.custom_minimum_size = Vector2(WIN_BTN_W, 0)
			var id := (w as PcWindow).app.app_id
			b.set_lead(func(ci: CanvasItem, r: Rect2): PcIcons.paint(ci, id, r), LEAD_W)
			b.pressed.connect(func():
				Kit.tick()
				window_pressed.emit(w))
			DeskUI.tip(b, (w as PcWindow).app.title())
			_wins.add_child(b)
			_buttons[w] = b
		(_buttons[w] as PcLook.BevelButton).set_down(w == focused and (w as PcWindow).visible)
	layout_windows()


func window_button(w: PcWindow) -> Button:
	return _buttons.get(w)


## The heat thermometer: a glass tube that fills with the PC's heat. TEXT
## while cool, WARN (amber, a warning that is not a loss) when hot.
class Thermo:
	extends Button

	func _init() -> void:
		flat = true
		focus_mode = Control.FOCUS_NONE
		for s in ["normal", "hover", "pressed", "disabled", "focus"]:
			add_theme_stylebox_override(s, StyleBoxEmpty.new())

	func _draw() -> void:
		var h := clampf(PcApi.heat(), 0.0, 1.0)
		var tall := minf(size.y - 6.0, 30.0)
		var c := Vector2(size.x * 0.5, size.y * 0.5 + tall * 0.5 - 5.0)
		var tube := Rect2(c.x - 3.5, c.y - tall + 8.0, 7.0, tall - 6.0)
		var fill := UI.WARN if PcApi.hot() else UI.INK
		draw_rect(tube.grow(1.0), UI.DIM, true)
		draw_rect(tube, UI.TEXT, true)
		var fh := tube.size.y * h
		draw_rect(Rect2(tube.position.x + 1.5, tube.end.y - fh, tube.size.x - 3.0, fh), fill, true)
		draw_circle(c, 6.0, UI.DIM)
		draw_circle(c, 5.0, fill)
		for k in 3:
			draw_rect(Rect2(tube.end.x + 2.0, tube.position.y + 3.0 + k * (tube.size.y / 3.0), 3.0, 1.0), UI.INK, true)
