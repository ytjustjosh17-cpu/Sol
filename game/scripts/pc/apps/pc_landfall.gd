class_name PcLandfall
extends AppWindow
## Landfall (1.11 and 1.12, docs/PLAN_1.11.md, PLAN_1.12.md): a short
## land-grab against computer rivals. Screens in one window:
##   Home: the difficulty (Easy, Normal, Hard, each with its 1st-place pay),
##   the map (Island, Archipelago, Continent, River, Daily; a locked one shows
##   its level), the mode (Free for all or Team), a Profile button, today's
##   first-win bonus and full-pay matches, the x2 boost, wins, Play.
##   Profile (lf_profile.gd): level, rank, challenges, looks, stats. Back goes Home.
##   A match: a slim bar (time left, troops / cap with a store bar and growth,
##   land, gold, pause), the map (LfView, zoom and pan) with chips over its top
##   for attacks in flight, truce and alliance offers, being marked and a
##   strike; the live event feed (LfFeed) at its foot; a status line ("Send 45,
##   about 14 cells"), the troop slider (5 to 100%) and the build buttons
##   (City, Fort, Port, Factory, Bombard: the unlocked ones) and Truce at the
##   foot. Before the clock starts a pick phase: tap land to move your start,
##   Start (or 12 s) begins. Tap land next to yours to send troops at it, a far
##   shore to send a boat, your own land to build while a build is armed, an
##   enemy trade boat in reach of your port to sink it; Strike arms a bombard's
##   shell (tap a target inside the gold ring).
##   The end: a card over the map with the place, what it paid, the XP and how
##   it was made, your level bar, rank and unlocks, a chart of everyone's land,
##   your numbers and Watch replay (lf_replay.gd: the match in about 11 s).
## Keys (a computer, or a phone's keyboard): 1 to 0 send 10 to 100%, Q and E
## step the slider (so does the wheel over it), Space pauses, T asks for a
## truce, B arms a build (C a city, F a fort, P a port, G a factory, M a
## bombard), S arms a strike, + and - zoom the map (so does the wheel over it,
## and a pinch), Esc cancels, then asks to leave. Right or middle drag pans.
## The rules are LfSim's, the pay, the levels and the boost Game's (Game.lf_*);
## every number shown is read from them. The sim runs in _process only while the window shows and
## isn't paused (a minimised or covered window is paused, and losing focus or
## going away pauses the match until Play is tapped).
## Leaving mid-match (Back, closing the window) counts as played with no pay:
## Game.lf_abandon(), once, when the window goes (and when a window opens, for
## a match the app closed under). The first Easy match shows
## a few short tips over the map, one at a time; nothing else pops up (a
## rival's truce offer is a chip, never a pop-up).

const DIFFS := ["easy", "normal", "hard"]
const DIFF_NAMES := ["Easy", "Normal", "Hard"]
const MAP_IDS := ["island", "archipelago", "continent", "river", "daily"]
const MAP_NAMES := {"island": "Island", "archipelago": "Archipelago", "continent": "Continent", "river": "River", "daily": "Daily"}
const MAP_MIN := {"island": 6, "archipelago": 10, "continent": 10, "river": 8}   # minutes (LfSim: MATCH_S and friends)
const MAP_WHERE := {"island": "the island", "archipelago": "the islands", "continent": "the continent", "river": "the valley", "daily": "today's map"}
const MODE_IDS := ["ffa", "team"]
const MODE_NAMES := {"ffa": "Free for all", "team": "Team"}
const KIND_NAMES := {"builder": "Builder", "raider": "Raider", "schemer": "Schemer", "seafarer": "Seafarer"}
const BUILD_NAMES := {"city": "City", "fort": "Fort", "port": "Port", "factory": "Factory", "bombard": "Bombard"}
const BUILD_TIPS := {
	"city": "City: more room for troops and a little faster growth",
	"fort": "Fort: land near it is dear and slow to take",
	"port": "Port: a coast cell. One more boat, faster boats, trade boats for gold",
	"factory": "Factory: gold every second",
	"bombard": "Bombard: a slow long-range shell (arm Strike to fire it)",
}
const BUILD_KEYS := {"city": KEY_C, "fort": KEY_F, "port": KEY_P, "factory": KEY_G, "bombard": KEY_M}
const TIPS := [
	"You're red. Hold %d%% of the land to win.",
	"Tap open land or a rival next to yours to attack.",
	"Troops grow fastest about half full. Send too many and you grow slowly.",
	"Slide to pick how many of your troops a tap sends.",
	"Pinch to zoom the map, drag to move it. Fit puts it back.",
]
const HUD_S := 0.25          # the bar, names and troops: 4 times a second at most
const CARD_W := 360.0        # the end card's widest
const HOME_W := 520.0        # the home column's widest (a big computer window centres it)
const LOW_FILL := 0.4         # a tap from under this share of the cap may be told to wait (docs/BALANCE.md, the plain tapper)
const LOW_LEFT := 0.25        # and so may one that leaves less than this
const LOW_EVERY := 5          # the first such tap of a match, then one in this many
const LOW_WORDS := "Wait until half full: troops grow fastest"
const TIP_HALF := 2           # the tip about half full, shown on its own in the first Normal match
const HOLD_MS := 400         # after the screen changes under the finger, its new buttons wait this long
const SAY_MS := 3500         # a message on the status line, before it goes back to the hint
const BREAK_MS := 3000       # a second tap within this breaks a truce

const NARROW_W := 270.0      # a status line under this wide wraps its hint, and the growth line says /s
const SIDE_W := 250.0        # a phone held sideways: the column beside the map
const RAIL_W := 224.0        # desktop-ok: a computer's match keeps chips and the feed in a side rail
const SIDE_MIN_W := 500.0    # narrower than this has no room for a column beside the map (a split screen)
const TALL_MIN := 660.0      # a phone shorter than this: the match takes the whole screen
const PICK_S := 12.0         # the spawn pick phase's length (LfSim.PICK_S)

var diff := "easy"
var map_kind := "island"
var mode := "ffa"            # "ffa" or "team"
var sim: LfSim = null
var match_diff := ""
var phase := "home"          # "home", "profile", "play" or "end"
var send_pct := 30           # the troop slider, percent (Game.lf_send)
var build_kind := ""         # a build kind while that build is armed
var truce_mode := false
var _struck_ms := -100000    # when you last fired
var strike_mode := false     # a strike is armed: tap a target inside the ring
var tip_i := -1              # the tip showing, -1 none
var tip_one := false         # only that tip, not the rest after it
var _low_taps := 0           # taps this match that sent from a low store
var finished := false        # lf_finish was called for this match
var paid := {}               # what lf_finish returned
var status := ""
var aim := -1                # who the hovered or last tapped land belongs to (-1 none)
var aim_cell := -1
var replaying:= false       # the end's replay is on the map
var replay := LfReplay.new()

# Home.
var home_scroll: ScrollContainer
var home_m: MarginContainer
var home_cols: BoxContainer     # one column, or two on a phone held sideways (pickers on the right)
var home_l: VBoxContainer
var home_r: VBoxContainer
var _home_groups: Array = []    # the name and profile, the pickers, the day's pay
var _home_two := false
var hero_l: Label
var diff_seg: Segmented
var map_chips := {}          # map id -> LfProfile.Pick
var mode_chips := {}         # mode id -> LfProfile.Pick
var mode_note: Label
var profile_b: Button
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

# The profile page.
var profile: LfProfile
var profile_foot: PanelContainer
var profile_back_b: Button

# A match.
var match_box: VBoxContainer
var time_l: Label
var troops_l: Label
var troop_bar: LfProfile.Bar
var growth_l: Label
var land_l: Label
var gold_l: Label
var pause_b: Glyph
var stage_row: HBoxContainer
var stage: Control
var view: LfView
var feed: LfFeed
var rail: VBoxContainer      # a computer's side rail: chips and the feed
var chips: HFlowContainer
var fit_b: Button
var pick_box: PanelContainer
var pick_l: Label
var pick_start_b: Button
var replay_box: PanelContainer
var replay_l: Label
var replay_scrub: LfReplay.Scrub
var replay_done_b: Button
var status_l: Label
var send_bar: SendBar
var match_foot: Control
var status_m: Control          # the status line's margin box
var top_m: Control             # the slim bar's margin box
var side: VBoxContainer        # a phone held sideways: status, slider and builds beside the map
var side_head: HBoxContainer   # in the column: the status line and Pause
var back_b: Glyph              # sideways: Back, while the match holds the whole screen
var _side_on := false
var _small := false          # a short screen held upright: the match fills it, Back beside the status line
var status_row: HBoxContainer
var _tiny := false
var _card_two := false
var _card_compact := false
var acts: GridContainer
var build_btns := {}         # kind -> Button
var truce_b: Button
var tip_panel: PanelContainer
var tip_l: Label
var tip_n: Label
var paused_l: Label
var leave_l: Label
var leave_box: PanelContainer   # Back mid-match: "Leave match?" with Leave and Keep playing
var _leaving := false
var card: PanelContainer
var card_cols: BoxContainer
var card_row: HBoxContainer
var place_l: Label
var reason_l: Label
var won_l: Label
var bonus_won_l: Label
var boost_won_l: Label
var xp_box: VBoxContainer
var xp_l: Label
var parts_l: Label
var level_bar: LfProfile.Bar
var level_l: Label
var rank_l: Label
var unlock_l: Label
var chal_l: Label
var chart: LfChart
var legend: HFlowContainer
var story_l: Label
var again_b: Button
var home_b: Button
var replay_b: Button

var _hud_acc := 0.0
var _shown_ms := -100000     # when the screen last changed (Play, the end card)
var _home_acc := 0.0
var _say_ms := -100000       # when the status line's message was set
var _break_ms := -100000     # when a truce break was armed (a second tap breaks)
var _ally_break_ms := -100000
var _ally_ask_ms := -100000    # Hard: the first tap on "Ask to ally" says the prize is split
var _pull_ms := -100000      # when pulling back was armed, and from whom (0 is open land)
var _pull_p := -1
var _chip_keys: Array = []   # what the chips show now (rebuilt only on change)
var _rp_frame := -1          # the replay frame on the map
var _was_picking := false
var _pick_waits := false        # your first match ever: the spawn pick has no countdown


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


static func tx(t: String) -> String:
	## A computer clicks: the phone's "tap" words read "click" there.
	if not Kit.desktop:
		return t
	return t.replace("Tap ", "Click ").replace("tap ", "click ").replace("a tap", "a click")


func _no(b: Control, why: String) -> void:
	AppWindow.no(b, tx(why))   # once-ok: a refusal, not a spend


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


static func map_minutes(kind: String) -> int:
	## Minutes a match on this map runs (the Daily map's depends on its day).
	if kind == "daily":
		kind = String(LfSim.daily_opts(Game._today())["map"])
	return int(MAP_MIN.get(kind, 10))


func _picking() -> bool:
	return sim != null and sim.picking()


func _unlocked_map(id: String) -> bool:
	return Game.lf_unlocked(id) or id == "island" or id == "archipelago"


func _unlocked_mode(m: String) -> bool:
	return m == "ffa" or Game.lf_unlocked("team")


func _size_of(kind: String) -> String:
	## The old size names (LfSim's `size`, Game.lf_size): island and daily are small.
	return "small" if kind == "island" or kind == "daily" else "large"


func build_kinds() -> Array:
	## The kinds this match's sim can build and you have unlocked, in button order.
	var out: Array = []
	if sim == null:
		return out
	for k in sim.BUILD_KINDS:
		if k == "city" or k == "fort" or Game.lf_unlocked(String(k)):
			out.append(String(k))
	return out


func build_btn(kind: String) -> Button:
	return build_btns.get(kind) as Button


