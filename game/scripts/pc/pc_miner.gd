class_name PcMiner
extends AppWindow
## Crypto Miner: the mining room. Graphics cards stand on shelves, each with
## a glowing strip and two fans (faster when the PC runs hot); a block
## is found now and then, and a small "+0.002 BTC" rises off a card with it.
## Under it the coin they dig (a list to change it), what you really get an
## hour and the heat, Auto-sell, why mining can't grow (the cap, the heat, no
## cards yet) and what the next card costs. Details (1.13) holds the hash
## rate, the power taken off and the Bitcoin halving.
## Cards and other parts are bought in My Computer ("Upgrade parts").
## The blocks are only a picture of the rate (Game.mine_per_hour): they pay
## nothing themselves.

var room: Room
var coin_box: Control
var coin_title: Label
var coin_sub: Label
var change_b: Button
var figs := {}            # "hash", "power", "net", "heat" -> value Label
static var blocks := 0    # blocks shown this session (a picture: nothing is paid per block)
var blocks_l: Label
var more: VBoxContainer   # under Details
var more_b: Button
var _open := false
var autosell: Switch
var autosell_sub: Label
var why_l: Label
var halve_l: Label        # 1.7 step 3: the Bitcoin halving countdown
var parts_b: Button
var payback_l: Label      # "Next card pays back in 5h": the best early buy, said out loud
var cols: BoxContainer    # a phone or tablet: the rig and coin beside the numbers when the window is wide
var _coin_sym := ""
const BLOCK_S := 6.0
const TWO_COLS_AT := 600.0   # a phone or tablet window this wide puts the rig beside the numbers      # a block every few seconds while the cards run


func _init() -> void:
	super()
	pref_size = Vector2(520, 640)


