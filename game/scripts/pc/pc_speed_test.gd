class_name PcSpeedTest
extends AppWindow
## Speed Test: a dial whose needle swings up to your internet speed while the
## number counts up, the level's name, and the next level with its price.
## The dial is on a log scale (dial-up to gigabit). It runs once when the
## app opens; Run test runs it again. With Less motion the needle is simply
## there.

var dial: Dial
var level_l: Label
var run_b: Button
var next_l: Label
var buy_b: Button
var cols: BoxContainer   # a phone or tablet: the dial beside the rest on a low, wide window


func _init() -> void:
	super()
	pref_size = Vector2(400, 480)


func build_app() -> void:
	var side: VBoxContainer = content
	if not Kit.desktop:
		# A low, wide window (a phone on its side): the dial on the left at its
		# full size, the level, Run test and the next level on the right.
		# Otherwise one column, as it always was.
		cols = BoxContainer.new()
		cols.name = "SpeedCols"
		cols.vertical = true
		cols.add_theme_constant_override("separation", 12)
		content.add_child(cols)
		side = VBoxContainer.new()
		side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		side.add_theme_constant_override("separation", 12)
	dial = Dial.new()
	(cols if cols != null else content).add_child(dial)
	if cols != null:
		cols.add_child(side)
		resized.connect(_arrange)
	level_l = UI.label("", Kit.fs_figure(), UI.TEXT)
	level_l.add_theme_font_override("font", UI.DISPLAY)
	level_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	side.add_child(level_l)
	run_b = UI.secondary_btn("Run test")
	run_b.name = "RunTest"
	run_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	run_b.custom_minimum_size.x = 160
	run_b.pressed.connect(func():
		Kit.tick()
		run())
	side.add_child(run_b)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.box(UI.RAISED, 6 if Kit.desktop else 10, 14, 12))
	side.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	next_l = AppWindow.line("", UI.TEXT)
	next_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(next_l)
	buy_b = PriceChip.make("")
	buy_b.name = "Upgrade"
	buy_b.custom_minimum_size.x = 84.0 if not Kit.desktop else 72.0
	buy_b.pressed.connect(_buy)
	row.add_child(buy_b)
	run.call_deferred()


func _arrange() -> void:
	## Two columns once the window is wide and low (wider than 1.3 times its
	## height); the dial then may take most of the window's height.
	var two := size.x >= 520.0 and size.x > size.y * 1.3
	if cols.vertical != two:
		return
	cols.vertical = not two
	(cols.get_child(1) as Control).size_flags_vertical = Control.SIZE_SHRINK_CENTER if two else Control.SIZE_FILL
	dial.share = 0.85 if two else Dial.SHARE
	dial._fit()


static func mbps_text(v: float) -> String:
	if v < 1.0:
		return "%d kbps" % roundi(v * 1000.0)
	if v < 10.0:
		return "%.1f Mbps" % v
	return "%d Mbps" % roundi(v)


func run() -> void:
	dial.swing_to(PcApi.net_mbps())


func _buy() -> void:
	if not BusinessPage.once(buy_b):
		return   # a fast double tap buys one level (DESIGN.md Motion)
	var why := PcApi.net_block_reason()
	if why == "" and Game.cash < PcApi.net_price():
		why = "Not enough cash"
	if why != "":
		AppWindow.no(buy_b, why)
		return
	if PcApi.buy_net():
		AppWindow.bought()
		refresh_app()
		run()
	else:
		AppWindow.no(buy_b, "Can't buy that now")


func refresh_app() -> void:
	if level_l == null:
		return
	var lv: Array = PcApi.net_levels()
	var n := clampi(PcApi.net_level(), 0, maxi(0, lv.size() - 1))
	level_l.text = String(lv[n]["name"]) if not lv.is_empty() else ""
	if n + 1 >= lv.size():
		next_l.text = "The fastest there is."
		buy_b.visible = false
		return
	var nx: Dictionary = lv[n + 1]
	next_l.text = "Next: %s, %s" % [String(nx["name"]), mbps_text(float(nx["mbps"]))]
	var price := PcApi.net_price()
	var can := Game.cash >= price
	buy_b.visible = true
	buy_b.text = Game.money_short(price) if can else PriceChip.wait_text(Game.money_short(price), price)
	PriceChip.paint(buy_b, PriceChip.state(can))


