class_name PcLandfall
extends AppWindow
## Landfall (1.11, docs/PLAN_1.11.md and docs/PLAN_LANDFALL.md): a short
## land-grab against computer rivals. Three screens in one window:
##   Home: the difficulty (Easy, Normal, Hard, each with its 1st-place pay),
##   the map (Island, 6 min, or Archipelago, 10 min), today's first-win bonus
##   and full-pay matches, the x2 boost, wins, Play.
##   A match: a slim bar (time left, troops / cap and growth, land, gold,
##   pause), the map (LfView) with chips over its top for attacks in flight,
##   a truce offer, a truce and being marked; a status line ("Send 45, about
##   14 cells"), the troop slider (5 to 100%) and Camp, Fort and Truce at the
##   foot. Tap land next to yours to send troops at it, a far shore to send a
##   boat, your own land to build while a build is armed.
##   The end: a card over the map with the place and what it paid, a chart of
##   everyone's land over the match and your numbers.
## Keys (a computer, or a phone's keyboard): 1 to 0 send 10 to 100%, Q and E
## step the slider (so does the wheel over it), Space pauses, T asks for a
## truce, B arms a build (C a camp, F a fort), Esc cancels, then asks to leave.
## The rules are LfSim's, the pay and the boost Game's (Game.lf_*); every
## number shown is read from them. The sim runs in _process only while the
## window shows and isn't paused (a minimised or covered window is paused,
## and losing focus or going away pauses the match until Play is tapped).
## Leaving mid-match (Back, closing the window) counts as played with no pay:
## Game.lf_abandon(), once, when the window goes (and when a window opens, for
## a match the app closed under). The first Easy match shows
## four short tips over the map, one at a time; nothing else pops up (a
## rival's truce offer is a chip, never a pop-up).

const DIFFS := ["easy", "normal", "hard"]
const DIFF_NAMES := ["Easy", "Normal", "Hard"]
const SIZE_NAMES := ["Island", "Archipelago"]   # Data.LF_SIZES in order
const KIND_NAMES := {"builder": "Builder", "raider": "Raider", "schemer": "Schemer", "seafarer": "Seafarer"}
const BUILD_NAMES := {"camp": "Camp", "fort": "Fort"}
const TIPS := [
	"You're red. Take the land.",
	"Slide to pick how many of your troops a tap sends.",
	"Tap open land or a rival next to yours to attack.",
	"Troops grow fastest about half full: let them build, then send. Hold %d%% of the land to win.",
]
const HUD_S := 0.25          # the bar, names and troops: 4 times a second at most
const CARD_W := 360.0        # the end card's widest
const HOME_W := 520.0        # the home column's widest (a big computer window centres it)
const LOW_FILL := 0.25        # under this share of the cap the status line says growth is slow
const HOLD_MS := 400         # after the screen changes under the finger, its new buttons wait this long
const SAY_MS := 3500         # a message on the status line, before it goes back to the hint
const BREAK_MS := 3000       # a second tap within this breaks a truce

var diff := "easy"
var map_size := "small"
var sim: LfSim = null
var match_diff := ""
var phase := "home"          # "home", "play" or "end"
var send_pct := 30           # the troop slider, percent (Game.lf_send)
var build_kind := ""         # "camp" or "fort" while a build is armed
var truce_mode := false
var tip_i := -1              # the tip showing, -1 none
var finished := false        # lf_finish was called for this match
var paid := {}               # what lf_finish returned
var status := ""
var aim := -1                # who the hovered or last tapped land belongs to (-1 none)
var aim_cell := -1

# Home.
var home_scroll: ScrollContainer
var home_m: MarginContainer
var hero_l: Label
var diff_seg: Segmented
var size_seg: Segmented
var size_ls: Array = []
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
var gold_l: Label
var pause_b: Glyph
var stage: Control
var view: LfView
var chips: HFlowContainer
var status_l: Label
var send_bar: SendBar
var match_foot: Control
var camp_b: Button
var fort_b: Button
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
var chart: LfChart
var legend: HFlowContainer
var story_l: Label
var again_b: Button
var home_b: Button

var _hud_acc := 0.0
var _shown_ms := -100000     # when the screen last changed (Play, the end card)
var _home_acc := 0.0
var _say_ms := -100000       # when the status line's message was set
var _break_ms := -100000     # when a truce break was armed (a second tap breaks)
var _chip_keys: Array = []   # what the chips show now (rebuilt only on change)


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


func kind_name(p: int) -> String:
	## A rival's personality ("Raider"), "" for you or open land.
	if sim == null or p <= 1 or p >= sim.players.size():
		return ""
	return String(KIND_NAMES.get(String((sim.players[p] as Dictionary).get("kind", "")), ""))


