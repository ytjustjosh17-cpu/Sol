extends CanvasLayer
## Custom sheets, alerts and toasts drawn in the game's own style.
## Nothing here uses Godot's or Android's default pop-ups.

const DIM := Color(0.0, 0.03, 0.03, 0.62)
const SHEET_TINT := Color(0.035, 0.133, 0.145, 0.97)   # near solid: text behind must not show through the card
const ALERT_TINT := Color(0.035, 0.133, 0.145, 0.97)

var top_inset := 0.0
var bottom_inset := 0.0
var left_inset := 0.0
var right_inset := 0.0

var _stack: Array = []  # [{"root": Control, "close": Callable}]
var _toast: Control
var toasts_asked := 0           # every toast() call (tests: a greyed button's tap says why)
var _toast_q: Array = []     # waiting toasts: each gets its full time on screen
# Drag-versus-tap handling, so lists scroll even when the finger starts on a button.
const DRAG_PX := 14.0
var dragged := false
var _pressing := false
var _press_pos := Vector2.ZERO
var _down_btn: BaseButton
var _cancelled: Array = []


var sfx: Sfx


func _ready() -> void:
	var args := OS.get_cmdline_args()
	if args.has("-s") or args.has("--script"):
		Lazy.warm_cached()   # 1.11.2: a test run, see Lazy.warm_cached()
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	sfx = Sfx.new()
	add_child(sfx)
	get_tree().node_added.connect(_on_node_added)
	_read_dp_override()
	if OS.has_feature("web"):
		_hook_browser_back()
	if desktop:
		window = DeskWindow.new()
		window.name = "DeskWindow"
		add_child(window)
		window.graphics_changed.connect(func(): graphics_changed.emit())
		ui_scale = window.scale_now()
	get_tree().root.size_changed.connect(_sync_orientation)
	_sync_orientation()
	apply_rotation_setting()


# ---- laying out again when something changes size (r8) -----------------------
# A deferred call made by a deferred call runs in the same frame, so a layout
# that changes the size that asked for it goes round for ever and the game
# freezes (Earn sideways, 1.12.18). A size-changed handler asks here instead
# (rule R26): asked twice it runs once, and after RELAYOUT_MAX passes in one
# frame it stops and says so in the log. The next frame starts fresh.

const RELAYOUT_MAX := 8
var relayout_stops := 0   # how many times one was stopped (tests)
var _relays := {}   # the call's hash -> [frame, passes, waiting]


# The cash pill at a phone's top right (main.gd draws it; a page's title
# stands beside it, page.gd _title_band()).
var top_line := false   # side rail: the guide's line stands on that row, so titles keep their own


func cash_pill_w() -> float:
	## How wide the pill is with the cash shown now.
	return maxf(96.0, UI.SEMI.get_string_size(Game.cash_text(Game.shown_cash()), HORIZONTAL_ALIGNMENT_LEFT, -1, UI.FS_SECONDARY).x + 32.0) + (22.0 if Game.banking() else 0.0)


func layout_soon(fn: Callable) -> void:
	var k := fn.hash()
	var f := Engine.get_process_frames()
	if not _relays.has(k):
		if _relays.size() > 200:
			for x in _relays.keys():
				if not bool(_relays[x][2]):
					_relays.erase(x)
		_relays[k] = [f, 0, false]
	var e: Array = _relays[k]
	if int(e[0]) != f:
		e[0] = f
		e[1] = 0
	elif bool(e[2]):
		return
	if int(e[1]) >= RELAYOUT_MAX:
		if int(e[1]) == RELAYOUT_MAX:
			e[1] = RELAYOUT_MAX + 1
			relayout_stops += 1
			GameLog.info("layout", "%s kept changing its own size: stopped" % fn.get_method())
		return
	e[1] = int(e[1]) + 1
	e[2] = true
	_layout_now.call_deferred(fn, e)


func _layout_now(fn: Callable, e: Array) -> void:
	e[2] = false
	if fn.is_valid():
		fn.call()


# ---- screen size and layout (1.3, every Android screen) --------------------
# One game unit is about one dp on every device (see docs/LAYOUT.md). The
# window is measured in units and sorted into classes here, in ONE place;
# pages read the results and never ask what device they are on.
#   size_class  COMPACT / MEDIUM / EXPANDED / LARGE (Android width classes)
#   short       height under 480 units (a phone held sideways)
#   rail        navigation rail on the left instead of the bottom bar
#   cols, wide  columns the page area fits (1 to 3); wide = cols >= 2
#   detail_pane pushed pages open beside the tab page
# `layout_changed` fires whenever any of these change (turn, fold, split
# screen, window resize, text size). Re-lay out on it; never rebuild.
signal layout_changed(landscape: bool)
const UNIT_DP := 1.055       # one unit in dp: a 411 dp phone (Galaxy S23) is 390 units wide, as designed
const MIN_SIDE := 360.0      # the window's shorter side is at least this many units...
const MIN_SIDE_LARGE := 330.0   # Text size Large may shrink the shorter side to this (see min_side())
const MIN_UNIT_DP := 0.9     # ...unless a unit would then be smaller than 0.9 dp
const NARROWEST := 320.0     # but never fewer than this many units: the narrowest layout pages must fit (a 280 dp fold cover)
const HYST := 16.0           # a class only changes back once the size is this far past its edge
const TEXT_SIZES := [[0.9, "Small"], [1.0, "Normal"], [1.15, "Large"], [1.3, "Extra"]]
const RAIL_W := 72.0         # the tab rail on the left
const RAIL_SPACE := 84.0     # the rail and its gap: what the page area loses to it
const COLUMN_MAX := 600.0    # one column of reading never gets wider than this
const COLS_MAX := [600.0, 1040.0, 1400.0]   # page content width for 1, 2 and 3 columns
const TWO_COLS_AT := 704.0  # page area for two columns: each keeps 320 of content (2 x 320 + gap 16 + margins 2 x 24)
const THREE_COLS_AT := 1080.0
const PANE_MIN := 360.0      # each side of a list and detail pair is at least this wide
enum {COMPACT, MEDIUM, EXPANDED, LARGE}
const CLASS_W := [600.0, 840.0, 1200.0]   # Android width classes (dp)
var size_class := COMPACT
var short := false         # height compact: a phone held sideways, or a short split screen
var rail := false
var wide := false
var cols := 1
var detail_pane := false
# ---- desktop (Windows build) ---------------------------------------------
# One switch for the PC version: the Windows export adds the custom feature
# "desktop", and tests or renders pass the user arg `--desktop`. Never test
# the platform (Linux test runs are PCs too). Pages read Kit.desktop to pick
# their desktop design; the phone build never sees it on.
var desktop := OS.has_feature("desktop") or OS.get_cmdline_user_args().has("--desktop") or WebHost.wide()   # 1.9: a wide browser window with a mouse
## Desktop frame (main.gd): a sidebar on the left (labels from SIDEBAR_AT
## units wide, an icon strip below that), a status bar along the top, the
## page area, and an inspector on the right for pushed pages.
const SIDEBAR_W := 224.0      # sidebar with labels
const SIDEBAR_SLIM := 64.0    # icon strip (a narrow window)
const SIDEBAR_AT := 1100.0    # window width (units) from which the sidebar shows labels
const TOPBAR_H := 64.0        # status bar (56 until 1.13: the cash sat on its edge)
const DESK_MIN := Vector2(960, 600)   # the window in units never lays out smaller than this
const DESK_HEADLESS := Vector2i(1440, 900)   # a headless --desktop test lays out at this size
const INSPECTOR_MIN := 400.0
const INSPECTOR_MAX := 560.0
const DESK_MAIN_MIN := 560.0   # a computer: the page beside the inspector keeps this much, else the inspector covers it
## Desktop content rule (review 1): every section page starts at the same
## left edge (the sidebar plus DESK_GUTTER) and fills the room to its right
## up to DESK_CONTENT_MAX, left-aligned, never centred. Page applies it;
## pages read desk_content_width() instead of working out their own margins.
const DESK_GUTTER := 24.0
const DESK_GUTTER_INSPECTOR := 16.0   # pages in the inspector (400 to 560 wide) keep the tighter edge
const DESK_CONTENT_MAX := 1600.0
var sidebar_full := true      # desktop: the sidebar shows labels (else icons only)
var ui_scale := 1.0           # desktop: px per unit before Text size (Settings > Display > UI scale)
var window: DeskWindow        # desktop: window size, position, full screen and UI scale
var pane_open := false     # main.gd: a pushed page is showing in the detail pane now
var moving_pages := false  # r6: main.gd is moving open pages to another holder (a turn): their "you left" handlers wait
## Deprecated: page code must not read this (rule R14). It stays true where
## the old two-column landscape layouts still fit (rail and two columns), so
## pages not yet moved to `wide`/`cols`/`rail` keep working.
var landscape := false
var units := Vector2(390, 844)   # the window in units
var px_per_unit := 1.0
## Pretend safe areas on a computer (top, bottom, left, right in units);
## x < 0 means none. Set it, or `--fake-insets=t,b,l,r` after `--`. main.gd
## uses it instead of the screen's, and keeps it across resizes.
var fake_insets := Vector4(-1, 0, 0, 0)
var dp_scale := 0.0        # px per dp; 0 = automatic (the phone's density, or 1 / UNIT_DP on a computer)
var _orient_busy := false
var _first_classes := true
var _pane_was := false     # pane_open at the last class update (margins change with it)
var _sf_was := true        # sidebar_full at the last class update
var _logged_scale := ""


func _sync_orientation() -> void:
	## Sets the scale (px per unit) from the screen density, the window and
	## Settings > Text size, then sorts the window into classes. The root's
	## content scale factor does the scaling, so nothing is rebuilt.
	if _orient_busy:
		return
	var root := get_tree().root
	var win := Vector2(root.size)
	if win.x < 2.0 or win.y < 2.0:
		return
	var s := _scale_for(win)
	var csz := root.size
	var u := win / s
	if win.x < 200.0 and win.y < 200.0 and not OS.has_feature("mobile"):
		# A headless test with no window size given (64 x 64): lay out as
		# the 390 x 844 phone, as tests always have (desktop: 1440 x 900).
		csz = DESK_HEADLESS if desktop else Vector2i(390, 844)
		s = 1.0
		u = Vector2(csz)
	_orient_busy = true
	if root.content_scale_size != csz:
		root.content_scale_size = csz
	if absf(root.content_scale_factor - s) > 0.0005:
		root.content_scale_factor = s
	_orient_busy = false
	# r11: inside the window's own resize the engine ends by sharpening text
	# for the scale from before it, so after a turn all text stayed soft.
	_resharpen.call_deferred()
	px_per_unit = s
	units = u
	var note := "%.3f" % s
	if note != _logged_scale and has_node("/root/GameLog"):
		_logged_scale = note
		GameLog.info("ui", "Screen %dx%d px, %d dpi, %.3f px per unit, %dx%d units" % [int(win.x), int(win.y), DisplayServer.screen_get_dpi(), s, int(units.x), int(units.y)])
	if _update_classes(units):
		_last_pw = page_width()
		layout_changed.emit(landscape)
	elif absf(page_width() - _last_pw) >= 1.0 and not _pw_queued:
		# Same classes, but the page area changed size (a free window, the
		# pane, insets): pages re-lay out too, at most once a frame.
		_pw_queued = true
		_emit_resized.call_deferred()
	_refit_sheets.call_deferred()


func _resharpen() -> void:
	var ts := TextServerManager.get_primary_interface()
	if absf(ts.font_get_global_oversampling() - px_per_unit) < 0.001:
		return
	_orient_busy = true
	get_tree().root.content_scale_factor = px_per_unit   # the engine works it out again
	_orient_busy = false


var _last_pw := -1.0
var _pw_queued := false


func _emit_resized() -> void:
	_pw_queued = false
	if absf(page_width() - _last_pw) >= 1.0:
		_last_pw = page_width()
		layout_changed.emit(landscape)


func _density() -> float:
	## px per dp. Tests and tools can pretend to be a phone: `--dp-scale=2.625`
	## after `--`, SOL_DP_SCALE=2.625, or Kit.set_dp_scale(2.625).
	if dp_scale > 0.0:
		return dp_scale
	if WebHost.on():
		# 1.9.3: a phone or tablet browser gives real pixels; one CSS pixel
		# is one dp (it showed the phone design at a third of its size).
		return WebHost.dpr()
	if OS.has_feature("mobile"):
		# Android's densityDpi bucket (follows the phone's Display size choice).
		var dpi := DisplayServer.screen_get_dpi()
		if dpi >= 100:
			return clampf(float(dpi), 100.0, 800.0) / 160.0
		return 2.625
	return 1.0 / UNIT_DP   # a computer: one window pixel is one unit at Normal text


