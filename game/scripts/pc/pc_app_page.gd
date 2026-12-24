class_name PcAppPage
extends Page
## One Helios OS app full screen (a phone shows one window at a time): the
## app's window frame fills the page; its close button goes back, as does
## Back in the bottom bar.

var app: AppWindow
var frame: PcWindow
var app_id := ""
var _full_layer: CanvasLayer   # the app held over the whole screen (set_full)
var _full_host: Control
var _full_idx := 0


func _init(id := "", _back := true) -> void:   # pushed page: back in the bottom bar (R10)
	app_id = id
	set_process(false)   # only while an app is held full screen (set_full)
	super(PcApi.app_name(id), true)


static func of(a: AppWindow) -> PcAppPage:
	## A page for an app window made elsewhere (an upload, a hosted page).
	var p := PcAppPage.new(a.app_id)
	p.app = a
	if a.app_title != "":
		p.title = a.app_title
	return p


func back_first() -> bool:
	## The app may use Back first (Landfall: "Leave match?").
	return app != null and app.back_first()


func build() -> void:
	PcDesktopPage.fill(self, "My PC")   # the window carries the app's name
	if app == null:
		app = PcApps.make(app_id)
	app.push_page.connect(func(p: Control): push_page.emit(p))
	frame = PcWindow.new(app, false)
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.close_pressed.connect(func():
		if not back_first():
			pop_page.emit())
	frame.add_to_group("pc_toast_window")   # a phone's toasts sit under its title bar (Kit._pc_toast_y)
	body.add_child(frame)
	if not Kit.desktop:
		_watch_hug.call_deferred()


func _watch_hug() -> void:
	## An app that asks to hug (the Miner's two columns): on a tall screen its window ends
	## under its content instead of a tall empty card; when the content is
	## taller than the room, it fills the page and scrolls as before.
	if app.content == null or app.scroll == null:
		return
	var fit := func():
		if not is_instance_valid(frame) or not is_instance_valid(app):
			return
		if not app.hug and frame.custom_minimum_size.y == 0.0:
			return   # most apps (and a phone's Miner): the window fills the page
		var chrome := frame.size.y - app.size.y   # the title bar and frame
		var want := app.content.get_combined_minimum_size().y + AppWindow.pad() * 2.0 + chrome
		var room := body.size.y - frame.position.y
		var hugs := app.hug and want < room - 1.0
		frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN if hugs else Control.SIZE_EXPAND_FILL
		frame.custom_minimum_size.y = ceilf(want) if hugs else 0.0
	app.content.minimum_size_changed.connect(func(): Kit.layout_soon(fit))
	body.resized.connect(func(): Kit.layout_soon(fit))
	fit.call()


func full() -> bool:
	return _full_host != null


func set_full(on: bool) -> void:
	## A phone held sideways has no height to spare for the rail, the cash row
	## and a window's title bar (Landfall's match): the app takes the whole
	## screen, inside the safe area, over a layer under Kit's toasts and dialogs.
	## Back in the window afterwards. Never on a computer.
	if Kit.desktop or app == null or frame == null or on == full():
		return
	if on:
		_full_layer = CanvasLayer.new()
		_full_layer.layer = 10   # under Kit's 20: toasts and dialogs stay on top
		add_child(_full_layer)
		_full_host = Control.new()
		_full_host.name = "FullWindow"
		_full_host.mouse_filter = Control.MOUSE_FILTER_STOP
		_full_layer.add_child(_full_host)
		var bg := ColorRect.new()
		bg.color = UI.PANEL
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_full_host.add_child(bg)
		_full_idx = app.get_index()
		frame.remove_child(app)
		_full_host.add_child(app)
		app.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_fit_full()
		set_process(true)
		if not Kit.layout_changed.is_connected(_on_full_layout):
			Kit.layout_changed.connect(_on_full_layout)
		if not visibility_changed.is_connected(_on_full_shown):
			visibility_changed.connect(_on_full_shown)
	else:
		if Kit.layout_changed.is_connected(_on_full_layout):
			Kit.layout_changed.disconnect(_on_full_layout)
		if visibility_changed.is_connected(_on_full_shown):
			visibility_changed.disconnect(_on_full_shown)
		_full_host.remove_child(app)
		app.set_anchors_preset(Control.PRESET_TOP_LEFT)
		frame.add_child(app)
		frame.move_child(app, mini(_full_idx, frame.get_child_count() - 1))
		set_process(false)
		_full_layer.queue_free()
		_full_layer = null
		_full_host = null
		frame.resized.emit()   # PcWindow lays the app out again


func _fit_full() -> void:
	if _full_host == null:
		return
	_full_host.anchor_left = 0.0
	_full_host.anchor_top = 0.0
	_full_host.anchor_right = 1.0
	_full_host.anchor_bottom = 1.0
	_full_host.offset_left = Kit.left_inset
	_full_host.offset_top = Kit.top_inset
	_full_host.offset_right = -Kit.right_inset
	_full_host.offset_bottom = -Kit.bottom_inset


func _process(_delta: float) -> void:
	## The page slides out on Back: the held app goes with it.
	if _full_host != null:
		_full_host.position.x = Kit.left_inset + position.x if position.x != 0.0 else Kit.left_inset


func _on_full_layout(_l: bool) -> void:
	_fit_full()


func _on_full_shown() -> void:
	if _full_layer != null:
		_full_layer.visible = is_visible_in_tree()