func who(p: int) -> String:
	## A rival with its kind ("Ash, Raider"); open land as itself.
	var k := kind_name(p)
	return player_name(p) + (", " + k if k != "" else "")


static func size_minutes(sz: String) -> int:
	return int(round((LfSim.MATCH_LARGE_S if sz == "large" else LfSim.MATCH_S) / 60.0))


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
	map_size = Game.lf_size()
	send_pct = Game.lf_send()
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
	hero_l = AppWindow.line("", UI.sub(), Kit.fs_caption())
	hero_l.name = "Hero"
	hv.add_child(hero_l)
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
	# The map: the island, or the archipelago (bigger, more rivals, boats matter).
	col.add_child(VidKit.caption("Map"))
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 4)
	col.add_child(mv)
	size_seg = Segmented.new(SIZE_NAMES)
	size_seg.name = "MapSize"
	size_seg.select(maxi(0, Data.LF_SIZES.find(map_size)))
	size_seg.changed.connect(func(i: int):
		Kit.tick()
		map_size = String(Data.LF_SIZES[i])
		Game.lf_set_size(map_size)
		refresh_app())
	mv.add_child(size_seg)
	var mins := HBoxContainer.new()
	mins.add_theme_constant_override("separation", 2)
	mv.add_child(mins)
	for i in Data.LF_SIZES.size():
		var l := UI.label("%d min" % size_minutes(String(Data.LF_SIZES[i])), Kit.fs_caption(), UI.sub())
		l.name = "Minutes_" + String(Data.LF_SIZES[i])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mins.add_child(l)
		size_ls.append(l)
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
	top.add_theme_constant_override("separation", 10)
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
	var gv := VBoxContainer.new()
	gv.add_theme_constant_override("separation", -2)
	gv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(gv)
	land_l = UI.label("", Kit.fs_secondary(), UI.TEXT, true)
	land_l.name = "Land"
	land_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	gv.add_child(land_l)
	gold_l = UI.label("", Kit.fs_caption(), LfLook.GOLD)
	gold_l.name = "Gold"
	gold_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	gv.add_child(gold_l)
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
	view.hovered.connect(_on_hover)
	stage.add_child(view)
	# Chips over the map's top: your attacks (tap to pull back), ones at you,
	# a truce offer (tap to accept), your truce, being marked.
	chips = HFlowContainer.new()
	chips.name = "Chips"
	chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chips.add_theme_constant_override("h_separation", 4)
	chips.add_theme_constant_override("v_separation", 0)
	chips.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	chips.offset_left = 6
	chips.offset_right = -6
	stage.add_child(chips)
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
	bm.name = "Foot"
	for k in ["margin_left", "margin_right"]:
		bm.add_theme_constant_override(k, AppWindow.pad())
	bm.add_theme_constant_override("margin_top", 4)
	bm.add_theme_constant_override("margin_bottom", 10)
	match_box.add_child(bm)
	match_foot = bm
	# A computer: the slider and the three buttons on one row. A phone: the
	# slider gets its own row, full width, so a thumb has room to slide.
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 6)
	bm.add_child(rows)
	var bot := HBoxContainer.new()
	bot.add_theme_constant_override("separation", 8)
	send_bar = SendBar.new()
	send_bar.name = "Send"
	send_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	send_bar.value = send_pct
	send_bar.changed.connect(_on_send_changed)
	var acts := bot
	if Kit.desktop:
		rows.add_child(bot)
		bot.add_child(send_bar)
	else:
		rows.add_child(send_bar)
		rows.add_child(bot)
	camp_b = _act_btn("camp")
	acts.add_child(camp_b)
	fort_b = _act_btn("fort")
	acts.add_child(fort_b)
	truce_b = _btn("Truce", false)
	truce_b.name = "Truce"
	_small_font(truce_b)
	truce_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL if not Kit.desktop else Control.SIZE_FILL
	truce_b.custom_minimum_size.x = 0 if not Kit.desktop else 84
	truce_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	truce_b.pressed.connect(_on_truce)
	acts.add_child(truce_b)


func _act_btn(kind: String) -> Button:
	var b := _btn(String(BUILD_NAMES[kind]), false)
	b.name = String(BUILD_NAMES[kind])
	_small_font(b)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL if not Kit.desktop else Control.SIZE_FILL
	b.custom_minimum_size.x = 0 if not Kit.desktop else 96
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.tooltip_text = "Camp: more room for troops" if kind == "camp" else "Fort: land near it is dear and slow to take"
	b.pressed.connect(func(): _on_build_btn(kind))
	return b