func _scale_for(win: Vector2) -> float:
	if desktop:
		# A computer: the UI scale (from the screen's DPI, or Settings) times
		# Text size, shrunk only so the window keeps DESK_MIN units.
		var k := ui_scale * text_scale()
		k = minf(k, minf(win.x / DESK_MIN.x, win.y / DESK_MIN.y))
		return maxf(k, 0.5)
	var d := _density()
	var s := d * UNIT_DP * text_scale()
	# A narrow or short window: shrink a little so the shorter side still
	# fits MIN_SIDE units, but never so far that text gets tiny.
	var side := minf(win.x, win.y)
	var floor_side := min_side(win)
	if side / s < floor_side:
		s = maxf(side / floor_side, d * MIN_UNIT_DP)
	# A very narrow window (a fold's cover screen): text may go below 0.9 dp
	# rather than squeeze pages under NARROWEST units.
	if side / s < NARROWEST:
		s = side / NARROWEST
	return s


func min_side(win: Vector2) -> float:
	## The fewest units the shorter side may shrink to before text stops
	## growing (phones). Normal keeps MIN_SIDE (360); Large and Extra give up
	## some of that room so their text really grows on a 360 dp phone too:
	## Large 330, Extra NARROWEST (320, the narrowest every page fits).
	## Only on an upright, tall window (_scale_for): a split or sideways
	## screen keeps MIN_SIDE, as its height is the short side.
	var t := text_scale()
	if t <= 1.0 or win.y < win.x * 1.5:
		var web := WebHost.text_side(t, win, MIN_SIDE, MIN_SIDE_LARGE, NARROWEST)   # 1.13: a browser's window is often short
		return web if web > 0.0 else MIN_SIDE
	if t <= 1.15:
		return lerpf(MIN_SIDE, MIN_SIDE_LARGE, (t - 1.0) / 0.15)
	return maxf(NARROWEST, lerpf(MIN_SIDE_LARGE, NARROWEST, (t - 1.15) / 0.15))


func text_scale() -> float:
	## Settings > Text size. Phones: kept in Game.ui, 0.9, 1.0, 1.15 or 1.3.
	## A computer: a slider from 85% to 150%, kept in user://window.cfg
	## (it starts from the save's value).
	if not has_node("/root/Game"):
		return 1.0
	var v := float(get_node("/root/Game").ui.get("text_size", 1.0))
	if desktop and window != null:
		return window.text_size(v)
	return clampf(v, 0.8, 1.4)


func set_text_scale(v: float) -> void:
	## Desktop: Text size from the slider (85% to 150%, 5% steps).
	if window != null:
		window.set_text_size(v)
	_sync_orientation()


# ---- graphics (desktop) ------------------------------------------------------------
# Settings > Graphics on a computer (DeskWindow keeps them in window.cfg).
# Scene code reads these; phones always get the phone's answer.
signal graphics_changed


func fx_level() -> int:
	## The effects level for scene code: 0 Low, 1 Normal, 2 High. Phones are
	## always 0, and level 0 must look exactly like today's phone scenes;
	## 1 and 2 add movement, light and detail on a computer (2 by default).
	if not desktop or window == null:
		return 0
	return window.fx()


func frame_rate() -> float:
	## The frame rate the game aims for now: the limit in Settings > Graphics
	## (the screen's own rate by default), or 60 on phones and in tests.
	if desktop and window != null and window.managed:
		var lim := window.fps_limit()
		return float(lim if lim > 0 else window.screen_hz())
	return 60.0


func redraw_step(phone_s: float) -> float:
	## How often a scene that throttles its redraws should redraw: `phone_s`
	## on phones (and at Low effects), every frame (0) on a computer, so
	## movement runs at the screen's real rate. Use with an accumulator:
	##   _acc += delta; if _acc >= Kit.redraw_step(0.1): _acc = 0.0; queue_redraw()
	return 0.0 if fx_level() >= 1 else phone_s


func set_ui_scale(v: float) -> void:
	## Desktop: 0 = automatic (from the screen), else 0.75 to 2.0. Kept in
	## the window settings on this computer, not in the save.
	if window != null:
		window.set_ui_scale(v)
		ui_scale = window.scale_now()
	else:
		ui_scale = clampf(v, 0.75, 2.5) if v > 0.0 else 1.0
	_sync_orientation()


func set_dp_scale(px_per_dp: float) -> void:
	## Pretend to be a screen of this density (0 = automatic). For tests.
	dp_scale = maxf(0.0, px_per_dp)
	_sync_orientation()


func relayout() -> void:
	## Text size changed, or main.gd changed the insets or opened the pane.
	_sync_orientation()


func _read_dp_override() -> void:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--fake-insets="):
			var v := String(a).get_slice("=", 1).split(",")
			if v.size() == 4:
				fake_insets = Vector4(v[0].to_float(), v[1].to_float(), v[2].to_float(), v[3].to_float())
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--dp-scale="):
			dp_scale = maxf(0.0, String(a).get_slice("=", 1).to_float())
			return
	var env := OS.get_environment("SOL_DP_SCALE")
	if env != "":
		dp_scale = maxf(0.0, env.to_float())


static func _class_of(w: float, cur: int) -> int:
	var cls := COMPACT
	for i in CLASS_W.size():
		var edge: float = CLASS_W[i]
		if cur > i:
			edge -= HYST   # already above this edge: stay until clearly below
		if w >= edge:
			cls = i + 1
	return cls


func _update_classes(u: Vector2) -> bool:
	## Size class, rail, columns and detail pane from the window in units.
	## Returns true when anything changed. Hysteresis keeps a window that
	## sits on an edge from flipping back and forth.
	var first := _first_classes
	_first_classes = false
	var cls := _class_of(u.x, COMPACT if first else size_class)
	var sh := u.y < (480.0 + HYST if short and not first else 480.0)
	var r := cls >= EXPANDED or (sh and cls >= MEDIUM)
	var sf := sidebar_full
	if desktop:
		r = true   # no bottom bar on a computer: the sidebar is the navigation
		sf = u.x >= (SIDEBAR_AT - HYST if sidebar_full and not first else SIDEBAR_AT)
		sidebar_full = sf
	var full := u.x - left_inset - right_inset - _nav_space_for(r)
	var dp := cls >= EXPANDED and not sh and full >= PANE_MIN * 2.0 + 24.0
	if desktop:
		dp = full >= DESK_MAIN_MIN + INSPECTOR_MIN
	var area := full
	if dp and pane_open:
		area = minf(pane_widths(full).x, pane_widths(full).y)
	var c := 1
	var two := TWO_COLS_AT - (HYST if cols >= 2 and not first else 0.0)
	var three := THREE_COLS_AT - (HYST if cols >= 3 and not first else 0.0)
	if area >= three:
		c = 3
	elif area >= two:
		c = 2
	var land := r and c >= 2
	var po := dp and pane_open
	var changed := cls != size_class or r != rail or c != cols or dp != detail_pane or sh != short or land != landscape or po != _pane_was or sf != _sf_was
	_sf_was = sf
	_pane_was = po
	size_class = cls
	short = sh
	rail = r
	cols = c
	wide = c >= 2
	detail_pane = dp
	landscape = land
	return changed or first


func pane_widths(full := -1.0) -> Vector2:
	## List and detail widths when the detail pane is open: the list keeps a
	## phone-like width, the detail page gets the rest.
	if full < 0.0:
		full = units.x - left_inset - right_inset - nav_space()
	if desktop:
		# A computer: the inspector on the right has a fixed range, the page
		# beside it keeps the rest (it is the main view, not a list).
		var insp := clampf(full * 0.4, INSPECTOR_MIN, INSPECTOR_MAX)
		return Vector2(maxf(PANE_MIN, full - insp), insp)
	var list := clampf(full * 0.4, PANE_MIN, 440.0)
	return Vector2(list, maxf(PANE_MIN, full - list))


func nav_space() -> float:
	## What the navigation takes from the page area's width: the desktop
	## sidebar, the rail and its gap, or nothing (bottom bar).
	return _nav_space_for(rail)


func _nav_space_for(r: bool) -> float:
	if desktop:
		return SIDEBAR_W if sidebar_full else SIDEBAR_SLIM
	return RAIL_SPACE if r else 0.0


func main_width() -> float:
	## Desktop: the width of the section page (left of the inspector when
	## it is open). Pages that lay out tables read this or their own size.
	var full := units.x - left_inset - right_inset - nav_space()
	if detail_pane and pane_open:
		return pane_widths(full).x
	return full


func inspector_width() -> float:
	## Desktop: the width of the inspector (pushed pages); 0 when it can't open.
	if not detail_pane:
		return 0.0
	return pane_widths().y


func page_width() -> float:
	## Width of the area one page gets (its slot): the window less the rail
	## and safe areas, or one side of the list and detail pair.
	## With the pane open it is the narrower side, so content sized from it
	## fits whichever side it is in (pages in a slot can also read their size).
	var full := units.x - left_inset - right_inset - nav_space()
	if detail_pane and pane_open:
		var pw := pane_widths(full)
		return minf(pw.x, pw.y)
	return full


func apply_rotation_setting() -> void:
	## Settings > Auto-rotate (on by default). Off keeps the game in portrait.
	if not OS.has_feature("mobile"):
		return
	var on := true
	if has_node("/root/Game"):
		on = bool(get_node("/root/Game").ui.get("rotate", true))
	DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR if on else DisplayServer.SCREEN_PORTRAIT)


func column_max() -> float:
	## The widest page content may get for the columns it has. A phone held
	## sideways keeps the 600 unit column it always had. A computer: the one
	## desktop content width (DESK_CONTENT_MAX).
	if desktop:
		return DESK_CONTENT_MAX
	if short:
		return COLUMN_MAX
	return COLS_MAX[clampi(cols, 1, 3) - 1]


func column_width() -> float:
	## Width of the page's content: the page area less its margins, at most
	## column_max().
	return minf(column_max(), page_width() - margin() * 2.0)


func art_max() -> float:
	## Widest a picture that fills its width (tower card, company art, slot
	## reels, card table) should get, so it doesn't grow very tall on a wide
	## upright screen. Centre the art in the spare room.
	return minf(column_width(), 420.0 if short else 560.0)


func margin() -> float:
	## Side margin of page content: 16 on phones (and on each side of the
	## list and detail pair, both phone width), 24 on bigger screens. A
	## computer's section pages always start at DESK_GUTTER (Page does that);
	## this is 16 there only while the inspector is open, for sizes worked
	## out from page_width() (the narrower side).
	return 16.0 if _phone_room() else 24.0


func content_max() -> float:
	## The widest page content may get: on a computer the one shared
	## DESK_CONTENT_MAX (1600) every section and casino game reads; on
	## phones and tablets column_max().
	return DESK_CONTENT_MAX if desktop else column_max()


func desk_content_max() -> float:
	## Another name for content_max() (pages written before it was named).
	return content_max()


func desk_content_width(room: float, in_inspector := false) -> float:
	## Desktop: how wide a page's content is in `room` (its own width): the
	## room less the gutters, at most DESK_CONTENT_MAX.
	var s := desk_sides(room, in_inspector)
	return maxf(0.0, room - s.x - s.y)


func desk_sides(room: float, in_inspector := false) -> Vector2:
	## Desktop: the left and right margins for content in `room`: the
	## gutter on the left always; on the right the gutter or whatever the
	## content cap leaves. The inspector is narrow: 16 on both sides.
	if in_inspector:
		return Vector2(DESK_GUTTER_INSPECTOR, DESK_GUTTER_INSPECTOR)
	return Vector2(DESK_GUTTER, maxf(DESK_GUTTER, room - DESK_GUTTER - DESK_CONTENT_MAX))


func _phone_room() -> bool:
	return size_class == COMPACT or short or (detail_pane and pane_open)


func gap() -> float:
	## Space between cards in a group (between groups use about twice this).
	return 12.0 if _phone_room() else 16.0


# ---- size tokens: phone or desktop ------------------------------------------
# Desktop has a mouse, not a thumb, so controls are 36 to 40 and rows 44 to 52,
# but its text is read from further away: body 16, nothing under 14 (1.13; 14
# and 13 before read too small). Phones keep the 1.2 spec (UI.ROW_H, UI.BTN_H, 17 body). Read these
# instead of typing sizes, so one page reads right on both.

func row_h(sub_line := false) -> int:
	## A list or table row: phone 56 (60 with a second line), desktop 44 (52).
	if desktop:
		return 52 if sub_line else 44
	return UI.ROW_H_SUB if sub_line else UI.ROW_H


func ctrl_h() -> int:
	## A button, field or drop-down: phone 48, desktop 36.
	return 36 if desktop else UI.BTN_H


func primary_h() -> int:
	## The main action: phone 52, desktop 40.
	return 40 if desktop else UI.BTN_PRIMARY_H


func fs_body() -> int:
	## Body text and row titles: phone 17, desktop 16.
	return 16 if desktop else UI.FS_BODY


func fs_secondary() -> int:
	## Secondary text and values beside a title: phone 15, desktop 14.
	return 14 if desktop else UI.FS_SECONDARY


