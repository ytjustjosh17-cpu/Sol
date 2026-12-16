class_name PcAppPage
extends Page
## One Helios OS app full screen (a phone shows one window at a time): the
## app's window frame fills the page; its close button goes back, as does
## Back in the bottom bar.

var app: AppWindow
var frame: PcWindow
var app_id := ""


func _init(id := "", _back := true) -> void:   # pushed page: back in the bottom bar (R10)
	app_id = id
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
	app.content.minimum_size_changed.connect(fit, CONNECT_DEFERRED)
	body.resized.connect(fit, CONNECT_DEFERRED)
	fit.call()
