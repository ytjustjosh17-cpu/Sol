class_name Lazy
extends RefCounted
## Scripts the app needs only once you open them (1.11.2, start-up time):
## the casino lobby and games, Sun Forge and the PC's pages. Godot compiles
## every script a starting script names before the first frame (about 60 µs
## a line: the whole game took 4 to 6 s on a fast PC), so the pages that
## start the app name these by path here, never by class: they compile the
## first time they open. Keep this file free of class names.

const CASINO_PAGE := "res://scripts/casino_page.gd"
const CASINO_GAME := "res://scripts/casino_game.gd"
const CASINO_SCREENS := "casino_screen"   # CasinoGame.SCREEN_GROUP: the lobby and every game
const PC_DESKTOP := "res://scripts/pc/pc_desktop_page.gd"
const PC_APP_PAGE := "res://scripts/pc/pc_app_page.gd"
const PC_INSTALLER := "res://scripts/pc/pc_installer.gd"
# Tabs and pages that are not on screen at start (speed pass): main.gd makes
# the Invest, Items and Profile tabs the first time they open.
const BUSINESS_PAGE := "res://scripts/business_page.gd"
const BUSINESS_DETAIL := "res://scripts/business_detail.gd"
const START_BUSINESS_PAGE := "res://scripts/start_business_page.gd"
const HEAD_OFFICE_PAGE := "res://scripts/head_office_page.gd"
const GOALS_PAGE := "res://scripts/goals_page.gd"
const SMART_SPEND_FORM := "res://scripts/smart_spend_form.gd"
const SAVE_BLOCKED_PAGE := "res://scripts/save_blocked_page.gd"
# The computer's frame: a phone never compiles it.
const DESK_SIDEBAR := "res://scripts/desktop_sidebar.gd"
const DESK_TOP_BAR := "res://scripts/desktop_top_bar.gd"
const EARN_DESK := "res://scripts/earn_desk.gd"
const DESK_KEYS := "res://scripts/desktop_keys.gd"
const INVEST_PAGE := "res://scripts/invest_page.gd"
const ITEMS_PAGE := "res://scripts/items_page.gd"
const PROFILE_PAGE := "res://scripts/profile_page.gd"
const SETTINGS_PAGE := "res://scripts/settings_page.gd"
const BANK_PAGE := "res://scripts/bank_page.gd"
const ACHIEVEMENTS_PAGE := "res://scripts/achievements_page.gd"
const STATS_PAGE := "res://scripts/stats_page.gd"
const REBIRTH_PAGE := "res://scripts/rebirth_page.gd"
const ASSET_DETAIL := "res://scripts/asset_detail.gd"
const PROPERTY_DETAIL := "res://scripts/property_detail.gd"
const SAVES_PAGE := "res://scripts/saves_page.gd"
const STATS_CHART := "res://scripts/stats_chart.gd"


# Speed pass (bench, 1.11.12): the pages above compile on a worker thread a
# moment after start, most likely first, one at a time, so the first tap on
# Invest (1.3 s of compiling on a fast PC) or the PC opens at once. A page
# opened before its turn waits for its own load (the loader shares it), never
# for the whole list. (Loading them in a few big bundles saved nothing that
# could be measured, and made that wait longer: docs/PERFORMANCE.md.) Not on
# the web (no threads there) and not in test runs (a -s script), which keep
# the old first-open path; tests call warm() itself.
const WARM := [BUSINESS_PAGE, GOALS_PAGE, INVEST_PAGE, PROFILE_PAGE, ITEMS_PAGE, PC_DESKTOP, PC_APP_PAGE,
	CASINO_PAGE, SETTINGS_PAGE, BANK_PAGE, REBIRTH_PAGE, ACHIEVEMENTS_PAGE, STATS_PAGE, ASSET_DETAIL,
	PROPERTY_DETAIL, SAVES_PAGE, CASINO_GAME,
	"res://scripts/roulette_page.gd", "res://scripts/blackjack_page.gd", "res://scripts/slots_page.gd",
	"res://scripts/forge_page.gd", "res://scripts/plinko_page.gd", "res://scripts/crash_page.gd",
	"res://scripts/sicbo_page.gd", "res://scripts/video_poker_page.gd", "res://scripts/race_page.gd",
	"res://scripts/tower_page.gd"]
const WARM_DELAY_S := 0.5   # after the first frames: start-up stays as fast as before
static var warm_left: Array = []
static var _warm_cur := ""


static func warm_wanted() -> bool:
	## The real game on a device with threads (not the web, not a test run).
	var tree := Engine.get_main_loop() as SceneTree
	return not OS.has_feature("web") and tree != null and tree.get_script() == null and OS.get_processor_count() > 1


