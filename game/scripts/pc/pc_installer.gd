class_name PcInstaller
extends AppWindow
## App Installer: the shop window. Each app shows its icon, name, one short
## line and its price. Buy starts the download (your internet speed sets how
## long): a bar with pages dropping into it, then "Installed", and its icon
## pops onto the desktop. Apps from a later step say "Coming soon".

var _rows := {}      # id -> {row, chip, state_l, bar}
var _was := {}       # id -> "buy" | "busy" | "done" (to see an install finish)
var net_l: Label
var nudge: Control    # a slow download: where a faster line comes from, with a way there
var nudge_l: Label
var nudge_b: Button
const SLOW_S := 60.0  # a download with more left than this shows the nudge
var focus := ""      # an app to show first (a link from Shares, Crypto or mining): scrolled to and lit


func _init() -> void:
	super()
	pref_size = Vector2(460, 560)


static func at(id: String) -> PcInstaller:
	## App Installer opened at one app's row (PcRoute: the app isn't installed yet).
	var a := PcInstaller.new()
	a.app_id = "installer"
	a.focus = id
	return a


func show_app(id: String) -> void:
	## Scrolls to an app's row and lights it for a moment.
	focus = id
	if not _rows.has(id) or not is_inside_tree():
		return
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(self) or not _rows.has(id):
		return
	var box: Control = _rows[id]["box"]
	if scroll != null:
		scroll.ensure_control_visible(box)
	await get_tree().process_frame   # the scroll has moved
	if not is_instance_valid(self) or not is_instance_valid(box):
		return
	var glow := ColorRect.new()   # over the row (not in its box: a container would lay it out)
	glow.color = Color(UI.TEXT, 0.10)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.position = box.global_position - global_position - Vector2(6, 4)
	glow.size = box.size + Vector2(12, 8)
	add_child(glow)
	var t := glow.create_tween()
	t.tween_interval(1.2)
	t.tween_property(glow, "modulate:a", 0.0, Motion.d(0.6))
	t.tween_callback(glow.queue_free)


func build_app() -> void:
	add_to_group("pc_installer")   # PcNews: no "installed" toast while this shows it
	net_l = AppWindow.line("", UI.sub())
	content.add_child(net_l)
	# A slow download (Dial-up): say plainly that a faster line is cheap, and
	# take you there (Speed Test's row, or the app once you have it).
	var nc := PanelContainer.new()
	nc.name = "Nudge"
	nc.add_theme_stylebox_override("panel", UI.box(UI.RAISED, 6 if Kit.desktop else 10, 14, 10))
	nc.visible = false
	content.add_child(nc)
	nudge = nc
	var nh := HBoxContainer.new()
	nh.add_theme_constant_override("separation", 10)
	nc.add_child(nh)
	nudge_l = AppWindow.line("", UI.TEXT)
	nudge_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nh.add_child(nudge_l)
	nudge_b = UI.secondary_btn("Show")
	nudge_b.name = "NudgeGo"
	nudge_b.custom_minimum_size = Vector2(84.0 if not Kit.desktop else 72.0, 40 if Kit.desktop else 48)
	nudge_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nudge_b.pressed.connect(func():
		Kit.tick()
		if PcApi.installed("speed"):
			PcRoute.open(self, "speed")
		else:
			show_app("speed"))
	nh.add_child(nudge_b)
	var first := true
	for a in PcApi.apps():
		var id := String(a["id"])
		if bool(a.get("builtin", false)):
			continue
		if not first:
			var rule := ColorRect.new()
			rule.color = UI.RAISED
			rule.custom_minimum_size = Vector2(0, 1)
			rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
			content.add_child(rule)
		first = false
		content.add_child(_row(a))
	if focus != "":
		show_app.call_deferred(focus)


func _row(a: Dictionary) -> Control:
	var id := String(a["id"])
	var box := VBoxContainer.new()
	box.name = "App_" + id
	box.add_theme_constant_override("separation", 6)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	box.add_child(top)
	var pic := PcIcons.View.new(id, 36.0 if Kit.desktop else 40.0, String(a.get("icon", "")))
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(pic)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 0)
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(words)
	var nm := UI.label(String(a["name"]), Kit.fs_body(), UI.TEXT, true)
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # big text: the name wraps, never cut
	words.add_child(nm)
	var blurb := AppWindow.line(String(a.get("blurb", "")), UI.sub(), Kit.fs_caption())
	words.add_child(blurb)
	# What holds it back when it isn't the cash ("Needs Coin Wallet first").
	var why_l := AppWindow.line("", UI.TEXT, Kit.fs_caption())
	why_l.name = "Why"
	why_l.visible = false
	words.add_child(why_l)
	var chip := PriceChip.make("")
	chip.name = "Buy"
	chip.custom_minimum_size.x = 84.0 if not Kit.desktop else 72.0
	chip.pressed.connect(func(): _buy(id, chip))
	top.add_child(chip)
	var state_l := UI.label("", Kit.fs_secondary(), UI.sub(), true)
	state_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	state_l.custom_minimum_size.x = 0.0 if not Kit.desktop else 72.0   # a phone: as wide as its word, so the line beside it fits
	state_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top.add_child(state_l)
	var bar := PcTransfer.new("down", true)
	bar.visible = false
	box.add_child(bar)
	_rows[id] = {"chip": chip, "state": state_l, "bar": bar, "box": box, "why": why_l}
	return box


