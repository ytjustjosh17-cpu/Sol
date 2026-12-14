class_name PcLandfall
extends AppWindow
## Landfall (1.11, docs/PLAN_1.11.md): a short land-grab against computer
## rivals on a generated island. Three screens in one window:
##   Home: the difficulty (Easy, Normal, Hard, each with its 1st-place pay),
##   today's first-win bonus and full-pay matches, the x2 boost, wins, Play.
##   A match: a slim bar (time left, troops / cap and growth, land, pause),
##   the map (LfView), a status line, and the send share (25, 50, 75%) and
##   Truce at the foot. Tap land next to yours to send troops at it.
##   The end: a card over the map with the place and what it paid.
## The rules are LfSim's, the pay and the boost Game's (Game.lf_*); every
## number shown is read from them. The sim runs in _process only while the
## window shows and isn't paused (a minimised or covered window is paused,
## and losing focus or going away pauses the match until Play is tapped).
## Leaving mid-match (Back, closing the window) counts as played with no pay:
## Game.lf_abandon(), once, when the window goes (and when a window opens, for
## a match the app closed under). The first Easy match shows
## four short tips over the map, one at a time; nothing else pops up.

const DIFFS := ["easy", "normal", "hard"]
const DIFF_NAMES := ["Easy", "Normal", "Hard"]
const TIPS := [
	"You're red. Take the island.",
	"Pick how many troops to send: 25, 50 or 75%.",
	"Tap open land or a rival next to yours to attack.",
	"Troops grow fastest about half full: let them build, then send. Hold %d%% of the land to win.",
]
const HUD_S := 0.25          # the bar, names and troops: 4 times a second at most
const CARD_W := 360.0        # the end card's widest
const HOME_W := 520.0        # the home column's widest (a big computer window centres it)
const LOW_FILL := 0.25        # under this share of the cap the status line says growth is slow
const HOLD_MS := 400         # after the screen changes under the finger, its new buttons wait this long

var diff := "easy"
var sim: LfSim = null
var match_diff := ""
var phase := "home"          # "home", "play" or "end"
var send_i := 1              # LfSim.SENDS index (50%)
var truce_mode := false
var tip_i := -1              # the tip showing, -1 none
var finished := false        # lf_finish was called for this match
var paid := {}               # what lf_finish returned
var status := ""

# Home.
var home_scroll: ScrollContainer
var home_m: MarginContainer
var diff_seg: Segmented
var pay_ls: Array = []
var pay_l: HBoxContainer
var bonus_l: HBoxContainer
var full_l: HBoxContainer
var boost_title: Label
var boost_l: Label
var boost_b: Button
var stats_l: Label
var foot: PanelContainer
var play_b: Button

# A match.
var match_box: VBoxContainer
var time_l: Label
var troops_l: Label
var growth_l: Label
var land_l: Label
var pause_b: Glyph
var stage: Control
var view: LfView
var status_l: Label
var send_seg: Segmented
var truce_b: Button
var tip_panel: PanelContainer
var tip_l: Label
var tip_n: Label
var paused_l: Label
var leave_box: PanelContainer   # Back mid-match: "Leave match?" with Leave and Keep playing
var _leaving := false
var card: PanelContainer
var place_l: Label
var reason_l: Label
var won_l: Label
var bonus_won_l: Label
var boost_won_l: Label
var again_b: Button
var home_b: Button

var _hud_acc := 0.0
var _shown_ms := -100000     # when the screen last changed (Play, the end card)
var _home_acc := 0.0


func _init() -> void:
	super()
	scrolls = false
	pref_size = Vector2(760, 680) if Kit.desktop else Vector2(440, 720)


# ---- small helpers -----------------------------------------------------------------

static func short(v: float) -> String:
	## Troops: 840, 4.2K, 12K, 1.3M.
	var a := maxf(0.0, v)
	if a >= 1.0e6:
		return "%.1fM" % (a / 1.0e6)
	if a >= 1.0e4:
		return "%dK" % int(a / 1000.0)
	if a >= 1000.0:
		return "%.1fK" % (a / 1000.0)
	return "%d" % int(a)


static func rate(v: float) -> String:
	## Troops a second: 0.8, 2.4, then as short() from 10 (a slow start never reads +0).
	return "%.1f" % maxf(0.0, v) if v < 9.95 else short(v)