func first_kind() -> String:
	## The first build button's kind: the city.
	var ks := build_kinds()
	return String(ks[0]) if not ks.is_empty() else ""


func team_pips(p: int) -> int:
	return int(sim.team_of(p)) if int(sim.teams()) > 0 else 0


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
	map_kind = Game.lf_map()
	if map_kind not in MAP_IDS or not _unlocked_map(map_kind):
		map_kind = "island"
	mode = Game.lf_mode()
	if mode not in MODE_IDS or not _unlocked_mode(mode):
		mode = "ffa"
	send_pct = Game.lf_send()
	Game.game_reset.connect(func(): finished = true)   # r13: another game is open: this window's match isn't its own to close
	content.add_theme_constant_override("separation", 0)
	# A match still open in Game with no window running it was cut off (the
	# app closed mid-match without the window going): played, no pay, so
	# Home's pay reads today's real full or late pay again.
	var was_open := not Game.lf_open().is_empty()
	var rp0 := int(Game.lf_rank()["pts"])
	Game.lf_abandon()
	if was_open:
		var lost := rp0 - int(Game.lf_rank()["pts"])
		var note := "Your last match was left open: it counted as a loss"
		if lost > 0:
			note += " (-%d rank points)" % lost
		Kit.toast.call_deferred(note, true)
	_build_home()
	_build_profile()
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
	content.resized.connect(_fit_home)
	# Three groups: the name and profile, the pickers, today's pay. One column
	# stacks them; a phone held sideways puts the pickers on the right, first
	# in view (the strip is only ~140 tall), the rest on the left (_lay_home).
	home_cols = BoxContainer.new()
	home_cols.vertical = true
	home_cols.add_theme_constant_override("separation", 12)
	home_m.add_child(home_cols)
	home_l = VBoxContainer.new()
	home_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	home_l.add_theme_constant_override("separation", 12 if not Kit.desktop else 10)
	home_cols.add_child(home_l)
	home_r = VBoxContainer.new()
	home_r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	home_r.add_theme_constant_override("separation", 12)
	home_r.visible = false
	home_cols.add_child(home_r)
	for i in 3:
		var gv := VBoxContainer.new()
		gv.name = "HomeGroup%d" % i
		gv.add_theme_constant_override("separation", 12 if not Kit.desktop else 10)
		_home_groups.append(gv)
		home_l.add_child(gv)
	var col: VBoxContainer = _home_groups[0]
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
	var hcol := col
	hero_l.minimum_size_changed.connect(func():
		if is_instance_valid(hcol):
			Kit.layout_soon(hcol.queue_sort))   # restored to a narrow window, its second line sat under Profile
	# Your level and rank, and the way to the profile page.
	profile_b = _btn("Profile", false)
	profile_b.name = "ProfileBtn"
	profile_b.pressed.connect(func():
		if not held():
			go_profile())
	col.add_child(profile_b)
	# Difficulty, each with its 1st-place pay under it.
	col = _home_groups[1]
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
	# The map: a row of chips that wraps (a locked one says its level), then the mode.
	col.add_child(VidKit.caption("Map"))
	var mf := HFlowContainer.new()
	mf.name = "Maps"
	mf.add_theme_constant_override("h_separation", 6)
	mf.add_theme_constant_override("v_separation", 6)
	col.add_child(mf)
	for id in MAP_IDS:
		var c := LfProfile.Pick.new(String(MAP_NAMES[id]), "x min")
		c.name = "Map_" + String(id)
		c.pressed.connect(_on_pick_map.bind(String(id)))
		mf.add_child(c)
		map_chips[id] = c
	col.add_child(VidKit.caption("Mode"))
	var mh := HBoxContainer.new()
	mh.name = "Modes"
	mh.add_theme_constant_override("separation", 6)
	col.add_child(mh)
	for id in MODE_IDS:
		var c := LfProfile.Pick.new(String(MODE_NAMES[id]), "x")
		c.name = "Mode_" + String(id)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.pressed.connect(_on_pick_mode.bind(String(id)))
		mh.add_child(c)
		mode_chips[id] = c
	mode_note = AppWindow.line("", UI.sub(), Kit.fs_caption())
	mode_note.name = "ModeNote"
	col.add_child(mode_note)
	# Today, for the chosen difficulty.
	col = _home_groups[2]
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
	_lay_home()


func _build_profile() -> void:
	## The profile page (a phase of this window) and its Back bar.
	profile = LfProfile.new()
	profile.visible = false
	profile.looked.connect(_on_looked)
	content.add_child(profile)
	profile_foot = PanelContainer.new()
	profile_foot.name = "ProfileBar"
	var sb := UI.box(PcLook.WELL, 0, AppWindow.pad(), 10)
	sb.border_width_top = 1
	sb.border_color = UI.DIM
	profile_foot.add_theme_stylebox_override("panel", sb)
	profile_foot.visible = false
	content.add_child(profile_foot)
	profile_back_b = _btn("Back", false)
	profile_back_b.name = "ProfileBack"
	profile_back_b.pressed.connect(func():
		if not held():
			go_home())
	profile_foot.add_child(profile_back_b)


func _on_looked() -> void:
	_apply_look()


func _apply_look() -> void:
	## Your border colour, pattern and flag onto the map (the end card too).
	if view != null:
		view.set_look(profile.current_look())


func _lay_home() -> void:
	## A phone held sideways (Kit.short): two columns, the name, profile and
	## today's pay on the left, Difficulty, Map and Mode on the right; else one.
	var two := Kit.short and not Kit.desktop and Kit.units.x >= SIDE_MIN_W
	if two == _home_two and home_l != null and _home_groups[0].get_parent() != null:
		return
	_home_two = two
	for gv in _home_groups:
		(gv as Control).get_parent().remove_child(gv)
	home_l.add_child(_home_groups[0])
	if two:
		home_l.add_child(_home_groups[2])
		home_r.add_child(_home_groups[1])
	else:
		home_l.add_child(_home_groups[1])
		home_l.add_child(_home_groups[2])
	home_r.visible = two
	home_cols.vertical = not two
	home_cols.add_theme_constant_override("separation", 16 if two else 12)
	if home_scroll != null:
		_fit_home()


func _fit_home() -> void:
	## A wide window centres the column (at most HOME_W across, a third more
	## in two columns).
	var pad := AppWindow.pad()
	var room := content.size.x   # not the home list's: hidden under Profile, it keeps its old size
	var w := HOME_W * 1.5 if _home_two else HOME_W
	hero_l.visible = not _home_two or room >= 560.0   # a narrow strip keeps the name and the profile in view
	var side := maxi(pad, int((room - w) * 0.5))
	for k in ["margin_left", "margin_right"]:
		home_m.add_theme_constant_override(k, side)
	home_m.add_theme_constant_override("margin_top", 8 if _home_two else pad)
	home_m.add_theme_constant_override("margin_bottom", 8 if _home_two else pad)
	if play_b == null or profile_back_b == null:
		return
	var wide := room > HOME_W + pad * 2.0 and not _home_two
	play_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if wide else Control.SIZE_FILL
	play_b.custom_minimum_size.x = HOME_W if wide else 0.0
	profile_back_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if wide else Control.SIZE_FILL
	profile_back_b.custom_minimum_size.x = HOME_W if wide else 0.0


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
	top_m = tm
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
	troop_bar = LfProfile.Bar.new()
	troop_bar.name = "TroopBar"
	troop_bar.mark = 0.5   # troops grow fastest about here
	troop_bar.custom_minimum_size.y = 6
	tv.add_child(troop_bar)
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
	if Kit.desktop:
		pause_b.tooltip_text = "Pause (key Space)"
	pause_b.pressed.connect(_on_pause)
	top.add_child(pause_b)
	# The map and what sits over it. A computer keeps a rail beside it for
	# the chips and the feed.
	stage_row = HBoxContainer.new()
	stage_row.name = "StageRow"
	stage_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_row.add_theme_constant_override("separation", 0)
	match_box.add_child(stage_row)
	stage = Control.new()
	stage.name = "Stage"
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage.clip_contents = true
	stage_row.add_child(stage)
	view = LfView.new()
	view.name = "Map"
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.tapped.connect(_on_map)
	view.hovered.connect(_on_hover)
	view.view_changed.connect(_on_view_changed)
	stage.add_child(view)
	# Chips over the map's top (a computer: in the rail): your attacks (tap to
	# pull back), ones at you, a truce or alliance offer, your truce, being
	# marked, a strike.
	chips = HFlowContainer.new()
	chips.name = "Chips"
	chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chips.add_theme_constant_override("h_separation", 4)
	chips.add_theme_constant_override("v_separation", 0)
	feed = LfFeed.new()
	feed.name = "Feed"
	if Kit.desktop:
		rail = VBoxContainer.new()
		rail.name = "Rail"
		rail.custom_minimum_size.x = RAIL_W
		rail.add_theme_constant_override("separation", 8)
		var rm := MarginContainer.new()
		rm.name = "RailBox"
		for k in ["margin_left", "margin_right"]:
			rm.add_theme_constant_override(k, 8)
		rm.add_theme_constant_override("margin_top", 6)
		rm.add_child(rail)
		stage_row.add_child(rm)
		chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rail.add_child(chips)
		feed.from_top = true
		feed.size_flags_vertical = Control.SIZE_EXPAND_FILL
		feed.custom_minimum_size.y = 120
		rail.add_child(feed)
	else:
		stage.add_child(feed)
		chips.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		chips.offset_left = 6
		chips.offset_right = -6
		stage.add_child(chips)
	# The spawn pick banner (before the clock starts).
	pick_box = PanelContainer.new()
	pick_box.name = "PickBox"
	pick_box.add_theme_stylebox_override("panel", UI.box(Color(UI.INK, 0.9), Kit.radius(), 14, 6))
	pick_box.visible = false
	stage.add_child(pick_box)
	var ph := HBoxContainer.new()
	ph.add_theme_constant_override("separation", 10)
	pick_box.add_child(ph)
	pick_l = UI.label("", Kit.fs_secondary(), UI.TEXT, true)
	pick_l.name = "PickText"
	pick_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pick_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ph.add_child(pick_l)
	pick_start_b = _btn("Start", true)
	pick_start_b.name = "PickStart"
	pick_start_b.custom_minimum_size.x = 84
	pick_start_b.pressed.connect(_on_pick_start)
	ph.add_child(pick_start_b)
	# Fit (while zoomed in) at the map's bottom right.
	fit_b = _btn("Fit", false)
	fit_b.name = "Fit"
	fit_b.visible = false
	fit_b.custom_minimum_size = Vector2(56, 48 if not Kit.desktop else 32)
	fit_b.tooltip_text = "Show the whole map"
	fit_b.pressed.connect(func(): view.fit_view())
	stage.add_child(fit_b)
	# The replay's bar (time, scrubber, Skip or Done) at the map's foot.
	replay_box = PanelContainer.new()
	replay_box.name = "ReplayBar"
	replay_box.add_theme_stylebox_override("panel", UI.box(Color(UI.INK, 0.9), Kit.radius(), 12, 4))
	replay_box.visible = false
	stage.add_child(replay_box)
	var rh := HBoxContainer.new()
	rh.add_theme_constant_override("separation", 8)
	replay_box.add_child(rh)
	replay_l = UI.label("", Kit.fs_secondary(), UI.TEXT, true)
	replay_l.name = "ReplayTime"
	replay_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rh.add_child(replay_l)
	replay_scrub = LfReplay.Scrub.new()
	replay_scrub.name = "ReplayScrub"
	replay_scrub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	replay_scrub.scrubbed.connect(_on_scrub)
	rh.add_child(replay_scrub)
	replay_done_b = _btn("Skip", false)
	replay_done_b.name = "ReplayDone"
	replay_done_b.custom_minimum_size.x = 72
	replay_done_b.pressed.connect(_end_replay)
	rh.add_child(replay_done_b)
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
	status_row = HBoxContainer.new()
	status_row.name = "StatusRow"
	status_row.add_theme_constant_override("separation", 0)
	match_box.add_child(status_row)
	sm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_row.add_child(sm)
	status_m = sm
	status_l = UI.label("", Kit.fs_caption(), UI.sub())
	status_l.name = "Status"
	status_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if Kit.desktop else TextServer.OVERRUN_NO_TRIMMING   # (a trim stops the wrap)
	sm.add_child(status_l)
	var bm := MarginContainer.new()
	bm.name = "Foot"
	for k in ["margin_left", "margin_right"]:
		bm.add_theme_constant_override(k, AppWindow.pad())
	bm.add_theme_constant_override("margin_top", 4)
	bm.add_theme_constant_override("margin_bottom", 10)
	match_box.add_child(bm)
	match_foot = bm
	# The slider on its own row, full width (a thumb needs room), then the
	# build buttons and Truce in a grid: three across on a phone, in a row on a computer.
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 6)
	bm.add_child(rows)
	send_bar = SendBar.new()
	send_bar.name = "Send"
	send_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	send_bar.value = send_pct
	send_bar.changed.connect(_on_send_changed)
	rows.add_child(send_bar)
	acts = GridContainer.new()
	acts.name = "Acts"
	acts.columns = 3 if not Kit.desktop else 6
	acts.add_theme_constant_override("h_separation", 8)
	acts.add_theme_constant_override("v_separation", 6)
	rows.add_child(acts)
	truce_b = _btn("Truce", false)
	truce_b.name = "Truce"
	if Kit.desktop:
		truce_b.tooltip_text = "Ask a rival not to attack (key T)"
	_small_font(truce_b)
	truce_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	truce_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	truce_b.pressed.connect(_on_truce)
	acts.add_child(truce_b)
	_rebuild_acts([])
	# A phone held sideways has no height for a foot under the map: the
	# status line, slider and builds move into a column beside it.
	side = VBoxContainer.new()
	side.name = "Side"
	side.custom_minimum_size.x = SIDE_W
	side.add_theme_constant_override("separation", 0)
	side.visible = false
	side_head = HBoxContainer.new()
	side_head.name = "SideHead"
	side_head.add_theme_constant_override("separation", 0)
	side.add_child(side_head)
	# The match holds the whole screen sideways or on a short phone (no rail or
	# title bar): Back is here, beside the status line.
	back_b = Glyph.new()
	back_b.kind = "back"
	back_b.name = "BackGlyph"
	back_b.visible = false
	back_b.pressed.connect(func():
		if not held():
			close_requested.emit())   # the window's close: asks "Leave match?" first
	status_row.add_child(back_b)
	status_row.move_child(back_b, 0)
	stage_row.add_child(side)
	Kit.layout_changed.connect(_on_layout)   # a method, so it goes with the window
	status_l.resized.connect(_fit_narrow)
	if not Kit.desktop:
		_fit_narrow()   # its room first, so the map is laid out (and painted) once
	resized.connect(_apply_short, CONNECT_DEFERRED)   # a height change alone sends no layout_changed
	_apply_short()