func build_app() -> void:
	var left: VBoxContainer = content
	var right: VBoxContainer = content
	if not Kit.desktop:
		# A phone: one column. A wide window (a tablet, a phone on its side):
		# the rig, the coin and its lines on the left, the numbers, Auto-sell
		# and Upgrade parts on the right, so nothing sits stretched or far
		# below, and the window is no taller than that.
		cols = BoxContainer.new()
		cols.name = "MinerCols"
		cols.vertical = true
		cols.add_theme_constant_override("separation", 12)
		content.add_child(cols)
		left = VBoxContainer.new()
		right = VBoxContainer.new()
		for v in [left, right]:
			v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			v.add_theme_constant_override("separation", 12)
			cols.add_child(v)
	room = Room.new()
	room.block_found.connect(_on_block)
	left.add_child(room)
	# The coin: its logo, what it brings an hour, Change.
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 12)
	left.add_child(ch)
	coin_box = Control.new()
	coin_box.custom_minimum_size = Vector2(40, 40)
	coin_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ch.add_child(coin_box)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 0)
	cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ch.add_child(cv)
	coin_title = UI.label("", Kit.fs_body(), UI.TEXT, true)
	coin_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # big text: wraps, never cut
	cv.add_child(coin_title)
	coin_sub = UI.label("", Kit.fs_caption(), UI.sub())
	coin_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cv.add_child(coin_sub)
	change_b = UI.secondary_btn("Change")
	change_b.name = "ChangeCoin"
	change_b.custom_minimum_size = Vector2(96 if not Kit.desktop else 84, 48 if not Kit.desktop else Kit.ctrl_h())
	change_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	change_b.pressed.connect(func():
		Kit.tick()
		pick_coin())
	ch.add_child(change_b)
	# A narrow window (Extra text on a 320 phone): the coin's name would break
	# mid-word ("Avalanch / e"), so Change drops under it.
	var seat := func():
		if not is_instance_valid(left) or left.size.x < 10.0:
			return
		var room_for_name := left.size.x - coin_box.custom_minimum_size.x - 24.0 - change_b.custom_minimum_size.x
		var under := room_for_name < 120.0 and not Kit.desktop
		if (change_b.get_parent() == cv) == under:
			return
		change_b.get_parent().remove_child(change_b)
		if under:
			change_b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			cv.add_child(change_b)
		else:
			ch.add_child(change_b)
	left.resized.connect(func(): Kit.layout_soon(seat))
	# The numbers, two by two (four across on a computer's wide window).
	var grid := GridContainer.new()
	grid.name = "Figures"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	right.add_child(grid)
	for spec in [["net", "You get"], ["heat", "Heat"]]:
		var cell := PanelContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_stylebox_override("panel", UI.box(UI.RAISED, 6 if Kit.desktop else 10, 12, 8))
		grid.add_child(cell)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		cell.add_child(v)
		v.add_child(UI.label(String(spec[1]), Kit.fs_caption(), UI.sub()))
		var val := UI.label("", Kit.fs_body(), UI.TEXT, true)
		val.name = "Fig_" + String(spec[0])
		val.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # a very narrow cell wraps, never cuts
		v.add_child(val)
		figs[spec[0]] = val
	resized.connect(func():
		var two := cols != null and size.x >= TWO_COLS_AT
		if cols != null and cols.vertical == two:
			_arrange(two)
		var w := size.x * (0.5 if two else 1.0)
		grid.columns = 2 if w >= 260.0 else 1)
	# Auto-sell.
	var ar := HBoxContainer.new()
	ar.add_theme_constant_override("separation", 12)
	right.add_child(ar)
	var av := VBoxContainer.new()
	av.add_theme_constant_override("separation", 0)
	av.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	av.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ar.add_child(av)
	av.add_child(UI.label("Auto-sell", Kit.fs_body(), UI.TEXT))
	autosell_sub = AppWindow.line("", UI.sub(), Kit.fs_caption())
	av.add_child(autosell_sub)
	autosell = Switch.new(Game.mine_autosell)
	autosell.name = "AutoSell"
	autosell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	autosell.toggled_on.connect(func(on: bool):
		Game.set_mine_autosell(on)
		Kit.toast(("Mined coins now go straight to %s" % ("the bank" if Game.banking() else "cash")) if on else "Mined coins now go to Coin Wallet"))
	ar.add_child(autosell)
	more_b = VidKit.details_btn("MinerDetails")
	more_b.pressed.connect(func():
		Kit.tick()
		_open = not _open
		refresh_app())
	more = VBoxContainer.new()
	more.name = "MinerMore"
	more.add_theme_constant_override("separation", 6)
	for spec in [["hash", "Hash rate"], ["power", "Power"]]:
		var p := VidKit.pair(String(spec[1]), "")
		more.add_child(p)
		figs[spec[0]] = p.get_node("Value")
	halve_l = AppWindow.line("", UI.sub(), Kit.fs_caption())
	halve_l.name = "Halving"
	blocks_l = AppWindow.line("", UI.sub(), Kit.fs_caption())
	blocks_l.name = "Blocks"
	more.add_child(blocks_l)
	more.add_child(halve_l)
	why_l = AppWindow.line("", UI.sub(), Kit.fs_caption())
	why_l.name = "Why"
	right.add_child(why_l)
	payback_l = AppWindow.line("", UI.TEXT)
	payback_l.name = "Payback"
	right.add_child(payback_l)
	parts_b = UI.secondary_btn("Upgrade parts")
	parts_b.name = "UpgradeParts"
	parts_b.pressed.connect(func():
		Kit.tick()
		_open_parts())
	right.add_child(parts_b)
	right.add_child(more_b)
	right.add_child(more)


func _arrange(two: bool) -> void:
	## One column (a phone): rig, coin, numbers, Auto-sell. Two: Details goes
	## under the coin, so the sides come out about as tall as each other.
	cols.vertical = not two
	hug = two   # two columns end under their content (PcAppPage), not in a tall empty card
	var left := cols.get_child(0) as VBoxContainer
	var right := cols.get_child(1) as VBoxContainer
	for l in [more_b, more]:
		l.get_parent().remove_child(l)
		(left if two else right).add_child(l)


func _open_parts() -> void:
	## My Computer, where cards, the processor, cooling and power are bought.
	if shell != null and is_instance_valid(shell):
		(shell as PcShell).open_app("computer")
	else:
		push_page.emit(PcAppPage.new("computer"))