func fs_caption() -> int:
	## Captions, sub-lines, table headers: phone 13, desktop 14 (12, then
	## 13, read too small on a PC screen at arm's length).
	return UI.DESK_TEXT_MIN if desktop else UI.FS_CAPTION


func fs_section() -> int:
	## A section or panel title: phone 17, desktop 17.
	return 17 if desktop else UI.FS_BODY


func fs_title() -> int:
	## A page title (Tanker): phone 40, desktop 28.
	return 28 if desktop else UI.FS_TITLE


func fs_figure() -> int:
	## A big value in a dashboard tile (Tanker or Semibold): phone 28, desktop 28.
	return 28 if desktop else UI.FS_FIGURE


func radius() -> int:
	## Card and panel corners: phone 16, desktop 10.
	return 10 if desktop else 16


const NARROW := 310.0   # content narrower than this: only a fold's cover (288 at 320 units)


func narrow() -> bool:
	## A very narrow page (a fold's cover, under NARROW units of content):
	## rows use their short words. Phones (360 units and up) never are.
	return column_width() < NARROW


func two_cols_for(min_content: float) -> bool:
	## Two columns for content that needs min_content units across both
	## (TwoCol and TwoColMove take it as `min_content`).
	return wide and page_width() - 2.0 * margin() >= min_content


func cols_for(width: float, most := 3) -> int:
	## Columns a box of this width fits (about 300 units each), at most Kit.cols.
	return clampi(int((width + gap()) / 300.0), 1, mini(most, cols))


func sheet_width(wide_card := false) -> float:
	## Pop-up card width. Phones upright: the full width less the margins.
	## A phone held sideways: 420 (720 for cards that ask for room, meta
	## "wide_sheet", e.g. TradeSheet). Bigger screens: a centred 520 card.
	var full := screen().x - SHEET_MARGIN * 2.0
	if desktop:
		# A centred dialog: 440 (640 for trade sheets) up to a 1440 wide
		# window, then a little wider with it, so it never sits tiny in a
		# big dimmed screen: 520 (760) from 1920.
		var grow := clampf((screen().x - 1440.0) / 480.0, 0.0, 1.0)
		return minf(full, lerpf(640.0, 760.0, grow) if wide_card else lerpf(440.0, 520.0, grow))
	if size_class == COMPACT and not short:
		return full
	if short:
		return minf(full, 720.0 if wide_card else 420.0)
	return minf(full, 720.0 if wide_card else 520.0)


func _on_node_added(n: Node) -> void:
	## Every button lets drags through to the scroll view behind it.
	if n is BaseButton and desktop and (n as Control).mouse_filter == Control.MOUSE_FILTER_PASS and _in_button(n):
		# A button inside another button (a row's Buy) keeps its click to
		# itself on a computer: passed on, the row under it pressed too (Buy
		# also opened the inspector, which then covered the next Buy). Seen
		# on every add: a cell is often made, hooked, then put in its row.
		# (One set to ignore, like a row's own switch, stays out of it.)
		(n as BaseButton).mouse_filter = Control.MOUSE_FILTER_STOP
	if n is BaseButton and not n.has_meta("kit_hooked"):
		var b := n as BaseButton
		b.set_meta("kit_hooked", true)   # rows re-added to a list would stack hooks
		if not (desktop and _in_button(b)):
			b.mouse_filter = Control.MOUSE_FILTER_PASS
		_btns[b.get_instance_id()] = true
		b.button_down.connect(func():
			_down_btn = b
			if _too_soon(b) or (_tap_live and _stray(b)):
				dragged = true
				_cancel_press())
		if not b.has_theme_stylebox_override("disabled") and b.has_theme_stylebox_override("normal"):
			b.add_theme_stylebox_override("disabled", b.get_theme_stylebox("normal"))
		if desktop:
			_desk_hook(b)
	elif n is Control and (n as Control).mouse_filter == Control.MOUSE_FILTER_STOP and not (desktop and n is BaseButton and _in_button(n)):
		_let_drags_through.call_deferred(n)


static func _in_button(c: Node) -> bool:
	var n := c.get_parent()
	while n != null:
		if n is BaseButton:
			return true
		n = n.get_parent()
	return false


static func _let_drags_through(o: Variant) -> void:
	## 1.11.12: a plain Control or panel takes every touch by default (STOP),
	## so a drag that started on one (a card, a spacer, a Segmented, a header)
	## never reached the list behind it: on a phone half of a PC app or a
	## page could not be scrolled. Inside a scroll view, let it pass through
	## (it still gets its own input first). meta "keep_stop" opts out.
	if not is_instance_valid(o):
		return   # freed before the deferred call (a typed Control argument errors then)
	var c := o as Control
	if c == null or not c.is_inside_tree() or c.mouse_filter != Control.MOUSE_FILTER_STOP:
		return
	if c is ScrollContainer or c is Slider or c is ScrollBar or c is SpinBox or c is LineEdit or c is TextEdit or c.has_meta("keep_stop"):
		return
	var n := c.get_parent()
	while n != null:
		if n is ScrollContainer:
			c.mouse_filter = Control.MOUSE_FILTER_PASS
			return
		n = n.get_parent()


func _desk_hook(b: BaseButton) -> void:
	## Desktop: every button shows a pointer, and one that draws no hover of
	## its own (UI.paint, Row and flat buttons do) lifts a little under the
	## mouse, so everything clickable answers before the click.
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	# No lambdas holding the button: a button freed under the mouse (a table
	# re-sorted, a page closed) gets mouse_exited while it is being freed,
	# and a lambda then finds its button gone ("Lambda capture was freed").
	b.mouse_entered.connect(_desk_hover_in.bind(b))
	b.mouse_exited.connect(b.set_self_modulate.bind(Color.WHITE))


static func _desk_hover_in(b: BaseButton) -> void:
	if is_instance_valid(b) and not b.has_meta("own_hover") and not b.disabled:
		b.self_modulate = Color(1.12, 1.12, 1.12)


func _input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_press_ms = Time.get_ticks_msec()
		_note_press(e.position, e.pressed)
	elif e is InputEventMouseButton:
		_taps.clear()   # the wheel moved the page on purpose: what is there now is what you aim at
	if desktop:
		# A mouse: a click that moves a little is still a click, and wheels scroll.
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				dragged = false   # r17: a second click held back left it on, and hold to buy did nothing from then on
				_press_pos = e.position
				_down_btn = null
			elif not _cancelled.is_empty():
				_restore.call_deferred()
		elif e is InputEventKey and e.pressed:
			if _page_is_new() and _open_key != KEY_NONE and e.keycode == _open_key:
				get_viewport().set_input_as_handled()   # Enter twice: the second was for the row, not the new page
				return
			_last_key = e.keycode
			_key_ms = Time.get_ticks_msec()
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_pressing = true
			dragged = false
			_press_pos = e.position
			_down_btn = null
		else:
			_pressing = false
			if not _cancelled.is_empty():
				_restore.call_deferred()
	elif e is InputEventMouseMotion and _pressing and not dragged:
		if e.position.distance_to(_press_pos) > DRAG_PX:
			dragged = true
			_cancel_press()
			if not _taps.is_empty():
				_taps.pop_back()   # a scroll, not a tap


# ---- the second tap of a double tap (round 13) ----------------------------------
# One rule for every button: a tap close behind another, on the same spot, only
# presses a button that was already there to press at the first tap. A page,
# sheet, card or row that has just come under the finger takes nothing. The
# same button again (Buy one unit, twice) and the button next to it work at
# once, as does any tap elsewhere. doubletap_test tries every button.
const STRAY_MS := 600        # a slow double tap is 0.4 to 0.6 s
const NOTE_GAP_MS := 40      # an auto clicker: not every click looks round
var _btns := {}              # every button made, and what watch() adds, by id
var _taps: Array = []        # the presses of the last STRAY_MS: {ms, pos, near, hit, words, rect, over}
var _tap_live := false       # the button going down now is under a finger or mouse, not a key


func _note_press(pos: Vector2, down: bool) -> void:
	_tap_live = down
	if not down:
		return
	var t := Time.get_ticks_msec()
	while not _taps.is_empty() and t - int(_taps[0]["ms"]) > STRAY_MS:
		_taps.pop_front()
	if not _taps.is_empty() and t - int(_taps.back()["ms"]) < NOTE_GAP_MS and pos.distance_to(_taps.back()["pos"]) < SAME_SPOT:
		return
	var near := {}
	for id in _btns.keys():
		var b := instance_from_id(id) as Control
		if b == null:
			_btns.erase(id)
		elif b.is_visible_in_tree():
			var r := b.get_global_rect()
			if r.grow(SAME_SPOT).has_point(pos):
				near[id] = r
	_taps.append({"ms": t, "pos": pos, "near": near, "hit": 0, "words": "", "rect": Rect2(),
		"over": _stack.back()["root"].get_instance_id() if not _stack.is_empty() and is_instance_valid(_stack.back()["root"]) else 0})


func watch(c: Control) -> void:
	## For something that isn't a button but does something when tapped (it
	## reads gui_input itself): watch it once made, then ask stray() on a tap.
	_btns[c.get_instance_id()] = true


func stray(c: Control) -> bool:
	## True when the tap on c now is the second of a double tap that was on
	## something else: c does nothing then.
	return _stray(c)


func same_spot_again(ms: int) -> bool:
	## The last two taps were on one spot, this close together (a double tap);
	## a tap on another button between them makes it a new one.
	if _taps.size() < 2:
		return false
	var a: Dictionary = _taps[-2]
	var b: Dictionary = _taps[-1]
	return int(b["ms"]) - int(a["ms"]) < ms and (b["pos"] as Vector2).distance_to(a["pos"]) < SAME_SPOT


func _stray(b: Control) -> bool:
	## b is going down: did it only just come under the finger?
	if _taps.is_empty() or b.has_meta("tap_moves"):
		return false   # (r17: a golden sun drifts under the finger by itself: a miss, then a catch, is no double tap)
	var now: Dictionary = _taps.back()
	for t in _taps:
		if t == now or _press_pos.distance_to(t["pos"]) >= SAME_SPOT:
			continue
		if not _was_there(b, t):
			return true
	if int(now["hit"]) == 0:
		now["hit"] = b.get_instance_id()
		now["words"] = _job(b)
		now["rect"] = b.get_global_rect()
		now["layer"] = _tap_layer(b)
		now["row"] = b.get_meta("tap_id", "")
	return false


func _was_there(b: Control, t: Dictionary) -> bool:
	## Would the earlier tap t, on this very spot, have pressed b?
	var id := b.get_instance_id()
	var hit := int(t["hit"])
	if hit == id:
		return b.get_meta("tap_id", "") == t["row"]   # a row used again for something else (meta "tap_id")
	if hit != 0:
		var r: Rect2 = t["rect"]
		if b.get_global_rect().is_equal_approx(r) and _job(b) == String(t["words"]):
			return true   # a list built again after a buy: the same row's same button
		if r.has_point(_press_pos):
			var a := instance_from_id(hit) as Node
			if a == null or not (a.is_ancestor_of(b) or b.is_ancestor_of(a)):
				return false
		if _tap_layer(b) != int(t["layer"]):
			return false
	elif int(t["over"]) != 0 and _tap_layer(b) != int(t["over"]):
		return false   # that tap was on a pop-up (its dim closes it)
	return (t["near"] as Dictionary).has(id) and (t["near"][id] as Rect2).has_point(_press_pos)


static func _tap_layer(n: Node) -> int:
	## The page, window or pop-up a button is on.
	while n.get_parent() != null:
		if n.has_meta("tap_layer") or n.get_parent() is CanvasLayer:
			return n.get_instance_id()
		n = n.get_parent()
	return n.get_instance_id()


static func _job(b: Control) -> String:
	## What a button is for: its own words and, when they are few ("Buy"),
	## those beside it, without the numbers. (Not a whole list's.)
	var t := String(b.get_meta("tap_id", "")) + "|" + _words_in(b)
	if t.length() < 14 and b.get_parent().find_children("*", "BaseButton", true, false).size() <= 3:
		t += _words_in(b.get_parent())
	return t


static func _words_in(c: Node) -> String:
	var t := ""
	for n in [c] + c.find_children("*", "Label", true, false):
		if n is Button or n is Label:
			t += String(n.get("text")) + "|"
	for d in "0123456789.,":
		t = t.replace(d, "")
	return t


const PAGE_GUARD_MS := 450   # as long as main.push drops a second page for
const SAME_SPOT := 60.0      # units: a double tap's second tap lands this near the first
const OPENED_BY_MS := 300    # a page opened this soon after a press was opened by it
var _new_page: Control
var _new_page_ms := -100000
var _press_ms := -100000     # the last press or release, and the last key down
var _key_ms := -100000
var _last_key := KEY_NONE
var _open_pos := Vector2.INF   # the tap that opened the page (INF: a key or the game did)
var _open_key := KEY_NONE