func _on_layout(_landscape: bool) -> void:
	_apply_short()
	_lay_home()


func _apply_short() -> void:
	## Kit.short (a phone sideways) on a phone: the foot goes beside the map and
	## the bar slims down; back on a tall screen it returns under the map.
	if side == null:
		return
	var on := Kit.short and not Kit.desktop and Kit.units.x >= SIDE_MIN_W
	var small := not on and not Kit.desktop and Kit.units.y < TALL_MIN
	if on == _side_on and small == _small:
		return
	_side_on = on
	_small = small
	for n in [back_b, status_m, match_foot, pause_b]:
		(n as Control).get_parent().remove_child(n)
	if on:
		side_head.add_child(back_b)
		side_head.add_child(status_m)
		side_head.add_child(pause_b)
		side.add_child(match_foot)
	else:
		top_m.get_child(0).add_child(pause_b)
		status_row.add_child(back_b)
		status_row.add_child(status_m)
		match_box.add_child(match_foot)
	side.visible = on and phase == "play"
	side_head.visible = side.visible   # a turn mid-match: Back, the status line and Pause live in it
	_sync_full.call_deferred()
	growth_l.visible = not on
	_fit_narrow()   # two lines beside the map; on a narrow window too
	top_m.add_theme_constant_override("margin_top", 2 if on else 4)
	top_m.add_theme_constant_override("margin_bottom", 2 if on else 4)
	status_m.add_theme_constant_override("margin_top", 0 if on else 6)
	status_m.size_flags_vertical = Control.SIZE_SHRINK_CENTER if on else Control.SIZE_FILL
	match_foot.add_theme_constant_override("margin_top", 2 if on else 4)
	match_foot.add_theme_constant_override("margin_bottom", 4 if on else 10)
	_fit_overlays.call_deferred()


func _fit_narrow() -> void:
	## A narrow window (a fold's cover screen, 280 wide) wraps the status line
	## instead of cutting it, and the growth line says "/s" (it was "+0.9 a s...").
	var was := _tiny
	_tiny = status_l.size.x < NARROW_W and status_l.size.x > 0.0
	# A phone wraps it too ("Tap again to pull back: you lose 12 of 48" was
	# cut), in a room of two lines so the map under a finger never moves.
	var wrap := not Kit.desktop or _side_on or _tiny
	status_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	# r5: a wrapping label that also trims is 1 px tall (the hint never showed)
	status_l.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING if wrap else TextServer.OVERRUN_TRIM_ELLIPSIS
	# (Two lines at most, three on a fold's cover: before it has its width it would ask for many.)
	status_l.max_lines_visible = -1 if Kit.desktop or _side_on else (3 if _tiny and status_l.size.x > 100.0 else 2)
	if not Kit.desktop and not _side_on:
		var fs := Kit.fs_caption()
		status_l.custom_minimum_size.y = ceilf(status_l.get_theme_font("font").get_height(fs)) * 2.0 + float(status_l.get_theme_constant("line_spacing")) + 1.0
	else:
		status_l.custom_minimum_size.y = 0.0
	if _tiny != was and sim != null and growth_l != null:
		_refresh_hud()


func _page() -> Control:
	## The phone page this window sits in (PcAppPage, not named: that would pull
	## its scripts in before the autoloads exist). Null on a computer.
	var n := get_parent()
	while n != null and not n.has_method("set_full"):
		n = n.get_parent()
	return n as Control


func full_window() -> bool:
	## A phone held sideways or a short one, in a match (or its end card): the match fills the
	## screen, no rail, header or title bar (PcAppPage.set_full).
	return (_side_on or _small) and phase != "home" and phase != "profile"


func _sync_full() -> void:
	if not is_inside_tree() and _page() == null:
		return
	var pg := _page()
	if pg != null:
		pg.call("set_full", full_window())
	if back_b != null:
		back_b.visible = full_window() and phase == "play"


func _rebuild_acts(kinds: Array) -> void:
	## One button per build kind this match offers (a new sim makes new ones),
	## Truce last. A phone's reads name over cost on two lines.
	for k in build_btns:
		var old: Button = build_btns[k]
		acts.remove_child(old)
		old.queue_free()
	build_btns = {}
	for kind in kinds:
		var b := _btn(String(BUILD_NAMES.get(kind, String(kind).capitalize())), false)
		b.name = String(BUILD_NAMES.get(kind, "Build"))
		_small_font(b)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.tooltip_text = String(BUILD_TIPS.get(kind, ""))
		if Kit.desktop:
			b.tooltip_text += " (key %s)" % OS.get_keycode_string(int(BUILD_KEYS[kind]))
		b.clip_text = true
		b.pressed.connect(func(): _on_build_btn(String(kind)))
		acts.add_child(b)
		build_btns[kind] = b
	acts.move_child(truce_b, acts.get_child_count() - 1)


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
	leave_l = l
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


const SNUG := 3.0            # a build button's side margins
const LEAVE_HOLD_MS := 700
var _leave_ms := -100000   # when Back opened "Leave match?"
var _still_at := 0.0       # Game's time up to which a still match's wait has been given back


func _standing() -> void:
	## Time the match stands still isn't match time: "Leave match?" (r12), and
	## a pause, a tip, a pick not begun, another window or app (r13). Leaving a
	## match played for a second took rank points once LF_MIN_S had gone by.
	var t := Game.now()
	if phase == "play" and not finished and _still_at > 0.0 and (not running() or (_pick_waits and _picking())):
		Game.lf_wait(t - _still_at)
	_still_at = t


func back_first() -> bool:
	## Back (or the window's close) mid-match pauses and asks first. Back
	## again, or Leave, leaves: the match counts as played with no pay. On the
	## profile page, or over a replay, Back goes one step back first.
	if phase == "profile":
		go_home()
		return true
	if replaying:
		_end_replay()
		return true
	if _leaving or phase != "play" or sim == null or finished or sim.over():
		return false
	if leave_box != null and leave_box.visible:
		if Kit.desktop:
			keep_playing()   # Esc again means "never mind": two quick Escs must not throw the match away
			return true
		return Time.get_ticks_msec() - _leave_ms < LEAVE_HOLD_MS   # r8: a double tap on Back asks, it never leaves
	if build_kind != "" or truce_mode or strike_mode:
		build_kind = ""   # Back first puts down an armed build, truce or strike
		truce_mode = false
		if strike_mode:
			_arm_strike(false)
		_say("")
		return true
	sim.paused = true
	var cost := leave_cost()
	leave_l.text = "Leave match? You'll lose this match." + (" It costs %d rank points." % cost if cost > 0 else "")
	leave_box.visible = true
	_standing()
	_leave_ms = Time.get_ticks_msec()
	feed.visible = false   # the question has the map's middle to itself
	_refresh_hud()
	view.queue_redraw()
	return true


func ask_before_going() -> bool:
	## A computer: a sidebar click, a section key or the mouse's back button
	## mid-match would take My PC and the match with it (played, no pay), so
	## "Leave match?" shows first. It stays up until Leave or Keep playing.
	if phase != "play" or sim == null or finished or sim.over():
		return false
	if leave_box.visible:
		return true
	build_kind = ""
	truce_mode = false
	if strike_mode:
		_arm_strike(false)
	return back_first()


func leave_cost() -> int:
	## The rank points leaving now costs (Game.lf_abandon: a paid Normal or Hard
	## match after LF_MIN_S), never more than you have.
	var o: Dictionary = Game.lf_open()
	if o.is_empty():
		return 0
	var paid_match := bool(o.get("full", false)) or bool(o.get("late", false))
	if not paid_match or not Game.lf_long_enough():
		return 0
	return mini(Game.lf_quit_cost(String(o.get("diff", ""))), int(Game.lf_rank()["pts"]))


func keep_playing() -> void:
	if leave_box == null or not leave_box.visible:
		return
	Kit.tick()
	_standing()
	leave_box.visible = false
	_shown_ms = Time.get_ticks_msec()   # r12: the map is under the finger now: a double tap sent troops
	feed.visible = phase == "play"
	if sim != null and not sim.over():
		sim.paused = false
	_refresh_hud()
	view.queue_redraw()


func leave_match() -> void:
	Kit.tick()
	_leaving = true
	_standing()
	leave_box.visible = false
	var pg := _page()
	if pg != null:
		pg.call("set_full", false)   # the window slides away whole
	var main := get_tree().root.get_node_or_null("Main")
	if main != null and not Kit.desktop:
		main.set("_last_push_ms", Time.get_ticks_msec())   # r12: a double tap opened the desktop icon behind it
	close_requested.emit()