func _small_font(b: Button) -> void:
	b.add_theme_font_size_override("font_size", Kit.fs_secondary())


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
	if build_kind != "" or truce_mode:
		build_kind = ""   # Back first puts down an armed build or truce
		truce_mode = false
		_say("")
		return true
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
	# The story: everyone's land over the match, who they were, your numbers.
	chart = LfChart.new()
	chart.name = "Chart"
	chart.custom_minimum_size.y = 96
	cv.add_child(chart)
	legend = HFlowContainer.new()
	legend.name = "Legend"
	legend.alignment = FlowContainer.ALIGNMENT_CENTER
	legend.add_theme_constant_override("h_separation", 10)
	legend.add_theme_constant_override("v_separation", 0)
	cv.add_child(legend)
	story_l = AppWindow.line("", UI.sub(), Kit.fs_caption())
	story_l.name = "Story"
	story_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(story_l)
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
		# A short stage: the chart shrinks, then the names, then the chart go.
		chart.visible = true
		legend.visible = true
		chart.custom_minimum_size.y = clampf(s.y * 0.2, 64.0, 120.0)
		card.reset_size()
		card.position = ((s - card.size) * 0.5).max(Vector2(m, m * 0.5))
		# Wrapped lines know their height only once laid out: measure again then.
		if is_inside_tree() and not get_tree().process_frame.is_connected(_fit_card_late):
			get_tree().process_frame.connect(_fit_card_late, CONNECT_ONE_SHOT)
	chips.offset_top = 4


func _fit_card_late() -> void:
	if card == null or not card.visible or stage == null:
		return
	var s := stage.size
	var m := 12.0
	card.reset_size()
	if card.size.y > s.y - m:
		legend.visible = false
		card.reset_size()
	if card.size.y > s.y - m:
		chart.visible = false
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
	match_foot.visible = p == "play"
	chips.visible = p == "play"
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
	var where := "the island" if map_size == "small" else "the islands"
	hero_l.text = "Grow your troops, push your borders, hold %d%% of %s. %d minutes a match." % [int(round(LfSim.WIN_SHARE * 100.0)), where, size_minutes(map_size)]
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
	sim = LfSim.new(seed, d, -1, map_size)
	match_diff = d
	finished = false
	paid = {}
	truce_mode = false
	build_kind = ""
	aim = -1
	aim_cell = -1
	_break_ms = -100000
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
	return float(send_pct) / 100.0


func set_send(pct: int, say := true) -> void:
	## The slider, a key or the wheel: 5 to 100% in 5% steps, remembered.
	var v := clampi(int(round(float(pct) / Data.LF_SEND_STEP)) * Data.LF_SEND_STEP, Data.LF_SEND_MIN, 100)
	if send_bar != null and send_bar.value != v:
		send_bar.value = v
		send_bar.queue_redraw()
	if v == send_pct:
		return
	send_pct = v
	Game.lf_set_send(v)
	_send_troops()
	if say and sim != null:
		_hint()


func _on_send_changed(v: int) -> void:
	if held():
		send_bar.value = send_pct
		send_bar.queue_redraw()
		return
	set_send(v)


func _send_troops() -> void:
	if send_bar == null:
		return
	send_bar.troops = short(sim.troops(1) * send_frac()) if sim != null else ""
	send_bar.queue_redraw()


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
		view.tick(delta)   # a fade under way finishes
		return
	sim.advance(minf(delta, 0.25))
	view.pull()
	view.tick(delta)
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
	gold_l.text = "%s gold +%s" % [short(sim.gold(1)), rate(sim.gold_rate(1))]
	pause_b.set_play(sim.paused)
	paused_l.visible = sim.paused and phase == "play" and not leave_box.visible
	view.dim = phase == "end" or (sim.paused and phase == "play")
	_send_troops()
	_refresh_acts()
	_refresh_chips()
	if Time.get_ticks_msec() - _say_ms > SAY_MS:
		_hint()


func _refresh_acts() -> void:
	## Camp and Fort show their cost; dimmed when you can't pay, gold-edged when armed.
	var rad := 8 if Kit.desktop else 24
	for kind in BUILD_NAMES:
		var b: Button = camp_b if kind == "camp" else fort_b
		var cost := sim.build_cost(1, kind)
		b.text = "%s %s" % [BUILD_NAMES[kind], short(cost)]
		if build_kind == kind:
			UI.paint(b, Color(LfLook.GOLD, 0.14), LfLook.GOLD, rad, LfLook.GOLD)
		elif sim.gold(1) < cost:
			UI.paint_off(b, rad)
		else:
			UI.paint_outline(b, UI.TEXT, rad)
	var tw := sim.truce_with(1)
	if truce_mode:
		truce_b.text = "Cancel"
	elif tw > 0 and _break_armed():
		truce_b.text = "Break"
	elif tw > 0:
		truce_b.text = "%ds" % int(ceil(sim.truce_left(1)))
	else:
		truce_b.text = "Truce"


