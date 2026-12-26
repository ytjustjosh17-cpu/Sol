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
## 1.8 (make the PC yours): the wallpaper and taskbar accent come from
## Personalise (PcStyle); icons sit on a grid and can be moved (a computer:
## drag; a phone: long press, then drag), snapping to a free cell; windows
## resize and maximise, and each app's size is remembered.

signal open_app_page(id: String)
signal open_page(app: AppWindow)   # a phone: show this app (any AppWindow) as its own page
signal turn_off
signal leave                       # Esc with no window up (all minimised or none open): leave My PC

var wall: PcStyle.Wall
var icons: Control
var icon_scroll: ScrollContainer   # 1.11.12: more icons than the desktop holds scroll (a short phone)
var layer: Control              # the windows (computer only)
var taskbar: PcTaskbar
var menu: PcStartMenu = null
var _menu_room := Vector2.ZERO   # the desktop the open Start menu was laid out for
var boot_screen: PcBoot = null
var focused: PcWindow = null
var _icon_btns := {}            # app id -> DeskIcon
var _wins: Array = []           # PcWindows in the order they opened
var _shown_ids: Array = []      # the icons on the desktop now
var _cells := {}                # app id -> Vector2i: where each icon sits on the grid now
var _style_sig := ""            # the wallpaper, accent and icon layout last shown
const BEZEL := 3.0              # the monitor's own bevel round the desktop


func _init() -> void:
	name = "PcShell"
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_PASS
	wall = PcStyle.Wall.new(PcStyle.current())
	add_child(wall)
	icons = Control.new()
	icons.name = "Icons"
	icons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_scroll = ScrollContainer.new()
	icon_scroll.name = "IconScroll"
	icon_scroll.scroll_deadzone = 10   # a finger wobbling on a tap is not a scroll
	icon_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	icon_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	icon_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(icon_scroll)
	icons.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	icon_scroll.add_child(icons)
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
	Game.changed.connect(_sync_style)
	Game.game_reset.connect(_close_all, CONNECT_DEFERRED)   # deferred: Camera settles its take first
	_sync_icons()
	_sync_style()
	_layout()
	var corner := SecretSpot.new()   # a secret: five taps in the top right corner
	corner.id = "corner"
	corner.taps = 5
	corner.name = "Secret_corner"
	corner.mouse_filter = Control.MOUSE_FILTER_PASS
	corner.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	corner.offset_left = -44.0
	corner.offset_bottom = 44.0
	add_child(corner)
	move_child(corner, layer.get_index())   # under the windows: a maximised window's Close sits there (1.11.12)


func _layout() -> void:
	var inner := Rect2(Vector2(BEZEL, BEZEL), size - Vector2(BEZEL, BEZEL) * 2.0)
	var th := PcLook.taskbar_h()
	taskbar.position = Vector2(inner.position.x, inner.end.y - th)
	taskbar.size = Vector2(inner.size.x, th)
	var desk := Rect2(inner.position, Vector2(inner.size.x, inner.size.y - th))
	wall.position = desk.position
	wall.size = desk.size
	icon_scroll.position = desk.position
	icon_scroll.size = desk.size
	icons.size = desk.size   # _place_icons sets its height (taller when the icons need it)
	layer.position = desk.position
	layer.size = desk.size
	_place_icons()
	for w in _wins:
		_fit_window(w)
	_update_cover()
	if is_instance_valid(menu) and menu.panel != null and not _menu_room.is_equal_approx(taskbar.position + Vector2(taskbar.size.x, 0.0)):
		# Its rows are laid out for the desktop it opened on: on a smaller one
		# Turn off and the last apps were out of reach.
		menu.close()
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


func _sync_style() -> void:
	## Personalise changed something: the wallpaper, the taskbar's accent, or
	## the icons were tidied.
	var sig := "%s|%s|%s" % [PcStyle.current(), PcStyle.accent(), str(Game.ui.get(PcStyle.icons_key(), ""))]
	if sig == _style_sig:
		return
	_style_sig = sig
	wall.set_id(PcStyle.current())
	taskbar.queue_redraw()
	_place_icons()