func _buy(id: String, chip: Button) -> void:
	if not BusinessPage.once(self):
		return   # a fast double tap buys once (the next row's chip may slide under the finger)
	var why := PcApi.block_reason(id)
	if why == "" and PcApi.app_price(id) > 0.0 and Game.cash < PcApi.app_price(id):
		why = "Not enough cash"
	if why != "":
		AppWindow.no(chip, why)
		return
	var price := PcApi.app_price(id)   # read before the buy: a free app plays no buy feedback
	if PcApi.buy_app(id):
		AppWindow.bought(price)
		refresh_app()
	else:
		AppWindow.no(chip, "Can't buy that now")


func refresh_app() -> void:
	if net_l == null:
		return
	var lv: Array = PcApi.net_levels()
	var nl := clampi(PcApi.net_level(), 0, maxi(0, lv.size() - 1))
	var hint := PcTransfer.faster_hint(true)
	net_l.text = "Internet: %s. %s" % [String(lv[nl]["name"]) if not lv.is_empty() else "", hint if hint != "" else "The fastest line: installs are quick."]
	var nt := nudge_text()
	nudge.visible = nt != ""
	net_l.visible = nt == ""   # the nudge says it all
	if nt != "":
		nudge_l.text = nt
		nudge_b.text = "Open" if PcApi.installed("speed") else "Show"
	for id in _rows:
		var r: Dictionary = _rows[id]
		var chip: Button = r["chip"]
		var state_l: Label = r["state"]
		var bar: PcTransfer = r["bar"]
		var now := "buy"
		var busy := PcApi.installing(id)
		if PcApi.installed(id):
			now = "done"
		elif busy >= 0.0:
			now = "busy"
		elif PcApi.coming_soon(id):
			now = "soon"
		chip.visible = now == "buy"
		state_l.visible = now != "buy"
		bar.visible = now == "busy"
		var why_l: Label = r["why"]
		var why := PcApi.block_reason(id) if now == "buy" else ""
		why_l.visible = why != ""
		why_l.text = why if why.ends_with(".") else why + "."
		match now:
			"buy":
				var price := PcApi.app_price(id)
				var can := Game.cash >= price and why == ""
				# Blocked by another app (not the cash): the price alone, and
				# the reason under the name, so a wait for cash isn't implied.
				var txt := Game.money_short(price) if can or why != "" else PriceChip.wait_text(Game.money_short(price), price)
				chip.text = "Free" if price <= 0.0 else txt
				PriceChip.paint(chip, PriceChip.state(can))
			"busy":
				state_l.text = "Installing"
				state_l.add_theme_color_override("font_color", UI.sub())
				bar.set_progress(busy, PcApi.install_left(id))
			"done":
				state_l.text = "Installed"
				state_l.add_theme_color_override("font_color", UI.TEXT)
				if _was.get(id, "done") == "busy":
					Motion.pop(state_l, 1.15)
			"soon":
				state_l.text = "Coming soon"
				state_l.add_theme_color_override("font_color", UI.sub())
		_was[id] = now


static func slow_download() -> bool:
	## An app downloading with more than SLOW_S left.
	for a in PcApi.apps():
		var id := String(a["id"])
		if PcApi.installing(id) >= 0.0 and PcApi.install_left(id) > SLOW_S:
			return true
	return false


static func nudge_text() -> String:
	## "" unless a download is slow and a faster line exists. The price is
	## the game's (PcApi.net_price), for the next line.
	var lv: Array = PcApi.net_levels()
	var n := PcApi.net_level()
	if n + 1 >= lv.size() or not slow_download():
		return ""
	var nx := String(lv[n + 1]["name"])
	var price := Game.money_short(PcApi.net_price())
	if PcApi.installed("speed"):
		return "Slow download? %s is %s in Speed Test." % [nx, price]
	return "Slow download? Get Speed Test, then %s for %s." % [nx, price]


func _process(_d: float) -> void:
	## While something installs, its bar moves every frame.
	if not is_visible_in_tree():
		return
	for id in _rows:
		if _was.get(id, "") == "busy":
			var busy := PcApi.installing(id)
			if busy < 0.0 or PcApi.installed(id):
				refresh_app()
				return
			(_rows[id]["bar"] as PcTransfer).set_progress(busy, PcApi.install_left(id))