func page_opened(p: Control) -> void:
	## A page is sliding in over what was pressed (main.push).
	_new_page = p
	_new_page_ms = Time.get_ticks_msec()
	_open_pos = _press_pos if _new_page_ms - _press_ms < OPENED_BY_MS else Vector2.INF
	_open_key = _last_key if _new_page_ms - _key_ms < OPENED_BY_MS and _key_ms > _press_ms else KEY_NONE


func _page_is_new() -> bool:
	return Time.get_ticks_msec() - _new_page_ms < PAGE_GUARD_MS and is_instance_valid(_new_page)


func _too_soon(b: Node) -> bool:
	## The second tap of a double tap on a row lands on the page it opened: a
	## company's "+1" was bought that way. Only that: a quick tap anywhere else
	## on the new page works at once, and a drag from there still scrolls.
	return _page_is_new() and _open_pos != Vector2.INF and _press_pos.distance_to(_open_pos) < SAME_SPOT and _new_page.is_ancestor_of(b)


func fresh_press() -> bool:
	## The last press was a new one on the page that just opened (a quick
	## player's next button), so main.push may open another page already.
	return _page_is_new() and is_instance_valid(_down_btn) and not _cancelled.has(_down_btn) \
		and _new_page.is_ancestor_of(_down_btn) and not _too_soon(_down_btn)


func let_go(m: InputEventMouseMotion) -> bool:
	## A computer: a drag's motion with the left button already up. Its release
	## never came (the page was hidden mid-drag by a section key): end the drag.
	return desktop and (m.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0


func _cancel_press() -> void:
	## The finger is scrolling: cancel the button it started on so it doesn't fire.
	if _down_btn == null or not is_instance_valid(_down_btn) or _down_btn.disabled:
		return
	var b := _down_btn
	_cancelled.append(b)
	# (r13) As the engine cancels a press when a list scrolls. It was disabled
	# and enabled again, and then its next press went unannounced (no
	# button_down), so nothing here could cancel that one.
	b.notification(Control.NOTIFICATION_SCROLL_BEGIN)
	b.create_tween().tween_property(b, "scale", Vector2.ONE, Motion.d(0.15))


func _restore() -> void:
	_cancelled.clear()


func dim_alpha() -> float:
	## How dark the page goes behind a dialog: a computer a step darker, so
	## table rows don't read through beside the card.
	if desktop:
		return 0.74
	# A tablet: much more of the page shows round the centred card, so it
	# goes a step darker and the card stands out (a phone as before).
	return DIM.a if size_class == COMPACT or short else 0.72


func screen() -> Vector2:
	return get_viewport().get_visible_rect().size


func has_open() -> bool:
	return not _stack.is_empty()


func close_top() -> bool:
	if _stack.is_empty():
		return false
	(_stack.back()["close"] as Callable).call()
	return true


func tick(ms := 8) -> void:
	## Light tap feedback; stronger values map to stronger haptics.
	haptic("selection" if ms <= 8 else ("light" if ms <= 15 else "medium"))
	sound("tap")


func sound(name: String) -> void:
	## Short sound effect (see sfx.gd); does nothing when sound is off.
	if sfx != null:
		sfx.play(name)


static func tap_buzz_on() -> bool:
	## Settings > Tap buzz: a light buzz on each tower tap. Off unless chosen
	## (tapping for minutes shouldn't buzz the hand); kept in Game.ui.
	return bool(Game.ui.get("tap_buzz", false))


func tap_buzz(strong := false) -> void:
	## Tower taps only. Buys, level ups and errors use haptic() (Settings > Buzz).
	if tap_buzz_on() and not desktop:
		Input.vibrate_handheld(16 if strong else 8, 0.6 if strong else 0.35)


const HAPTIC_GAP_MS := 120
var _haptic_kind := ""
var _haptic_at := -100000


func haptic(kind: String) -> void:
	## Small haptic vocabulary, in the spirit of Apple's feedback generators.
	## Game.vibrate is Settings > Buzz (buys, errors, level ups); tower taps
	## have their own switch (tap_buzz). The same kind again within
	## HAPTIC_GAP_MS is skipped (a caller and Motion.shake both asking: one buzz).
	var t := Time.get_ticks_msec()
	if kind == _haptic_kind and t - _haptic_at < HAPTIC_GAP_MS:
		return
	_haptic_kind = kind
	_haptic_at = t
	if kind == "success":
		sound("buy")
	elif kind == "error":
		sound("error")
	if not Game.vibrate or desktop:
		return
	match kind:
		"selection":
			Input.vibrate_handheld(6, 0.35)
		"light":
			Input.vibrate_handheld(10, 0.5)
		"medium":
			Input.vibrate_handheld(18, 0.75)
		"success":
			Input.vibrate_handheld(12, 0.6)
			get_tree().create_timer(0.09).timeout.connect(func(): Input.vibrate_handheld(22, 0.9))
		"error":
			Input.vibrate_handheld(24, 0.8)
			get_tree().create_timer(0.08).timeout.connect(func(): Input.vibrate_handheld(24, 0.8))


# ---- press feedback ---------------------------------------------------------

func press_fx(c: Control) -> void:
	## Apple-style squish on press for any button.
	if not c is BaseButton:
		return
	var b := c as BaseButton
	var fit := func(): b.pivot_offset = b.size / 2.0
	b.resized.connect(fit)
	fit.call()
	b.button_down.connect(func():
		if Game.reduce_motion:
			return
		var t := Motion.tween(b, "press")
		t.tween_property(b, "scale", Vector2(0.97, Motion.d(0.97)), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT))
	b.button_up.connect(func():
		var t := Motion.tween(b, "press")
		t.tween_property(b, "scale", Vector2.ONE, Motion.d(0.2)).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT))


# ---- buttons used inside overlays ------------------------------------------

func _action_button(a: Dictionary, height := 52) -> Button:
	## Styles: "primary" (the one solid shape), "secondary" (1 px outline, no
	## fill), "plain" (just the word). A "disabled" action keeps a readable
	## SUB label; only its fill steps back.
	var style: String = a.get("style", "primary")
	if desktop:
		return _desk_action(a, style)
	var b: Button
	match style:
		"primary":
			b = UI.pill(a["text"], UI.TEXT, UI.INK, 17, height / 2)
		"plain":
			b = UI.pill(a["text"], Color(0, 0, 0, 0), UI.SUB, 17, height / 2)
		_:
			b = UI.pill(a["text"], Color(0, 0, 0, 0), UI.TEXT, 17, height / 2)
			UI.paint_outline(b, UI.TEXT, height / 2)
	b.custom_minimum_size = Vector2(0, height)
	b.disabled = a.get("disabled", false)
	if b.disabled and style != "plain":
		UI.paint_off(b, height / 2)
	press_fx(b)
	return b


func _desk_action(a: Dictionary, style: String) -> Button:
	## A dialog button on a computer: 36 high, as wide as its words (at
	## least 96), corners 8, and it takes keyboard focus (Tab, Enter).
	var h := primary_h()
	var r := 8
	var b: Button
	match style:
		"primary":
			b = UI.pill(a["text"], UI.TEXT, UI.INK, fs_body(), r)
		"plain":
			b = UI.pill(a["text"], Color(0, 0, 0, 0), UI.SUB, fs_body(), r)
		_:
			b = UI.pill(a["text"], Color(0, 0, 0, 0), UI.TEXT, fs_body(), r)
			UI.paint_outline(b, UI.TEXT, r)
	b.custom_minimum_size = Vector2(96, h)
	b.focus_mode = Control.FOCUS_ALL
	b.disabled = a.get("disabled", false)
	if b.disabled and style != "plain":
		UI.paint_off(b, r)
	if a.has("tip"):
		b.tooltip_text = String(a["tip"])
	return b


func _desk_actbar(buttons: Array, width: float) -> BoxContainer:
	## Dialog buttons in one row at the right, in the order given (the main
	## one first, as on Windows). If they don't fit across, they stack.
	var bar := BoxContainer.new()
	bar.name = "Actions"
	bar.alignment = BoxContainer.ALIGNMENT_END
	bar.add_theme_constant_override("separation", 8)
	bar.custom_minimum_size.x = width
	for b in buttons:
		bar.add_child(b)
	var need := 0.0
	for b in buttons:
		need += (b as Control).get_combined_minimum_size().x + 8.0
	if need - 8.0 > width:
		bar.vertical = true
		for b in buttons:
			(b as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return bar


const LIST_ROW_H := 52.0


func list_row(text: String, value := "", lead: Control = null, chosen := false, width := 0.0) -> Button:
	## `width` is the row's room, when known: a value that would squeeze the
	## name goes under it instead (the name always shows in full).
	## One line of a list inside a sheet: the label on the left, its amount or
	## state on the right, an optional picture (a logo) in front, and a bare
	## tick on the chosen line. No fill: lines are split by hairlines (see
	## list_block). It stays a Button whose text is the label.
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var rh := float(row_h()) if desktop else LIST_ROW_H
	var fs := fs_body()
	b.custom_minimum_size = Vector2(0, rh)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_override("font", UI.SEMI if chosen else UI.REG)
	b.add_theme_font_size_override("font_size", fs)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "font_disabled_color"]:
		b.add_theme_color_override(k, UI.TEXT)
	var left := 4.0
	if lead != null:
		lead.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ls := lead.custom_minimum_size
		lead.position = Vector2(4.0, (rh - ls.y) / 2.0)
		lead.size = ls
		b.add_child(lead)
		left = 4.0 + ls.x + 12.0
	var right := 4.0
	var under := 0.0   # room below the name for a value that can't sit beside it
	if chosen:
		var m := Mark.new(20.0, UI.TEXT)
		m.anchor_left = 1.0
		m.anchor_right = 1.0
		m.offset_left = -24.0
		m.offset_right = -4.0
		m.offset_top = (rh - 20.0) / 2.0
		m.offset_bottom = m.offset_top + 20.0
		b.add_child(m)
		right += 28.0
	if value != "":
		var v := UI.label(value, fs, UI.TEXT if not chosen else UI.SUB, true)
		v.name = "Value"
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		v.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		v.anchor_left = 0.0
		v.anchor_right = 1.0
		v.anchor_bottom = 1.0
		v.offset_right = -right
		b.add_child(v)
		var vw := UI.SEMI.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x   # (measured on the text: the label's own size can read low before it is drawn)
		var font: Font = UI.SEMI if chosen else UI.REG
		if width > 0.0 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width - left - right - vw - 16.0:
			under = fs + 10.0
			var vroom := width - left - right - 1.0
			if vw > vroom:   # too long even for its own line: it wraps, never "..."
				under = maxf(under, UI.SEMI.get_multiline_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, vroom, fs).y + 4.0)
				v.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.custom_minimum_size.y = rh + under
			v.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			v.anchor_top = 1.0
			v.offset_top = -under - 6.0
			v.offset_bottom = -6.0
			v.offset_left = left
			if vw <= vroom:
				v.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				v.clip_text = true
		else:
			right += vw + 16.0
	# A name too long for the row's whole width wraps, never "...".
	if width > 0.0:
		var nfont: Font = UI.SEMI if chosen else UI.REG
		var nroom := width - left - right - 2.0
		if nfont.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > nroom:
			b.clip_text = false
			b.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.custom_minimum_size.y += nfont.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, nroom, fs).y - nfont.get_height(fs)
	var idle := UI.box(Color(0, 0, 0, 0), 12)
	idle.content_margin_left = left
	idle.content_margin_right = right
	var down := UI.box(Color(UI.RAISED, 0.6), 12)
	down.content_margin_left = left
	down.content_margin_right = right
	for st in ["normal", "hover", "disabled", "focus"]:
		b.add_theme_stylebox_override(st, idle)
	b.add_theme_stylebox_override("pressed", down)
	if desktop:
		var hov := UI.box(UI.HOVER, 6)
		hov.content_margin_left = left
		hov.content_margin_right = right
		b.add_theme_stylebox_override("hover", hov)
		b.set_meta("own_hover", true)
	if under > 0.0:   # the name keeps to the upper part
		for st in ["normal", "hover", "pressed", "disabled", "focus"]:
			var sb := (b.get_theme_stylebox(st) as StyleBoxFlat).duplicate() as StyleBoxFlat
			sb.content_margin_bottom = under
			b.add_theme_stylebox_override(st, sb)
	return b


static func list_block(rows: Array) -> VBoxContainer:
	## Rows stacked with a hairline between them (the Head office list look).
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	for i in range(rows.size()):
		if i > 0:
			var line := ColorRect.new()
			line.color = UI.RAISED
			line.custom_minimum_size = Vector2(0, 1)
			line.mouse_filter = Control.MOUSE_FILTER_IGNORE
			box.add_child(line)
		box.add_child(rows[i])
	return box


# ---- bottom sheet -----------------------------------------------------------

const SHEET_MARGIN := 14.0   # pop-up cards float with this gap at the sides


