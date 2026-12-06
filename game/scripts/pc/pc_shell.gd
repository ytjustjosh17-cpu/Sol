class_name PcShell
extends Control
## The Helios OS desktop: Sol's red-sun city as the wallpaper on a teal
## desktop, the installed apps as icons down the left, and the taskbar at the
## foot (Start, open windows, heat and the clock).
##
## Phone (not Kit.desktop): a tap on an icon asks for the app's own page
## (open_app_page; PcDesktopPage pushes a PcAppPage), one window at a time.
## Computer: apps open in PcWindows on the desktop, side by side; the title
## bar drags, a press brings a window to the front, close and minimise sit
## in its corner, the taskbar brings a minimised window back, and Esc closes
## the window in front.

signal open_app_page(id: String)
signal open_page(app: AppWindow)   # a phone: show this app (any AppWindow) as its own page
signal turn_off
signal leave                       # Esc with no window up (all minimised or none open): leave My PC

var wall: Wall
var icons: Control
var layer: Control              # the windows (computer only)
var taskbar: PcTaskbar
var menu: PcStartMenu = null
var boot_screen: PcBoot = null
var focused: PcWindow = null
var _icon_btns := {}            # app id -> DeskIcon
var _wins: Array = []           # PcWindows in the order they opened
var _shown_ids: Array = []      # the icons on the desktop now
const BEZEL := 3.0              # the monitor's own bevel round the desktop


func _init() -> void:
	name = "PcShell"
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_PASS
	wall = Wall.new()
	add_child(wall)
	icons = Control.new()
	icons.name = "Icons"
	icons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(icons)
	layer = Control.new()
	layer.name = "Windows"
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.clip_contents = true
	add_child(layer)
	taskbar = PcTaskbar.new()
	add_child(taskbar)
	taskbar.start_pressed.connect(toggle_menu)
	taskbar.window_pressed.connect(_on_task_button)
	resized.connect(_layout)


func _ready() -> void:
	PcApi.hub().pc_changed.connect(_sync_icons)
	PcApi.hub().app_installed.connect(_on_installed)
	Game.changed.connect(_sync_icons)
	_sync_icons()
	_layout()


func _layout() -> void:
	var inner := Rect2(Vector2(BEZEL, BEZEL), size - Vector2(BEZEL, BEZEL) * 2.0)
	var th := PcLook.taskbar_h()
	taskbar.position = Vector2(inner.position.x, inner.end.y - th)
	taskbar.size = Vector2(inner.size.x, th)
	var desk := Rect2(inner.position, Vector2(inner.size.x, inner.size.y - th))
	wall.position = desk.position
	wall.size = desk.size
	icons.position = desk.position
	icons.size = desk.size
	layer.position = desk.position
	layer.size = desk.size
	_place_icons()
	for w in _wins:
		_fit_window(w)
	_update_cover()
	if is_instance_valid(menu) and menu.panel != null:
		menu.panel.position.y = maxf(0.0, taskbar.position.y - menu.panel.size.y)
	queue_redraw()


func _draw() -> void:
	PcLook.bevel(self, Rect2(Vector2.ZERO, size), true)


# ---- icons ------------------------------------------------------------------------

func desktop_ids() -> Array:
	## The apps on the desktop: the built-in ones first (App Installer, My
	## Computer, Bin), then every installed one in PC_APPS order.
	var out: Array = []
	for pass_builtin in [true, false]:
		for a in PcApi.apps():
			var id := String(a["id"])
			if bool(a.get("builtin", false)) == pass_builtin and PcApi.installed(id):
				out.append(id)
	return out


func _sync_icons() -> void:
	var ids := desktop_ids()
	if ids == _shown_ids:
		return
	for id in _icon_btns.keys():
		if not ids.has(id):
			(_icon_btns[id] as Control).queue_free()
			_icon_btns.erase(id)
	for id in ids:
		if not _icon_btns.has(id):
			var b := DeskIcon.new(id)
			b.pressed.connect(func():
				Kit.tick()
				open_app(id))
			icons.add_child(b)
			_icon_btns[id] = b
	_shown_ids = ids
	_place_icons()