func _sync_icons() -> void:
	# The PC is gone (a rebirth): its windows go with it. Bought again from
	# Earn, the old ones came back for apps that weren't installed.
	if not Game.pc_owned() and not _wins.is_empty():
		_close_all()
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
				if b.take_dragged():
					return   # it was moved, not opened
				Kit.tick()
				if Kit.desktop:
					Kit.hold_spot(b.get_global_rect())   # r16: a double click also pressed what was in the window it opened
				open_app(id))
			b.drag_moved.connect(func(): _drag_icon(b))
			b.dropped.connect(func(): _drop_icon(b))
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


const ICON_PAD := 10.0
const ICON_GAP := 4.0   # between columns


func icon_cell() -> Vector2:
	## PcLook.icon_cell(), a little slimmer on the narrowest phones (Extra text
	## on 320): where a third column fits only that way, so the icons need one
	## row fewer and the grid is less often taller than the desktop.
	var cell := PcLook.icon_cell()
	var inner := icon_scroll.size.x - ICON_PAD * 2.0 + ICON_GAP
	if not Kit.desktop and floorf(inner / (cell.x + ICON_GAP)) < 3.0 and floorf(inner / (cell.x - 4.0 + ICON_GAP)) >= 3.0:
		cell.x -= 4.0
	# A split screen: two rows a little closer, so the second keeps its names.
	var half := floorf((icon_scroll.size.y - ICON_PAD * 2.0) * 0.5)
	if not Kit.desktop and half < cell.y and half >= ICON_LEAST_H:
		cell.y = half
	return cell


const ICON_LEAST_H := 66.0   # an icon with its name on one line


func icon_grid() -> Vector2i:
	## Columns and rows of icon cells the desktop holds now.
	var cell := icon_cell()
	var rows := maxi(1, int(floor((icon_scroll.size.y - ICON_PAD * 2.0) / cell.y)))
	var cols := maxi(1, int(floor((icon_scroll.size.x - ICON_PAD * 2.0 + ICON_GAP) / (cell.x + ICON_GAP))))
	# More icons than the desktop holds (a short phone): the columns grow
	# down and the desktop scrolls, so none sits off the right edge.
	rows = maxi(rows, ceili(float(_shown_ids.size()) / float(cols)))
	return Vector2i(cols, rows)


func cell_pos(c: Vector2i) -> Vector2:
	var cell := icon_cell()
	return Vector2(ICON_PAD + c.x * (cell.x + ICON_GAP), ICON_PAD + c.y * cell.y)


func cell_at(p: Vector2) -> Vector2i:
	## The grid cell under a point on the desktop (clamped to the grid).
	var cell := icon_cell()
	var g := icon_grid()
	var c := Vector2i(int(floor((p.x - ICON_PAD) / (cell.x + ICON_GAP))), int(floor((p.y - ICON_PAD) / cell.y)))
	return Vector2i(clampi(c.x, 0, g.x - 1), clampi(c.y, 0, g.y - 1))


func _place_icons() -> void:
	## On a grid down the left in columns (the sun keeps the right); a column
	## wraps when it reaches the foot. An icon the player moved keeps its
	## cell (PcStyle) while that cell is on the desktop and free; the rest
	## fill the first free cells in order. An icon being dragged is left be.
	var g := icon_grid()
	var tall := ICON_PAD * 2.0 + g.y * icon_cell().y
	icons.custom_minimum_size.y = maxf(tall, icon_scroll.size.y)   # at least the desktop: drops land anywhere on it
	var saved := PcStyle.icon_cells()
	var taken := {}
	var was := _cells if not saved.is_empty() else {}
	_cells = {}
	for id in _shown_ids:
		if saved.has(id):
			var c: Vector2i = saved[id]
			if c.x < g.x and c.y < g.y and not taken.has(c):
				_cells[id] = c
				taken[c] = id
	for id in _shown_ids:   # r14: a cell off this (shorter) desktop: it stays where it was put meanwhile
		var c: Vector2i = was.get(id, Vector2i(-1, -1))
		if saved.has(id) and not _cells.has(id) and c.x >= 0 and c.x < g.x and c.y < g.y and not taken.has(c):
			_cells[id] = c
			taken[c] = id
	var i := 0
	for id in _shown_ids:
		if _cells.has(id):
			continue
		while true:
			var c := Vector2i(i / g.y, i % g.y)
			i += 1
			if not taken.has(c):
				_cells[id] = c
				taken[c] = id
				break
	var cell := icon_cell()
	for id in _shown_ids:
		var b: DeskIcon = _icon_btns.get(id)
		if b == null or b.dragging:
			continue
		b.position = cell_pos(_cells[id])
		b.size = cell