static func hash_text(h: float) -> String:
	## "840 MH/s", "12.4 GH/s", "3.1 TH/s".
	var units := ["MH/s", "GH/s", "TH/s", "PH/s"]
	var i := 0
	while h >= 1000.0 and i < units.size() - 1:
		h /= 1000.0
		i += 1
	if h >= 100.0 or h == 0.0:
		return "%d %s" % [int(round(h)), units[i]]
	return "%.1f %s" % [h, units[i]]


static func coin_text(q: float) -> String:
	## A small amount of coin that still reads: 0.0021, 0.18, 4.25, 1,240.
	if q >= 1.0:
		return InvestPage.qty_short(q)
	if q <= 0.0:
		return "0"
	var d := clampi(int(ceil(-log(q) / log(10.0))) + 1, 2, 8)
	return String.num(q, d)


func target() -> String:
	return Game.mine_target if Game.mine_target != "" else Game._first_coin_owned()


func refresh_app() -> void:
	if coin_title == null:
		return
	var sym := target()
	if sym != _coin_sym:
		_coin_sym = sym
		for c in coin_box.get_children():
			c.queue_free()
		coin_box.add_child(AssetTile.new(sym))
	var c := Data.coin(sym)
	var n := Game.rigs_total()
	var rate := ("%s %s%s" % [coin_text(Game.mine_per_hour(sym)), sym, UI.per_h_unit()]) if Game.mining_on() else "Not mining yet"
	if Kit.desktop:
		coin_title.text = "Mining " + String(c[1])
		coin_sub.text = rate
	else:
		# A phone: the coin's name alone on its line (the rig says ON), its rate under it.
		coin_title.text = String(c[1])
		coin_sub.text = rate
	(figs["hash"] as Label).text = hash_text(Game.mine_hashrate())
	# At the cap the output is the cap whatever the power would cost: nothing is taken, so the line says so.
	(figs["power"] as Label).text = ("none at the cap" if Kit.desktop else "None") if Game.mining_capped() and Game.mine_power_cost_h() >= 0.01 else (("−" + UI.per_h(Game.mine_power_cost_h())) if Game.mine_power_cost_h() >= 0.01 else UI.per_h(0.0))
	(figs["net"] as Label).text = UI.per_h(Game.mine_net_h())
	(figs["heat"] as Label).text = "%d%%%s" % [int(round(Game.pc_heat() * 100.0)), " · hot" if Game.pc_hot() else ""]
	(figs["heat"] as Label).add_theme_color_override("font_color", UI.WARN if Game.pc_hot() else UI.TEXT)
	more.visible = _open
	more_b.text = "Less" if _open else "Details"
	blocks_l.text = "Blocks found this session: %s" % Game.group(blocks)
	blocks_l.visible = Game.mining_on()
	halve_l.text = halving_text()
	autosell_sub.text = autosell_text(Data.SELL_SPREAD * 100.0)
	if autosell.button_pressed != Game.mine_autosell:
		autosell.set_on(Game.mine_autosell)
	why_l.text = "\n".join([Game.plan_note("mine"), why_text()].filter(func(t): return t != ""))
	why_l.visible = why_l.text != ""
	payback_l.text = payback_text()
	payback_l.visible = payback_l.text != ""
	room.cards = n
	room.heat = Game.pc_heat()
	room.on = Game.mining_on()
	room.queue_redraw()


static func halving_text() -> String:
	## "Bitcoin halving in 9d 4h · Bitcoin mining pays ×1.12 now": counted on
	## play and paid time away, so the clock can't bring it closer.
	var f := "Bitcoin halving in %s · Bitcoin mining pays ×%s now" if Kit.desktop else "Bitcoin halving in %s · pays ×%s"   # a phone: one line
	return f % [UI.dur(Game.halving_left_s()), str(snappedf(Game.btc_mine_mult(), 0.01))]