func _on_installed(id: String) -> void:
	## A new app: its icon pops onto the desktop.
	_sync_icons()
	var b: Control = _icon_btns.get(id)
	if b != null:
		Motion.pop(b, 1.18)
		Kit.haptic("success")


func _place_icons() -> void:
	## Down the left in columns (the sun keeps the right). On a narrow phone
	## that is one or two columns; a column wraps when it reaches the foot.
	var cell := PcLook.icon_cell()
	var pad := 10.0
	var rows := maxi(1, int(floor((icons.size.y - pad * 2.0) / cell.y)))
	var i := 0
	for id in _shown_ids:
		var b: Control = _icon_btns.get(id)
		if b == null:
			continue
		var col := i / rows
		var row := i % rows
		b.position = Vector2(pad + col * (cell.x + 4.0), pad + row * cell.y)
		b.size = cell
		i += 1


func icon(id: String) -> Button:
	return _icon_btns.get(id)


static func download_share() -> float:
	## How far the app downloading now has got (0..1), or -1 with none.
	for a in PcApi.apps():
		var p := PcApi.installing(String(a["id"]))
		if p >= 0.0:
			return p
	return -1.0


var _dl_t := 0.0


func _process(delta: float) -> void:
	## A download in progress shows on App Installer's icon (a small bar
	## under its picture), so the desktop says something is coming. Checked
	## four times a second; nothing to draw once it is done.
	_dl_t += delta
	if _dl_t < 0.25:
		return
	_dl_t = 0.0
	var b := icon("installer") as DeskIcon
	if b != null:
		b.set_progress(download_share())
	for id in _icon_btns:
		(_icon_btns[id] as DeskIcon).set_fresh(PcNews.is_new(String(id)))


# ---- apps and windows ---------------------------------------------------------------

func open_app(id: String) -> void:
	if is_instance_valid(menu):
		menu.close()
	if not PcApi.installed(id):
		return
	if not Kit.desktop:
		open_app_page.emit(id)
		return
	for w in _wins:
		if (w as PcWindow).app.app_id == id:
			restore(w)
			return
	open_window(PcApps.make(id))


func open_window(a: AppWindow) -> PcWindow:
	## Shows any app window (an upload, a hosted page): on a computer a new
	## window on the desktop, on a phone its own pushed page (null then).
	if is_instance_valid(menu):
		menu.close()
	if not Kit.desktop:
		open_page.emit(a)
		return null
	a.shell = self
	var w := PcWindow.new(a, true)
	w.close_pressed.connect(func(): close_window(w))
	w.minimise_pressed.connect(func(): minimise(w))
	w.drag_started.connect(func(): focus_window(w))
	w.moved.connect(_update_cover)
	a.push_page.connect(_on_app_push)
	layer.add_child(w)
	w.size = _window_size(a)
	w.position = _place_new(w.size)
	_wins.append(w)
	focus_window(w)
	taskbar.layout_windows()
	if not Motion.reduced():
		w.modulate.a = 0.0
		var tw := w.create_tween().set_parallel(true)
		tw.tween_property(w, "modulate:a", 1.0, Motion.QUICK)
		var to := w.position
		w.position = to + Vector2(0, 8)
		tw.tween_property(w, "position", to, Motion.d(Motion.STANDARD)).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	return w


func _on_app_push(p: Control) -> void:
	## A hosted page asked for a detail page: the desktop's own page pushes it.
	var pg := get_parent()
	while pg != null and not pg.has_signal("push_page"):
		pg = pg.get_parent()
	if pg != null:
		pg.emit_signal("push_page", p)
	else:
		p.queue_free()


func _window_size(a: AppWindow) -> Vector2:
	var room := layer.size - Vector2(32, 24)
	return Vector2(minf(a.pref_size.x, room.x), minf(a.pref_size.y, room.y)).max(Vector2(260, 200)).round()


func icons_right() -> float:
	## Where the desktop icons' columns end (new windows start right of them).
	var x := 0.0
	for b in _icon_btns.values():
		x = maxf(x, (b as Control).position.x + (b as Control).size.x)
	return x