func icon_cell_of(id: String) -> Vector2i:
	return _cells.get(id, Vector2i(-1, -1))


func _drag_icon(b: DeskIcon) -> void:
	## Keeps a dragged icon on the desktop.
	var hi := (icons.size - b.size).max(Vector2.ZERO)
	b.position = b.position.clamp(Vector2.ZERO, hi)


func _drop_icon(b: DeskIcon) -> void:
	## A dropped icon snaps to the cell under its middle, or the nearest free
	## one: never on top of another. Every icon's cell is remembered, so the
	## others stay where they are.
	var want := cell_at(b.position + b.size * 0.5)
	var g := icon_grid()
	var taken := {}
	for id in _cells:
		if id != b.id:
			taken[_cells[id]] = id
	var best := want
	if taken.has(want):
		var best_d := INF
		for x in g.x:
			for y in g.y:
				var c := Vector2i(x, y)
				if taken.has(c):
					continue
				var d := Vector2(c - want).length_squared() + (0.01 if c == _cells.get(b.id, c) else 0.0)
				if d < best_d:
					best_d = d
					best = c
		if best_d == INF:
			best = _cells.get(b.id, want)   # a full grid: back where it was
	var moved_to: bool = best != (_cells.get(b.id, best) as Vector2i)
	_cells[b.id] = best
	if moved_to:
		# r14: an app not on the desktop now (after a rebirth), or whose cell is
		# off a shorter one, keeps the cell the player gave it.
		var keep := PcStyle.icon_cells()
		for id in _cells:
			var c: Vector2i = keep.get(id, Vector2i.ZERO)
			if id == b.id or not keep.has(id) or (c.x < g.x and c.y < g.y):
				keep[id] = _cells[id]
		PcStyle.set_icon_cells(keep)   # a hold let go where it was saves nothing
	_style_sig = ""
	_place_icons()
	_sync_style()
	if Kit.desktop:
		Kit.tick()
	else:
		Kit.haptic("selection")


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
	w.close_pressed.connect(func(): request_close(w))
	w.minimise_pressed.connect(func(): minimise(w))
	w.drag_started.connect(func(): focus_window(w))
	w.moved.connect(_update_cover)
	w.resize_done.connect(func():
		PcStyle.set_win_size(w.app.app_id, w.size)
		_update_cover())
	w.max_toggled.connect(func(): PcStyle.set_win_max(w.app.app_id, w.maximised))
	a.push_page.connect(_on_app_push)
	layer.add_child(w)
	w.size = _narrowed(a, _window_size(a))
	w.position = _place_new(w.size)
	_wins.append(w)
	if PcStyle.win_max(a.app_id):
		w.set_max(true)
	focus_window(w)
	taskbar.layout_windows()
	if not Motion.reduced() and not w.maximised:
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
	## The size the player gave this app's window (remembered), else the
	## app's pref_size; either way it fits the desktop.
	var want := PcStyle.win_size(a.app_id)
	if want != Vector2.ZERO:
		var least := a.min_size.max(Vector2(220, 160)).min(layer.size)
		return want.min(layer.size).max(least).round()
	var room := layer.size - Vector2(32, 24)
	return Vector2(minf(a.pref_size.x, room.x), minf(a.pref_size.y, room.y)).max(Vector2(260, 200)).round()


func icons_right() -> float:
	## Where the desktop icons' columns end (new windows start right of them).
	var x := 0.0
	for b in _icon_btns.values():
		x = maxf(x, (b as Control).position.x + (b as Control).size.x)
	return x


const CASCADE := Vector2(28, 28)   # a new window that finds no free spot steps this far from the last


func _side_spot(sz: Vector2) -> Variant:
	## The first free spot for a window of this size (right of the icons, or
	## right of or under an open window) that overlaps nothing; null when
	## there is none.
	var room := Rect2(Vector2.ZERO, layer.size)
	var open := _open_rects()
	var spots: Array = [_start_spot(sz)]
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
	return null