func _build_tip() -> void:
	## A tip over the foot of the map (first Easy match): tap it, or the map, to go on.
	tip_panel = PanelContainer.new()
	tip_panel.name = "Tip"
	tip_panel.add_theme_stylebox_override("panel", UI.box(UI.TEXT, Kit.radius(), 16, 10))
	tip_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	tip_panel.custom_minimum_size.y = 48
	tip_panel.minimum_size_changed.connect(func(): Kit.layout_soon(_place_tip))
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
	# Two columns on a short stage (a phone sideways): the result on the left,
	# the XP and the story on the right; one column otherwise.
	card_cols = BoxContainer.new()
	card_cols.vertical = true
	card_cols.add_theme_constant_override("separation", 6)
	cv.add_child(card_cols)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 6)
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_cols.add_child(lv)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 6)
	rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_cols.add_child(rv)
	place_l = UI.display("", Kit.fs_title())
	place_l.name = "Place"
	place_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_child(place_l)
	reason_l = AppWindow.line("", UI.sub(), Kit.fs_caption())
	reason_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_child(reason_l)
	won_l = UI.label("", Kit.fs_figure(), UI.TEXT, true)
	won_l.name = "Paid"
	won_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_child(won_l)
	bonus_won_l = AppWindow.line("", UI.TEXT, Kit.fs_secondary())
	bonus_won_l.name = "BonusPaid"
	bonus_won_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_child(bonus_won_l)
	boost_won_l = AppWindow.line("", UI.TEXT, Kit.fs_secondary())
	boost_won_l.name = "BoostEarned"
	boost_won_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_child(boost_won_l)
	# Your Landfall XP: the total, what made it, the level bar, rank, unlocks.
	xp_box = VBoxContainer.new()
	xp_box.name = "XpBox"
	xp_box.add_theme_constant_override("separation", 2)
	rv.add_child(xp_box)
	xp_l = UI.label("", Kit.fs_body(), UI.TEXT, true)
	xp_l.name = "Xp"
	xp_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	xp_box.add_child(xp_l)
	parts_l = AppWindow.line("", UI.sub(), Kit.fs_caption())
	parts_l.name = "XpParts"
	parts_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	xp_box.add_child(parts_l)
	level_bar = LfProfile.Bar.new()
	level_bar.name = "LevelBar"
	xp_box.add_child(level_bar)
	level_l = AppWindow.line("", UI.TEXT, Kit.fs_caption())
	level_l.name = "LevelLine"
	level_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	xp_box.add_child(level_l)
	rank_l = AppWindow.line("", UI.TEXT, Kit.fs_caption())
	rank_l.name = "RankLine"
	rank_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	xp_box.add_child(rank_l)
	unlock_l = AppWindow.line("", UI.TEXT, Kit.fs_caption())
	unlock_l.name = "UnlockLine"
	unlock_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	xp_box.add_child(unlock_l)
	chal_l = AppWindow.line("", UI.UP, Kit.fs_caption())
	chal_l.name = "ChallengeLine"
	chal_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	xp_box.add_child(chal_l)
	# The story: everyone's land over the match, who they were, your numbers.
	chart = LfChart.new()
	chart.name = "Chart"
	chart.custom_minimum_size.y = 96
	rv.add_child(chart)
	legend = HFlowContainer.new()
	legend.name = "Legend"
	legend.alignment = FlowContainer.ALIGNMENT_CENTER
	legend.add_theme_constant_override("h_separation", 10)
	legend.add_theme_constant_override("v_separation", 0)
	rv.add_child(legend)
	story_l = AppWindow.line("", UI.sub(), Kit.fs_caption())
	story_l.name = "Story"
	story_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rv.add_child(story_l)
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	cv.add_child(gap)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card_row = row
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
	replay_b = _btn("Watch replay", false)
	replay_b.name = "ReplayBtn"
	replay_b.pressed.connect(func():
		if not held():
			start_replay())
	cv.add_child(replay_b)


func _place_tip() -> void:
	## Again whenever its words wrap anew: a resize measured it a line short.
	if not tip_panel.visible:
		return
	var s := stage.size
	tip_panel.reset_size()
	tip_panel.position = Vector2((s.x - tip_panel.size.x) * 0.5, maxf(6.0, s.y - tip_panel.size.y - 12.0))


func _fit_overlays() -> void:
	if stage == null:
		return
	var s := stage.size
	var m := 12.0
	# A phone sideways: the end card has the whole window (no bar over it).
	top_m.visible = not ((_side_on or _small) and card.visible)
	if tip_panel.visible:
		tip_panel.custom_minimum_size.x = maxf(0.0, minf(s.x - m * 2.0, CARD_W + 80.0))
		_place_tip()
	if card.visible:
		# A short, wide stage lays the card in two columns, buttons in one row.
		var two := _side_on and s.x >= 460.0
		card_cols.vertical = not two
		_card_shape(two, two or s.y < 300.0)
		card.custom_minimum_size.x = maxf(0.0, minf(s.x - m * 2.0, CARD_W * 1.5 if two else CARD_W))
		# A short stage: the chart shrinks, then the names, then the chart go.
		chart.visible = true
		legend.visible = true
		parts_l.visible = parts_l.text != ""
		rank_l.visible = rank_l.text != ""
		unlock_l.visible = unlock_l.text != ""
		chal_l.visible = chal_l.text != ""
		story_l.visible = true
		reason_l.visible = true
		boost_won_l.visible = _boost_waits()
		chart.custom_minimum_size.y = clampf(s.y * 0.2, 64.0, 120.0)
		card.reset_size()
		card.position = ((s - card.size) * 0.5).max(Vector2(m, m * 0.5))
		# Wrapped lines know their height only once laid out: measure again then.
		if is_inside_tree() and not get_tree().process_frame.is_connected(_fit_card_late):
			get_tree().process_frame.connect(_fit_card_late, CONNECT_ONE_SHOT)
	# The pick banner at the top, the replay bar at the foot, Fit and the feed in the corners.
	if pick_box.visible:
		pick_box.custom_minimum_size.x = maxf(0.0, minf(s.x - m * 2.0, CARD_W + 80.0))
		pick_box.reset_size()
		pick_box.position = Vector2((s.x - pick_box.size.x) * 0.5, m * 0.5)
	if replay_box.visible:
		replay_box.custom_minimum_size.x = maxf(0.0, minf(s.x - m * 2.0, CARD_W + 120.0))
		replay_box.reset_size()
		replay_box.position = Vector2((s.x - replay_box.size.x) * 0.5, s.y - replay_box.size.y - m * 0.5)
	fit_b.reset_size()
	fit_b.position = Vector2(s.x - fit_b.size.x - 8.0, s.y - fit_b.size.y - 8.0)
	if not Kit.desktop:
		var lh := float(Kit.fs_caption()) * 1.7 + 3.0
		var fw := maxf(0.0, s.x - 16.0 - (fit_b.size.x + 8.0 if fit_b.visible else 0.0))
		feed.position = Vector2(8.0, s.y - lh * float(LfFeed.MAX_LINES) - 8.0)
		feed.size = Vector2(fw, lh * float(LfFeed.MAX_LINES))
	if not Kit.desktop:
		# Chips sit under the pick banner, not behind it.
		chips.offset_top = (pick_box.position.y + pick_box.size.y + 4.0) if pick_box.visible else 4.0


func _card_shape(two: bool, compact: bool) -> void:
	## The end card's columns (two on a short wide stage), its padding and where
	## Watch replay sits (in the button row when space is tight).
	card_cols.vertical = not two
	card.add_theme_stylebox_override("panel", UI.box(UI.PANEL, Kit.radius(), 14 if compact else 20, 8 if compact else 18))
	_place_replay(two, compact)
	# Three in a row wider than the card's room (Extra text on a small phone)
	# cut Replay off at the side: it goes back under the other two.
	if compact and not two and card.get_combined_minimum_size().x > stage.size.x - 24.0:
		_place_replay(two, false)
	_card_two = two
	_card_compact = compact


func _place_replay(two: bool, in_row: bool) -> void:
	var want: Control = card_row if in_row else card_row.get_parent()
	if replay_b.get_parent() != want:
		replay_b.get_parent().remove_child(replay_b)
		want.add_child(replay_b)
	replay_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL if in_row else Control.SIZE_FILL
	replay_b.text = "Replay" if in_row and not two else "Watch replay"
	for b in [again_b, home_b, replay_b]:
		if in_row and not two:
			b.add_theme_font_size_override("font_size", Kit.fs_secondary())
		else:
			b.remove_theme_font_size_override("font_size")


func _fit_card_late() -> void:
	if card == null or not card.visible or stage == null:
		return
	var s := stage.size
	var m := 12.0
	card.reset_size()
	# Too tall for the stage: the least important lines go first, and only a
	# line whose going makes the card shorter (in two columns the taller column
	# sets the height, so a line in the other one stays unless it is needed
	# later). A second pass tries the lines the first one found no use for.
	var order := [legend, chart, story_l, parts_l, boost_won_l, reason_l, rank_l, unlock_l, chal_l]
	var shown := []
	for n in order:
		if (n as Control).visible:
			shown.append(n)
	var hid_one := true
	while hid_one and card.size.y > s.y - m:
		hid_one = false
		for hide in order:
			if card.size.y <= s.y - m:
				break
			var c := hide as Control
			if not c.visible:
				continue
			if hide == rank_l and not _card_compact:
				_card_shape(_card_two, true)   # tighter first, before any unlock or challenge line goes
				card.reset_size()
				if card.size.y <= s.y - m:
					break
			var before := card.size.y
			c.visible = false
			card.reset_size()
			if card.size.y >= before - 0.5:
				c.visible = true   # it was not the one holding the card up
				card.reset_size()
			else:
				hid_one = true
	# What a later hide made room for comes back, the most important first.
	for i in range(order.size() - 1, -1, -1):
		var c := order[i] as Control
		if c.visible or not shown.has(c):
			continue
		c.visible = true
		card.reset_size()
		if card.size.y > s.y - m:
			c.visible = false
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
	var prof := p == "profile"
	home_scroll.visible = home
	foot.visible = home
	profile.visible = prof
	profile_foot.visible = prof
	match_box.visible = not home and not prof
	pause_b.visible = p == "play"
	fit_b.visible = p == "play" and view.zoomed() and not replaying
	match_foot.visible = p == "play"
	side.visible = _side_on and p == "play"
	side_head.visible = side.visible
	chips.visible = p == "play"
	feed.visible = p == "play"
	if rail != null:
		rail.get_parent().visible = p == "play"
	status_l.visible = p == "play"
	# A phone's toasts sit at the map's foot in a match, off the time, troops and land.
	if p == "play" and not stage.is_in_group("pc_toast_foot"):
		stage.add_to_group("pc_toast_foot")
	elif p != "play" and stage.is_in_group("pc_toast_foot"):
		stage.remove_from_group("pc_toast_foot")
	card.visible = p == "end" and not replaying
	view.dim = p == "end" and not replaying
	if home or prof:
		view.set_sim(null)
		pick_box.visible = false
		fit_b.visible = false
		replay_box.visible = false
	if prof:
		profile.refresh()
	_sync_full.call_deferred()
	_fit_overlays.call_deferred()
	refresh_app()


# ---- home ----------------------------------------------------------------------------

func refresh_app() -> void:
	if phase == "home":
		_refresh_home()
	elif phase == "play":
		_refresh_hud()
	elif phase == "end":
		boost_won_l.visible = boost_won_l.visible and _boost_waits()


func _boost_waits() -> bool:
	## r14: the x2 goes when the day ends: the card promised it past midnight.
	return bool(paid.get("boost", false)) and Game.lf_boost_have()