static func clock(s: float) -> String:
	var t := int(ceil(maxf(0.0, s)))
	return "%d:%02d" % [t / 60, t % 60]


static func ordinal(n: int) -> String:
	if n % 100 in [11, 12, 13]:
		return "%dth" % n
	match n % 10:
		1:
			return "%dst" % n
		2:
			return "%dnd" % n
		3:
			return "%drd" % n
	return "%dth" % n


static func boost_words() -> String:
	## "x2 for 10 min", from Data.
	var m := Data.LF_BOOST_MULT
	var ms := ("x%d" % int(m)) if is_equal_approx(m, round(m)) else ("x%.1f" % m)
	return "%s for %d min" % [ms, int(round(float(Data.LF_BOOST_S) / 60.0))]


func player_name(p: int) -> String:
	if sim == null or p <= 0 or p >= sim.players.size():
		return "open land"
	return String((sim.players[p] as Dictionary).get("name", "?"))


func _btn(text: String, primary: bool) -> Button:
	var b := UI.primary_btn(text) if primary else UI.secondary_btn(text)
	b.focus_mode = Control.FOCUS_NONE
	if not Kit.desktop:
		Kit.press_fx(b)
	return b


# ---- building ---------------------------------------------------------------------

func build_app() -> void:
	diff = String(Game.ui.get("lf_diff", "easy"))
	if diff not in DIFFS:
		diff = "easy"
	content.add_theme_constant_override("separation", 0)
	# A match still open in Game with no window running it was cut off (the
	# app closed mid-match without the window going): played, no pay, so
	# Home's pay reads today's real full or late pay again.
	Game.lf_abandon()
	_build_home()
	_build_match()
	Game.desk_away_changed.connect(_on_away)   # a method, so it goes with the window
	_show(phase)


func _build_home() -> void:
	home_scroll = ScrollContainer.new()
	home_scroll.name = "Home"
	home_scroll.scroll_deadzone = 10   # a finger wobbling on a tap is not a scroll
	home_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	home_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if Kit.desktop else ScrollContainer.SCROLL_MODE_SHOW_NEVER
	home_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(home_scroll)
	home_m = MarginContainer.new()
	home_m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	home_scroll.add_child(home_m)
	home_scroll.resized.connect(_fit_home)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12 if not Kit.desktop else 10)
	home_m.add_child(col)
	# The name and what it is.
	var hero := HBoxContainer.new()
	hero.add_theme_constant_override("separation", 12)
	col.add_child(hero)
	var pic := PcIcons.View.new("landfall", 48.0)
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hero.add_child(pic)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 0)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero.add_child(hv)
	hv.add_child(UI.display("LANDFALL", Kit.fs_figure()))
	hv.add_child(AppWindow.line("Grow your troops, push your borders, hold %d%% of the island. %d minutes a match." % [int(round(LfSim.WIN_SHARE * 100.0)), int(round(LfSim.MATCH_S / 60.0))], UI.sub(), Kit.fs_caption()))
	# Difficulty, each with its 1st-place pay under it.
	col.add_child(VidKit.caption("Difficulty"))
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 4)
	col.add_child(dv)
	diff_seg = Segmented.new(DIFF_NAMES)
	diff_seg.name = "Difficulty"
	diff_seg.select(DIFFS.find(diff))
	diff_seg.changed.connect(func(i: int):
		Kit.tick()
		diff = String(DIFFS[i])
		Game.ui["lf_diff"] = diff
		refresh_app())
	dv.add_child(diff_seg)
	var pays := HBoxContainer.new()
	pays.add_theme_constant_override("separation", 2)
	dv.add_child(pays)
	for i in DIFFS.size():
		var l := UI.label("", Kit.fs_caption(), UI.sub())
		l.name = "Pay_" + String(DIFFS[i])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		pays.add_child(l)
		pay_ls.append(l)
	# Today, for the chosen difficulty.
	var tc := VidKit.card()
	col.add_child(VidKit.wrap(tc))
	pay_l = VidKit.pair("1st place pays", "")
	pay_l.name = "FirstPays"
	tc.add_child(pay_l)
	bonus_l = VidKit.pair("First win today", "")
	bonus_l.name = "Bonus"
	tc.add_child(bonus_l)
	full_l = VidKit.pair("Full pay", "")
	full_l.name = "FullLeft"
	tc.add_child(full_l)
	# The x2 boost.
	var bc := VidKit.card()
	col.add_child(VidKit.wrap(bc))
	boost_title = UI.label("", Kit.fs_body(), UI.TEXT, true)
	bc.add_child(boost_title)
	boost_l = AppWindow.line("", UI.sub(), Kit.fs_caption())
	boost_l.name = "BoostLine"
	bc.add_child(boost_l)
	boost_b = _btn("Start " + boost_words(), false)
	boost_b.name = "BoostStart"
	boost_b.pressed.connect(_on_boost)
	bc.add_child(boost_b)
	# Wins.
	col.add_child(VidKit.caption("Wins"))
	stats_l = AppWindow.line("", UI.TEXT, Kit.fs_secondary())
	stats_l.name = "Stats"
	col.add_child(stats_l)
	# Play, always in view at the foot.
	foot = PanelContainer.new()
	foot.name = "PlayBar"
	var sb := UI.box(PcLook.WELL, 0, AppWindow.pad(), 10)
	sb.border_width_top = 1
	sb.border_color = UI.DIM
	foot.add_theme_stylebox_override("panel", sb)
	content.add_child(foot)
	play_b = _btn("Play", true)
	play_b.name = "Play"
	play_b.pressed.connect(_on_play)
	foot.add_child(play_b)