func _open_rects() -> Array:
	var open: Array = []
	for w in _wins:
		if (w as PcWindow).visible:
			open.append(Rect2((w as PcWindow).position, (w as PcWindow).size))
	return open


func _start_spot(sz: Vector2) -> Vector2:
	## Right of the icons when the window fits there; else it covers the
	## icon column whole (no slivers of names peeking out at its left edge).
	var fit_x := maxf(0.0, layer.size.x - sz.x - 8.0)
	var ir := maxf(icons_right() + 12.0, 8.0)
	if fit_x < ir:
		return Vector2(minf(fit_x, ICON_PAD - 2.0), 16.0)
	return Vector2(ir, 16.0)


func _narrowed(a: AppWindow, sz: Vector2) -> Vector2:
	## A small desktop (1366 x 768): when a window of its usual size would not
	## sit beside the open ones, it comes a little narrower (never under the
	## app's least, or a width the player set) so two apps can still sit side by side.
	if _open_rects().is_empty() or _side_spot(sz) != null or PcStyle.win_size(a.app_id) != Vector2.ZERO:
		return sz
	var least := maxf(a.min_size.x, 340.0)
	var wd := sz.x - 20.0
	while wd >= least:
		if _side_spot(Vector2(wd, sz.y)) != null:
			return Vector2(wd, sz.y)
		wd -= 20.0
	return sz


func _place_new(sz: Vector2) -> Vector2:
	## Side by side: the first free spot that overlaps nothing; else a
	## cascade from the start, each step CASCADE on, never within a step of
	## another window's corner (a full desktop once stacked them 8 px apart).
	var room := Rect2(Vector2.ZERO, layer.size)
	var start := _start_spot(sz)
	var open := _open_rects()
	if open.is_empty():
		return start.round()
	var spot = _side_spot(sz)
	if spot != null:
		return spot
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
	## r10: worked out from where it was last put (home), not from where the
	## last fit left it: the side panel, or a step on the way to a bigger game
	## window, pushed it left for good.
	var room := layer.size
	if w.resizing():
		w.end_resize()
	var at := w.restore_rect.position if w.maximised else w.position
	if at != w.fit_at:
		w.home = at   # moved since the last fit
	var sz := _window_size(w.app)
	var hi := Vector2(maxf(0.0, room.x - sz.x), maxf(0.0, room.y - sz.y))
	w.fit_at = w.home.clamp(Vector2.ZERO, hi).round()
	if w.maximised:
		w.restore_rect = Rect2(w.fit_at, sz)   # what it comes back to fits this desktop
		w.position = Vector2.ZERO
		w.size = room
		return
	w.size = sz
	w.position = w.fit_at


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


func request_close(w: PcWindow) -> void:
	## The close X and Esc ask the app first (Landfall: "Leave match?"), as a
	## phone's Back does; only an app that doesn't need it lets the window go.
	if is_instance_valid(w) and not w.app.back_first():
		close_window(w)


func _close_all() -> void:
	## Another game was opened, restored or started under this PC: its windows
	## close. They kept showing the old game's videos, offers and prices, and
	## their buttons acted on the new one.
	for w in _wins.duplicate():
		close_window(w)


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


func match_asks(quitting := false) -> bool:
	## A Landfall match in play asks before My PC goes (main.gd). Quitting with
	## the question already up gets no second one: the app must always close.
	var w := window_of("landfall")
	if w == null or not w.app.has_method("ask_before_going") or (quitting and w.app.get("leave_box").visible) \
			or not w.app.ask_before_going():
		return false
	w.visible = true   # a minimised match shows its question
	focus_window(w)
	return true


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
	if not layer.get_global_rect().has_point(mb.global_position):
		return   # the taskbar, over a window dragged partly under it: its button decides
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
	var m := get_tree().current_scene
	if m == null:
		m = get_tree().root.get_node_or_null("Main")
	if m != null and m.get("_stack") is Array and not (m.get("_stack") as Array).is_empty():
		var top = (m.get("_stack") as Array).back()
		if top is Node and not (top as Node).is_ancestor_of(self):
			return   # r5: a page in the side panel (a coin's Details) closes first, as Back (main.gd)
	Game.note_input(e)
	var f := get_viewport().gui_get_focus_owner()
	if (f is LineEdit or f is TextEdit) and f.is_visible_in_tree():
		f.release_focus()   # Esc leaves a text box first; the next one closes the window
		get_viewport().set_input_as_handled()
		return
	if focused == null:
		leave.emit()   # every window minimised (or none open): Esc leaves My PC
	else:
		request_close(focused)
	get_viewport().set_input_as_handled()