## The gauge: a 240 degree dial with ticks at 0.01, 0.1, 1, 10, 100 and
## 1,000 Mbps, a needle and the speed in Tanker counting up under it.
class Dial:
	extends Control
	const LO := -2.0    # log10 of the dial's start (10 kbps)
	const HI := 3.0     # and its end (1,000 Mbps)
	const SWEEP := 240.0
	var shown := 0.0     # where the needle is, 0..1
	var target := 0.0
	var mbps := 0.0
	var _from := 0.0
	var _t := 1.0
	const SECS := 1.4
	const SHARE := 0.46   # a phone: the most of the window's height the dial takes
	var share := SHARE

	func _init() -> void:
		name = "Dial"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		custom_minimum_size = Vector2(0, 200)
		resized.connect(_fit)

	func _enter_tree() -> void:
		AppWindow.watch_art(self, _fit)

	func radius() -> float:
		# A phone: the dial takes under half the window, so the next line shows.
		return clampf(minf(size.x * 0.40, (AppWindow.art_cap(self, share) - 24.0) * 0.5), 72.0, 120.0)

	func _fit() -> void:
		var h := radius() * 2.0 + 24.0
		if absf(custom_minimum_size.y - h) > 0.5:
			custom_minimum_size.y = h
		queue_redraw()

	static func pos_of(v: float) -> float:
		return clampf((log(maxf(v, 0.001)) / log(10.0) - LO) / (HI - LO), 0.0, 1.0)

	func swing_to(v: float) -> void:
		mbps = v
		target = pos_of(v)
		_from = 0.0
		_t = 0.0
		if Motion.reduced():
			_t = 1.0
			shown = target
		set_process(true)
		queue_redraw()

	func _process(delta: float) -> void:
		if _t >= 1.0:
			set_process(false)
			return
		_t = minf(1.0, _t + delta / SECS)
		# Quint out with a small settle: the needle overshoots a hair and comes back.
		var e := 1.0 - pow(1.0 - _t, 5.0)
		var wob := sin(_t * PI * 3.0) * 0.03 * (1.0 - _t)
		shown = lerpf(_from, target, e) + wob
		queue_redraw()

	func reading() -> float:
		## The number shown: it counts with the needle.
		if target <= 0.0:
			return 0.0
		return pow(10.0, LO + clampf(shown, 0.0, 1.0) * (HI - LO)) if _t < 1.0 else mbps

	func _mark(f: Font, fs: int, at: Vector2, t: String, rim: bool) -> void:
		## A dial number centred on `at`; `rim` rings it in the dish's colour.
		var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var p := at + Vector2(-tw * 0.5, fs * 0.35)
		if rim:
			draw_string_outline(f, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, UI.BG)
		draw_string(f, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.SUB)


	func _draw() -> void:
		var rad := radius()
		var c := Vector2(size.x * 0.5, rad + 12.0)
		var a0 := deg_to_rad(90.0 + (360.0 - SWEEP) * 0.5)
		var sweep := deg_to_rad(SWEEP)
		# The face: a bevelled ring, a dark dish.
		draw_circle(c, rad + 6.0, PcLook.LO)
		draw_circle(c, rad + 4.0, PcLook.FACE)
		draw_circle(c, rad, UI.BG)
		draw_arc(c, rad - 8.0, a0, a0 + sweep, 64, UI.TRACK, 6.0, true)
		draw_arc(c, rad - 8.0, a0, a0 + sweep * clampf(shown, 0.0, 1.0), 64, UI.TEXT, 6.0, true)
		var f: Font = UI.REG
		var fs := UI.FS_CAPTION if not Kit.desktop else Kit.fs_caption()
		var marks := [[0.01, "0"], [0.1, "0.1"], [1.0, "1"], [10.0, "10"], [100.0, "100"], [1000.0, "1K"]]
		for m in marks:
			var a: float = a0 + sweep * pos_of(float(m[0]))
			var dir := Vector2(cos(a), sin(a))
			if not Kit.desktop and rad < 108.0 and String(m[1]) in ["0", "1K"]:
				continue   # a small dial: the speed sits where its two ends are
			draw_line(c + dir * (rad - 18.0), c + dir * (rad - 26.0), UI.SUB, 2.0, true)
			if not Kit.desktop:
				_mark(f, fs, c + dir * (rad - 40.0), String(m[1]), false)
		# The needle.
		var na := a0 + sweep * clampf(shown, -0.02, 1.02)
		var nd := Vector2(cos(na), sin(na))
		draw_line(c - nd * 10.0, c + nd * (rad - 14.0), UI.TEXT, 3.0, true)
		if Kit.desktop:
			# On a computer the numbers sit over the needle, ringed in the
			# dish's colour, so the one it points at still reads ("10").
			for m in marks:
				var a: float = a0 + sweep * pos_of(float(m[0]))
				_mark(f, fs, c + Vector2(cos(a), sin(a)) * (rad - 40.0), String(m[1]), true)
		draw_circle(c, 7.0, PcLook.FACE)
		draw_circle(c, 3.0, UI.INK)
		# The speed, counting with the needle.
		var big: Font = UI.DISPLAY
		var bfs := UI.FS_FIGURE if not Kit.desktop else Kit.fs_figure()
		var txt := PcSpeedTest.mbps_text(reading())
		var bw := big.get_string_size(txt.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, bfs).x
		draw_string(big, Vector2(c.x - bw * 0.5, c.y + rad * 0.55), txt.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, bfs, UI.TEXT)