func _break_armed() -> bool:
	return Time.get_ticks_msec() - _break_ms < BREAK_MS


func _hint() -> void:
	## The status line when no message is up: what a tap would do now.
	if status_l == null or sim == null:
		return
	var t := ""
	if build_kind != "":
		t = "Tap your land to build a %s (%s gold)" % [String(BUILD_NAMES[build_kind]).to_lower(), short(sim.build_cost(1, build_kind))]
	elif truce_mode:
		t = "Tap a rival to ask for a truce"
	elif aim >= 0:
		t = aim_words(aim, aim_cell)
	if t == "":
		t = "Tap land next to yours to send troops"
	status = ""
	status_l.text = t
	status_l.add_theme_color_override("font_color", UI.sub())


func aim_words(target: int, cell: int) -> String:
	## "Send 45 at Ash, Raider: about 14 cells" (sim.estimate), or the boat
	## a tap there would send.
	var n := int(round(sim.troops(1) * send_frac()))
	if target == -2:
		return "Boat with %d to %s" % [n, who(int(sim.owner[cell])) if cell >= 0 else "that shore"]
	if target < 0:
		return ""
	var cells := sim.estimate(1, target, send_frac())
	return "Send %d at %s: about %d %s" % [n, who(target), cells, "cell" if cells == 1 else "cells"]


func _say(t: String, warn := false) -> void:
	status = t
	_say_ms = Time.get_ticks_msec()
	if status_l == null:
		return
	if t == "":
		_say_ms = -100000
		_refresh_hud()
		return
	status_l.text = t
	status_l.add_theme_color_override("font_color", UI.WARN if warn else UI.TEXT)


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
			if p == 1:
				_say("You broke the truce. You're marked for %ds" % int(ceil(sim.oath_left(1))), true)
			elif int(e.get("with", 0)) == 1:
				_say("%s broke your truce" % who(p), true)
		"truce_no":
			_say("%s refused a truce" % who(p))
		"offer":
			_say("%s offers a truce: tap its chip to accept" % who(p))
			_refresh_chips()
		"landed":
			if p == 1:
				_say("Your boat landed")
		"built":
			if p == 1:
				_say("%s built" % String(BUILD_NAMES.get(String(e.get("kind", "")), "Building")))


func _on_map(cell: int, at: Vector2) -> void:
	if phase != "play" or sim == null or held():
		return
	if tip_i >= 0:
		next_tip()
		return
	if sim.paused:
		AppWindow.no(view, "Paused")
		return
	if build_kind != "":
		_build_at(cell, at)
		return
	if truce_mode:
		_truce_at(at)
		return
	# Your truce partner's land: a first tap warns, a second breaks the truce.
	var tw := sim.truce_with(1)
	if tw > 0 and cell >= 0 and int(sim.owner[cell]) == tw:
		_break_tap(view)
		return
	var target := _target_at(cell, at, false)
	if target < 0:
		if _boat_at(cell, at):
			return
		_target_at(cell, at, true)   # says why nothing went
		return
	var est := aim_words(target, cell)
	if sim.attack(1, target, send_frac()):
		Kit.tick()
		aim = target
		aim_cell = cell
		var low := sim.troops(1) < sim.cap(1) * LOW_FILL
		_say(est.replace("Send ", "Sent ") + (". Low troops grow slowly" if low else ""))
		_refresh_hud()
	elif sim.attack_count(1) >= LfSim.ATTACK_CAP and not sim.attacking(1, target):
		AppWindow.no(view, "%d attacks at once at most" % LfSim.ATTACK_CAP)
	else:
		AppWindow.no(view, "Too few troops to send")


func _on_hover(cell: int, at: Vector2) -> void:
	## A computer: the land under the mouse says what a click would send.
	if phase != "play" or sim == null:
		return
	view.hover_col = LfLook.GOLD if build_kind != "" else Color(UI.TEXT, 0.7)
	aim = -1
	aim_cell = cell
	if cell >= 0 and build_kind == "" and not truce_mode:
		aim = _target_at(cell, at, false)
		if aim < 0 and _boat_cell(cell, at) >= 0:
			aim = -2
			aim_cell = _boat_cell(cell, at)
	if Time.get_ticks_msec() - _say_ms > SAY_MS or aim != -1:
		_say_ms = -100000
		_hint()