static func cap_text() -> String:
	## The cap as the game pays it: a share of company income, but never
	## under Data.MINE_CAP_FLOOR an hour (early on the floor is the cap).
	var pct := int(round(Game.mine_cap() * 100.0))
	var cap := Game._mine_cap_value()
	if cap <= Data.MINE_CAP_FLOOR + 0.005:
		return "At the cap: %s. Rises with company income (%d%%)." % [UI.per_h(cap), pct]
	if not Kit.desktop:
		return "Capped at %s (%d%% of income)." % [UI.per_h(cap), pct]   # a phone: shorter
	return "At the cap: %s (%d%% of company income)." % [UI.per_h(cap), pct]


static func payback_text() -> String:
	## "Next card £X · pays back in 5h" from Game.miner_payback_h ("" when it
	## would add nothing: the cap is reached, all bought, or no PC).
	var h := Game.miner_payback_h()
	if h > 24.0 * 365.0 or not Game.pc_owned():   # all but at the cap: the crumb it adds gave a payback of -9223372036854775808s
		return ""
	return "Next card %s · pays back in %s" % [Game.money_short(Game.rig_price()), UI.dur(h * 3600.0)]


static func why_text() -> String:
	## Why mining doesn't grow now, in a line ("" when nothing holds it back).
	if Game.rigs_total() <= 0:
		return "No graphics cards. Buy one in My Computer."
	if Game.pc_hot():
		return "Too hot. Better cooling first."
	if Game.mining_capped():
		var why := cap_text()
		if Game.miner_up_level("cool") < Game.miner_up_max("cool"):
			var need := Game.miner_up_need("cool")
			if Game.rigs_total() < need:
				var cf := " Better cooling lifts it, from %d cards (you have %d)." if Kit.desktop else " Better cooling from %d cards (%d now)."
				why += cf % [need, Game.rigs_total()]
			else:
				why += " Better cooling lifts it."
		return why
	var room_n := Game.cards_room(Game.miner_up_level("cool"))
	if Game.rigs_total() >= room_n and Game.rigs_total() < Data.RIG_MAX:
		return "Case full at %d cards. Better cooling makes room." % room_n
	return ""


func _on_block() -> void:
	## A block found: its share of coin rises off a card (a picture: nothing is paid per block).
	if not Game.mining_on():
		return
	blocks += 1
	var sym := target()
	var q := Game.mine_per_hour(sym) * BLOCK_S / 3600.0
	room.float_text("+%s %s" % [coin_text(q), sym])
	if blocks_l != null:
		blocks_l.text = "Blocks found this session: %s" % Game.group(blocks)


static func pick_coin() -> void:
	## A plain list of coins, each with its logo; the one being mined is
	## first, with a tick. Tap a row and every card switches to it.
	var cur := Game.mine_target if Game.mine_target != "" else Game._first_coin_owned()
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 0)
	var picked := [false]   # one pick: a fast second tap on the closing list does nothing
	var coins: Array = Data.COINS.filter(func(c): return String(c[0]) == cur)
	coins.append_array(Data.COINS.filter(func(c): return String(c[0]) != cur))
	for c in coins:
		var sym := String(c[0])
		var r := Row.new("", "", false)
		r.set_lead(AssetTile.new(sym, 36.0))
		var mm := Game.coin_mine_mult(sym)   # 1.7: mining news and the Bitcoin halving
		r.set_texts(String(c[1]), sym if absf(mm - 1.0) < 0.005 else "%s · mining ×%s" % [sym, str(snappedf(mm, 0.01))])
		r.set_bold(sym == cur)
		if sym == cur:
			var tick := Mark.new(20.0, UI.TEXT)   # the same bare tick as every drop-down list
			tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			r.value_l.get_parent().add_child(tick)
		r.pressed.connect(func():
			if picked[0]:
				return
			picked[0] = true
			Kit.tick()
			Kit.close_top()
			if sym == cur:
				return
			if Game.set_mine_target(sym):
				Kit.haptic("selection")
				Kit.toast("Now mining " + String(c[1]), true)
				Game.flush_changes())
		list.add_child(r)
	Kit.sheet("Mine which coin?", "Same pay, unless news or the halving changes one.", [{"text": "Close", "style": "plain"}], true, list)