func _on_pick_map(id: String) -> void:
	if held():
		return
	if not _unlocked_map(id):
		_no(map_chips[id], "%s unlocks at level %d" % [MAP_NAMES[id], Game.lf_unlock_level(id)])
		return
	if not Game.lf_set_map(id):
		_no(map_chips[id], "Can't pick %s yet" % MAP_NAMES[id])
		return
	Kit.tick()
	map_kind = id
	refresh_app()


func _on_pick_mode(id: String) -> void:
	if held():
		return
	if map_kind == "daily":
		_no(mode_chips[id], "The daily map sets its own mode")
		return
	if not _unlocked_mode(id):
		_no(mode_chips[id], "Team games unlock at level %d" % Game.lf_unlock_level("team"))
		return
	if not Game.lf_set_mode(id):
		_no(mode_chips[id], "Can't pick that mode yet")
		return
	Kit.tick()
	mode = id
	refresh_app()


func _daily_opts() -> Dictionary:
	## Today's map, rivals and teams (LfSim.daily_opts, the same for everyone that day).
	return LfSim.daily_opts(Game._today())


const FULL_DAY := "Paid in full today"   # the day's cap is reached (Data.LF_DAY_CAP_H)


func _refresh_home() -> void:
	var where := String(MAP_WHERE.get(map_kind, "the island"))
	var mins := map_minutes(map_kind)
	hero_l.text = "Grow your troops, push your borders, hold %d%% of %s. %s a match." % [int(round(LfSim.WIN_SHARE * 100.0)), where, ("%d minutes" % mins) if mins > 0 else "A new map each day"]
	for i in DIFFS.size():
		(pay_ls[i] as Label).text = "1st " + Game.money_short(Game.lf_quote(String(DIFFS[i]), 1))
	for id in MAP_IDS:
		var c: LfProfile.Pick = map_chips[id]
		var locked := not _unlocked_map(String(id))
		c.locked = locked
		c.selected = id == map_kind
		c.sub = "Level %d" % Game.lf_unlock_level(String(id)) if locked else ("%d min" % map_minutes(String(id)) if map_minutes(String(id)) > 0 else "Today")
		c.queue_redraw()
	var daily := map_kind == "daily"
	for id in MODE_IDS:
		var c: LfProfile.Pick = mode_chips[id]
		var locked := not _unlocked_mode(String(id))
		c.locked = locked or (daily and id != _daily_mode())
		c.selected = id == (_daily_mode() if daily else mode)
		c.sub = ("Level %d" % Game.lf_unlock_level("team") if locked else ("Alone" if id == "ffa" else "With bots"))
		c.queue_redraw()
	mode_note.text = "Today's map sets the teams." if daily else ("You and bot allies against other teams. Allies share the win." if mode == "team" else "Everyone for themselves.")
	profile_b.text = "Profile  ·  Level %d  ·  %s" % [Game.lf_level(), String(Game.lf_rank()["name"])]
	VidKit.set_pair(pay_l, Game.money_short(Game.lf_quote(diff, 1)))
	var bq := Game.lf_bonus_quote(diff)
	VidKit.set_pair(bonus_l, "Claimed today" if Game.lf_daily_done(diff) else (FULL_DAY if bq <= 0.0 else "+" + Game.money_short(bq)))
	var left := Game.lf_full_left()
	if Game.lf_cap_left() <= 0.0:
		VidKit.set_pair(full_l, FULL_DAY)
	elif left > 0:
		VidKit.set_pair(full_l, "%d %s left today" % [left, "match" if left == 1 else "matches"])
	elif Game.lf_share_next() > 0.0:
		VidKit.set_pair(full_l, "Used up: %d%% pay now" % int(round(Data.LF_LATE_SHARE * 100.0)))
	else:
		var bonus_open := DIFFS.any(func(d): return Game.lf_bonus_quote(String(d)) > 0.0)
		VidKit.set_pair(full_l, "No match pay today." + (" First win bonuses still pay." if bonus_open else ""))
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


func _daily_mode() -> String:
	return "team" if int(_daily_opts().get("teams", 0)) > 0 else "ffa"


func _on_boost() -> void:
	if not BusinessPage.once(boost_b):
		return
	if Game.lf_boost_start():
		AppWindow.bought()
		Kit.toast("Income " + boost_words(), true)
	else:
		_no(boost_b, "No x2 to start today")
	refresh_app()


func _on_play() -> void:
	if held() or not BusinessPage.once(play_b):
		return   # r12: held() as every other button here: a double tap on Profile's Back or the card's Home started a match
	start_match(diff, play_b)


func _on_again() -> void:
	if not BusinessPage.once(again_b) or held():
		return
	start_match(match_diff, again_b)


func match_opts() -> Dictionary:
	## What this match asks of LfSim (opts in the 1.12 contract): the map, the
	## teams, your perk from your level, the buildings you have unlocked, and
	## the spawn pick. Today's map for Daily.
	var o := {"map": map_kind, "pick": true}
	if map_kind == "daily":
		o.merge(_daily_opts(), true)
	elif mode == "team":
		var big := map_kind == "continent"
		o["teams"] = 3 if big else 2
		o["allies"] = 2 if big else 1
		# Even teams: every side is the size of yours (the bots are balanced for it).
		o["rivals"] = (int(o["allies"]) + 1) * int(o["teams"]) - 1
	o["perk"] = Game.lf_perks(diff)
	var builds: Array = []
	for k in ["city", "fort", "port", "factory", "bombard"]:
		if k == "city" or k == "fort" or Game.lf_unlocked(String(k)):
			builds.append(k)
	o["builds"] = builds
	return o


func _new_sim(seed: int, d: String, opts: Dictionary) -> LfSim:
	return LfSim.new(int(opts.get("seed", seed)), d, -1, _size_of(map_kind), opts)


func start_match(d: String, from: Control) -> void:
	## Opens a match with Game (it counts the play and gives the seed), then
	## the sim. The callers guard the tap with BusinessPage.once().
	var seed := Game.lf_start(d)
	if seed == 0:
		_no(from, "Can't start a match now")
		return
	Kit.tick()
	_leave_replay()
	sim = _new_sim(seed, d, match_opts())
	match_diff = d
	finished = false
	paid = {}
	truce_mode = false
	strike_mode = false
	build_kind = ""
	aim = -1
	aim_cell = -1
	_break_ms = -100000
	_ally_ask_ms = -100000
	_ally_break_ms = -100000
	_pull_ms = -100000
	_hud_acc = HUD_S
	_chip_keys = []
	view.set_look(profile.current_look())
	view.set_sim(sim)
	feed.clear()
	_rebuild_acts(build_kinds())
	_was_picking = _picking()
	_pick_waits = int(Game.lf_stats()["played"]) <= 1   # lf_start has counted this one
	_say("")
	tip_i = 0 if d == "easy" and not Game.lf_tutorial_seen() else -1
	tip_one = d == "normal" and not Game.lf_half_seen()
	if tip_one:
		tip_i = TIP_HALF
	_low_taps = 0
	_show("play")
	_show_tip()
	_update_pick()


func go_home() -> void:
	_leave_replay()
	sim = null
	tip_i = -1
	tip_panel.visible = false
	_show("home")


func go_profile() -> void:
	_show("profile")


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
	## The sim moves only now: a match on, the window showing, no tip (the
	## pick phase counts down under no tip), not paused, no replay.
	return phase == "play" and sim != null and (tip_i < 0 or _picking()) and not sim.paused and is_visible_in_tree()


func _process(delta: float) -> void:
	_standing()
	if phase == "home":
		if Game.lf_boost_active() and is_visible_in_tree():
			_home_acc += delta
			if _home_acc >= 1.0:
				_home_acc = 0.0
				boost_l.text = "On: %s left" % clock(Game.lf_boost_left())
		return
	if sim == null or not is_visible_in_tree():
		return
	if replaying:
		_tick_replay(delta)
		return
	if view.img == null or not running():
		view.pull()   # the first paint (or a new size) even while a tip shows
	if not running():
		view.tick(delta)   # a fade under way finishes
		return
	# A waiting pick gives the sim no time: only Start begins it.
	sim.advance(0.0 if _pick_waits and _picking() else minf(delta, 0.25))
	view.pull()
	view.tick(delta)
	feed.tick(delta)
	for e in sim.events():
		_on_event(e as Dictionary)
	if _was_picking and not _picking():
		_after_pick()
	_hud_acc += delta
	if _hud_acc >= HUD_S:
		_hud_acc = 0.0
		_refresh_hud()
		view.labels()
	if sim.over() or not bool((sim.players[1] as Dictionary).get("alive", true)):
		finish()


func _name_of(p: int) -> String:
	return "You" if p == 1 else player_name(p)


func _refresh_hud() -> void:
	if sim == null:
		return
	if strike_mode and not _has_bombard():   # lost while aiming: nothing left to fire
		_arm_strike(false)
		_say("You lost your bombard")
		return
	time_l.text = clock(sim.time_left())
	var cap: float = sim.cap(1)
	troops_l.text = "%s / %s" % [short(sim.troops(1)), short(cap)]
	troop_bar.value = clampf(sim.troops(1) / maxf(1.0, cap), 0.0, 1.0)
	troop_bar.queue_redraw()
	growth_l.text = _full_words() if sim.troops(1) >= cap * 0.98 else ("+%s/s" if _tiny else "+%s a second") % rate(sim.growth(1))
	land_l.text = "%d%% land" % int(floor(sim.share(1) * 100.0))
	gold_l.text = "%s gold +%s/s" % [short(sim.gold(1)), rate(sim.gold_rate(1))]
	pause_b.set_play(sim.paused)
	paused_l.visible = sim.paused and phase == "play" and not leave_box.visible
	view.dim = phase == "end" and not replaying or (sim.paused and phase == "play")
	_send_troops()
	_refresh_acts()
	_refresh_chips()
	feed.set_feed(sim.feed(), sim.elapsed(), _name_of)
	_update_pick()
	if Time.get_ticks_msec() - _say_ms > SAY_MS:
		_hint()


func _update_pick() -> void:
	## The spawn pick banner: "Tap land to pick your start" and the seconds left.
	var on := phase == "play" and _picking() and not leave_box.visible   # r12: its Start ran the match behind "Leave match?"
	if on:
		var left := 0 if _pick_waits else int(ceil(sim.pick_left()))
		pick_l.text = tx(("Tap to pick your start\nStarts in %ds" % left) if left > 0 else "Tap to pick your start")
	if pick_box.visible != on:
		pick_box.visible = on
		_fit_overlays.call_deferred()
	elif on:
		_fit_overlays.call_deferred()


func _on_pick_start() -> void:
	if phase != "play" or sim == null or held() or not _picking() or leave_box.visible:
		return
	Kit.tick()
	sim.paused = false   # r8: hidden while picking, it came back paused and Start alone didn't start
	sim.begin()
	_shown_ms = Time.get_ticks_msec()   # r12: as keep_playing()
	_after_pick()


func _after_pick() -> void:
	## The clock starts: the banner goes, the first tips show, the flag stays.
	_was_picking = false
	view.pull()
	view.labels()
	_update_pick()
	_show_tip()
	_say("")
	_refresh_hud()


func _full_words() -> String:
	## "Full: send some", or "Full" where that would be cut (a narrow phone).
	var t := "Full: send some"
	var w := growth_l.get_theme_font("font").get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, growth_l.get_theme_font_size("font_size")).x
	return "Full" if growth_l.size.x > 1.0 and w > growth_l.size.x else t