func buy_action(price: float, buy: Callable, words := "Buy", wait := Callable()) -> Dictionary:
	## A sheet's buy button ("Buy · £10M", or "Need £2M more" and off). It
	## keeps up while the sheet is open (r12: cash came in and it stayed off),
	## and cash spent meanwhile (a wage, a loan payment) is said, never a
	## button that did nothing. wait: price -> how long until you can pay.
	var live := func() -> Array:
		if Game.cash >= price:
			return ["%s · %s" % [words, Game.money_short(price)], true]
		var w: String = wait.call(price) if wait.is_valid() else ""
		return ["Need %s more" % Game.money_short(price - Game.cash) + (" · " + w if w != "" else ""), false]
	var now: Array = live.call()
	return {"text": now[0], "style": "primary", "disabled": not now[1], "live": live, "call": func():
		if Game.cash < price:
			haptic("error")
			toast("Need %s more" % Game.money_short(price - Game.cash))
		else:
			buy.call()}


func _keep_live(b: Button, live: Callable) -> void:
	var tm := Timer.new()
	tm.wait_time = 0.4
	tm.autostart = true
	b.add_child(tm)
	tm.timeout.connect(func():
		var now: Array = live.call()
		if b.text != String(now[0]):
			b.text = now[0]
		if b.disabled != not now[1]:
			b.disabled = not now[1]
			var r := 8 if desktop else 26
			if b.disabled:
				UI.paint_off(b, r)
			else:
				UI.paint(b, UI.TEXT, UI.INK, r))


