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