func _fit_home() -> void:
	## A wide window centres the column (at most HOME_W across).
	var pad := AppWindow.pad()
	var side := maxi(pad, int((home_scroll.size.x - HOME_W) * 0.5))
	for k in ["margin_left", "margin_right"]:
		home_m.add_theme_constant_override(k, side)
	home_m.add_theme_constant_override("margin_top", pad)
	home_m.add_theme_constant_override("margin_bottom", pad)
	if play_b == null:
		return
	var wide := home_scroll.size.x > HOME_W + pad * 2.0
	play_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if wide else Control.SIZE_FILL
	play_b.custom_minimum_size.x = HOME_W if wide else 0.0


func _build_match() -> void:
	match_box = VBoxContainer.new()
	match_box.name = "Match"
	match_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	match_box.add_theme_constant_override("separation", 0)
	content.add_child(match_box)
	# The slim bar.
	var tm := MarginContainer.new()
	for k in ["margin_left", "margin_right"]:
		tm.add_theme_constant_override(k, AppWindow.pad())
	tm.add_theme_constant_override("margin_top", 4)
	tm.add_theme_constant_override("margin_bottom", 4)
	match_box.add_child(tm)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	tm.add_child(top)
	time_l = UI.label("", Kit.fs_body(), UI.TEXT, true)
	time_l.name = "Time"
	time_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(time_l)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", -2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(tv)
	troops_l = UI.label("", Kit.fs_secondary(), UI.TEXT, true)
	troops_l.name = "Troops"
	troops_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tv.add_child(troops_l)
	growth_l = UI.label("", Kit.fs_caption(), UI.sub())
	growth_l.name = "Growth"
	growth_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tv.add_child(growth_l)
	land_l = UI.label("", Kit.fs_secondary(), UI.TEXT, true)
	land_l.name = "Land"
	land_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	land_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(land_l)
	pause_b = Glyph.new()
	pause_b.name = "Pause"
	pause_b.pressed.connect(_on_pause)
	top.add_child(pause_b)
	# The map and what sits over it.
	stage = Control.new()
	stage.name = "Stage"
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.clip_contents = true
	match_box.add_child(stage)
	view = LfView.new()
	view.name = "Map"
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.tapped.connect(_on_map)
	stage.add_child(view)
	paused_l = UI.label("Paused", Kit.fs_section(), UI.TEXT, true)
	paused_l.name = "PausedLabel"
	paused_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	paused_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	paused_l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	paused_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paused_l.visible = false
	stage.add_child(paused_l)
	_build_leave()
	_build_tip()
	_build_card()
	stage.resized.connect(_fit_overlays)
	# The status line and the foot.
	var sm := MarginContainer.new()
	for k in ["margin_left", "margin_right"]:
		sm.add_theme_constant_override(k, AppWindow.pad())
	sm.add_theme_constant_override("margin_top", 6)
	match_box.add_child(sm)
	status_l = UI.label("", Kit.fs_caption(), UI.sub())
	status_l.name = "Status"
	status_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sm.add_child(status_l)
	var bm := MarginContainer.new()
	for k in ["margin_left", "margin_right"]:
		bm.add_theme_constant_override(k, AppWindow.pad())
	bm.add_theme_constant_override("margin_top", 6)
	bm.add_theme_constant_override("margin_bottom", 10)
	match_box.add_child(bm)
	var bot := HBoxContainer.new()
	bot.add_theme_constant_override("separation", 8)
	bm.add_child(bot)
	var names: Array = []
	for f in LfSim.SENDS:
		names.append("%d%%" % int(round(float(f) * 100.0)))
	send_seg = Segmented.new(names)
	send_seg.name = "Send"
	send_seg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	send_seg.select(send_i)
	send_seg.changed.connect(func(i: int):
		if held():
			send_seg.select(send_i)
			return
		Kit.tick()
		send_i = i
		_say("%d%% of your troops a tap" % int(round(send_frac() * 100.0))))
	bot.add_child(send_seg)
	truce_b = _btn("Truce", false)
	truce_b.name = "Truce"
	truce_b.custom_minimum_size.x = 96 if not Kit.desktop else 84
	truce_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	truce_b.pressed.connect(_on_truce)
	bot.add_child(truce_b)