func sheet(title: String, body: String, actions: Array, dismissable := true, extra: Control = null) -> Control:
	_cele_step_aside()
	## actions: [{"text": String, "style": "primary"|"secondary"|"plain", "call": Callable}]
	# A fast double tap mustn't stack two copies of the same sheet.
	for it in _stack:
		if is_instance_valid(it["root"]) and String(it.get("title", "")) == title and title != "":
			# The extra content was built for a sheet that won't show: free it, or
			# it lingers as an orphan (with any signals the caller hooked to it).
			if extra != null and extra.get_parent() == null:
				extra.queue_free()
			return it["root"]
	var scr := screen()
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.set_meta("opened_ms", Time.get_ticks_msec())
	root.set_meta("opened_at", _press_pos)
	add_child(root)
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(DIM, 0.0)
	root.add_child(dim)

	# A card that floats in the middle of the screen (owner's choice).
	var pad := 20.0
	var wide_card := extra != null and extra.has_meta("wide_sheet")
	var w := sheet_width(wide_card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	col.position = Vector2(pad, 22)
	col.size = Vector2(w - pad * 2, 0)
	if desktop:
		pad = 24.0
		col.position = Vector2(pad, 22)
		col.size = Vector2(w - pad * 2, 0)
	if title != "":
		var t := UI.label(title, 18 if desktop else UI.FS_SHEET_TITLE, UI.TEXT, true)
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.custom_minimum_size.x = w - pad * 2
		col.add_child(t)
	if body != "":
		var bl := UI.label(body, fs_body(), UI.SUB)
		bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bl.custom_minimum_size.x = w - pad * 2
		col.add_child(bl)
	if extra != null:
		col.add_child(extra)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 4)
	col.add_child(gap)
	var closing := [false]
	var buttons: Array = []   # the action buttons, in order (pinned on a tall card)
	var panel: Control = _desk_dialog_panel() if desktop else GlassPanel.new(28.0, Color(SHEET_TINT, 1.0), 10.0)   # a phone: opaque, nothing reads through
	var default_btn: Array = [null]   # desktop: Enter presses this (the first live primary)
	panel.set_meta("wide_sheet", wide_card)
	var close := func(after: Callable = Callable()):
		if closing[0]:
			return
		closing[0] = true
		for i in range(_stack.size()):
			if _stack[i]["root"] == root:
				_stack.remove_at(i)
				break
		# One mover at a time ("move"): the opening slide, a spring back and
		# this never write the card's height together.
		Motion.tween(panel, "move").tween_property(panel, "position:y", panel.position.y + 16.0, Motion.d(0.18)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		var tw := root.create_tween().set_parallel(true)
		tw.tween_property(panel, "modulate:a", 0.0, 0.18)
		tw.tween_property(dim, "color:a", 0.0, 0.22)
		tw.chain().tween_callback(func():
			root.queue_free()
			if after.is_valid():
				after.call())
	var rows: Array = []   # "row" actions waiting to be set as one list
	for i in range(actions.size() + 1):
		var a: Dictionary = actions[i] if i < actions.size() else {}
		var is_row: bool = String(a.get("style", "")) == "row"
		if not rows.is_empty() and not is_row:
			# A list of choices scrolls with the card; only the buttons after it pin.
			var blk := list_block(rows)
			blk.custom_minimum_size.x = w - pad * 2
			col.add_child(blk)
			rows = []
		if a.is_empty():
			break
		var b: Button
		if is_row:
			b = list_row(String(a["text"]), String(a.get("value", "")), a.get("lead", null), bool(a.get("chosen", false)), w - pad * 2)
			b.disabled = a.get("disabled", false)
			rows.append(b)
		else:
			b = _action_button(a)
			if not desktop:
				b.custom_minimum_size.x = w - pad * 2
			elif bool(a.get("default", false)) and not b.disabled:
				default_btn[0] = b   # r6: a dialog that names its safe choice (Not yet, Cancel) as Enter's
			elif default_btn[0] == null and String(a.get("style", "primary")) == "primary" and not b.disabled and not _names_default(actions):
				default_btn[0] = b
		if a.has("live"):
			_keep_live(b, a["live"])
		var cb: Callable = a.get("call", Callable())
		var keep_open: bool = a.get("keep_open", false)
		var guard := int(a.get("guard_ms", OPEN_GUARD_MS))
		var pays := a.has("live") or spends(String(a.get("text", "")))
		b.pressed.connect(func():
			if just_opened(root, guard) or (pays and second_tap(root)):
				return   # the second tap of the double tap that opened it
			tick()
			if keep_open:
				if cb.is_valid():
					cb.call()
			elif not closing[0]:
				# Do the action now (so leaving the page can't lose it), then slide away.
				close.call()
				if cb.is_valid():
					cb.call())
		if not is_row:
			if not desktop:
				col.add_child(b)
			buttons.append(b)
	if desktop and not buttons.is_empty():
		var bar := _desk_actbar(buttons, w - pad * 2)
		col.add_child(bar)
		buttons = [bar]
	panel.size = Vector2(w, 10)
	panel.position = Vector2((scr.x - w) * 0.5, scr.y * 0.4)
	panel.modulate.a = 0.0
	root.add_child(panel)
	panel.add_child(col)
	var geo := {"rest": scr.y, "buttons": buttons}
	_present_sheet(root, panel, col, dim, geo)

	var opened_ms := Time.get_ticks_msec()
	if dismissable:
		dim.gui_input.connect(func(e: InputEvent):
			# A double tap on whatever opened the sheet mustn't close it at once.
			if e is InputEventMouseButton and e.pressed and Time.get_ticks_msec() - opened_ms > 400:
				close.call())
	if dismissable and not desktop:
		# Apple-style drag: follows the finger down, resists going up (rubber
		# band), and a quick flick down closes it even if it moved only a little.
		var drag := {"on": false, "y0": 0.0, "last_y": 0.0, "last_t": 0, "vel": 0.0}
		panel.gui_input.connect(func(e: InputEvent):
			if closing[0]:
				return
			if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
				if e.pressed:
					drag["on"] = true
					# Caught while it still moves: it stops under the finger.
					Motion.tween(panel, "move").kill()
					drag["y0"] = e.global_position.y - maxf(0.0, panel.position.y - float(geo["rest"]))
					drag["last_y"] = e.global_position.y
					drag["last_t"] = Time.get_ticks_msec()
					drag["vel"] = 0.0
				elif drag["on"]:
					drag["on"] = false
					var moved: float = panel.position.y - float(geo["rest"])
					if Time.get_ticks_msec() - int(drag["last_t"]) > 80:
						drag["vel"] = 0.0   # it had stopped before the finger left: not a flick
					if moved > 90.0 or (float(drag["vel"]) > 900.0 and moved > 12.0):
						close.call()
					else:
						Motion.tween(panel, "move").tween_property(panel, "position:y", geo["rest"], Motion.d(0.3)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			elif e is InputEventMouseMotion and drag["on"]:
				var t_ms := Time.get_ticks_msec()
				var dt := maxf(1.0, float(t_ms - int(drag["last_t"]))) / 1000.0
				drag["vel"] = lerpf(float(drag["vel"]), (e.global_position.y - float(drag["last_y"])) / dt, 0.5)
				drag["last_y"] = e.global_position.y
				drag["last_t"] = t_ms
				var dy: float = e.global_position.y - float(drag["y0"])
				# Downwards follows the finger; upwards moves a little and pushes back.
				panel.position.y = float(geo["rest"]) + (dy if dy >= 0.0 else -sqrt(-dy) * 2.5))
	_stack.append({"root": root, "title": title, "close": func(): close.call() if dismissable else null,
		"panel": panel, "col": col, "geo": geo, "default": default_btn[0]})
	_toast_on_top()
	if desktop:
		_focus_dialog(root, default_btn[0])
	return root


func _desk_dialog_panel() -> Panel:
	## Desktop dialogs: a solid card with a 1 px edge and a soft shadow, no
	## glass (it reads as a window over the page, not a sheet over a phone).
	var p := Panel.new()
	var sb := UI.box(SHEET_TINT, 12)
	sb.set_border_width_all(1)
	sb.border_color = UI.DESK_LINE
	sb.shadow_color = UI.SHADOW   # one light from above: short and tight, not a halo
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 6)
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p


static func _names_default(actions: Array) -> bool:
	for a in actions:
		if a is Dictionary and bool((a as Dictionary).get("default", false)):
			return true
	return false


func _focus_dialog(root: Control, first: Control) -> void:
	## r6: a dialog on a computer takes the keyboard: focus moves into it (its
	## default, else its first button or row), and Tab and the arrows go round
	## its own buttons only. Without it, focus stayed on the page behind, so
	## Enter pressed a hidden button and Tab never reached the dialog.
	var opener := get_viewport().gui_get_focus_owner()
	root.tree_exiting.connect(func(): _refocus(int(root.get_meta("page_opener", 0))))   # opened from another dialog, now gone
	if opener != null and not root.is_ancestor_of(opener):
		# Closed, the dialog hands the focus back to what had it (the next Tab
		# carries on from there, not from the top of the page). By id: a
		# lambda holding a freed node logs an error when it runs.
		var oid := opener.get_instance_id()
		root.tree_exiting.connect(_refocus.bind(oid))
	await get_tree().process_frame
	if not is_instance_valid(root) or not root.is_inside_tree():
		return
	for it in _stack:
		if it["root"] == root and it.get("default") is Control and is_instance_valid(it["default"]):
			first = it["default"]   # set_default may have named it since
	# set_default() may have named one since (a trade, Lock): Enter presses the
	# focused button, so the focus must go to that one, not the first in the
	# ring. A computer's own buttons take no focus until keys are used: let it.
	var named := default_button(root)
	if named != null and not named.disabled and named.focus_mode == Control.FOCUS_NONE:
		named.focus_mode = Control.FOCUS_ALL
	var ring: Array = []
	for n in root.find_children("*", "BaseButton", true, false):
		var b := n as BaseButton
		if b.is_visible_in_tree() and b.focus_mode != Control.FOCUS_NONE and not b.disabled:
			ring.append(b)
	for n in root.find_children("*", "LineEdit", true, false):
		if (n as Control).is_visible_in_tree():
			ring.append(n)
	if ring.is_empty():
		var f := get_viewport().gui_get_focus_owner()
		if f != null and not root.is_ancestor_of(f):
			f.release_focus()   # nothing to focus: at least Enter can't press the page behind
		return
	ring.sort_custom(func(a: Control, b: Control) -> bool:
		var pa := a.get_global_rect().position
		var pb := b.get_global_rect().position
		return pa.y < pb.y - 1.0 or (absf(pa.y - pb.y) <= 1.0 and pa.x < pb.x))
	for i in ring.size():
		var c: Control = ring[i]
		var nx: NodePath = c.get_path_to(ring[(i + 1) % ring.size()])
		var pv: NodePath = c.get_path_to(ring[(i - 1 + ring.size()) % ring.size()])
		c.focus_next = nx
		c.focus_previous = pv
		for side in ["focus_neighbor_bottom", "focus_neighbor_right"]:
			c.set(side, nx)
		for side in ["focus_neighbor_top", "focus_neighbor_left"]:
			c.set(side, pv)
	var f0 := get_viewport().gui_get_focus_owner()
	if f0 != null and root.is_ancestor_of(f0):
		return   # something inside (an amount box) has it already
	var pick_first: Control = named if named != null and ring.has(named) else first
	var want: Control = pick_first if pick_first != null and is_instance_valid(pick_first) and pick_first.is_visible_in_tree() else ring[0]
	want.grab_focus()


func _refocus(oid: int) -> void:
	## A dialog closed: the focus goes back to what had it. Not while another
	## dialog is up (Delete, opened from a save's sheet): that one keeps the
	## keyboard and hands it back when it closes. The page behind once took it,
	## and Enter pressed a hidden button there.
	if oid == 0:
		return
	var o = instance_from_id(oid)
	var top = _stack.back()["root"] if not _stack.is_empty() else null
	if o is Node and top is Node and is_instance_valid(top) and not (top as Node).is_ancestor_of(o):
		(top as Node).set_meta("page_opener", oid)
		return
	if o is Control and is_instance_valid(o) and (o as Control).is_inside_tree() and (o as Control).is_visible_in_tree() and (o as Control).focus_mode != Control.FOCUS_NONE:
		(o as Control).grab_focus.call_deferred()


func _focus_later(b: Control) -> void:
	await get_tree().process_frame
	if is_instance_valid(b) and b.is_visible_in_tree():
		b.grab_focus()


func confirm_top() -> bool:
	## Desktop Enter: presses the open dialog's focused button (Tab moves it),
	## else its main button. False when nothing was pressed.
	if _stack.is_empty():
		return false
	var it: Dictionary = _stack.back()
	var b = it.get("default", null)
	var f := get_viewport().gui_get_focus_owner()
	if f is BaseButton and is_instance_valid(it["root"]) and (it["root"] as Node).is_ancestor_of(f):
		return true   # a focused button presses itself on Enter: pressing it here too ran it twice
	if b is BaseButton and is_instance_valid(b) and not (b as BaseButton).disabled and (b as Control).is_visible_in_tree():
		(b as BaseButton).pressed.emit()
		return true
	return false


func set_default(root: Control, b: BaseButton, focus := false) -> void:
	## Desktop: Enter presses `b` in the open sheet or alert `root` (what
	## sheet() or alert() returned), for a dialog whose main button is in its
	## own content (a trade, Lock). The keyboard focus stays where it is (an
	## amount box keeps it) unless `focus` asks to move it to `b`.
	for it in _stack:
		if it["root"] == root:
			it["default"] = b
			if desktop and focus and b != null:
				_focus_later(b)
			return


func default_button(root: Control) -> BaseButton:
	## The button Enter presses in this open dialog (null: none).
	for it in _stack:
		if it["root"] == root:
			var b = it.get("default", null)
			return b if b is BaseButton and is_instance_valid(b) else null
	return null


func add_overlay(root: Control, close: Callable) -> void:
	## Puts a pop-up made elsewhere (a ContextMenu) on the pop-up stack, so
	## has_open() is true while it shows and Esc or the mouse's back button
	## (close_top) calls `close`. It leaves the stack when it leaves the tree.
	for it in _stack:
		if it["root"] == root:
			return
	_stack.append({"root": root, "title": "", "close": close})
	root.tree_exiting.connect(func(): remove_overlay(root))


func remove_overlay(root: Control) -> void:
	for i in range(_stack.size()):
		if _stack[i]["root"] == root:
			_stack.remove_at(i)
			return


func _present_sheet(root: Control, panel: Control, col: Control, dim: ColorRect, geo: Dictionary) -> void:
	await get_tree().process_frame
	if not is_instance_valid(root):
		return
	var inner := col.get_combined_minimum_size().y
	if desktop:
		# New content is laid out by deferred calls. A frame that starts before
		# they run (a click on a fast PC, in a frame with no physics step)
		# measures wrapped labels at width 0, one word a line, and the card
		# came out as tall as the window. Wait until the height holds still.
		for i in 4:
			await get_tree().process_frame
			if not is_instance_valid(root):
				return
			var again := col.get_combined_minimum_size().y
			if absf(again - inner) < 0.5:
				break
			inner = again
	var scr := screen()
	col.size = Vector2(col.size.x, inner)
	var h := inner + 22.0 + 20.0
	# Taller than the screen (landscape is only 390 high): the card's content
	# scrolls inside it instead of running off the bottom.
	var avail := scr.y - top_inset - bottom_inset - 24.0
	if h > avail and col.get_parent() == panel:
		_scroll_tall(panel, col, geo, col.size.x, avail)
		h = avail
	var sw := sheet_width(bool(panel.get_meta("wide_sheet", false)))
	panel.size = Vector2(sw, h)
	panel.position.x = (scr.x - sw) * 0.5
	# Centred; a tall card starts under the status bar and stays on screen.
	geo["rest"] = _sheet_rest(h, scr)
	panel.position.y = float(geo["rest"]) + (8.0 if desktop else 24.0)
	Motion.tween(panel, "move").tween_property(panel, "position:y", geo["rest"], Motion.d(0.32)).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	var tw := root.create_tween().set_parallel(true)
	tw.tween_property(panel, "modulate:a", 1.0, Motion.d(0.2))
	tw.tween_property(dim, "color:a", dim_alpha(), Motion.d(0.25))


const SHEET_PILL_CLEAR := 52.0   # a phone: the cash pill's 8 + 36, and 8 under it
const SHEET_BAR_CLEAR := 80.0    # a phone: the tab bar's 64 and the 12 under it, and 4 over it


func _sheet_rest(h: float, scr: Vector2) -> float:
	## Where a pop-up card sits. A phone with the bottom tab bar: centred
	## between the cash pill and the bar when it fits there; a taller one
	## keeps its foot clear of the bar first. Otherwise (a computer, the
	## side rail, a very tall card) centred, starting under the status bar.
	var lo := top_inset + 12.0
	if desktop or rail:
		return maxf(lo, (scr.y - h) * 0.5)
	var top := top_inset + SHEET_PILL_CLEAR
	var bot := scr.y - bottom_inset - SHEET_BAR_CLEAR
	if h <= bot - top:
		return top + (bot - top - h) * 0.5
	if h <= bot - lo:
		return bot - h
	return maxf(lo, (scr.y - h) * 0.5)


func _refit_sheets() -> void:
	## The phone turned with a pop-up open: resize and re-centre each card for
	## the new screen (its content, typed amounts and scroll stay as they are).
	# Twice: words that wrap to the new width are only as tall as they need a frame later.
	for i in 2:
		await get_tree().process_frame
		_refit_sheets_now()


func _refit_sheets_now() -> void:
	var scr := screen()
	for it in _stack:
		if it.has("card") and is_instance_valid(it["card"]):
			# An alert: centred again (it stayed where the old screen's middle was).
			var card: Control = it["card"]
			card.position = (scr - card.size) / 2.0
			card.pivot_offset = card.size / 2.0
		if not it.has("panel") or not is_instance_valid(it["panel"]):
			continue
		var panel: Control = it["panel"]
		var col: Control = it["col"]
		var geo: Dictionary = it["geo"]
		var pad := 24.0 if desktop else 20.0
		var old_inner := panel.size.x - pad * 2.0
		var sw := sheet_width(bool(panel.get_meta("wide_sheet", false)))
		var new_inner := sw - pad * 2.0
		for ch in col.find_children("*", "Control", true, false):
			var cw := (ch as Control).custom_minimum_size.x
			if absf(cw - old_inner) < 1.0:
				(ch as Control).custom_minimum_size.x = new_inner
			elif cw > new_inner and cw < old_inner:   # words inside a box in the sheet (Rakeback on a fold's cover)
				(ch as Control).custom_minimum_size.x = maxf(48.0, cw - (old_inner - new_inner))
		col.size.x = new_inner
		var inner := col.get_combined_minimum_size().y
		var avail := scr.y - top_inset - bottom_inset - 24.0
		var h := inner + 42.0
		var pinned: Control = geo.get("acts", null)
		if pinned != null and is_instance_valid(pinned):
			for b in pinned.get_children():
				(b as Control).custom_minimum_size.x = new_inner
			h += pinned.get_combined_minimum_size().y + 12.0
		if col.get_parent() is ScrollContainer:
			var sc := col.get_parent() as ScrollContainer
			h = minf(h, avail)
			_size_tall(sc, pinned, new_inner, h)
		elif h > avail:
			_scroll_tall(panel, col, geo, new_inner, avail)
			h = avail
		panel.size = Vector2(sw, h)
		panel.position.x = (scr.x - sw) * 0.5
		geo["rest"] = _sheet_rest(h, scr)
		panel.position.y = float(geo["rest"])


func _scroll_tall(panel: Control, col: Control, geo: Dictionary, width: float, avail: float) -> void:
	## A card taller than the screen: its text scrolls, and its buttons move to
	## a strip pinned below the scroll, so the way out is always in view.
	# Moving them drops the keyboard's place: a tall window on a computer
	# opened (or shrank) with nothing lit (r18). Given back at the end.
	var held: Control = get_viewport().gui_get_focus_owner() if desktop else null
	if held != null and not panel.is_ancestor_of(held):
		held = null
	var sc := ScrollContainer.new()
	sc.scroll_deadzone = 10
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	sc.position = col.position
	panel.remove_child(col)
	col.position = Vector2.ZERO
	sc.add_child(col)
	panel.add_child(sc)
	var buttons: Array = geo.get("buttons", [])
	# r8: the sheet's own main button (Buy, Sell: meta "pin_go") comes along,
	# above Close: it was under the fold, with only Close in view.
	for n in col.find_children("*", "Button", true, false):
		if n.has_meta("pin_go") and not buttons.has(n):
			n.get_parent().remove_child(n)
			col.add_child(n)
			buttons = [n] + buttons
	var acts: VBoxContainer = null
	if not buttons.is_empty():
		acts = VBoxContainer.new()
		acts.add_theme_constant_override("separation", 12)
		panel.add_child(acts)
		for b in buttons:
			if is_instance_valid(b) and (b as Node).get_parent() == col:
				col.remove_child(b)
				acts.add_child(b)
		if acts.get_combined_minimum_size().y + 12.0 > avail - 42.0 - 120.0:
			# Too many buttons to pin (Autoplay's counts on a phone held
			# sideways, 1.11.12: Close ran off the screen): they stay at the
			# foot of the scroll instead, every one reachable.
			for b in acts.get_children():
				acts.remove_child(b)
				col.add_child(b)
			acts.queue_free()
			acts = null
		else:
			geo["acts"] = acts
	if not desktop:
		# A phone: a short fade at the foot of the scroll while more is below,
		# so a cut line reads as "scrolls", not as the end of the card.
		var fade := TextureRect.new()
		var g := Gradient.new()
		g.set_color(0, Color(SHEET_TINT, 0.0))
		g.set_color(1, Color(SHEET_TINT, 1.0))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill_from = Vector2(0, 0)
		gt.fill_to = Vector2(0, 1)
		gt.width = 4
		gt.height = 32
		fade.texture = gt
		fade.stretch_mode = TextureRect.STRETCH_SCALE
		fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fade.name = "ScrollFade"
		panel.add_child(fade)
		sc.set_meta("fade", fade)
		sc.get_v_scroll_bar().value_changed.connect(func(_v: float): _sync_tall_fade(sc))
		sc.get_v_scroll_bar().changed.connect(func(): _sync_tall_fade(sc))
	_size_tall(sc, acts, width, avail)
	if held != null and is_instance_valid(held) and held.is_visible_in_tree():
		held.grab_focus()


func _sync_tall_fade(sc: ScrollContainer) -> void:
	if not is_instance_valid(sc) or not sc.has_meta("fade"):
		return
	var fade := sc.get_meta("fade") as Control
	if not is_instance_valid(fade):
		return
	var fh := 32.0
	fade.position = Vector2(sc.position.x, sc.position.y + sc.size.y - fh)
	fade.size = Vector2(sc.size.x, fh)
	var bar := sc.get_v_scroll_bar()
	fade.visible = bar.max_value - bar.page - bar.value > 2.0


func _size_tall(sc: ScrollContainer, acts: Control, width: float, h: float) -> void:
	var ah := 0.0
	if acts != null and is_instance_valid(acts) and acts.get_combined_minimum_size().y > 0.0:
		ah = acts.get_combined_minimum_size().y + 12.0   # hidden buttons (none showing) take no room
	sc.size = Vector2(width, maxf(60.0, h - 42.0 - ah))
	if ah > 0.0:
		acts.position = Vector2(sc.position.x, sc.position.y + sc.size.y + 12.0)
		acts.size = Vector2(width, ah - 12.0)
	_sync_tall_fade(sc)


# ---- money flies to your cash (1.2) -------------------------------------------
# A claimed amount leaves where you tapped and lands on the cash readout (the
# pill, or the big number on Earn), which then counts up. Never blocks taps.
var cash_target: Callable   # set by main.gd: returns the global centre of the cash readout


func fly_money(from: Vector2, amount: float) -> void:
	if amount <= 0.0 or not cash_target.is_valid():
		return
	var to: Vector2 = cash_target.call()
	if Motion.reduced():
		return
	var chip := Label.new()
	chip.text = "+" + Game.money_short(amount)
	chip.add_theme_font_override("font", UI.SEMI)
	chip.add_theme_font_size_override("font_size", UI.FS_SECONDARY)
	chip.add_theme_color_override("font_color", UI.INK)
	chip.add_theme_stylebox_override("normal", UI.box(UI.TEXT, 14, 12, 4))
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(chip)
	chip.position = from - Vector2(30, 14)
	var mid := (from + to) * 0.5 + Vector2(0, -60)
	var t := chip.create_tween()
	t.tween_method(func(k: float):
		var p := from.lerp(mid, k).lerp(mid.lerp(to, k), k)   # a soft arc
		chip.position = p - chip.size * 0.5
		chip.scale = Vector2.ONE * (1.0 - 0.35 * k), 0.0, 1.0, Motion.d(0.55)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(func():
		chip.queue_free()
		haptic("light"))


# ---- centred alert ----------------------------------------------------------

func alert(title: String, body: String, actions: Array) -> Control:
	_cele_step_aside()
	# A second request for the same alert while it is open is the same one.
	for it in _stack:
		if is_instance_valid(it["root"]) and String(it.get("alert", "")) == title:
			return it["root"]
	var scr := screen()
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.set_meta("opened_ms", Time.get_ticks_msec())
	root.set_meta("opened_at", _press_pos)
	add_child(root)
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(DIM, 0.0)
	root.add_child(dim)
	var w := minf((380.0 + 60.0 * clampf((scr.x - 1440.0) / 480.0, 0.0, 1.0)) if desktop else 310.0, scr.x - 48.0)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	col.position = Vector2(20, 22)
	# Desktop: words line up on the left and the buttons sit at the right.
	var align := HORIZONTAL_ALIGNMENT_LEFT if desktop else HORIZONTAL_ALIGNMENT_CENTER
	var t := UI.label(title, UI.FS_BODY if not desktop else 16, UI.TEXT, true)
	t.horizontal_alignment = align
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size.x = w - 40
	col.add_child(t)
	if body != "":
		var b := UI.label(body, 14 if desktop else UI.FS_CAPTION, UI.SUB)
		b.horizontal_alignment = align
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size.x = w - 40
		col.add_child(b)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	col.add_child(gap)
	var card: Control = _desk_dialog_panel() if desktop else GlassPanel.new(22.0, ALERT_TINT, 10.0)
	var closing := [false]
	var close := func(after: Callable = Callable()):
		if closing[0]:
			return
		closing[0] = true
		for i in range(_stack.size()):
			if _stack[i]["root"] == root:
				_stack.remove_at(i)
				break
		var tw := root.create_tween().set_parallel(true)
		tw.tween_property(card, "modulate:a", 0.0, 0.16)
		tw.tween_property(dim, "color:a", 0.0, 0.18)
		tw.chain().tween_callback(func():
			root.queue_free()
			if after.is_valid():
				after.call())
	var desk_btns: Array = []
	var default_btn: Button = null
	for a in actions:
		var btn := _action_button(a, 44)
		if desktop:
			desk_btns.append(btn)
			if bool(a.get("default", false)) and not btn.disabled:
				default_btn = btn   # r6: the safe choice named as Enter's
			elif default_btn == null and String(a.get("style", "primary")) == "primary" and not btn.disabled and not _names_default(actions):
				default_btn = btn
		else:
			btn.custom_minimum_size.x = w - 40
		var cb: Callable = a.get("call", Callable())
		var guard := int(a.get("guard_ms", OPEN_GUARD_MS))
		var pays := spends(String(a.get("text", "")))
		btn.pressed.connect(func():
			if just_opened(root, guard) or (pays and second_tap(root)):
				return   # the second tap of the double tap that opened it
			tick()
			close.call(cb))
		if not desktop:
			col.add_child(btn)
	if desktop and not desk_btns.is_empty():
		col.add_child(_desk_actbar(desk_btns, w - 40))
		dim.gui_input.connect(func(e: InputEvent):
			if e is InputEventMouseButton and e.pressed and not just_opened(root):
				close.call())
	card.size = Vector2(w, 100)
	card.modulate.a = 0.0
	root.add_child(card)
	card.add_child(col)
	_present_alert(root, card, col, dim)
	_stack.append({"root": root, "alert": title, "card": card, "close": func(): close.call(), "default": default_btn})
	_toast_on_top()
	if desktop:
		_focus_dialog(root, default_btn)
	elif default_btn != null:
		_focus_later(default_btn)
	return root


const OPEN_GUARD_MS := 350   # a pop-up's buttons ignore taps this soon after it opens
const LOSS_GUARD_MS := 700   # and one that throws something away ("guard_ms" in its action) this soon: a slow double tap is 0.4 to 0.6 s


static func spends(t: String) -> bool:
	## A pop-up button that pays a price ("Buy · £1M", "Hire · £18K", "Move for
	## £2M"): a slow double tap on the row that opened it must not pay.
	for w in ["Buy", "Upgrade", "Hire", "Open ·", "Move for"]:
		if t.begins_with(w) and (t.contains(" · ") or t.contains(Game.CUR)):
			return true
	return false


func second_tap(root: Control) -> bool:
	## A slow double tap: a press on the very spot whose tap opened this
	## pop-up, within LOSS_GUARD_MS. A finger that moved to the button is a
	## real tap at once, so buying one thing after another is never slowed.
	return just_opened(root, LOSS_GUARD_MS) and _press_ms >= _key_ms and _press_pos.distance_to(root.get_meta("opened_at", Vector2.INF)) < SAME_SPOT


func just_opened(root: Control, ms := OPEN_GUARD_MS) -> bool:
	## True for a moment after a sheet or alert opens: a fast double tap on
	## whatever opened it must not also press the button that slid under the
	## finger. Buttons meant to repeat (keep_open) are only slowed at the start.
	return is_instance_valid(root) and Time.get_ticks_msec() - int(root.get_meta("opened_ms", 0)) < ms


func _present_alert(root: Control, card: Control, col: Control, dim: ColorRect) -> void:
	await get_tree().process_frame
	if not is_instance_valid(root):
		return
	var scr := screen()
	var inner := col.get_combined_minimum_size().y
	col.size = Vector2(card.size.x - 40.0, inner)
	card.size = Vector2(card.size.x, inner + 22.0 + 20.0)
	card.position = (scr - card.size) / 2.0
	card.pivot_offset = card.size / 2.0
	card.scale = Vector2(1.03, 1.03) if desktop else Vector2(1.08, 1.08)
	var tw := root.create_tween().set_parallel(true)
	tw.tween_property(card, "scale", Vector2.ONE, Motion.d(0.24)).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "modulate:a", 1.0, 0.18)
	tw.tween_property(dim, "color:a", dim_alpha(), 0.2)


# ---- browser Back (F3) -------------------------------------------------------

var _back_cb: JavaScriptObject   # kept alive while the page runs


func _hook_browser_back() -> void:
	## The page keeps one history entry of its own (export_presets.cfg
	## head_include) and puts it back on every Back press, then calls
	## window.solBack: the same back request Android sends, so a sheet
	## closes, a page pops, a tab goes home, and on Earn "Swipe again to exit"
	## shows (a browser tab itself is closed by the browser).
	_back_cb = JavaScriptBridge.create_callback(func(_a: Array):
		# A computer's layout has no "back again to exit" (Esc never quits):
		# with nothing open to close, the browser's Back leaves the page.
		back_wants_exit = desktop and not has_open()
		back_pressed()   # synchronous: main sets back_wants_exit on a second Back at home
		JavaScriptBridge.get_interface("window").solExit = back_wants_exit   # read by the page (a callback's return value may not reach JS)
		return back_wants_exit)
	JavaScriptBridge.get_interface("window").solBack = _back_cb


var back_wants_exit := false   # web: the game asked to leave (the page then lets the browser go back)


func back_pressed() -> void:
	## A back request to every node, as the phone's back gesture does.
	get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)