const CASCADE := Vector2(28, 28)   # a new window that finds no free spot steps this far from the last


func _place_new(sz: Vector2) -> Vector2:
	## Side by side: the first free spot (right of the icons, or right of or
	## under an open window) that overlaps nothing; else a cascade from the
	## start, each step CASCADE on, never within a step of another window's
	## corner (a full desktop once stacked them 8 px apart).
	var room := Rect2(Vector2.ZERO, layer.size)
	var fit_x := maxf(0.0, room.size.x - sz.x - 8.0)
	var ir := icons_right() + 12.0
	# Right of the icons when the window fits there, else as far right as it can go.
	var start := Vector2(minf(maxf(ir, 8.0), fit_x), 16.0)
	var open: Array = []
	for w in _wins:
		if (w as PcWindow).visible:
			open.append(Rect2((w as PcWindow).position, (w as PcWindow).size))
	if open.is_empty():
		return start.round()
	var spots: Array = [start]
	for r in open:
		spots.append(Vector2((r as Rect2).end.x + 16.0, (r as Rect2).position.y))
		spots.append(Vector2((r as Rect2).position.x, (r as Rect2).end.y + 16.0))
	for p in spots:
		var cand := Rect2(p, sz)
		if not room.grow(-4.0).encloses(cand):
			continue
		var free := true
		for r in open:
			if (r as Rect2).intersects(cand):
				free = false
				break
		if free:
			return (p as Vector2).round()
	var hi := Vector2(maxf(0.0, room.size.x - sz.x), maxf(0.0, room.size.y - sz.y))
	var best := start.clamp(Vector2.ZERO, hi)
	var best_d := -1.0
	var shifts := [0.0, 2.0, -2.0, 4.0, -4.0]
	for k in 30:
		# Steps down and right from the start, six to a run; each next run
		# starts two steps right (or left) of the first, so no two land close.
		var p := start + Vector2(CASCADE.x * float(shifts[k / 6]), 0.0) + CASCADE * float(k % 6)
		p = p.clamp(Vector2.ZERO, hi)
		var near := INF
		for r in open:
			near = minf(near, ((r as Rect2).position - p).length())
		if near >= CASCADE.x * 0.9:
			return p.round()
		if near > best_d:
			best_d = near
			best = p
	return best.round()


func _fit_window(w: PcWindow) -> void:
	## After the desktop changes size: the window's wanted size again (the
	## app's pref_size) where it fits, smaller where it doesn't, and moved so
	## all of it shows (its close button never ends up off the desktop). A
	## drag may still leave it part off; a resize brings it back.
	var room := layer.size
	w.size = _window_size(w.app)
	var hi := Vector2(maxf(0.0, room.x - w.size.x), maxf(0.0, room.y - w.size.y))
	w.position = w.position.clamp(Vector2.ZERO, hi).round()


func focus_window(w: PcWindow) -> void:
	if w == null or not is_instance_valid(w):
		return
	focused = w
	layer.move_child(w, -1)
	for x in _wins:
		(x as PcWindow).set_active(x == w)
	taskbar.sync_windows(_wins, focused)
	_update_cover()


func _update_cover() -> void:
	## A window wholly under others (or minimised) shows nothing, so its app
	## sleeps: the app is hidden, which stops its refreshes (AppWindow and
	## hosted pages refresh only while visible; Stocks and Coin Wallet are
	## costly) and pauses a take in the Camera. It wakes, refreshed, the
	## moment any of it shows again.
	var order: Array = []
	for i in layer.get_child_count():
		var w := layer.get_child(i) as PcWindow
		if w != null and _wins.has(w):
			order.append(w)
	for i in order.size():
		var w: PcWindow = order[i]
		var above: Array = []
		for j in range(i + 1, order.size()):
			var o: PcWindow = order[j]
			if o.visible:
				above.append(Rect2(o.position, o.size))
		w.set_covered(w.visible and covered_by(Rect2(w.position, w.size), above))