func _target_at(cell: int, at: Vector2, tell: bool) -> int:
	## Who a tap attacks: the nearest hex, or one beside it the finger nearly
	## hit, owned by someone you border (0 = open land). -1 (and why, if
	## `tell`) if none.
	for c in view.cells_near(at, view.reach(1.3)):
		var i := int(c)
		if sim.terrain[i] == LfSim.SEA or int(sim.owner[i]) == 1:
			continue
		if sim.borders(1, int(sim.owner[i])):
			return int(sim.owner[i])
	if not tell:
		return -1
	if cell < 0 or sim.terrain[cell] == LfSim.SEA:
		AppWindow.no(view, "Tap land next to yours")
	elif int(sim.owner[cell]) == 1:
		AppWindow.no(view, "That's yours. Tap land next to it")
	elif int(sim.owner[cell]) == 0:
		AppWindow.no(view, "Not next to your land yet")
	else:
		AppWindow.no(view, "No border with %s yet" % player_name(int(sim.owner[cell])))
	return -1


func _boat_cell(cell: int, at: Vector2) -> int:
	## A shore near the tap a boat can reach (-1 none).
	for c in view.cells_near(at, view.reach(1.3)):
		if sim.can_boat(1, int(c)):
			return int(c)
	return -1


func _boat_at(cell: int, at: Vector2) -> bool:
	## A far shore: a boat goes with the slider's share. False if none could.
	var c := _boat_cell(cell, at)
	if c < 0:
		return false
	var n := int(round(sim.troops(1) * send_frac()))
	if not sim.boat(1, c, send_frac()):
		return false
	Kit.tick()
	_say("Boat away with %d" % n)
	_refresh_hud()
	return true


func _build_at(cell: int, at: Vector2) -> void:
	var kind := build_kind
	var c := -1
	for k in view.cells_near(at, view.reach(1.0)):
		if int(sim.owner[int(k)]) == 1 and sim.terrain[int(k)] != LfSim.SEA:
			c = int(k)
			break
	if c < 0:
		AppWindow.no(view, "Build on your own land")
		return
	if sim.gold(1) < sim.build_cost(1, kind):
		AppWindow.no(view, "A %s costs %s gold" % [String(BUILD_NAMES[kind]).to_lower(), short(sim.build_cost(1, kind))])
		return
	if sim.building(c) > 0:
		AppWindow.no(view, "There's a building there")
		return
	if not sim.can_build(1, kind, c) or not sim.build(1, kind, c):
		AppWindow.no(view, "Can't build there")
		return
	Kit.tick()
	build_kind = ""
	view.pull()
	_say("%s built" % String(BUILD_NAMES[kind]))
	_refresh_hud()


func arm_build(kind: String) -> void:
	## Camp or Fort (or C, F, B): arms that build, or disarms it.
	if phase != "play" or sim == null:
		return
	if tip_i >= 0:
		next_tip()
		return
	if build_kind == kind or kind == "":
		build_kind = ""
		_say("")
		_refresh_hud()
		return
	var b: Button = camp_b if kind == "camp" else fort_b
	if sim.gold(1) < sim.build_cost(1, kind):
		AppWindow.no(b, "A %s costs %s gold. You have %s" % [String(BUILD_NAMES[kind]).to_lower(), short(sim.build_cost(1, kind)), short(sim.gold(1))])
		return
	Kit.tick()
	build_kind = kind
	truce_mode = false
	view.hover_col = LfLook.GOLD
	_say_ms = -100000
	_refresh_hud()


func _on_build_btn(kind: String) -> void:
	if phase != "play" or sim == null or held():
		return
	arm_build(kind)


func _break_tap(from: Control) -> void:
	## Breaking a truce takes two taps: the first warns what it costs.
	var tw := sim.truce_with(1)
	if tw <= 0:
		return
	if _break_armed():
		_break_ms = -100000
		Kit.tick()
		sim.break_truce(1)
		_say("You broke the truce with %s. You're marked for %ds" % [player_name(tw), int(ceil(maxf(sim.oath_left(1), LfSim.OATH_S)))], true)
		_refresh_hud()
		return
	_break_ms = Time.get_ticks_msec()
	_say("Truce with %s. Tap again to break it: everyone hits you cheaply for %ds" % [player_name(tw), int(LfSim.OATH_S)], true)
	_refresh_hud()