func _build_leave() -> void:
	## Back mid-match (1.11.1) pauses and asks here, over the map: one line
	## and two buttons, nothing else. Back again leaves.
	leave_box = PanelContainer.new()
	leave_box.name = "LeaveBox"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(UI.INK, 0.94)
	sb.border_color = Color(UI.TEXT, 0.12)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(14 if not Kit.desktop else 8)
	for k in ["left", "right", "top", "bottom"]:
		sb.set("content_margin_" + k, 14)
	leave_box.add_theme_stylebox_override("panel", sb)
	leave_box.visible = false
	leave_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	leave_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	leave_box.grow_vertical = Control.GROW_DIRECTION_BOTH
	stage.add_child(leave_box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	leave_box.add_child(v)
	var l := UI.label("Leave match? You'll lose this match.", Kit.fs_body(), UI.TEXT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 240
	v.add_child(l)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	v.add_child(h)
	var go := _btn("Leave", false)
	go.name = "Leave"
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go.pressed.connect(leave_match)
	h.add_child(go)
	var stay := _btn("Keep playing", true)
	stay.name = "Stay"
	stay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stay.pressed.connect(keep_playing)
	h.add_child(stay)


func back_first() -> bool:
	## Back (or the window's close) mid-match pauses and asks first. Back
	## again, or Leave, leaves: the match counts as played with no pay.
	if _leaving or phase != "play" or sim == null or finished or sim.over():
		return false
	if leave_box != null and leave_box.visible:
		return false
	sim.paused = true
	leave_box.visible = true
	_refresh_hud()
	view.queue_redraw()
	return true


func keep_playing() -> void:
	if leave_box == null or not leave_box.visible:
		return
	Kit.tick()
	leave_box.visible = false
	if sim != null and not sim.over():
		sim.paused = false
	_refresh_hud()
	view.queue_redraw()


func leave_match() -> void:
	Kit.tick()
	_leaving = true
	leave_box.visible = false
	close_requested.emit()


func _build_tip() -> void:
	## A tip over the foot of the map (first Easy match): tap it, or the map, to go on.
	tip_panel = PanelContainer.new()
	tip_panel.name = "Tip"
	tip_panel.add_theme_stylebox_override("panel", UI.box(UI.TEXT, Kit.radius(), 16, 10))
	tip_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	tip_panel.custom_minimum_size.y = 48
	tip_panel.visible = false
	tip_panel.gui_input.connect(func(e: InputEvent):
		var b := e as InputEventMouseButton
		if b != null and b.button_index == MOUSE_BUTTON_LEFT and not b.pressed:
			tip_panel.accept_event()
			if not held():
				next_tip())
	stage.add_child(tip_panel)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 2)
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_panel.add_child(tv)
	tip_l = UI.label("", Kit.fs_secondary(), UI.INK, true)
	tip_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_child(tip_l)
	tip_n = UI.label("", Kit.fs_caption(), UI.INK)
	tip_n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_child(tip_n)


func _build_card() -> void:
	## The end card, centred over the dimmed map.
	card = PanelContainer.new()
	card.name = "Result"
	card.add_theme_stylebox_override("panel", UI.box(UI.PANEL, Kit.radius(), 20, 18))
	card.visible = false
	stage.add_child(card)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 6)
	card.add_child(cv)
	place_l = UI.display("", Kit.fs_title())
	place_l.name = "Place"
	place_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(place_l)
	reason_l = AppWindow.line("", UI.sub(), Kit.fs_caption())
	reason_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(reason_l)
	won_l = UI.label("", Kit.fs_figure(), UI.TEXT, true)
	won_l.name = "Paid"
	won_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(won_l)
	bonus_won_l = AppWindow.line("", UI.TEXT, Kit.fs_secondary())
	bonus_won_l.name = "BonusPaid"
	bonus_won_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(bonus_won_l)
	boost_won_l = AppWindow.line("", UI.TEXT, Kit.fs_secondary())
	boost_won_l.name = "BoostEarned"
	boost_won_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(boost_won_l)
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	cv.add_child(gap)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	cv.add_child(row)
	again_b = _btn("Play again", true)
	again_b.name = "PlayAgain"
	again_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	again_b.pressed.connect(_on_again)
	row.add_child(again_b)
	home_b = _btn("Home", false)
	home_b.name = "HomeBtn"
	home_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	home_b.pressed.connect(func():
		if not held():
			go_home())
	row.add_child(home_b)