static func covered_by(r: Rect2, above: Array) -> bool:
	## True when every point of `r` sits under one of `above` (checked on a
	## 7 x 7 grid with the edges: windows are rectangles, so that is exact
	## enough to say "you can't see any of it").
	if above.is_empty():
		return false
	for iy in 7:
		for ix in 7:
			var p := r.position + Vector2(r.size.x * ix / 6.0, r.size.y * iy / 6.0)
			p = p.clamp(r.position + Vector2.ONE, r.end - Vector2.ONE)
			var hid := false
			for a in above:
				if (a as Rect2).has_point(p):
					hid = true
					break
			if not hid:
				return false
	return true


func close_window(w: PcWindow) -> void:
	if not _wins.has(w):
		return
	_wins.erase(w)
	w.queue_free()
	if focused == w:
		focused = null
		for i in range(_wins.size() - 1, -1, -1):
			if (_wins[i] as PcWindow).visible:
				focus_window(_wins[i])
				break
	taskbar.sync_windows(_wins, focused)
	_update_cover()


func minimise(w: PcWindow) -> void:
	w.visible = false
	if focused == w:
		focused = null
		for i in range(_wins.size() - 1, -1, -1):
			if (_wins[i] as PcWindow).visible:
				focus_window(_wins[i])
				break
	for x in _wins:
		(x as PcWindow).set_active(x == focused)
	taskbar.sync_windows(_wins, focused)
	_update_cover()


func restore(w: PcWindow) -> void:
	w.visible = true
	focus_window(w)


func _on_task_button(w: PcWindow) -> void:
	## Minimised: back. In front: down to the taskbar. Behind: to the front.
	if not w.visible:
		restore(w)
	elif w == focused:
		minimise(w)
	else:
		focus_window(w)


func windows() -> Array:
	return _wins.duplicate()


func window_of(id: String) -> PcWindow:
	for w in _wins:
		if (w as PcWindow).app.app_id == id:
			return w
	return null


func _input(e: InputEvent) -> void:
	## A computer: a press anywhere in a window brings it to the front. Only
	## looks; the press still goes on to whatever was pressed.
	if not Kit.desktop or _wins.is_empty() or not is_visible_in_tree():
		return
	var mb := e as InputEventMouseButton
	if mb == null or not mb.pressed or Kit.has_open():
		return
	for i in range(layer.get_child_count() - 1, -1, -1):
		var w := layer.get_child(i) as PcWindow
		if w != null and w.visible and w.get_global_rect().has_point(mb.global_position):
			if w != focused:
				focus_window(w)
			return


func _unhandled_key_input(e: InputEvent) -> void:
	## Esc closes the window in front (before main.gd hears it as Back).
	var k := e as InputEventKey
	if not Kit.desktop or k == null or not k.pressed or k.echo or k.keycode != KEY_ESCAPE:
		return
	if Kit.has_open() or not is_visible_in_tree():
		return
	Game.note_input(e)
	if focused == null:
		leave.emit()   # every window minimised (or none open): Esc leaves My PC
	else:
		close_window(focused)
	get_viewport().set_input_as_handled()


# ---- Start menu and start-up ---------------------------------------------------------

func toggle_menu() -> void:
	if menu != null and is_instance_valid(menu) and not menu.is_queued_for_deletion():
		menu.close()
		return
	menu = PcStartMenu.new()
	add_child(menu)
	menu.build(desktop_ids(), taskbar.position.y)
	menu.picked.connect(open_app)
	menu.turn_off.connect(func():
		menu.close()
		turn_off.emit())
	Kit.add_overlay(menu, menu.close)
	taskbar.start_b.set_down(true)
	menu.tree_exiting.connect(func():
		if is_instance_valid(taskbar):
			taskbar.start_b.set_down(false))


func boot(hold := -1.0) -> PcBoot:
	## The start-up screen over the whole desktop (PcBoot.shown says once a
	## session; the caller decides). `hold` keeps it at one share (shots).
	boot_screen = PcBoot.new()
	boot_screen.hold = hold
	add_child(boot_screen)
	return boot_screen