# ---- Start menu and start-up ---------------------------------------------------------

func toggle_menu() -> void:
	if menu != null and is_instance_valid(menu) and not menu.is_queued_for_deletion():
		menu.close()
		return
	menu = PcStartMenu.new()
	add_child(menu)
	menu.build(desktop_ids(), taskbar.position.y)
	_menu_room = taskbar.position + Vector2(taskbar.size.x, 0.0)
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
## Moving it (1.8): a computer drags it straight away; a phone holds it for
## LONG_MS first (a buzz says it is picked up), so a tap, a wobbly tap or a
## swipe still do what they did. Dropped, PcShell snaps it to the grid.
class DeskIcon:
	extends Button
	signal drag_moved
	signal dropped
	const LONG_MS := 450      # a phone: hold this long to pick an icon up
	const SLOP_PHONE := 10.0  # a finger may wobble this far and still tap or hold
	const SLOP_DESK := 6.0    # a mouse moved this far with the button down drags
	var id := ""
	var dragging := false
	var _dragged := false     # this press moved it: its release opens nothing
	var _down := false
	var _down_at := Vector2.ZERO
	var _down_ms := 0
	var _grab := Vector2.ZERO

	func take_dragged() -> bool:
		## True (once) when the press that just ended moved the icon.
		var was := _dragged
		_dragged = false
		return was

	func _gui_input(e: InputEvent) -> void:
		var mb := e as InputEventMouseButton
		if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_down = true
				_dragged = false
				_down_at = mb.global_position
				_down_ms = Time.get_ticks_msec()
				set_process(not Kit.desktop)
			else:
				_down = false
				set_process(false)
				if dragging:
					_end_drag()
			return
		var mm := e as InputEventMouseMotion
		if mm == null or not _down:
			return
		if Kit.let_go(mm):
			_down = false
			if dragging:
				_end_drag()
			_dragged = false   # no click follows to use it up
			return
		if dragging:
			position = mm.global_position - _grab - get_parent_control().global_position
			drag_moved.emit()
			accept_event()
		elif mm.global_position.distance_to(_down_at) > (SLOP_DESK if Kit.desktop else SLOP_PHONE):
			if Kit.desktop:
				_start_drag(_down_at)
				position = mm.global_position - _grab - get_parent_control().global_position
				drag_moved.emit()
				accept_event()
			else:
				_down = false   # a swipe, not a hold: no pick-up
				set_process(false)

	func _process(_dt: float) -> void:
		if _down and not dragging and Time.get_ticks_msec() - _down_ms >= LONG_MS:
			set_process(false)
			_start_drag(_down_at)
			Kit.haptic("medium")

	func _start_drag(at: Vector2) -> void:
		## `at` is where the press began: the icon keeps that spot under the pointer.
		dragging = true
		_dragged = true
		_grab = at - global_position
		get_parent().move_child(self, -1)   # over the other icons
		scale = Vector2(1.08, 1.08)
		modulate.a = 0.85
		_hold_scroll(true)

	func _hold_scroll(on: bool) -> void:
		## A held icon moves; the desktop under it must not scroll (1.11.12).
		var sc := get_parent().get_parent() as ScrollContainer
		if sc != null:
			sc.mouse_filter = Control.MOUSE_FILTER_IGNORE if on else Control.MOUSE_FILTER_PASS

	func _end_drag() -> void:
		dragging = false
		_hold_scroll(false)
		scale = Vector2.ONE
		modulate.a = 1.0
		dropped.emit()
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
		set_process(false)   # on only while a phone's finger is down (the long press)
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
		var top := pic.position.y + side + (2.0 if Kit.desktop else 4.0)
		name_l.position = Vector2(2.0, top)
		name_l.size = Vector2(size.x - 4.0, maxf(0.0, size.y - top))
		pivot_offset = size * 0.5