static func warm(tree: SceneTree, delay := WARM_DELAY_S) -> void:
	## Compiles every page in WARM on a worker thread, one after another.
	if not warm_left.is_empty() or _warm_cur != "":
		return
	warm_left = WARM.duplicate()
	if delay > 0.0:
		await tree.create_timer(delay).timeout
	var t0 := Time.get_ticks_msec()
	while not warm_left.is_empty():
		_warm_cur = String(warm_left.pop_front())
		if not ResourceLoader.has_cached(_warm_cur) and ResourceLoader.load_threaded_request(_warm_cur, "", false) == OK:
			while ResourceLoader.load_threaded_get_status(_warm_cur) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				await tree.process_frame
			ResourceLoader.load_threaded_get(_warm_cur)   # done: hand it to the cache
	_warm_cur = ""
	GameLog.info("app", "Pages ready in the background in %d ms" % (Time.get_ticks_msec() - t0))


static func warm_done() -> bool:
	return warm_left.is_empty() and _warm_cur == ""


static func script(path: String) -> Script:
	## The script at `path`, compiled. One left half-loaded in the cache (a
	## test script that failed to compile before the autoloads existed
	## names it, and only its outline is read) is compiled now.
	var s: Script = load(path)
	if s != null and not s.can_instantiate():
		s.reload()
	return s


static func casino_page() -> Control:
	## A new casino lobby (CasinoPage.new()).
	return script(CASINO_PAGE).new()


static func casino_art(kind: String, side: float) -> Control:
	## The casino's picture (CasinoPage.CasinoArt).
	return script(CASINO_PAGE).CasinoArt.new(kind, side)


static func page(path: String) -> Control:
	## A new page from one of the paths above (e.g. BankPage.new()).
	return script(path).new()


static func is_inner(o, path: String, inner: String) -> bool:
	## `o is <class in path>.<inner>`, without naming it. A script not loaded
	## yet has made nothing, so the answer is no and it stays unloaded.
	if not (o is Object) or not is_instance_valid(o) or not ResourceLoader.has_cached(path):
		return false
	var want = script(path).get(inner)
	var s = (o as Object).get_script()
	while s is Script:
		if s == want:
			return true
		s = (s as Script).get_base_script()
	return false


static func pc_desktop() -> Control:
	return script(PC_DESKTOP).new()


static func pc_app(app: String) -> Control:
	return script(PC_APP_PAGE).new(app)


static func pc_installer_at(app: String) -> Control:
	## App Installer at an app's row, as a page (PcAppPage.of(PcInstaller.at(app))).
	return script(PC_APP_PAGE).of(script(PC_INSTALLER).at(app))


static func warm_cached(dir := "res://scripts") -> int:
	## Test runs only (a -s script): every script a test named while it
	## failed to compile (before the autoloads existed) is compiled now, as
	## the whole game was at start before 1.11.2. Returns how many.
	var n := 0
	for f in DirAccess.get_files_at(dir):
		var path := dir.path_join(f)
		if f.ends_with(".gd") and ResourceLoader.has_cached(path):
			var s: Script = load(path)
			if s != null and not s.can_instantiate():
				s.reload()
				n += 1
	for d in DirAccess.get_directories_at(dir):
		n += warm_cached(dir.path_join(d))
	return n


static func is_a(o, path: String) -> bool:
	## `o is <the class in path>`, without naming the class.
	if not (o is Object) or not is_instance_valid(o):
		return false
	var s = (o as Object).get_script()
	while s is Script:
		if (s as Script).resource_path == path:
			return true
		s = (s as Script).get_base_script()
	return false


static func casino_game_shown(tree: SceneTree, busy := false) -> bool:
	## A casino game on screen (with a round going, when `busy`).
	for n in tree.get_nodes_in_group(CASINO_SCREENS):
		if is_a(n, CASINO_GAME) and (n as Control).is_visible_in_tree() and (not busy or bool(n.call("is_busy"))):
			return true
	return false


static func casino_bet_live(tree: SceneTree) -> bool:
	## A casino game on screen with a bet still in play (an update waits for it).
	for n in tree.get_nodes_in_group(CASINO_SCREENS):
		if is_a(n, CASINO_GAME) and (n as Control).is_visible_in_tree() and bool(n.call("bet_live")):
			return true
	return false


class Later extends Control:
	## Holds the place of a picture from a script that compiles when first
	## needed (the casino's): it is made the first time this shows, and fills
	## this box. Square `side` units.
	var _make: Callable
	var made: Control = null

	func _init(make: Callable, side: float) -> void:
		_make = make
		custom_minimum_size = Vector2(side, side)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _notification(what: int) -> void:
		if (what == NOTIFICATION_READY or what == NOTIFICATION_VISIBILITY_CHANGED) and made == null and is_visible_in_tree():
			_build.call_deferred()

	func _build() -> void:
		if made != null or not is_instance_valid(self) or not is_visible_in_tree():
			return
		made = _make.call()
		made.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		made.custom_minimum_size = Vector2.ZERO
		add_child(made)