## A desktop icon: the app's picture with its name under it, on a soft dark
## backing so the words read over the wallpaper. One tap or click opens it.
class DeskIcon:
	extends Button
	var id := ""
	var pic: PcIcons.View
	var name_l: Label
	var progress := -1.0   # an install under way (App Installer's icon): a bar under the picture
	var fresh := false     # new (PcNews): a small red dot at the picture's corner until opened

	var _dot: Panel

	func set_fresh(on: bool) -> void:
		if on == fresh:
			return
		fresh = on
		if _dot == null:
			_dot = Panel.new()   # over the picture (a child draws on top of the button)
			var sb := UI.box(UI.RED, 5)
			sb.set_border_width_all(2)
			sb.border_color = UI.BG
			_dot.add_theme_stylebox_override("panel", sb)
			_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_dot.size = Vector2(10, 10)
			add_child(_dot)
			_fit()
		_dot.visible = on

	func set_progress(p: float) -> void:
		if absf(p - progress) < 0.001:
			return
		progress = p
		queue_redraw()

	func _draw() -> void:
		var side := pic.custom_minimum_size.x
		if progress < 0.0:
			return
		var r := Rect2(pic.position.x, pic.position.y + side - 2.0, side, 6.0)
		draw_rect(r.grow(1.0), UI.BG, true)
		draw_rect(r, UI.TRACK, true)
		draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(progress, 0.0, 1.0), r.size.y)), UI.TEXT, true)

	func _init(app_id: String) -> void:
		id = app_id
		name = "Icon_" + app_id
		flat = true
		focus_mode = Control.FOCUS_NONE
		for s in ["normal", "hover", "pressed", "disabled", "focus"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(UI.TEXT, 0.10) if s == "hover" and Kit.desktop else (Color(UI.TEXT, 0.16) if s == "pressed" else Color(0, 0, 0, 0))
			sb.set_corner_radius_all(4)
			add_theme_stylebox_override(s, sb)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if Kit.desktop else Control.CURSOR_ARROW
		var side := 36.0 if Kit.desktop else 44.0
		pic = PcIcons.View.new(app_id, side, String(PcApi.app(app_id).get("icon", "")))
		add_child(pic)
		name_l = UI.label(PcApi.app_name(app_id), UI.FS_CAPTION if not Kit.desktop else Kit.fs_caption(), UI.TEXT, true)
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_l.max_lines_visible = 2
		# Words over the wallpaper: a dark rim round each letter, so they
		# read on sky, roofs or the sun alike.
		name_l.add_theme_color_override("font_outline_color", Color(UI.BG, 0.9))
		name_l.add_theme_constant_override("outline_size", 5)
		add_child(name_l)
		resized.connect(_fit)
		if Kit.desktop:
			DeskUI.tip(self, String(PcApi.app(app_id).get("blurb", "")))

	func _fit() -> void:
		var side := pic.custom_minimum_size.x
		pic.position = Vector2((size.x - side) * 0.5, 4.0)
		if _dot != null:
			_dot.position = pic.position + Vector2(side - 6.0, -3.0)
		pic.size = Vector2(side, side)
		var top := pic.position.y + side + 4.0
		name_l.position = Vector2(2.0, top)
		name_l.size = Vector2(size.x - 4.0, maxf(0.0, size.y - top))
		pivot_offset = size * 0.5


## The wallpaper: Sol's city at dusk, the one red sun over the water. Drawn
## once per size (no motion).
class Wall:
	extends Control

	func _init() -> void:
		name = "Wallpaper"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if r.size.x < 4.0 or r.size.y < 4.0:
			return
		draw_rect(r, PcLook.DESK, true)
		var clip := UI.rect_poly(r)
		var sun_r := clampf(minf(r.size.x, r.size.y) * 0.17, 28.0, 150.0)
		var sc := Vector2(r.size.x * (0.70 if r.size.x > r.size.y else 0.66), r.size.y * 0.50)
		Art.begin(self)
		Art.backdrop(self, r, clip, sc, sun_r, UI.RED, 23, {"sky": "city", "ground": "water", "pylon": r.size.x > 520.0, "pylon_x": 0.9})
		Art.finish(self)