# ---- toast ------------------------------------------------------------------

const TOAST_WAIT := 6   # the notes that wait at most (three lost some of a start's: a bet paid, an editor gone)


func toast(text: String, red_mark := false, kind := "") -> void:
	## Toasts queue: a new one never cuts the last one short. A `kind` is for
	## notes the next one makes untrue ("Level 7", then "Level 9"): only the
	## newest of a kind waits.
	toasts_asked += 1
	if kind == "" and (text.begins_with("Need " + Game.CUR) or text.begins_with("Not enough cash")):
		kind = "need"   # ten taps on a dear button left 20 s of these, and pushed real ones out
	if _toast != null and is_instance_valid(_toast):
		if String(_toast.get_meta("text", "")) == text:
			return   # the same message is already showing
		for q in _toast_q:
			if String(q[0]) == text:
				return
		if kind != "":
			_toast_q = _toast_q.filter(func(q): return String(q[2]) != kind)
		_toast_q.append([text, red_mark, kind, Game.started_at])
		if _toast_q.size() > TOAST_WAIT:
			# Keep the newest few, and always a save that failed.
			var drop := 0
			while drop < _toast_q.size() - 1 and String(_toast_q[drop][0]).begins_with("Can't save"):
				drop += 1
			_toast_q.remove_at(drop)
		return
	var pill: Control
	if desktop:
		pill = _desk_dialog_panel()
		pill.add_theme_stylebox_override("panel", _desk_toast_box())
	else:
		pill = GlassPanel.new(22.0, SHEET_TINT, 10.0)   # F2: solid, so the cash never ghosts through
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.modulate.a = 0.0
	pill.position = Vector2(-1000, -1000)
	add_child(pill)
	var l := UI.label(text, 14 if desktop else UI.FS_SECONDARY, UI.TEXT, true)
	l.position = Vector2(32.0 if red_mark else 20.0, 12)
	if desktop:
		l.position.y = 11
	pill.add_child(l)
	if red_mark:
		var m := ColorRect.new()
		m.color = UI.RED
		m.size = Vector2(8, 8)
		m.position = Vector2(18, 18)
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE   # as the pill: the dot took the click meant for the Convert under it
		pill.add_child(m)
	_toast = pill
	pill.set_meta("text", text)
	pill.set_meta("red", red_mark)
	pill.set_meta("kind", kind)
	pill.set_meta("ms", Time.get_ticks_msec())
	_present_toast(pill, l, red_mark)


func _next_toast() -> void:
	## The next note waiting. One said in another game (a reset, a saved game
	## opened) stays with it, as a celebration does.
	_toast = null
	_toast_q = _toast_q.filter(func(q): return Game._same_start(float(q[3]), Game.started_at))
	if not _toast_q.is_empty():
		var nx: Array = _toast_q.pop_front()
		toast(String(nx[0]), bool(nx[1]), String(nx[2]))


func _toast_on_top() -> void:
	## A pop-up or a card opened over the note showing: it stays readable, not
	## dimmed behind it. On a phone it starts again below the pop-up.
	if _toast == null or not is_instance_valid(_toast) or _toast.is_queued_for_deletion():
		return
	var age := Time.get_ticks_msec() - int(_toast.get_meta("ms", 0))
	if desktop or not _toast.has_meta("placed") or not has_open():
		_toast.move_to_front()   # (not placed yet: it finds its own place)
		return
	if age > 1800:
		return   # read by now: it leaves behind the pop-up, never over its buttons
	var again := [String(_toast.get_meta("text", "")), bool(_toast.get_meta("red", false)), String(_toast.get_meta("kind", ""))]
	var first := int(_toast.get_meta("ms", 0))
	_toast.queue_free()
	_toast = null
	toast(again[0], again[1], again[2])
	_toast.set_meta("ms", first)   # once is enough: pop-ups opening one after another kept it up for good