func _refresh_acts() -> void:
	## Each build button shows its cost; dimmed when you can't pay, gold-edged
	## when armed. Truce says its seconds, or Cancel, or Break.
	var rad := 8 if Kit.desktop else 24
	for kind in build_btns:
		var b: Button = build_btns[kind]
		var cost: float = sim.build_cost(1, kind)
		var nm := String(BUILD_NAMES.get(kind, kind))
		b.text = ("%s %s" % [nm, short(cost)]) if Kit.desktop else ("%s\n%s" % [nm, short(cost)])
		if build_kind == kind:
			UI.paint(b, Color(LfLook.GOLD, 0.14), LfLook.GOLD, rad, LfLook.GOLD)
		elif sim.gold(1) < cost:
			UI.paint_off(b, rad)
		else:
			UI.paint_outline(b, UI.TEXT, rad)
		_snug(b)
	var tw: int = sim.truce_with(1)
	if truce_mode:
		truce_b.text = "Cancel"
	elif tw > 0 and _break_armed():
		truce_b.text = "Break"
	elif tw > 0:
		truce_b.text = "%ds" % int(ceil(sim.truce_left(1)))
	else:
		truce_b.text = "Truce"


static func _snug(b: Button) -> void:
	## Six buttons share a narrow row: small side margins, and the caption size
	## where a word still doesn't fit, so "Factory" and "Bombard" are whole
	## (sideways they read "Fact" and "Bom").
	if b.get_theme_stylebox("normal").content_margin_left != SNUG:
		for st in ["normal", "hover", "pressed", "disabled"]:
			var sb := b.get_theme_stylebox(st)
			sb.content_margin_left = SNUG
			sb.content_margin_right = SNUG
	if not b.has_meta("fs"):
		b.set_meta("fs", b.get_theme_font_size("font_size"))
	var fs := int(b.get_meta("fs"))
	var room := b.size.x - SNUG * 2.0
	for line in b.text.split("\n"):
		if room > 0.0 and b.get_theme_font("font").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
			fs = mini(fs, Kit.fs_caption())
	if b.get_theme_font_size("font_size") != fs:
		b.add_theme_font_size_override("font_size", fs)


func _break_armed() -> bool:
	return Time.get_ticks_msec() - _break_ms < BREAK_MS


func _ally_ask_armed() -> bool:
	return Time.get_ticks_msec() - _ally_ask_ms < BREAK_MS


func _ally_break_armed() -> bool:
	return Time.get_ticks_msec() - _ally_break_ms < BREAK_MS


func _hint() -> void:
	## The status line when no message is up: what a tap would do now.
	if status_l == null or sim == null:
		return
	var t := ""
	if _picking():
		t = "Tap open land to move your start, or press Start"
	elif strike_mode:
		t = "Tap a target inside the ring" + ((" (%s gold)" % short(strike_cost())) if strike_cost() > 0.0 else "")
	elif build_kind != "":
		t = "Tap your land to build a %s (%s gold)" % [String(BUILD_NAMES.get(build_kind, build_kind)).to_lower(), short(sim.build_cost(1, build_kind))]
	elif truce_mode:
		t = "Tap a rival to ask for a truce"
	elif aim >= 0:
		t = aim_words(aim, aim_cell)
	if t == "":
		t = "Tap land next to yours to send troops"
	status = ""
	status_l.text = tx(t)
	status_l.add_theme_color_override("font_color", UI.sub())


func strike_cost() -> float:
	var gs: GDScript = LfSim
	return float(gs.get_script_constant_map().get("STRIKE_GOLD", 0.0))


func aim_words(target: int, cell: int) -> String:
	## "Send 45 at Ash, Raider: about 14 cells" (sim.estimate), or the boat
	## a tap there would send.
	var n := int(sim.troops(1) * send_frac())   # rounded down, as the slider says
	if target == -2:
		return "Boat with %d to %s" % [n, who(int(sim.owner[cell])) if cell >= 0 else "that shore"]
	if target < 0:
		return ""
	var cells = sim.estimate(1, target, send_frac())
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
	status_l.text = tx(t)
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
	var q := int(e.get("q", 0))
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
		"struck":
			view.boom(int(e.get("cell", -1)))
			if p == 1:
				var hit := int(e.get("hit", 0))
				if hit == 1 or (hit > 0 and int(e.get("n", 0)) == 0 and (sim.allied(1, hit) or sim.truce_between(1, hit))):
					_say("Your shell did no harm: that land is %s now" % ("yours" if hit == 1 else "a friend's"))
				else:
					_say("Your shell hit %s" % (player_name(hit) if hit > 0 else "open land"))
			elif int(e.get("hit", 0)) == 1:
				_say("%s struck your land" % who(p), true)
		"trade":
			if p == 1 or q == 1:
				_say("Trade boat paid %d gold" % int(e.get("gold", 0)))
		"sunk":
			if q == 1:
				_say("%s sank your %s" % [who(p), "trade boat" if bool(e.get("trade", true)) else "boat"], true)
		"ally_made":
			if p == 1 or q == 1:
				_say("Allied with %s. You win together" % who(q if p == 1 else p))
			_refresh_chips()
		"ally_no":
			_say("%s refused an alliance" % who(p))
		"traitor":
			if p == 1:
				_say("You broke the alliance. You're a traitor for %ds" % int(ceil(maxf(float(sim.traitor_left(1)), 1.0))), true)
			elif q == 1:
				_say("%s broke your alliance" % who(p), true)
			_refresh_chips()
		"spawn":
			if p == 1:
				view.pull()


func _on_view_changed() -> void:
	fit_b.visible = view.zoomed() and phase == "play" and not replaying
	_fit_overlays.call_deferred()


func _on_map(cell: int, at: Vector2) -> void:
	if phase != "play" or sim == null or held():
		return
	if _picking():
		_pick_at(cell, at)
		return
	if tip_i >= 0:
		next_tip()
		return
	if sim.paused:
		_no(view, "Paused")
		return
	if strike_mode:
		_strike_at(cell, at)
		return
	if build_kind != "":
		_build_at(cell, at)
		return
	if truce_mode:
		_truce_at(at)
		return
	# A trade boat of a rival, in reach of your port: a tap sinks it.
	var bi := view.boat_index_at(at, false)
	if bi >= 0 and (sim.can_sink(1, bi) or _target_at(cell, at, false) < 0):   # r8: one out of reach never blocks an attack
		_sink(bi)
		return
	# Your truce partner's land: a first tap warns, a second breaks the truce.
	var tw: int = sim.truce_with(1)
	if tw > 0 and cell >= 0 and int(sim.owner[cell]) == tw:
		_break_tap(view)
		return
	if Time.get_ticks_msec() - _struck_ms < HOLD_MS:   # the second tap of a double tap never sends troops
		return
	var over_sea := _over_sea(at)
	var target := -1 if over_sea else _target_at(cell, at, false)
	if target < 0:
		if _boat_at(cell, at):
			return
		if over_sea or _boats_out(at):
			_no(view, _why_no_boat(at))
			return
		_target_at(cell, at, true)   # says why nothing went
		return
	if target > 0 and sim.allied(1, target):
		_no(view, "%s is your %s" % [player_name(target), "teammate" if sim.teams() > 0 else "ally"])
		return
	if target > 0 and sim.truce_between(1, target):   # your side of the border with your truce partner
		_break_tap(view)
		return
	var est := aim_words(target, cell)
	var low: bool = sim.troops(1) < sim.cap(1) * LOW_FILL
	if sim.attack(1, target, send_frac()):
		Kit.tick()
		aim = target
		aim_cell = cell
		if low or sim.troops(1) < sim.cap(1) * LOW_LEFT:
			_low_taps += 1
			low = _low_taps % LOW_EVERY == 1
		_say(LOW_WORDS if low else est.replace("Send ", "Sent "))
		_refresh_hud()
	elif sim.attack_count(1) >= LfSim.ATTACK_CAP and not sim.attacking(1, target):
		_no(view, "%d attacks at once at most" % LfSim.ATTACK_CAP)
	else:
		_no(view, "Too few troops to send")


func _pick_at(cell: int, at: Vector2) -> void:
	## The pick phase: a tap on land moves your start there.
	var c := -1
	for k in view.cells_near(at, view.reach(1.0)):
		if sim.terrain[int(k)] != LfSim.SEA:
			c = int(k)
			break
	if c < 0:
		_no(view, "Tap land to pick your start")
		return
	if int(sim.owner[c]) == 1:
		_say("That's your start. Press Start, or tap another place")
		return
	if sim.move_spawn(c):
		Kit.tick()
		view.pull()
		view.labels()
		_say("Start moved")
	elif int(sim.owner[c]) > 0:
		_no(view, "A rival's land. Pick open land")
	elif not sim.can_spawn(c):
		_no(view, "Too close to a rival")
	else:
		_no(view, "Can't start there")


func _sink(idx: int) -> void:
	## A tap on an enemy trade boat.
	if sim.can_sink(1, idx):
		if sim.sink(1, idx):
			Kit.tick()
			_say("You sank a trade boat")
			_refresh_hud()
		return
	_no(view, "Your port must be near it to sink a trade boat")


func _strike_at(cell: int, at: Vector2) -> void:
	## A strike is armed: a tap names the target. Say why when it can't go.
	var c := -1
	for k in view.cells_near(at, view.reach(1.0)):
		if sim.terrain[int(k)] != LfSim.SEA:
			c = int(k)
			break
	if c < 0:
		_no(view, "Tap land inside the ring")
		return
	if sim.can_strike(1, c):
		if sim.strike(1, c):
			Kit.tick()
			_struck_ms = Time.get_ticks_msec()
			_arm_strike(false)
			_say("Shell away. It lands in a few seconds")
			_refresh_hud()
		return
	if float(sim.strike_reload(1)) > 0.0:
		_no(view, "Reloading: %ds" % int(ceil(float(sim.strike_reload(1)))))
	elif sim.gold(1) < strike_cost():
		_no(view, "A strike costs %s gold" % short(strike_cost()))
	elif int(sim.owner[c]) == 1 or sim.allied(1, int(sim.owner[c])):
		_no(view, "That's yours or an ally's")
	elif sim.truce_between(1, int(sim.owner[c])):
		_no(view, "You have a truce with %s" % player_name(int(sim.owner[c])))
	else:
		_no(view, "Out of range: tap inside the ring")


func _arm_strike(on: bool) -> void:
	strike_mode = on
	if on:
		build_kind = ""
		truce_mode = false
	view.set_strike(on)
	_say_ms = -100000
	_chip_keys = []
	_refresh_hud()


func _on_hover(cell: int, at: Vector2) -> void:
	## A computer: the land under the mouse says what a click would send.
	if phase != "play" or sim == null:
		return
	view.hover_col = LfLook.GOLD if build_kind != "" else Color(UI.TEXT, 0.7)
	aim = -1
	aim_cell = cell
	if cell >= 0 and build_kind == "" and not truce_mode and not strike_mode and not _picking():
		aim = -1 if _over_sea(at) else _target_at(cell, at, false)
		if aim > 0 and (sim.allied(1, aim) or sim.truce_between(1, aim)):
			return _hover_friend(aim)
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
		_no(view, "Tap land next to yours")
	elif int(sim.owner[cell]) == 1:
		_no(view, "That's yours. Tap land next to it")
	elif int(sim.owner[cell]) == 0:
		_no(view, "Not next to your land yet")
	else:
		_no(view, "No border with %s yet" % player_name(int(sim.owner[cell])))
	return -1


func _hover_friend(p: int) -> void:
	## The mouse over a friend's land: a click sends nothing there.
	aim = -1
	if Time.get_ticks_msec() - _say_ms > SAY_MS:
		_say_ms = -100000
		_hint()
		status_l.text = tx("%s is your %s" % [player_name(p), "truce partner" if not sim.allied(1, p) else ("teammate" if sim.teams() > 0 else "ally")])