func _fit_overlays() -> void:
	if stage == null:
		return
	var s := stage.size
	var m := 12.0
	if tip_panel.visible:
		tip_panel.custom_minimum_size.x = maxf(0.0, minf(s.x - m * 2.0, CARD_W + 80.0))
		tip_panel.reset_size()
		tip_panel.position = Vector2((s.x - tip_panel.size.x) * 0.5, s.y - tip_panel.size.y - m)
	if card.visible:
		card.custom_minimum_size.x = maxf(0.0, minf(s.x - m * 2.0, CARD_W))
		card.reset_size()
		card.position = ((s - card.size) * 0.5).max(Vector2(m, m * 0.5))


func held() -> bool:
	## True just after the screen changed: the second tap of a double tap on
	## Play lands on the send buttons, and a tap meant for the map on the end
	## card. Neither may press what slid under the finger (DESIGN.md Motion).
	return Time.get_ticks_msec() - _shown_ms < HOLD_MS


func _show(p: String) -> void:
	if p != phase:
		_shown_ms = Time.get_ticks_msec()
	phase = p
	var home := p == "home"
	home_scroll.visible = home
	foot.visible = home
	match_box.visible = not home
	pause_b.visible = p == "play"
	send_seg.visible = p == "play"
	truce_b.visible = p == "play"
	status_l.visible = p == "play"
	card.visible = p == "end"
	view.dim = p == "end"
	if home:
		view.set_sim(null)
	_fit_overlays.call_deferred()
	refresh_app()


# ---- home ----------------------------------------------------------------------------

func refresh_app() -> void:
	if phase == "home":
		_refresh_home()
	elif phase == "play":
		_refresh_hud()


