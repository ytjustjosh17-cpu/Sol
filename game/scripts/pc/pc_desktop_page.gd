class_name PcDesktopPage
extends Page
## My PC: the Helios OS desktop as a page. On a phone it is pushed (Back in
## the bottom bar) and fills the room between the cash pill and the bar;
## each app opens as its own pushed page (PcAppPage). On a computer it is the
## My PC section (main.gd SEC_PC; a test may push it with the meta
## "desk_full") and apps open as windows on it.
## Before you own a PC it shows the buy screen instead (what the PC holds,
## Buy with its price); buying turns it on. A rebirth (the PC resets) brings the
## buy screen back. The start-up screen shows the first time the PC opens
## each session.

var shell: PcShell
var buy_view: Control
var buy_b: Button
var _pending := ""   # an app to show once the desktop has its size (show_app)


func _init(_t := "", _back := true) -> void:   # pushed page: back in the bottom bar (R10)
	super("My PC", true)


func build() -> void:
	fill(self)
	_sync()
	PcApi.hub().pc_changed.connect(_sync)


func _sync() -> void:
	## The desktop when you own a PC, else the buy screen.
	if not is_instance_valid(self) or body == null:
		return
	var own := PcApi.owned()
	if own and shell == null:
		if buy_view != null:
			buy_view.queue_free()
			buy_view = null
			scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED   # the desktop fills the page
		_build_shell()
	elif not own and buy_view == null:
		if shell != null:
			shell.queue_free()
			shell = null
		_build_buy()


func _build_shell() -> void:
	shell = PcShell.new()
	shell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shell.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(shell)
	shell.open_app_page.connect(func(id: String): push_page.emit(PcAppPage.new(id)))
	shell.open_page.connect(func(a: AppWindow): push_page.emit(PcAppPage.of(a)))
	shell.turn_off.connect(func():
		if Kit.desktop and has_meta("desk_section"):
			if shell.match_asks():
				return   # a Landfall match in play: "Leave match?" first
			for w in shell.windows():
				shell.close_window(w)   # a section can't close: Turn off shuts every window
		else:
			pop_page.emit())
	shell.leave.connect(_leave)
	shell.resized.connect(_try_pending)
	if not PcBoot.shown:
		shell.boot()


func _leave() -> void:
	## Esc with no window up: back where you were (the My PC section goes
	## to Earn; a pushed My PC pops).
	if has_meta("desk_section"):
		var m := get_tree().root.get_node_or_null("Main")
		if m != null and m.has_method("tab_request"):
			m.call("tab_request", 0)
	else:
		pop_page.emit()


func show_app(id: String) -> void:
	## Opens an app (a computer: its window), or App Installer at its row
	## when it isn't installed yet. Waits for the desktop's size the first
	## time (a section made this frame has none yet).
	_pending = id
	_try_pending.call_deferred()


func _try_pending() -> void:
	if _pending == "" or shell == null or not is_instance_valid(shell) or shell.layer.size.x < 300.0:
		return
	var id := _pending
	_pending = ""
	if PcApi.installed(id):
		shell.open_app(id)
		return
	var w := shell.window_of("installer")
	if w != null:
		shell.restore(w)
		(w.app as PcInstaller).show_app(id)
	else:
		shell.open_window(PcInstaller.at(id))


# ---- the buy screen ------------------------------------------------------------

func _build_buy() -> void:
	## A quiet card in the middle: the PC's picture, what it is for, the
	## price and Buy (the one filled button).
	var c := CenterContainer.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(c)
	buy_view = c
	var pc := PanelContainer.new()
	var sb := UI.box(UI.PANEL, Kit.radius() if Kit.desktop else 20, 24, 24)
	if Kit.desktop:
		sb.set_border_width_all(1)
		sb.border_color = UI.DESK_EDGE
	pc.add_theme_stylebox_override("panel", sb)
	pc.custom_minimum_size.x = minf(360.0, Kit.page_width() - 32.0)
	c.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	pc.add_child(v)
	var pic := PcIcons.View.new("computer", 96.0)
	pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(pic)
	var t := UI.display("Your own PC", Kit.fs_title() if Kit.desktop else UI.FS_FIGURE)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var l := AppWindow.line("Shares, crypto and mining are apps on it now. It runs %s." % Data.OS_NAME, UI.sub())
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	buy_b = button("Buy a PC", true, _buy)
	buy_b.name = "BuyPc"
	v.add_child(buy_b)
	_buy_pic = pic
	if not Kit.desktop:
		pc.minimum_size_changed.connect(_fit_buy)
		if not scroll.resized.is_connected(_fit_buy):
			scroll.resized.connect(_fit_buy)
		_fit_buy.call_deferred()
	refresh()


var _buy_pic: Control


func _fit_buy() -> void:
	## A split screen: no room for the picture, and if the card is still too
	## tall the page scrolls (Buy sat under the tab bar, out of reach).
	if buy_view == null or not is_instance_valid(buy_view) or not is_instance_valid(_buy_pic):
		if shell != null:
			scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		return
	_buy_pic.visible = size.y >= 480.0
	var need: float = (body.get_parent() as Control).get_combined_minimum_size().y
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER if need > size.y - scroll.offset_top + 0.5 else ScrollContainer.SCROLL_MODE_DISABLED


func _buy() -> void:
	if PcApi.owned() or not BusinessPage.once(self):
		return
	if not Game.can_buy_pc():
		Motion.shake(buy_b)
		Kit.toast(Game.pc_buy_problem())
		return
	if Game.buy_pc():
		AppWindow.bought()
		Game.flush_changes()
		_sync()   # the desktop, with its start-up screen


func refresh() -> void:
	_sync()   # a rebirth, a reset or a restored backup changes the PC without pc_changed
	if buy_b == null or not is_instance_valid(buy_b):
		return
	var p := Game.pc_price()
	buy_b.text = "Buy a PC · %s" % Game.money_short(p)
	Page.set_enabled(buy_b, Game.cash >= p)


static func fill(p: Page, small_title := "") -> void:
	## Shared by the desktop and app pages: no scrolling, the content fills the
	## page, and on a phone the title sits small in the cash pill's row.
	p.scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var margin := p.body.get_parent() as Control
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p.body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p.body.add_theme_constant_override("separation", 0)
	if Kit.desktop:
		return
	var tl: Label = p.get("_title_label")
	if tl != null:
		tl.visible = false
	var gap := p.body.get_child(0) as Control
	if gap != null and not (gap is Label):
		var small := UI.display(small_title if small_title != "" else p.title, UI.FS_FIGURE)
		small.position = Vector2(0, 6)
		small.size = Vector2(200, 40)
		small.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		small.clip_text = true
		small.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		gap.add_child(small)
		gap.custom_minimum_size.y = 52