func _on_truce() -> void:
	if phase != "play" or sim == null or held():
		return
	if tip_i >= 0:
		next_tip()
		return
	var tw := sim.truce_with(1)
	if tw > 0 and not truce_mode:
		_break_tap(truce_b)
		return
	var cd := sim.truce_cooldown(1)
	if cd > 0.0 and not truce_mode:
		AppWindow.no(truce_b, "Ask for a truce again in %ds" % int(ceil(cd)))   # a tap on a rival would only be refused unasked
		return
	Kit.tick()
	truce_mode = not truce_mode
	build_kind = ""
	_say("")
	_refresh_hud()


func _truce_at(at: Vector2) -> void:
	var rival := -1
	for c in view.cells_near(at, view.reach(1.3)):
		var o := int(sim.owner[int(c)])
		if o >= 2:
			rival = o
			break
	if rival < 0:
		AppWindow.no(view, "Tap a rival's land")
		return
	truce_mode = false
	if sim.distrusted(1):
		_say("Nobody trusts you yet: you broke a truce")
		_refresh_hud()
		return
	if sim.truce_with(rival) != 0:
		_say("%s is in a truce with someone else" % who(rival))
		_refresh_hud()
		return
	if sim.truce_ask(1, rival):
		Kit.tick()
		_say("Truce with %s for %ds" % [who(rival), int(ceil(sim.truce_left(1)))])
	else:
		_say("%s refused a truce" % who(rival))
	_refresh_hud()


# ---- chips (over the map's top) ----------------------------------------------------

func chip_specs() -> Array:
	## What the chips say now: [{key, text, kind, p}]. kind: "out" (yours, tap
	## pulls back), "in" (at you), "offer" (tap accepts), "truce" (tap twice
	## breaks), "marked".
	var out: Array = []
	if sim == null:
		return out
	var off := sim.offer()
	if off > 0 and sim.offer_left() > 0.0:
		out.append({"key": "offer%d" % off, "text": "%s offers a truce %ds · Accept" % [player_name(off), int(ceil(sim.offer_left()))], "kind": "offer", "p": off})
	var tw := sim.truce_with(1)
	if tw > 0:
		out.append({"key": "truce", "text": ("Break the truce?" if _break_armed() else "Truce %s %ds" % [player_name(tw), int(ceil(sim.truce_left(1)))]), "kind": "truce", "p": tw})
	if sim.oath_left(1) > 0.0:
		out.append({"key": "marked", "text": "Marked %ds" % int(ceil(sim.oath_left(1))), "kind": "marked", "p": 1})
	var ins := {}
	for a in sim.attacks():
		var f := int(a.get("from", 0))
		var t := int(a.get("to", 0))
		if f == 1:
			out.append({"key": "out%d" % t, "text": "%s %s" % [player_name(t) if t > 0 else "Land", short(float(a.get("troops", 0.0)))], "kind": "out", "p": t})
		elif t == 1:
			ins[f] = float(ins.get(f, 0.0)) + float(a.get("troops", 0.0))
	for f in ins:
		out.append({"key": "in%d" % f, "text": "%s %s" % [player_name(int(f)), short(float(ins[f]))], "kind": "in", "p": int(f)})
	return out


func _refresh_chips() -> void:
	var specs := chip_specs() if phase == "play" else []
	if specs == _chip_keys:
		return
	_chip_keys = specs
	for i in specs.size():
		var c: Chip
		if i < chips.get_child_count():
			c = chips.get_child(i) as Chip
		else:
			c = Chip.new()
			c.pressed.connect(_on_chip.bind(c))
			chips.add_child(c)
		var sp: Dictionary = specs[i]
		c.set_look(String(sp["text"]), String(sp["kind"]))
		c.name = "Chip_" + String(sp["key"])
		c.set_meta("spec", sp)
		c.tooltip_text = "Pull back: lose a quarter" if String(sp["kind"]) == "out" else ""
		c.visible = true
	for i in range(specs.size(), chips.get_child_count()):
		var c := chips.get_child(i) as Chip
		c.visible = false
		c.name = "Chip_off%d" % i


func chip(key: String) -> Chip:
	## The visible chip with this key (tests), or null.
	for c in chips.get_children():
		if (c as Control).visible and c.has_meta("spec") and String((c.get_meta("spec") as Dictionary).get("key", "")) == key:
			return c as Chip
	return null


