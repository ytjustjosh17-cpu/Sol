class_name PcEarnCard
extends PanelContainer
## Earn's PC card (1.7). Before you own a PC: "Buy a PC", what it is for and
## a price chip that buys it (and turns it on, My PC). After: "My PC", how
## many apps and what is downloading, and Open. A phone shows it only until
## the PC is bought (a My PC glyph at the top then opens it, so the tower
## keeps its room); a computer keeps it in Earn's column of panels.
## Once after the 1.7 update, an old save that had miners sees "Your old
## miners were refunded: £X" here (Got it clears it: Game.pc_refund_seen()).

var pic: PcIcons.View
var title_l: Label
var sub_l: Label
var chip: Button
var _owned := -1
var _row: HBoxContainer
var _words: VBoxContainer


func _init() -> void:
	name = "PcCard"
	mouse_filter = Control.MOUSE_FILTER_PASS
	var sb := UI.box(UI.PANEL, Kit.radius() if Kit.desktop else 16, 16, 12)
	if Kit.desktop:
		sb.set_border_width_all(1)
		sb.border_color = UI.DESK_EDGE
	add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	add_child(h)
	_row = h
	pic = PcIcons.View.new("computer", 36.0 if Kit.desktop else 40.0)
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(pic)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(v)
	_words = v
	title_l = UI.label("", Kit.fs_section() if Kit.desktop else UI.FS_SECONDARY, UI.TEXT, true)
	title_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # a narrow card wraps, never pushes Got it out
	v.add_child(title_l)
	sub_l = UI.label("", Kit.fs_caption(), UI.sub())
	sub_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(sub_l)
	chip = PriceChip.make("")
	chip.name = "PcChip"
	chip.custom_minimum_size.x = 96.0 if not Kit.desktop else 84.0
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.pressed.connect(_on_chip)
	h.add_child(chip)


func _ready() -> void:
	refresh()


func height_for(w: float) -> float:
	## The card's height at this width, worked out from its words (Earn
	## places it by hand, outside a container, before the wrap has settled).
	var tw := maxf(40.0, w - 32.0 - pic.custom_minimum_size.x - chip.custom_minimum_size.x - 24.0)
	var f: Font = sub_l.get_theme_font("font")
	var fs: int = sub_l.get_theme_font_size("font_size")
	var sub_h := f.get_multiline_string_size(sub_l.text, HORIZONTAL_ALIGNMENT_LEFT, tw, fs).y
	var tf: Font = title_l.get_theme_font("font")
	var title_h := tf.get_multiline_string_size(title_l.text, HORIZONTAL_ALIGNMENT_LEFT, tw, title_l.get_theme_font_size("font_size")).y
	var text_h := title_h + sub_h + 2.0
	return ceilf(maxf(text_h, maxf(pic.custom_minimum_size.y, chip.custom_minimum_size.y)) + 24.0)


func _on_chip() -> void:
	if not BusinessPage.once(self):
		return   # a fast double tap buys (or opens) once
	if Game.pc_refund() > 0.0:
		Kit.tick()
		Game.pc_refund_seen()
		Game.flush_changes()
		refresh()
		return
	if Game.pc_owned():
		Kit.tick()
		PcRoute.open(self, "")
		return
	if not Game.can_buy_pc():
		Motion.shake(chip)
		Kit.toast("Need %s more" % Game.money_short(Game.pc_price() - Game.cash))
		return
	if Game.buy_pc():
		Kit.haptic("success")   # AppWindow.bought(), not named: the PC compiles when first opened
		Kit.drop_stale_toasts()
		Game.flush_changes()
		PcRoute.open(self, "")   # turn it on


static func installing_text() -> String:
	## "Installing Stocks 40%", or "" when nothing downloads.
	for a in Data.PC_APPS:
		var id := String(a["id"])
		var p := Game.app_installing(id)
		if p >= 0.0:
			return "Installing %s %d%%" % [String(a["name"]), int(p * 100.0)]
	return ""


static func apps_count() -> int:
	var n := 0
	for a in Data.PC_APPS:
		if not bool(a["builtin"]) and Game.app_installed(String(a["id"])):
			n += 1
	return n


func refresh() -> void:
	if title_l == null:
		return
	var own := Game.pc_owned()
	var refund := Game.pc_refund()
	if refund > 0.0:
		title_l.text = "Your old miners were refunded: %s" % Game.money_short(refund)
		sub_l.text = "Mining is in Crypto Miner now"
		chip.text = "Got it"
		PriceChip.paint(chip, PriceChip.READY)
	elif own:
		title_l.text = "My PC"
		var busy := installing_text()
		var n := apps_count()
		sub_l.text = busy if busy != "" else "%s · %d app%s" % [Data.OS_NAME, n, "" if n == 1 else "s"]
		chip.text = "Open"
		PriceChip.paint(chip, PriceChip.READY)
	else:
		var p := Game.pc_price()
		var can := Game.cash >= p
		title_l.text = "Buy a PC"
		sub_l.text = "Shares, crypto, mining, videos" if not Kit.desktop else "Shares, crypto, mining and videos"   # a phone: one line
		chip.text = Game.money_short(p) if can else PriceChip.wait_text(Game.money_short(p), p)
		PriceChip.paint(chip, PriceChip.state(can))
	var st := 2 if refund > 0.0 else int(own)
	if st != _owned:
		_owned = st
		update_minimum_size()
