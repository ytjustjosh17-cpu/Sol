class_name AppWindow
extends Control
## The base of every Helios OS app: what sits inside a window's frame. One
## app script serves both builds: on a phone PcAppPage shows it full screen
## (a pushed page), on a computer PcShell puts it in a PcWindow on the
## desktop. Lay out from your own `size`, never from the screen.
##
## A subclass sets `app_id` (and `pref_size` for a computer's window, and
## `min_size`, the least a resize can make it), then
## writes build_app() (fill `content`) and refresh_app() (called on Game and
## PC changes, at most 4 times a second, and when it shows again).
## `scrolls = false` before it enters the tree gives a bare `content` that
## fills the window instead of a scrolling column.
##
## Hosting an existing Page (helper D: Shares, Crypto, the Miner):
##   var w := AppWindow.new(); w.app_id = "stocks"; w.host_page(StocksPage.new())
## The page fills the window, is marked `hosted` (main.gd leaves it alone),
## and its push_page and pop_page come out of this window's signals.

signal close_requested
signal push_page(page: Control)
signal pop_page


func back_first() -> bool:
	## Back or the window's close asks the app first: true when it used it
	## (Landfall asks before leaving a match) and the window stays.
	return false

var app_id := ""
var app_title := ""                    # "" = the app's name from PC_APPS
var pref_size := Vector2(440, 520)     # a computer's window size (clamped to the desktop)
var min_size := Vector2(320, 260)      # a computer: the least a resize can make it (PcApps.MIN_SIZE per app)
var scrolls := true
var hug := false                       # a phone or tablet: the window is no taller than its content (PcAppPage)
var scroll: ScrollContainer
var content: VBoxContainer
var shell: Control = null              # the PcShell on a computer (null on a phone)
var _hosted: Control = null
var _last_ms := -100000
var _queued := false
const REFRESH_MS := 250


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_PASS


func title() -> String:
	return app_title if app_title != "" else PcApi.app_name(app_id)


func _ready() -> void:
	if app_id != "":
		PcNews.opened(app_id)   # its "new" dot is seen
	if _hosted != null:
		return
	if scrolls:
		scroll = ScrollContainer.new()
		scroll.scroll_deadzone = 10   # a finger wobbling on a tap is not a scroll
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if Kit.desktop else ScrollContainer.SCROLL_MODE_SHOW_NEVER
		scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(scroll)
		var m := MarginContainer.new()
		m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pad := pad()
		for k in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
			m.add_theme_constant_override(k, pad)
		scroll.add_child(m)
		content = VBoxContainer.new()
		content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		m.add_child(content)
	else:
		content = VBoxContainer.new()
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(content)
	content.add_theme_constant_override("separation", 12 if not Kit.desktop else 10)
	build_app()
	Game.changed.connect(_on_changed)
	PcApi.hub().pc_changed.connect(_on_changed)
	visibility_changed.connect(func():
		if is_visible_in_tree():
			if app_id != "":
				PcNews.opened(app_id)
			refresh_app())
	refresh_app()


static func pad() -> int:
	return 12 if Kit.desktop else 16


static func of(c: Node) -> AppWindow:
	## The app window a control sits in (null outside one).
	var n := c
	while n != null and not (n is AppWindow):
		n = n.get_parent()
	return n as AppWindow


static func art_cap(c: Control, share: float) -> float:
	## A phone: the most height a picture may take, a share of the window it
	## sits in, so the controls under it show on a small screen. A computer
	## (or no window yet): no cap. Call watch_art() so it refits.
	if Kit.desktop:
		return INF
	var a := AppWindow.of(c)
	if a == null or a.size.y < 1.0:
		return INF
	return a.size.y * share


static func watch_art(c: Control, fit: Callable) -> void:
	## Refits a picture when its window's height changes (a phone).
	var a := AppWindow.of(c)
	if a != null and not Kit.desktop and not a.resized.is_connected(fit):
		a.resized.connect(fit)


func build_app() -> void:
	pass


func refresh_app() -> void:
	pass


func _on_changed() -> void:
	if not is_visible_in_tree():
		return
	var t := Time.get_ticks_msec()
	if t - _last_ms >= REFRESH_MS:
		_last_ms = t
		refresh_app()
	elif not _queued:
		_queued = true
		get_tree().create_timer(float(REFRESH_MS - (t - _last_ms)) / 1000.0).timeout.connect(func():
			_queued = false
			if is_instance_valid(self) and is_visible_in_tree():
				_last_ms = Time.get_ticks_msec()
				refresh_app())


func host_page(page: Control) -> void:
	## Shows an existing Page inside this window (see the header). Call it
	## before the window enters the tree.
	_hosted = page
	scrolls = false
	page.set_meta("hosted", true)
	add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if page.has_signal("push_page"):
		page.connect("push_page", func(p: Control): push_page.emit(p))
	if page.has_signal("pop_page"):
		page.connect("pop_page", func(): close_requested.emit())


func hosted_page() -> Control:
	return _hosted


# ---- small shared pieces for the apps -------------------------------------------

static func heading(text: String) -> Label:
	## A window's own heading: Switzer Semibold, the section size.
	return UI.label(text, Kit.fs_section(), UI.TEXT, true)


static func line(text: String, color: Color = UI.TEXT, fs := -1) -> Label:
	## Wrapped body text.
	var want := Kit.fs_secondary() if fs < 0 else fs   # a size from the scale (callers pass Kit.fs_*())
	var l := UI.label(text, want, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func go_app(id: String) -> void:
	## Opens another app, the next step of a flow (1.9.2: Camera's Edit now,
	## Video Editor's Upload): a window on a computer, its page on a phone.
	if not PcApi.installed(id):
		return
	if shell != null and is_instance_valid(shell):
		(shell as PcShell).open_app(id)
	else:
		push_page.emit(PcAppPage.new(id))


static func bought(price := 1.0) -> void:
	## A buy went through: the success buzz, and a stale "Need £X more" goes.
	## A free one (price 0: a free app or look) has nothing to celebrate.
	if price > 0.0:
		Kit.haptic("success")
	Kit.drop_stale_toasts()


static func no(b: Control, why: String) -> void:
	## "Not yet": the shake and a toast that says why (DESIGN, patterns to avoid).
	Motion.shake(b)
	Kit.toast(why)