func _refresh_home() -> void:
	for i in DIFFS.size():
		(pay_ls[i] as Label).text = "1st " + Game.money_short(Game.lf_quote(String(DIFFS[i]), 1))
	VidKit.set_pair(pay_l, Game.money_short(Game.lf_quote(diff, 1)))
	var bq := Game.lf_bonus_quote(diff)
	VidKit.set_pair(bonus_l, "Claimed today" if Game.lf_daily_done(diff) or bq <= 0.0 else "+" + Game.money_short(bq))
	var left := Game.lf_full_left()
	if left > 0:
		VidKit.set_pair(full_l, "%d %s left today" % [left, "match" if left == 1 else "matches"])
	elif Game.lf_share_next() > 0.0:
		VidKit.set_pair(full_l, "Used up: %d%% pay now" % int(round(Data.LF_LATE_SHARE * 100.0)))
	else:
		VidKit.set_pair(full_l, "Practice only today")
	boost_title.text = "x2 income"
	if Game.lf_boost_active():
		boost_l.text = "On: %s left" % clock(Game.lf_boost_left())
		boost_b.visible = false
	elif Game.lf_boost_have():
		boost_l.text = "Earned today. Doubles your income and taps once started. Keep it until the day ends."
		boost_b.visible = true
	else:
		boost_l.text = "Win any match today to earn %s." % boost_words()
		boost_b.visible = false
	var st: Dictionary = Game.lf_stats()
	var w: Dictionary = st.get("wins", {})
	stats_l.text = "Easy %d · Normal %d · Hard %d · %d played" % [int(w.get("easy", 0)), int(w.get("normal", 0)), int(w.get("hard", 0)), int(st.get("played", 0))]


func _on_boost() -> void:
	if not BusinessPage.once(boost_b):
		return
	if Game.lf_boost_start():
		AppWindow.bought()
		Kit.toast("Income " + boost_words(), true)
	else:
		AppWindow.no(boost_b, "No x2 to start today")
	refresh_app()


func _on_play() -> void:
	if not BusinessPage.once(play_b):
		return
	start_match(diff, play_b)


func _on_again() -> void:
	if not BusinessPage.once(again_b) or held():
		return
	start_match(match_diff, again_b)


func start_match(d: String, from: Control) -> void:
	## Opens a match with Game (it counts the play and gives the seed), then
	## the sim. The callers guard the tap with BusinessPage.once().
	var seed := Game.lf_start(d)
	if seed == 0:
		AppWindow.no(from, "Can't start a match now")
		return
	Kit.tick()
	sim = LfSim.new(seed, d)
	match_diff = d
	finished = false
	paid = {}
	truce_mode = false
	_hud_acc = HUD_S
	view.set_sim(sim)
	_say("")
	tip_i = 0 if d == "easy" and not Game.lf_tutorial_seen() else -1
	_show("play")
	_show_tip()


func go_home() -> void:
	sim = null
	tip_i = -1
	tip_panel.visible = false
	_show("home")


# ---- a match ----------------------------------------------------------------------

func send_frac() -> float:
	return float(LfSim.SENDS[send_i])


func running() -> bool:
	## The sim moves only now: a match on, the window showing, no tip, not paused.
	return phase == "play" and sim != null and tip_i < 0 and not sim.paused and is_visible_in_tree()


func _process(delta: float) -> void:
	if phase == "home":
		if Game.lf_boost_active() and is_visible_in_tree():
			_home_acc += delta
			if _home_acc >= 1.0:
				_home_acc = 0.0
				boost_l.text = "On: %s left" % clock(Game.lf_boost_left())
		return
	if sim == null or not is_visible_in_tree():
		return
	if view.img == null or not running():
		view.pull()   # the first paint (or a new size) even while a tip shows
	if not running():
		return
	sim.advance(minf(delta, 0.25))
	view.pull()
	for e in sim.events():
		_on_event(e as Dictionary)
	_hud_acc += delta
	if _hud_acc >= HUD_S:
		_hud_acc = 0.0
		_refresh_hud()
		view.labels()
	if sim.over() or not bool((sim.players[1] as Dictionary).get("alive", true)):
		finish()


func _refresh_hud() -> void:
	if sim == null:
		return
	time_l.text = clock(sim.time_left())
	troops_l.text = "%s / %s" % [short(sim.troops(1)), short(sim.cap(1))]
	growth_l.text = "+%s a second" % rate(sim.growth(1))
	land_l.text = "%d%% land" % int(floor(sim.share(1) * 100.0))
	pause_b.set_play(sim.paused)
	paused_l.visible = sim.paused and phase == "play" and not leave_box.visible
	view.dim = phase == "end" or (sim.paused and phase == "play")
	var tw := sim.truce_with(1)
	if truce_mode:
		truce_b.text = "Cancel"
	elif tw > 0:
		truce_b.text = "%ds" % int(ceil(sim.truce_left(1)))
	else:
		truce_b.text = "Truce"
	if status == "":
		status_l.text = "Tap land next to yours to send troops"
		status_l.add_theme_color_override("font_color", UI.sub())