## The mining room: shelves of graphics cards, drawn in code (tokens only, no
## red). Each card lies on its shelf with a glowing strip and two fans; fans
## turn faster as the PC heats up. As many cards a shelf as the width allows
## (5 on a phone, 10 on a wide window); a shelf more than the cards fill, so
## the next card's place shows. A block is "found" every BLOCK_S seconds
## while it mines, and its coin rises off a card as a small line of text.
## Still with Less motion (no fans turning, no rising text); no redraws
## while hidden.
class Room:
	extends Control
	signal block_found
	const CARD_W := 58.0     # a card's room on a shelf (the card is a little narrower)
	const SHELF_H := 40.0
	const TOP := 24.0
	const PAD := 14.0
	var cards := 0
	var heat := 0.1
	var on := false
	var _t := 0.0
	var _acc := 0.0
	var _block := 0.0
	var _floats: Array = []   # [text, life]

	func _init() -> void:
		name = "MiningRoom"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true
		custom_minimum_size = Vector2(0, TOP + SHELF_H * 2.0 + 12.0)
		resized.connect(queue_redraw)

	func per_shelf() -> int:
		return clampi(int(floor((size.x - PAD * 2.0) / CARD_W)), 5, 10)

	func shelves() -> int:
		## The shelves in use plus room for the next card (at least 2).
		var n := per_shelf()
		return clampi(int(ceil(float(mini(cards + 1, Data.RIG_MAX)) / n)), 2, int(ceil(float(Data.RIG_MAX) / n)))

	func _process(delta: float) -> void:
		var h := TOP + SHELF_H * shelves() + 12.0
		if custom_minimum_size.y != h:
			custom_minimum_size.y = h
		if not is_visible_in_tree():
			return
		if on:
			_block += delta
			if _block >= PcMiner.BLOCK_S:
				_block = 0.0
				block_found.emit()
		if Game.reduce_motion or not on:
			if not _floats.is_empty():
				_floats.clear()
				queue_redraw()
			return
		_t += delta * (1.0 + 2.5 * clampf((heat - 0.1) / 0.8, 0.0, 1.0))   # hotter, faster fans
		var i := _floats.size() - 1
		while i >= 0:
			var f: Array = _floats[i]
			f[1] = float(f[1]) - delta * 0.45
			if float(f[1]) <= 0.0:
				_floats.remove_at(i)
			i -= 1
		_acc += delta
		if _acc >= Kit.redraw_step(1.0 / 24.0):
			_acc = 0.0
			queue_redraw()

	func float_text(t: String) -> void:
		if Game.reduce_motion or cards <= 0:
			return
		_floats = [[t, 1.0]]   # one at a time, on the title row: never over the cards
		queue_redraw()

	func _card(i: int) -> Rect2:
		var n := per_shelf()
		var cw := (size.x - PAD * 2.0) / float(n)
		var col := i % n
		var row := i / n
		return Rect2(PAD + col * cw + 3.0, TOP + row * SHELF_H + 8.0, cw - 6.0, SHELF_H - 20.0)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if r.size.x < 40.0:
			return
		# The room: a dark back wall with faint upright lines.
		draw_rect(r, UI.BG, true)
		var x := 24.0
		while x < r.size.x:
			draw_line(Vector2(x, 0), Vector2(x, r.size.y), Color(UI.HAZE, 0.5), 1.0)
			x += 24.0
		var cap := Kit.fs_caption()
		draw_string(UI.SEMI, Vector2(PAD, 16), "MINING RIG", HORIZONTAL_ALIGNMENT_LEFT, -1, cap, Color(UI.SUB, 0.85))
		var lit := "ON" if on else ("IDLE" if cards > 0 else "EMPTY")
		var lw := UI.SEMI.get_string_size(lit, HORIZONTAL_ALIGNMENT_LEFT, -1, cap).x
		draw_string(UI.SEMI, Vector2(r.size.x - PAD - lw, 16), lit, HORIZONTAL_ALIGNMENT_LEFT, -1, cap, UI.TEXT if on else UI.DIM)
		if on:
			draw_circle(Vector2(r.size.x - PAD - lw - 8.0, 11.5), 3.0, UI.UP)
		var glow := (0.6 + 0.25 * sin(_t * 2.0)) if on and not Game.reduce_motion else (0.6 if on else 0.0)
		for s in shelves():
			# The shelf under its row, with two brackets.
			var y := TOP + (s + 1) * SHELF_H - 10.0
			draw_rect(Rect2(8.0, y, r.size.x - 16.0, 3.0), UI.RAISED, true)
			draw_rect(Rect2(8.0, y + 3.0, r.size.x - 16.0, 1.0), Color(UI.INK, 0.8), true)
			for bx in [16.0, r.size.x - 20.0]:
				draw_rect(Rect2(bx, y + 3.0, 4.0, 5.0), UI.DIM, true)
		for i in per_shelf() * shelves():
			var c := _card(i)
			if i >= cards:
				if i < Data.RIG_MAX:
					draw_rect(c, Color(UI.TRACK, 0.8), false, 1.0)   # a free slot
				continue
			if glow > 0.0:
				draw_rect(c.grow(2.0), Color(UI.HAZE, glow), true)   # a soft glow while it works
			draw_rect(c, UI.RAISED, true)
			draw_rect(Rect2(c.position, Vector2(c.size.x, 1.0)), Color(UI.TEXT, 0.25), true)
			draw_rect(Rect2(c.position.x, c.end.y - 1.0, c.size.x, 1.0), Color(UI.INK, 0.9), true)
			# The light strip along the top edge.
			draw_rect(Rect2(c.position.x + 3.0, c.position.y + 2.0, c.size.x - 6.0, 2.0), Color(UI.TEXT, 0.25 + 0.55 * glow) if on else UI.DIM, true)
			# Two fans side by side.
			var fr := minf(c.size.x * 0.21, (c.size.y - 6.0) * 0.5)
			for k in 2:
				var fc := Vector2(c.position.x + c.size.x * (0.28 + 0.44 * k), c.position.y + 4.0 + (c.size.y - 4.0) * 0.5)
				draw_circle(fc, fr + 1.0, UI.INK)
				for b in 3:
					var a := (_t * 10.0 if on else 0.0) + TAU * float(b) / 3.0 + float(i) * 0.7 + k
					draw_line(fc + Vector2(cos(a), sin(a)) * fr * 0.25, fc + Vector2(cos(a + 0.5), sin(a + 0.5)) * fr, UI.SUB, maxf(1.5, fr * 0.4), true)
				draw_circle(fc, maxf(1.2, fr * 0.22), UI.TEXT)
			# A tiny power light.
			draw_circle(Vector2(c.end.x - 3.5, c.end.y - 3.5), 1.4, UI.UP if on else UI.DIM)
		# Coins found, fading, beside ON.
		for f in _floats:
			var t2 := String(f[0])
			var tw := UI.SEMI.get_string_size(t2, HORIZONTAL_ALIGNMENT_LEFT, -1, cap).x
			var px := r.size.x - PAD - lw - 22.0 - tw
			if px < PAD + UI.SEMI.get_string_size("MINING RIG", HORIZONTAL_ALIGNMENT_LEFT, -1, cap).x + 8.0:
				continue   # no room beside the title: left out
			draw_string(UI.SEMI, Vector2(px, 16), t2, HORIZONTAL_ALIGNMENT_LEFT, -1, cap, Color(UI.GOLD, clampf(float(f[1]), 0.0, 1.0)))


static func autosell_text(fee_pct: float) -> String:
	## Where Auto-sell's money goes now: the bank while Auto deposit takes
	## earnings (Game.banking()), else cash; or the wallet when it is off.
	if not Game.mine_autosell:
		return "Coins go to Coin Wallet"
	return "Coins are sold into %s, less a %s%% fee" % ["the bank" if Game.banking() else "cash", String.num(fee_pct, 1).trim_suffix(".0")]