func _on_chip(c: Chip) -> void:
	if phase != "play" or sim == null or held() or not c.has_meta("spec"):
		return
	if sim.paused or (leave_box != null and leave_box.visible):
		return        # paused or asking to leave: the chips wait, as the map does
	var sp: Dictionary = c.get_meta("spec")
	var p := int(sp.get("p", 0))
	match String(sp.get("kind", "")):
		"out":
			var before := 0.0
			for a in sim.attacks():
				if int(a.get("from", 0)) == 1 and int(a.get("to", -1)) == p:
					before = float(a.get("troops", 0.0))
			if sim.retreat(1, p):
				Kit.tick()
				_say("Pulled back from %s: lost %d" % [player_name(p) if p > 0 else "open land", int(round(before * LfSim.RETREAT_LOSS))])
		"in":
			_say("%s attacks you. Hit back, or ask for a truce" % who(p), true)
		"offer":
			if sim.accept_offer():
				Kit.tick()
				_say("Truce with %s for %ds" % [who(p), int(ceil(sim.truce_left(1)))])
			else:
				AppWindow.no(c, "The offer has gone")
		"truce":
			_break_tap(c)
	_chip_keys = []
	_refresh_hud()


# ---- keys -------------------------------------------------------------------------------

func keys_mine() -> bool:
	## The keys are this window's: it shows, is in front (a computer) and no
	## text box has them.
	if not is_visible_in_tree():
		return false
	var f := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if f != null and (f is LineEdit or f is TextEdit) and f.is_visible_in_tree():
		return false
	var n := get_parent()
	while n != null:
		if n is PcWindow:
			return (n as PcWindow).active
		n = n.get_parent()
	return true


func _unhandled_key_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if k == null or not k.pressed or k.echo or phase != "play" or sim == null or not keys_mine():
		return
	if key(k.keycode):
		get_viewport().set_input_as_handled()


func key(code: int) -> bool:
	## One key in a match. True when it was used.
	if code == KEY_ESCAPE:
		# Cancel an armed build or truce, then (a computer) ask to leave.
		# A phone's Back reaches back_first() through the page.
		if not Kit.desktop and build_kind == "" and not truce_mode:
			return false
		return back_first()
	if leave_box.visible or held():
		return false
	if code >= KEY_0 and code <= KEY_9:
		var n := code - KEY_0
		set_send(100 if n == 0 else n * 10)
		return true
	match code:
		KEY_Q:
			set_send(send_pct - Data.LF_SEND_STEP)
		KEY_E:
			set_send(send_pct + Data.LF_SEND_STEP)
		KEY_SPACE:
			_on_pause()
		KEY_T:
			_on_truce()
		KEY_B:
			arm_build("" if build_kind != "" else "camp")
		KEY_C:
			arm_build("camp")
		KEY_F:
			arm_build("fort")
		_:
			return false
	return true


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
			var where := "the islands" if sim.size == "large" else "the island"
			reason_l.text = ("You hold %d%% of %s" % [int(round(LfSim.WIN_SHARE * 100.0)), where]) if place == 1 else "%s took %s" % [player_name(int(res.get("winner", 0))), where]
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
	_story(n)
	if place == 1 and not out:
		Kit.haptic("success")
	_show("end")
	Motion.pop(place_l)


func _story(_n: int) -> void:
	## The chart of everyone's land, who they were, and your numbers.
	chart.set_history(sim.history(), LfSim.WIN_SHARE)
	for c in legend.get_children():
		legend.remove_child(c)
		c.queue_free()
	for p in range(1, sim.players.size()):
		var t := "You" if p == 1 else who(p)
		var l := UI.label(t, Kit.fs_caption(), LfLook.color(p), p == 1)
		l.name = "Who_%d" % p
		legend.add_child(l)
	var st: Dictionary = sim.stats(1)
	var b: int = int(st.get("built", 0))
	story_l.text = "Peak land %d%% · Took %d cells · Knocked out %d · Built %d · %s long" % [int(round(float(st.get("peak", 0.0)) * 100.0)), int(st.get("taken", 0)), int(st.get("beaten", 0)), b, clock(sim.elapsed())]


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