func _shore_near(at: Vector2) -> bool:
	## A shore that isn't yours under the finger, or beside it.
	for k in view.cells_near(at, view.reach(1.3)):
		if sim.is_shore(int(k)) and int(sim.owner[int(k)]) != 1:
			return true
	return false


func _boats_out(at: Vector2) -> bool:
	## The tapped shore could take a boat, but all of yours are out.
	return sim.boat_count(1) >= sim.boat_limit(1) and _shore_near(at)


func _why_no_boat(at: Vector2) -> String:
	if not sim.has_coast(1):
		return "Reach the coast first, then boats can sail"
	if sim.boat_count(1) >= sim.boat_limit(1):
		return "%d boats out at most. Wait for one to land" % sim.boat_limit(1)
	if sim.troops(1) * send_frac() < LfSim.MIN_SEND:
		return "Too few troops to send"
	return "No way there by sea" if _shore_near(at) else "Tap its shore to send a boat"


func _over_sea(at: Vector2) -> bool:
	## A tap on open land across the water: troops can't walk there, so it
	## means a boat, never the open land beside yours at home.
	for k in view.cells_near(at, view.reach(1.3)):
		var c := int(k)
		if sim.terrain[c] != LfSim.SEA:
			return int(sim.owner[c]) == 0 and not sim.can_walk(1, c)
	return false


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
	var n := int(sim.troops(1) * send_frac())   # rounded down, as the slider says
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
		_no(view, "Build on your own land")
		return
	if sim.gold(1) < sim.build_cost(1, kind):
		_no(view, "A %s costs %s gold" % [String(BUILD_NAMES.get(kind, kind)).to_lower(), short(sim.build_cost(1, kind))])
		return
	if sim.building(c) > 0:
		_no(view, "There's a building there")
		return
	if not sim.can_build(1, kind, c) or not sim.build(1, kind, c):
		_no(view, _why_not_build(kind, c))
		return
	Kit.tick()
	build_kind = ""
	view.pull()
	_say("%s built" % String(BUILD_NAMES.get(kind, kind)))
	_refresh_hud()


func _why_not_build(kind: String, c: int) -> String:
	## A port needs a coast; the rest is "can't build there".
	if kind == "port":
		return "A port goes on a coast cell of yours"
	return "Can't build there"


func arm_build(kind: String) -> void:
	## A build button (or C, F, P, G, M, B): arms that build, or disarms it.
	if phase != "play" or sim == null or _picking():
		return
	if tip_i >= 0:
		next_tip()
		return
	if build_kind == kind or kind == "":
		build_kind = ""
		_say("")
		_refresh_hud()
		return
	if not build_btns.has(kind):
		return
	var b: Button = build_btns[kind]
	if sim.gold(1) < sim.build_cost(1, kind):
		_no(b, "A %s costs %s gold. You have %s" % [String(BUILD_NAMES.get(kind, kind)).to_lower(), short(sim.build_cost(1, kind)), short(sim.gold(1))])
		return
	Kit.tick()
	build_kind = kind
	truce_mode = false
	if strike_mode:
		_arm_strike(false)
	view.hover_col = LfLook.GOLD
	_say_ms = -100000
	_refresh_hud()


func _on_build_btn(kind: String) -> void:
	if phase != "play" or sim == null or held() or _picking():
		return
	arm_build(kind)


func _break_tap(from: Control) -> void:
	## Breaking a truce takes two taps: the first warns what it costs.
	var tw = sim.truce_with(1)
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
	if phase != "play" or sim == null or held() or _picking():
		return
	if tip_i >= 0:
		next_tip()
		return
	var tw = sim.truce_with(1)
	if tw > 0 and not truce_mode:
		_break_tap(truce_b)
		return
	var cd = sim.truce_cooldown(1)
	if cd > 0.0 and not truce_mode:
		_no(truce_b, "Ask for a truce again in %ds" % int(ceil(cd)))   # a tap on a rival would only be refused unasked
		return
	Kit.tick()
	truce_mode = not truce_mode
	build_kind = ""
	if strike_mode:
		_arm_strike(false)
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
		_no(view, "Tap a rival's land")
		return
	truce_mode = false
	if sim.allied(1, rival):   # nobody was asked, so nobody "refused"
		_say("%s is your %s" % [player_name(rival), "teammate" if sim.teams() > 0 else "ally"])
		_refresh_hud()
		return
	if sim.truce_with(1) != 0:   # an offer taken while the button was armed
		_say("One truce at a time")
		_refresh_hud()
		return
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
	## twice pulls back), "in" (at you), "offer" (tap accepts), "truce" (tap twice
	## breaks), "marked" (a mark, no tap), "ally_ask" (tap asks your truce
	## partner to ally), "ally" (tap twice breaks the alliance), "strike" (tap arms).
	var out: Array = []
	if sim == null or _picking():
		return out
	var off: int = sim.offer()
	if off > 0 and sim.offer_left() > 0.0:
		out.append({"key": "offer%d" % off, "text": "%s offers a truce %ds · Accept" % [player_name(off), int(ceil(sim.offer_left()))], "kind": "offer", "p": off})
	var tw: int = sim.truce_with(1)
	if tw > 0:
		out.append({"key": "truce", "text": ("Break the truce?" if _break_armed() else "Truce %s %ds" % [player_name(tw), int(ceil(sim.truce_left(1)))]), "kind": "truce", "p": tw})
	var ally: int = sim.ally_with(1)
	if ally > 0 and sim.teams() == 0:
		out.append({"key": "ally", "text": ("Break the alliance?" if _ally_break_armed() else "Allied with %s" % player_name(ally)), "kind": "ally", "p": ally})
	elif tw > 0 and ally == 0 and sim.teams() == 0:
		out.append({"key": "ally_ask", "text": ("Split 1st prize? Ask" if _ally_ask_armed() else "Ask %s to ally" % player_name(tw)), "kind": "ally_ask", "p": tw})
	if sim.oath_left(1) > 0.0:
		out.append({"key": "marked", "text": "Marked %ds" % int(ceil(sim.oath_left(1))), "kind": "marked", "p": 1})
	for p in range(1, sim.players.size()):
		if sim.traitor_left(p) > 0.0:
			out.append({"key": "traitor%d" % p, "text": "%s: traitor %ds" % [_name_of(p), int(ceil(sim.traitor_left(p)))], "kind": "marked", "p": p})
	if _has_bombard():
		var rl := float(sim.strike_reload(1))
		out.append({"key": "strike", "text": ("Strike %s" % short(strike_cost())) if rl <= 0.0 and not strike_mode else ("Cancel strike" if strike_mode else "Reload %ds" % int(ceil(rl))), "kind": "strike", "p": 1})
	var ins := {}
	for a in sim.attacks():
		var f := int(a.get("from", 0))
		var t := int(a.get("to", 0))
		if f == 1:
			out.append({"key": "out%d" % t, "text": "Pull back?" if _pull_armed(t) else "%s %s" % [player_name(t) if t > 0 else "Land", short(float(a.get("troops", 0.0)))], "kind": "out", "p": t})
		elif t == 1:
			ins[f] = float(ins.get(f, 0.0)) + float(a.get("troops", 0.0))
	for f in ins:
		out.append({"key": "in%d" % f, "text": "%s %s" % [player_name(int(f)), short(float(ins[f]))], "kind": "in", "p": int(f)})
	return out


func _has_bombard() -> bool:
	## You own a bombard (the Strike chip shows).
	return int((sim.buildings_of(1) as Dictionary).get("bombard", 0)) > 0


func _refresh_chips() -> void:
	var specs := chip_specs() if phase == "play" else []
	# (No chips wanted after a reset: one still on show from before must go.)
	var stale := specs.is_empty() and chips.get_child_count() > 0 and (chips.get_child(0) as Control).visible
	if specs == _chip_keys and not stale:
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


func _break_ally_tap() -> void:
	## Breaking an alliance takes two taps, like a truce: the first warns.
	var ally: int = sim.ally_with(1)
	if ally <= 0:
		return
	if _ally_break_armed():
		_ally_break_ms = -100000
		Kit.tick()
		sim.break_ally(1)
		_say("You broke the alliance with %s. You're a traitor: everyone hits you cheaply" % player_name(ally), true)
		return
	_ally_break_ms = Time.get_ticks_msec()
	_say("Allied with %s. Tap again to break it: you'd be a traitor and nobody would trust you" % player_name(ally), true)


func _pull_armed(p: int) -> bool:
	return _pull_p == p and Time.get_ticks_msec() - _pull_ms < BREAK_MS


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
			if not _pull_armed(p):
				# Two taps, like breaking a truce: a phone has no hint to hover.
				_pull_p = p
				_pull_ms = Time.get_ticks_msec()
				Kit.tick()
				_say("Tap again to pull back: you lose %d of %d" % [int(round(before * LfSim.RETREAT_LOSS)), int(round(before))], true)
				_refresh_chips()
				return
			_pull_ms = -100000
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
				_no(c, "The offer has gone")
		"truce":
			_break_tap(c)
		"ally_ask":
			if match_diff == "hard" and not _ally_ask_armed():
				_ally_ask_ms = Time.get_ticks_msec()
				_say("On Hard, allies split 1st prize: %s each. Tap again to ask %s" % [Game.money_short(Game.lf_quote("hard", 1, false, true)), player_name(p)])
				_chip_keys = []
				_refresh_hud()
				return
			_ally_ask_ms = -100000
			if sim.ally_ask(1, p):
				Kit.tick()
				_say("%s agrees: you are allies and win together" % who(p))
			else:
				_say("%s refused an alliance" % who(p))
		"ally":
			_break_ally_tap()
		"strike":
			_arm_strike(not strike_mode)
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
	if k == null or not k.pressed or k.echo or not keys_mine():
		return
	if phase == "profile" and k.keycode == KEY_ESCAPE:
		go_home()
		get_viewport().set_input_as_handled()
		return
	if phase != "play" or sim == null:
		return
	if key(k.keycode):
		get_viewport().set_input_as_handled()


func key(code: int) -> bool:
	## One key in a match. True when it was used.
	if code == KEY_ESCAPE:
		# Cancel an armed build, truce or strike, then (a computer) ask to leave.
		# A phone's Back reaches back_first() through the page.
		if replaying:
			_end_replay()
			return true
		if not Kit.desktop and build_kind == "" and not truce_mode and not strike_mode:
			return false
		return back_first()
	if leave_box.visible or held():
		return false
	if code >= KEY_0 and code <= KEY_9:
		var n := code - KEY_0
		set_send(100 if n == 0 else n * 10)
		return true
	for kind in BUILD_KEYS:
		if code == int(BUILD_KEYS[kind]):
			# A locked building's key stays here: P is also Profile's, and
			# falling through left the match for that page.
			if build_btns.has(kind):
				arm_build(String(kind))
			else:
				_no(view, "%s unlocks at level %d" % [BUILD_NAMES[kind], Game.lf_unlock_level(String(kind))])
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
			arm_build("" if build_kind != "" else first_kind())
		KEY_S:
			if _has_bombard() and not _picking():
				_arm_strike(not strike_mode)
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			view.zoom_step(1.25)
		KEY_MINUS, KEY_KP_SUBTRACT:
			view.zoom_step(0.8)
		_:
			return false
	return true


# ---- tips (the first Easy match, and one in the first Normal match) --------------------------------------------------

func tip_text(i: int) -> String:
	var t := String(TIPS[i])
	if i == TIPS.size() - 1 and Kit.desktop:
		t = "Scroll to zoom the map, drag with the right button to move it. Fit puts it back."
	return tx(t % int(round(LfSim.WIN_SHARE * 100.0)) if t.contains("%d") else t)