func _say(t: String) -> void:
	status = t
	if status_l == null:
		return
	status_l.text = t
	status_l.add_theme_color_override("font_color", UI.TEXT)
	if t == "":
		_refresh_hud()


func _on_pause() -> void:
	if leave_box.visible:
		keep_playing()   # the play button answers "Leave match?" too
		return
	if phase != "play" or sim == null or held():
		return
	Kit.tick()
	sim.paused = not sim.paused
	_refresh_hud()
	view.queue_redraw()


func _on_event(e: Dictionary) -> void:
	var p := int(e.get("p", 0))
	match String(e.get("t", "")):
		"town":
			if p == 1:
				_say("You took a town: your troop cap is higher")
		"out":
			if p > 1:
				_say("%s is out" % player_name(p))
		"truce_broken":
			_say("%s broke the truce" % player_name(p))
		"truce_no":
			_say("%s refused a truce" % player_name(p))


func _on_map(cell: int, at: Vector2) -> void:
	if phase != "play" or sim == null or held():
		return
	if tip_i >= 0:
		next_tip()
		return
	if sim.paused:
		AppWindow.no(view, "Paused")
		return
	if truce_mode:
		_truce_at(at)
		return
	var target := _target_at(cell, at)
	if target < 0:
		return
	if target > 0 and sim.truce_with(1) == target:   # 0 is both "no truce" and open land
		AppWindow.no(view, "You have a truce with %s" % player_name(target))
		return
	if sim.attack(1, target, send_frac()):
		Kit.tick()
		var low := sim.troops(1) < sim.cap(1) * LOW_FILL
		_say("Sending %d%% at %s%s" % [int(round(send_frac() * 100.0)), player_name(target), ". Low troops grow slowly" if low else ""])
		_refresh_hud()
	elif sim.attack_count(1) >= LfSim.ATTACK_CAP and not sim.attacking(1, target):
		AppWindow.no(view, "%d attacks at once at most" % LfSim.ATTACK_CAP)
	else:
		AppWindow.no(view, "Too few troops to send")


func _target_at(cell: int, at: Vector2) -> int:
	## Who a tap attacks: the nearest hex, or one beside it the finger nearly
	## hit, owned by someone you border (0 = open land). -1 (and why) if none.
	for c in view.cells_near(at, 1.3):
		var i := int(c)
		if sim.terrain[i] == LfSim.SEA or int(sim.owner[i]) == 1:
			continue
		if sim.borders(1, int(sim.owner[i])):
			return int(sim.owner[i])
	if cell < 0 or sim.terrain[cell] == LfSim.SEA:
		AppWindow.no(view, "Tap land next to yours")
	elif int(sim.owner[cell]) == 1:
		AppWindow.no(view, "That's yours. Tap land next to it")
	elif int(sim.owner[cell]) == 0:
		AppWindow.no(view, "Not next to your land yet")
	else:
		AppWindow.no(view, "No border with %s yet" % player_name(int(sim.owner[cell])))
	return -1


func _on_truce() -> void:
	if phase != "play" or sim == null or held():
		return
	if tip_i >= 0:
		next_tip()
		return
	var tw := sim.truce_with(1)
	if tw > 0 and not truce_mode:
		AppWindow.no(truce_b, "Truce with %s for %ds more" % [player_name(tw), int(ceil(sim.truce_left(1)))])
		return
	var cd := sim.truce_cooldown(1)
	if cd > 0.0 and not truce_mode:
		AppWindow.no(truce_b, "Ask for a truce again in %ds" % int(ceil(cd)))   # a tap on a rival would only be refused unasked
		return
	Kit.tick()
	truce_mode = not truce_mode
	_say("Tap a rival to ask for a truce" if truce_mode else "")
	_refresh_hud()


func _truce_at(at: Vector2) -> void:
	var rival := -1
	for c in view.cells_near(at, 1.3):
		var o := int(sim.owner[int(c)])
		if o >= 2:
			rival = o
			break
	if rival < 0:
		AppWindow.no(view, "Tap a rival's land")
		return
	truce_mode = false
	if sim.truce_ask(1, rival):
		Kit.tick()
		_say("Truce with %s for %ds" % [player_name(rival), int(ceil(sim.truce_left(1)))])
	else:
		_say("%s refused a truce" % player_name(rival))
	_refresh_hud()