func _present_toast(pill: Control, l: Label, red_mark: bool) -> void:
	await get_tree().process_frame
	if not is_instance_valid(pill):
		return
	pill.set_meta("placed", true)
	var scr := screen()
	# F1: wrap inside the page (never wider than the screen less gutters),
	# at most 3 lines; a short note stays one line.
	var pad := 52.0 if red_mark else 40.0
	var max_w := maxf(120.0, minf(scr.x - 32.0, 440.0 if desktop else maxf(column_width(), 288.0)))
	var w := l.get_minimum_size().x + pad
	var ph := 44.0
	if w > max_w:
		w = max_w
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.max_lines_visible = 3
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.custom_minimum_size.x = w - pad
		l.size = Vector2(w - pad, 0)
		await get_tree().process_frame
		if not is_instance_valid(pill):
			return
		# The label's height is set from its wrapped lines: left at the one-line
		# height, the trim could hide every line (an empty pill on the web).
		# r5: measured from the font (with autowrap and a trim, the label's own
		# minimum height is 1 px, so every line was hidden: an empty pill).
		var f := l.get_theme_font("font")
		var fs := l.get_theme_font_size("font_size")
		var all_h := f.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, w - pad, fs).y
		var n := clampi(roundi(all_h / maxf(1.0, f.get_height(fs))), 1, 3)
		var lh := float(n) * float(l.get_line_height()) + float(n - 1) * float(l.get_theme_constant("line_spacing")) + 2.0   # r7: without the gaps the last line never showed
		l.custom_minimum_size.y = lh
		l.size = Vector2(w - pad, lh)
		ph = maxf(44.0, lh + 24.0)
	pill.size = Vector2(w, ph)
	if desktop:
		_present_corner_toast(pill, l, w, scr)
		return
	# F2: the phone's lane is the foot of the screen, just above the tab bar
	# (a side rail: above the bottom edge), so the title, the cash and the
	# hero stay seen. Slides up from below.
	var y := scr.y - bottom_inset - (16.0 if rail else 104.0) - ph
	var dir := 1.0
	var pc_y := _pc_toast_y()
	var foot := get_tree().get_first_node_in_group("pc_toast_foot") as Control
	if foot != null and foot.is_visible_in_tree():
		y = foot.get_global_rect().end.y - ph - 8.0   # a Landfall match: over the map's foot, never the figures
	elif has_open():
		y = scr.y - bottom_inset - ph - 8.0   # over the tab bar, off while a pop-up is up: never the pop-up's own buttons
	elif pc_y >= 0.0 and not is_instance_valid(_cele_root):   # (a celebration covers that place)
		y = pc_y   # 1.7: My PC's window title bars and desktop icons stay clear
		dir = -1.0
	pill.position = Vector2((scr.x - w) / 2.0, y + (40.0 if dir > 0.0 else -60.0))
	# In, wait, out: one step after another (parallel() pairs each fade with
	# its slide). A parallel tween here once ran the way out during the wait.
	var tw := pill.create_tween()
	tw.tween_property(pill, "position:y", y, Motion.d(0.4)).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(pill, "modulate:a", 1.0, 0.2)
	# Long enough to read: at least 2.6 s, longer for longer messages.
	tw.tween_interval(toast_time(l.text))
	tw.tween_property(pill, "position:y", y + 40.0 * dir, Motion.d(0.3)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(pill, "modulate:a", 0.0, 0.3)
	tw.tween_callback(func():
		pill.queue_free()
		_next_toast())


func _pc_toast_y() -> float:
	## A phone over My PC: the toast sits inside an app's window, under its
	## title bar (close stays seen), or on the desktop just above the
	## taskbar (the icons down the left stay seen). -1 anywhere else.
	for n in get_tree().get_nodes_in_group("pc_toast_window"):
		var w := n as Control   # a PcWindow (not named: the PC compiles when first opened)
		if w != null and w.is_visible_in_tree():
			return w.global_position.y + (w.call("client_rect") as Rect2).position.y + 10.0
	var tb := get_tree().get_first_node_in_group("pc_taskbar") as Control
	if tb != null and tb.is_visible_in_tree():
		return tb.get_global_rect().position.y - 44.0 - 12.0
	return -1.0


func drop_stale_toasts() -> void:
	## After a buy goes through: a "Need £X more" or "Not enough cash" toast
	## showing (or waiting) is no longer true, so it goes at once.
	var stale := func(t: String) -> bool:
		return t.begins_with("Need " + Game.CUR) or t.begins_with("Not enough cash") or t.begins_with("Level up needs ") or t.begins_with("Auto clicker needs ")
	_toast_q = _toast_q.filter(func(q): return not stale.call(String(q[0])))
	if _toast != null and is_instance_valid(_toast) and stale.call(String(_toast.get_meta("text", ""))):
		_toast.queue_free()
		_next_toast()


func drop_run_notes() -> void:
	## A rebirth: the last run's levels, rivals and "Need" notes, waiting or
	## showing, are no longer true. The queue first, so none of them comes next.
	_toast_q = _toast_q.filter(func(q): return String(q[2]) == "")
	if _toast != null and is_instance_valid(_toast) and String(_toast.get_meta("kind", "")) != "":
		_toast.queue_free()
		_next_toast()


func toast_time(text: String) -> float:
	## Seconds a toast stays fully shown on a phone (tests read it).
	return clampf(1.4 + 0.045 * float(text.length()), 2.6, 4.5)


func _desk_toast_box() -> StyleBoxFlat:
	var sb := UI.box(SHEET_TINT, 10)
	sb.set_border_width_all(1)
	sb.border_color = UI.DESK_LINE
	sb.shadow_color = UI.SHADOW
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0, 4)
	return sb


func _present_corner_toast(pill: Control, l: Label, w: float, scr: Vector2) -> void:
	## Desktop: a small note in the bottom-right corner that slides in from
	## the right and leaves the same way; it never covers the page header.
	var x := scr.x - w - 24.0
	var y := scr.y - pill.size.y - 24.0
	# 1.7: over My PC it sits above the taskbar (its clock and heat stay seen).
	var tb := get_tree().get_first_node_in_group("pc_taskbar") as Control
	if tb != null and tb.is_visible_in_tree():
		y = minf(y, tb.get_global_rect().position.y - pill.size.y - 12.0)
	pill.position = Vector2(x + 24.0, y)
	# One step after another; parallel() pairs the fade with each slide.
	var tw := pill.create_tween()
	tw.tween_property(pill, "position:x", x, Motion.d(0.32)).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(pill, "modulate:a", 1.0, 0.18)
	tw.tween_interval(clampf(1.6 + 0.05 * float(l.text.length()), 3.0, 5.0))
	tw.tween_property(pill, "position:x", x + 24.0, Motion.d(0.24)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(pill, "modulate:a", 0.0, 0.24)
	tw.tween_callback(func():
		pill.queue_free()
		_next_toast())


# ---- celebration ------------------------------------------------------------

var _cele_queue: Array = []
var _cele_open := false
var _cele_aside: Callable = Callable()   # closes the card on show and queues it again
var _cele_root: Control                  # the card on show, if any


func clear_passing() -> void:
	## Renders and tests: takes the passing notes away at once, the
	## celebration card and toasts on show and those waiting, so a picture
	## shows the page. Sheets and dialogs stay (close_top() closes those).
	_cele_aside = Callable()
	_cele_queue.clear()
	if _cele_root != null and is_instance_valid(_cele_root):
		_cele_root.queue_free()
	_cele_root = null
	_cele_open = false
	_toast_q.clear()
	if _toast != null and is_instance_valid(_toast):
		_toast.queue_free()
	_toast = null


func _cele_step_aside() -> void:
	## A dialog opening while a celebration shows: the card leaves at once
	## and comes back once the dialog has closed, so it is never half
	## covered behind one.
	if _cele_aside.is_valid():
		var c := _cele_aside
		_cele_aside = Callable()
		c.call()


func celebrate(title: String, line: String, amount: String, still := Callable(), first := false) -> void:
	## Centred card with confetti, for finished goals. Queues if one is showing.
	## `still` is asked when its turn comes: false (claimed, or a Frenzy over)
	## and it isn't said any more. `first`: next in the queue, its time is running.
	var item := [title, line, amount, Game.started_at, still]
	if first:
		_cele_queue.push_front(item)
	else:
		_cele_queue.append(item)
	sound("fanfare")
	if not _cele_open:
		# Next frame: a sheet opened in the same moment (a purchase summary)
		# is in the stack by then, so the celebration waits for it to close.
		_cele_open = true
		_next_celebration.call_deferred()


func _next_celebration() -> void:
	# r15: a goal done in the game that was open before stays with it ("claim
	# it in Goals" over a game that had nothing to claim).
	_cele_queue = _cele_queue.filter(func(q): return Game._same_start(float(q[3]), Game.started_at) and (not (q[4] as Callable).is_valid() or bool(q[4].call())))
	if _cele_queue.is_empty():
		_cele_open = false
		return
	_cele_open = true
	# Never two pop-ups at once: a celebration waits until any open sheet
	# (a purchase summary, a picker) has closed, then shows.
	# Over My PC on a phone a note sits where the card goes: it is read first.
	if has_open() or (not desktop and is_instance_valid(_toast) and _pc_toast_y() >= 0.0):
		get_tree().create_timer(0.4).timeout.connect(_next_celebration)
		return
	var item: Array = _cele_queue.pop_front()
	var scr := screen()
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	_cele_root = root
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(DIM, 0.0)
	root.add_child(dim)
	var w := minf(300.0, scr.x - 56.0)
	# A solid panel: the glass shader bends the sides of a card this shape.
	var card := UI.panel(Color(UI.PANEL, 0.97), radius())   # a card's corner (16, a computer 10)
	card.size = Vector2(w, 210)
	card.position = Vector2((scr.x - w) * 0.5, scr.y * 0.36 - 105.0)
	card.pivot_offset = card.size * 0.5
	root.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.position = Vector2(20, 20)
	col.size = Vector2(w - 40, 170)
	card.add_child(col)
	var ic := Mark.new(40.0, UI.TEXT, 3.5)   # a bare tick: the confetti carries the colour
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(ic)
	var t := UI.label(item[0], UI.FS_SECONDARY, UI.SUB)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(t)
	var l := UI.label(item[1], UI.FS_BODY, UI.TEXT, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = w - 40
	col.add_child(l)
	var a := UI.display(item[2], 34, UI.TEXT)
	a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(a)
	haptic("success")
	if not Game.reduce_motion:
		root.add_child(Confetti.new(Vector2(scr.x * 0.5, card.position.y + 40.0)))
	_toast_on_top()
	# The glass can't be scaled cleanly, so it rises and fades in instead.
	var rest := card.position
	card.position.y += 24.0
	card.modulate.a = 0.0
	var tw := root.create_tween().set_parallel(true)
	tw.tween_property(dim, "color:a", DIM.a * 0.7, 0.2)
	tw.tween_property(card, "modulate:a", 1.0, 0.2)
	tw.tween_property(card, "position", rest, Motion.d(0.4)).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	var closing := [false]
	var close := func():
		if closing[0] or not is_instance_valid(root):
			return
		closing[0] = true
		var tc := root.create_tween().set_parallel(true)
		tc.tween_property(card, "modulate:a", 0.0, 0.18)
		tc.tween_property(card, "position:y", card.position.y - 12.0, Motion.d(0.18))
		tc.tween_property(dim, "color:a", 0.0, 0.22)
		tc.chain().tween_callback(func():
			root.queue_free()
			_next_celebration())
	_cele_aside = func():
		if closing[0]:
			return
		_cele_queue.push_front(item)   # shown again after the dialog
		close.call()
	# It never blocks: taps go straight through, and it leaves by itself.
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for n in card.find_children("*", "Control", true, false):
		(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The wait belongs to the card: a tree timer outlived a card a dialog had
	# already sent away (its nodes freed), and then cleared the next card's
	# step-aside. A tween on the root dies with it.
	var life := root.create_tween()
	life.tween_interval(3.2)
	life.tween_callback(func():
		if closing[0]:
			return
		_cele_aside = Callable()
		close.call())


# ---- drop-down picker -------------------------------------------------------

func pick(title: String, options: Array, current, on_pick: Callable, body := "") -> void:
	_cele_step_aside()
	## A drop-down: a sheet listing the choices as lines, a tick on the current
	## one. options: [[value, label, lead (optional Control, e.g. a logo),
	## value text on the right (optional)], ...]
	var actions: Array = []
	for o in options:
		var v = o[0]
		var lead: Control = o[2] if o.size() > 2 and o[2] is Control else null
		var right: String = String(o[3]) if o.size() > 3 else ""
		actions.append({"text": String(o[1]), "style": "row", "value": right, "lead": lead,
			"chosen": _same(v, current), "call": func(): _pick_call(on_pick, v)})
	actions.append({"text": "Close", "style": "plain"})   # a clear way out, near the thumb
	sheet(title, body, actions)


static func _pick_call(cb: Callable, v) -> void:
	## A pick row's tap: the page that asked may be gone by now (1.8 play
	## test: a freed page's lambda logged a script error).
	if cb.is_valid():
		cb.call(v)


static func _same(a, b) -> bool:
	## Equal values; 1 and 1.0 count as the same, a number never equals text.
	var na := typeof(a) == TYPE_INT or typeof(a) == TYPE_FLOAT
	var nb := typeof(b) == TYPE_INT or typeof(b) == TYPE_FLOAT
	if na and nb:
		return is_equal_approx(float(a), float(b))
	return typeof(a) == typeof(b) and a == b


static func drop_pill(text: String) -> Button:
	## The button that opens a drop-down: the label and a small down arrow,
	## no fill (a filter is not a badge). On a card, callers may paint it.
	var b := UI.pill(text + "  " + UI.DROP, Color(0, 0, 0, 0), UI.TEXT, Kit.fs_secondary() if Kit.desktop else 15, 8 if Kit.desktop else 24)
	# No fill, so no padding on the right: the arrow lines up with the page
	# edge, and a little on the left keeps two drop-downs in a row apart.
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb := b.get_theme_stylebox(st) as StyleBoxFlat
		sb.content_margin_left = 12
		sb.content_margin_right = 0
	b.custom_minimum_size = Vector2(0, Kit.ctrl_h())
	return b