## A chip over the map: a dark pill a thumb can still hit (48 tall on a
## phone, 28 on a computer, the pill itself thinner). Drawn in code.
class Chip:
	extends Button
	var kind := "out"

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		flat = true
		custom_minimum_size = Vector2(48, 28 if Kit.desktop else 48)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if Kit.desktop else Control.CURSOR_ARROW
		add_theme_font_override("font", UI.SEMI)
		add_theme_font_size_override("font_size", Kit.fs_caption())
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, UI.box(Color(0, 0, 0, 0), 0, 10, 0))
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			add_theme_color_override(k, Color(0, 0, 0, 0))   # the words are drawn over the pill

	func set_look(t: String, k: String) -> void:
		if t == text and k == kind:
			return
		text = t
		kind = k
		mouse_filter = Control.MOUSE_FILTER_IGNORE if k == "marked" else Control.MOUSE_FILTER_STOP
		queue_redraw()

	func colour() -> Color:
		match kind:
			"out":
				return LfLook.YOU
			"in", "marked":
				return UI.WARN
			"offer", "truce":
				return UI.TEXT
		return UI.sub()

	func _draw() -> void:
		var fs := Kit.fs_caption()
		var h := float(fs) * 1.9
		var pill := Rect2(Vector2(0.0, (size.y - h) * 0.5), Vector2(size.x, h))
		var poly := UI.rounded_rect_poly(pill, h * 0.5)
		draw_colored_polygon(poly, Color(UI.INK, 0.9 if is_hovered() else 0.8))
		var ring := poly.duplicate()
		ring.append(poly[0])
		draw_polyline(ring, Color(colour(), 0.9), 1.0, true)
		var f := UI.SEMI
		var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var tc: Color = UI.TEXT if kind == "out" else colour()
		draw_string(f, Vector2((size.x - tw) * 0.5, pill.position.y + h * 0.5 + float(fs) * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tc)


## The troop slider: 5 to 100% in 5% steps. "30%" and the troops it means
## on the left, the track on the right. Drag or tap along it; the wheel
## over it steps. Drawn in code; 48 tall on a phone, 32 on a computer.
class SendBar:
	extends Control
	signal changed(v: int)
	var value := 30
	var troops := ""
	var _drag := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(160, 32 if Kit.desktop else 48)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if Kit.desktop else Control.CURSOR_ARROW
		tooltip_text = "Troops a tap sends. Keys 1 to 0, Q and E, or the wheel"

	func label_w() -> float:
		return float(Kit.fs_body()) * 4.6

	func track() -> Rect2:
		var x0 := label_w() + 8.0
		return Rect2(Vector2(x0, size.y * 0.5 - 2.0), Vector2(maxf(8.0, size.x - x0 - 10.0), 4.0))

	func x_of(v: int) -> float:
		var t := track()
		var k := float(v - Data.LF_SEND_MIN) / float(100 - Data.LF_SEND_MIN)
		return t.position.x + t.size.x * k

	func value_at(x: float) -> int:
		var t := track()
		var k := clampf((x - t.position.x) / t.size.x, 0.0, 1.0)
		var v := float(Data.LF_SEND_MIN) + k * float(100 - Data.LF_SEND_MIN)
		return clampi(int(round(v / Data.LF_SEND_STEP)) * Data.LF_SEND_STEP, Data.LF_SEND_MIN, 100)

	func pick(v: int) -> void:
		if v != value:
			value = v
			queue_redraw()
			changed.emit(v)

	func _gui_input(e: InputEvent) -> void:
		var b := e as InputEventMouseButton
		if b != null:
			accept_event()
			if b.pressed and b.button_index == MOUSE_BUTTON_WHEEL_UP:
				pick(mini(100, value + Data.LF_SEND_STEP))
			elif b.pressed and b.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				pick(maxi(Data.LF_SEND_MIN, value - Data.LF_SEND_STEP))
			elif b.button_index == MOUSE_BUTTON_LEFT:
				_drag = b.pressed
				if b.pressed:
					pick(value_at(b.position.x))
			return
		var m := e as InputEventMouseMotion
		if m != null and _drag:
			accept_event()
			pick(value_at(m.position.x))

	func _draw() -> void:
		var fs := Kit.fs_body()
		var cs := Kit.fs_caption()
		var pct := "%d%%" % value
		var y := size.y * 0.5
		draw_string(UI.SEMI, Vector2(0, y + float(fs) * 0.36 - (float(cs) * 0.5 if troops != "" else 0.0)), pct, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.TEXT)
		if troops != "":
			draw_string(UI.REG, Vector2(0, y + float(fs) * 0.36 + float(cs) * 0.62), troops + " troops", HORIZONTAL_ALIGNMENT_LEFT, label_w() + 4.0, cs, UI.sub())
		var t := track()
		draw_colored_polygon(UI.rounded_rect_poly(t, 2.0), UI.TRACK)
		var x := x_of(value)
		draw_colored_polygon(UI.rounded_rect_poly(Rect2(t.position, Vector2(maxf(4.0, x - t.position.x), t.size.y)), 2.0), LfLook.YOU)
		var kr := 7.0 if Kit.desktop else 10.0
		draw_circle(Vector2(x, y), kr + 1.5, UI.BG)
		draw_circle(Vector2(x, y), kr, UI.TEXT)