# ---- tips (the first Easy match) --------------------------------------------------

func tip_text(i: int) -> String:
	var t := String(TIPS[i])
	return t % int(round(LfSim.WIN_SHARE * 100.0)) if t.contains("%d") else t


func _show_tip() -> void:
	tip_panel.visible = tip_i >= 0
	if tip_i < 0:
		return
	tip_l.text = tip_text(tip_i)
	tip_n.text = "%d of %d · Tap to go on" % [tip_i + 1, TIPS.size()]
	_fit_overlays.call_deferred()


func next_tip() -> void:
	if tip_i < 0:
		return
	Kit.tick()
	tip_i += 1
	if tip_i >= TIPS.size():
		tip_i = -1
		Game.lf_set_tutorial_seen()
	_show_tip()


# ---- the end --------------------------------------------------------------------------

func finish() -> void:
	## The match is over: Game pays once, the card shows over the map.
	if finished or sim == null:
		return
	finished = true
	var res: Dictionary = sim.result()
	var place := int(res.get("place", 0))
	var out := bool(res.get("out", false))
	var n := int(res.get("players", sim.players.size() - 1))
	paid = Game.lf_finish(match_diff, place, out, n)   # once-ok: the match ended, not a tap
	view.pull()
	view.labels()
	place_l.text = "OUT" if out else ordinal(place).to_upper()
	match String(res.get("reason", "")):
		"share":
			reason_l.text = ("You hold %d%% of the island" % int(round(LfSim.WIN_SHARE * 100.0))) if place == 1 else "%s took the island" % player_name(int(res.get("winner", 0)))
		"out":
			reason_l.text = "You lost all your land"
		_:
			reason_l.text = "Time's up. %s of %d" % [ordinal(place), n]
	var pay := float(paid.get("pay", 0.0))
	won_l.text = "+" + Game.money_short(pay) if pay > 0.0 else "No pay"
	var bonus := float(paid.get("bonus", 0.0))
	bonus_won_l.text = "First win today +%s" % Game.money_short(bonus)
	bonus_won_l.visible = bonus > 0.0
	boost_won_l.text = "You earned x2 income: start it on Home"
	boost_won_l.visible = bool(paid.get("boost", false))
	if place == 1 and not out:
		Kit.haptic("success")
	_show("end")
	Motion.pop(place_l)


func _notification(what: int) -> void:
	## The window went (Back, closed, the PC left) mid-match: played, no pay.
	if what == NOTIFICATION_PREDELETE and phase == "play" and not finished and is_instance_valid(Game):
		finished = true
		Game.lf_abandon()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		auto_pause()   # another window in front, the phone's shade, a call: the window still shows


func _on_away(away: bool) -> void:
	if away:
		auto_pause()


func auto_pause() -> void:
	## The player looked away (the game lost focus, or the PC went away):
	## the match pauses, so rivals never take land while nobody watches.
	if phase != "play" or sim == null or sim.paused or sim.over():
		return
	sim.paused = true
	_refresh_hud()
	view.queue_redraw()


## The pause button: two bars, or a play triangle while paused. Drawn in code.
class Glyph:
	extends Button
	var play := false

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		flat = true
		var side := 32.0 if Kit.desktop else 48.0
		custom_minimum_size = Vector2(side, side)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if Kit.desktop else Control.CURSOR_ARROW
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, UI.box(UI.HOVER if st == "hover" else (UI.SELECTED if st == "pressed" else Color(0, 0, 0, 0)), 8))

	func set_play(on: bool) -> void:
		if on != play:
			play = on
			queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var s := minf(size.x, size.y) * 0.18
		if play:
			draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.8, -s), c + Vector2(s, 0), c + Vector2(-s * 0.8, s)]), UI.TEXT)
		else:
			draw_rect(Rect2(c + Vector2(-s, -s), Vector2(s * 0.7, s * 2.0)), UI.TEXT, true)
			draw_rect(Rect2(c + Vector2(s * 0.3, -s), Vector2(s * 0.7, s * 2.0)), UI.TEXT, true)