func _show_tip() -> void:
	tip_panel.visible = tip_i >= 0 and not _picking()
	if tip_i < 0 or _picking():
		return
	tip_l.text = tip_text(tip_i)
	tip_n.text = tx("Tap to go on" if tip_one else "%d of %d · Tap to go on" % [tip_i + 1, TIPS.size()])
	_fit_overlays.call_deferred()


func next_tip() -> void:
	if tip_i < 0:
		return
	Kit.tick()
	if tip_one:
		tip_one = false
		tip_i = -1
		Game.lf_set_half_seen()
		_show_tip()
		return
	tip_i += 1
	if tip_i >= TIPS.size():
		tip_i = -1
		Game.lf_set_tutorial_seen()
	_show_tip()


# ---- the end --------------------------------------------------------------------------

func finish_info(res: Dictionary, place: int, out: bool) -> Dictionary:
	## What Game.lf_finish needs for the XP (docs: lf_xp_quote).
	var st: Dictionary = sim.stats(1)
	# The sim only knows the map under a Daily match: its challenges, XP and
	# stats are the Daily map's.
	return {"map": "daily" if map_kind == "daily" else sim.map_kind(), "mode": "team" if sim.teams() > 0 else "ffa", "taken": int(st["taken"]), "kos": int(st["kos"]),
		"builds": int(st["builds"]), "rivals": sim.player_count() - 1, "won": place == 1 and not out,
		"allied": bool(res.get("shared", false)) and sim.teams() == 0}


func finish() -> void:
	## The match is over: Game pays once, the card shows over the map.
	if finished or sim == null:
		return
	finished = true
	strike_mode = false
	view.set_strike(false)   # r12: an armed strike left its ring on the final map
	var res: Dictionary = sim.result()
	var place := int(res.get("place", 0))
	var out := bool(res.get("out", false))
	var n := int(res.get("players", sim.players.size() - 1))
	paid = Game.lf_finish(match_diff, place, out, n, finish_info(res, place, out))   # once-ok: the match ended, not a tap
	view.pull()
	view.labels()
	place_l.text = "OUT" if out else ordinal(place).to_upper()
	var where := String(MAP_WHERE.get(String(sim.map_kind()), "the island"))
	var shared := bool(res.get("shared", false))
	match String(res.get("reason", "")):
		"share":
			# A side game also ends when no other side is left, however little land that is.
			var held_share := 0.0
			for q in range(1, sim.players.size()):
				if sim.allied(1, q) or q == 1:
					held_share += sim.share(q)
			if place != 1:
				var top := int(res.get("winner", 0))
				var with_ally := range(1, sim.players.size()).any(func(q): return q != top and sim.allied(top, q))
				reason_l.text = "%s took %s" % [player_name(top) + ("'s side" if with_ally else ""), where]   # r16: a side's win was put down to one rival
			elif held_share < LfSim.WIN_SHARE:
				reason_l.text = "Every rival is out"
			else:
				reason_l.text = "%s %d%% of %s" % ["Your side holds" if shared else "You hold", int(round(LfSim.WIN_SHARE * 100.0)), where]
		"out":
			reason_l.text = "You lost all your land"
		_:
			reason_l.text = "Time's up. Your side led" if shared else "Time's up. %s of %d" % [ordinal(place), n]
	var pay := float(paid.get("pay", 0.0))
	won_l.text = "+" + Game.money_short(pay) if pay > 0.0 else "No pay"
	if shared and sim.teams() == 0 and match_diff == "hard" and pay > 0.0:
		reason_l.text += ". You split 1st prize"
	if not bool(paid.get("ok", true)):
		# Game refused it (under LF_MIN_S): close the match there too, so the
		# next visit never says it was "left open" (a quit this early costs nothing).
		if Game.now() - float(Game.lf_open().get("at", 0.0)) < Data.LF_MIN_S:
			Game.lf_abandon()
		if pay <= 0.0 and not out:
			reason_l.text += ". Too short to count: matches pay after %d seconds" % int(Data.LF_MIN_S)
	var bonus := float(paid.get("bonus", 0.0))
	bonus_won_l.text = "First win today +%s" % Game.money_short(bonus)
	bonus_won_l.visible = bonus > 0.0
	boost_won_l.text = "You earned x2 income: start it on Home"
	boost_won_l.visible = _boost_waits()
	_xp_lines()
	_story(n)
	view.fit_view()   # the card sits over the whole map
	if place == 1 and not out:
		Kit.haptic("success")
	_show("end")
	replay_b.visible = true
	Motion.pop(place_l)


func _xp_lines() -> void:
	## XP gained and its parts, your level bar, a rank change, what unlocked and
	## the challenges finished: nothing shows when Game gave no XP.
	var has := paid.has("xp") and bool(paid.get("ok", true))
	xp_box.visible = has
	if not has:
		return
	# Challenge XP is paid on top of the match's: shown as its own part so the
	# total is what was added (a number shown is the number paid).
	var cx := int(paid.get("challenge_xp", 0))
	var xp := int(paid.get("xp", 0)) + cx
	xp_l.text = "+%s XP" % Game.group(xp)
	var parts: Array = []
	var sub := 0   # the parts before the difficulty and map scaling
	for e in paid.get("parts", []):
		var q: Array = e
		if q.size() >= 2 and String(q[0]) != "Difficulty and map" and String(q[0]) != "Match limit" and String(q[0]) != "First win today":
			sub += int(q[1])
	for e in paid.get("parts", []):
		var pr: Array = e
		if pr.size() >= 2 and String(pr[0]) == "Difficulty and map" and int(pr[1]) < 0 and match_diff == "easy" and sub > 0:
			parts.append("Easy x%.1f" % (float(sub + int(pr[1])) / float(sub)))   # a tag, not a penalty
		elif pr.size() >= 2 and int(pr[1]) != 0:
			parts.append("%s %s%d" % [String(pr[0]), "+" if int(pr[1]) > 0 else "", int(pr[1])])
	if cx > 0:
		parts.append("Challenges +%d" % cx)
	parts_l.text = " · ".join(parts)
	parts_l.visible = parts_l.text != ""
	var l0 := int(paid.get("level_from", 1))
	var l1 := int(paid.get("level_to", l0))
	var prog: Dictionary = Game.lf_level_progress()
	var into := int(prog.get("into", 0))
	var need := maxi(1, int(prog.get("need", 1)))
	level_bar.value = 1.0 if int(prog["level"]) >= Data.LF_MAX_LEVEL else clampf(float(into) / float(need), 0.0, 1.0)
	level_bar.queue_redraw()
	level_l.text = ("Level %d to %d" % [l0, l1]) if l1 > l0 else ("Level %d · %s of %s XP" % [l1, Game.group(into), Game.group(need)] if int(prog["need"]) > 0 else "Level %d · top level" % l1)
	var r0 := String(paid.get("rank_from", ""))
	var r1 := String(paid.get("rank_to", r0))
	rank_l.text = ("Rank %s to %s" % [r0, r1]) if r1 != r0 and r0 != "" else (("Rank %s" % r1) if r1 != "" else "")
	rank_l.visible = rank_l.text != ""
	var un: Array = paid.get("unlocked", [])
	unlock_l.text = ("Unlocked: " + ", ".join(un)) if not un.is_empty() else ""
	unlock_l.visible = not un.is_empty()
	var ch: Array = paid.get("challenges", [])
	chal_l.text = ("Done: " + ", ".join(ch)) if not ch.is_empty() else ""
	chal_l.visible = not ch.is_empty()


func _story(_n: int) -> void:
	## The chart of everyone's land, who they were, and your numbers.
	chart.set_history(sim.history(), LfSim.WIN_SHARE)
	for c in legend.get_children():
		legend.remove_child(c)
		c.queue_free()
	var title := LfProfile.title_name(String(Game.lf_look()["title"]))
	for p in range(1, sim.players.size()):
		var t := ("You" + (", " + title if title != "" else "")) if p == 1 else who(p)
		var h := HBoxContainer.new()
		h.name = "Who_%d" % p
		h.add_theme_constant_override("separation", 4)
		var tm := team_pips(p)
		if tm > 0:
			h.add_child(TeamMark.new("team", tm))
		elif p > 1 and sim.allied(1, p):
			h.add_child(TeamMark.new("ally", 0))
		elif p > 1 and sim.traitor_left(p) > 0.0:
			h.add_child(TeamMark.new("traitor", 0))
		var l := UI.label(t, Kit.fs_caption(), LfLook.color(p), p == 1)
		h.add_child(l)
		legend.add_child(h)
	var st: Dictionary = sim.stats(1)
	var b := int(st["builds"])
	var kos := int(st["kos"])
	story_l.text = "Peak land %d%% · Took %d cells · Knocked out %d · Built %d · %s long" % [int(round(float(st.get("peak", 0.0)) * 100.0)), int(st.get("taken", 0)), kos, b, clock(sim.elapsed())]


# ---- the replay -------------------------------------------------------------------------

func start_replay() -> void:
	## Watch replay: the match's frames on the map in about 11 seconds. With
	## Reduce motion the last frame shows and the scrubber moves through the rest.
	if sim == null or phase != "end" or replaying:
		return
	if not replay.setup(sim.replay(), LfSim.HIST_S):
		_no(replay_b, "Nothing to replay")
		return
	Kit.tick()
	replaying = true
	card.visible = false
	view.dim = false
	chips.visible = false
	feed.visible = false
	replay_box.visible = true
	view.replay_begin(replay.land)
	if Motion.reduced():
		replay.skip()
	else:
		replay.start()
	_rp_frame = -1
	_show_replay_frame(replay.index())
	_fit_overlays.call_deferred()


func _show_replay_frame(i: int) -> void:
	if i != _rp_frame:
		_rp_frame = i
		view.replay_frame(replay.frame(i))
	replay_scrub.set_value(replay.progress())
	replay_l.text = clock(replay.match_time())
	replay_done_b.text = "Skip" if replay.playing else "Done"


func _tick_replay(delta: float) -> void:
	view.tick(delta)
	if replay.playing:
		_show_replay_frame(replay.advance(delta))


func _on_scrub(v: float) -> void:
	if replaying:
		_show_replay_frame(replay.seek(v))


func _end_replay() -> void:
	## Skip or Done: the map is the final one again, the end card is back.
	if not replaying:
		return
	Kit.tick()
	_leave_replay()
	_shown_ms = Time.get_ticks_msec()   # r12: "Watch replay" is back under the finger: a double tap ran it again
	_show("end")


func _leave_replay() -> void:
	if not replaying:
		replay_box.visible = false
		return
	replaying = false
	replay.playing = false
	replay_box.visible = false
	if view.replay_on:
		view.replay_end()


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


## A team, ally or traitor mark beside a name (the same drawing as on the map).
class TeamMark:
	extends Control
	var tag := "team"
	var team := 1

	func _init(t := "team", n := 1) -> void:
		tag = t
		team = n
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(14, 14)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		LfView.draw_mark(self, tag, team, size * 0.5, 5.0, UI.TEXT)


## The pause button: two bars, or a play triangle while paused. Drawn in code.
class Glyph:
	extends Button
	var play := false
	var kind := "pause"   # or "back" (a chevron)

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
		if kind == "back":
			draw_polyline(PackedVector2Array([c + Vector2(s * 0.6, -s * 1.2), c + Vector2(-s * 0.6, 0), c + Vector2(s * 0.6, s * 1.2)]), UI.TEXT, 2.5, true)
		elif play:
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
			"offer", "truce", "ally", "ally_ask":
				return UI.TEXT
			"strike":
				return LfLook.GOLD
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
		tooltip_text = "Troops a click sends. Keys 1 to 0, Q and E, or the wheel" if Kit.desktop else "Troops a tap sends. Keys 1 to 0, Q and E, or the wheel"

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
		if m != null and _drag and Kit.let_go(m):
			_drag = false
		elif m != null and _drag:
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
