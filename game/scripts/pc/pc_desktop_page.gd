class_name PcDesktopPage
extends Page
## My PC: the Helios OS desktop as a page. On a phone it is pushed (Back in
## the bottom bar) and fills the room between the cash pill and the bar;
## each app opens as its own pushed page (PcAppPage). On a computer the
## desktop fills the page's area (push it with the meta "desk_full", so it
## covers the section, not the inspector) and apps open as windows on it.
## The start-up screen shows the first time the PC opens each session.

var shell: PcShell


func _init(_t := "", _back := true) -> void:   # pushed page: back in the bottom bar (R10)
	super("My PC", true)


func build() -> void:
	fill(self)
	shell = PcShell.new()
	shell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shell.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(shell)
	shell.open_app_page.connect(func(id: String): push_page.emit(PcAppPage.new(id)))
	shell.open_page.connect(func(a: AppWindow): push_page.emit(PcAppPage.of(a)))
	shell.turn_off.connect(func(): pop_page.emit())
	if not PcBoot.shown:
		shell.boot()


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
