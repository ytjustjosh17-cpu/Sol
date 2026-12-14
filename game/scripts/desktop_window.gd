class_name DeskWindow
extends Node
## The PC window (Kit.desktop only): a sensible first size, a minimum size,
## size, place and maximised remembered on this computer, F11 for full
## screen, the UI scale (from the screen's DPI and size, or Settings >
## Display) and Text size, and the Graphics settings: frame rate limit,
## VSync, window mode, the FPS counter and the effects level.
## Kept in user://window.cfg, never in the save: it belongs to the computer,
## not the game.
## Tests and renders (`--desktop` without the export feature) leave the
## window alone and never read or write the file.

const CFG := "user://window.cfg"
const MIN_UNITS := Vector2(1024, 640)    # the smallest window, in units at the UI scale
const FIRST_MAX := Vector2(1600, 1000)   # a first start never opens bigger than this (units)
const SCALE_MIN := 0.75   # Settings > Display > Interface size slider, in 5% steps
const SCALE_MAX := 2.0
const TEXT_MIN := 0.85    # Settings > Display > Text size slider
const TEXT_MAX := 1.5
## Graphics (Settings > Graphics). A frame rate limit of FPS_SCREEN follows
## the screen's refresh rate (the default); 0 is no limit.
const FPS_SCREEN := -1
const FPS_CHOICES := [30, 60, 120, 144, 240, 0]
const MODES := ["windowed", "borderless", "fullscreen"]   # borderless full screen, or exclusive full screen
const FX_NAMES := ["Low", "Normal", "High"]

signal graphics_changed   # a Graphics setting changed (Kit passes it on)

var managed := false      # this run owns the real window (not a test or a render)
var web := false          # 1.11.2: a wide browser (the PC design): settings kept, only the frame rate applied
var _cfg := ConfigFile.new()
var _last := {}
var _poll := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Only the real PC build (export feature "desktop") or `--manage-window`
	# after `--` touches the window; `--desktop` renders and tests don't.
	var own := OS.has_feature("desktop") or OS.get_cmdline_user_args().has("--manage-window")
	managed = own and DisplayServer.get_name() != "headless"
	web = WebHost.on()
	if managed or web:
		_cfg.load(CFG)
		apply_graphics()
	if managed:
		_place_window.call_deferred()
	if "desk_stay_on" in Game:
		Game.set("desk_stay_on", stay_on())   # Settings > Game > Keep running when idle


func scale_pref() -> float:
	## The chosen UI scale: 0 = automatic. `--ui-scale=1.5` after `--` wins
	## (renders use it, so pictures don't depend on the machine).
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--ui-scale="):
			return clampf(String(a).get_slice("=", 1).to_float(), 0.0, 3.0)
	if not managed and not web and not _cfg.has_section_key("display", "ui_scale"):
		return 1.0   # tests and renders: 100% unless a test sets it
	return float(_cfg.get_value("display", "ui_scale", 0.0))


func scale_now() -> float:
	## Pixels per unit before Text size.
	var v := scale_pref()
	if v > 0.0:
		return v
	return auto_scale() if managed or web else 1.0   # a test's "automatic" is 100%, whatever the machine


static func auto_scale() -> float:
	## From the screen (never the window, so a resize never rescales): the
	## larger of its DPI scale and its size scale. Windows reports 96 dpi at
	## 100%, 144 at 150%, 192 at 200%; macOS gives its own scale. A big screen
	## at 100% (2560 x 1440, 3840 x 2160) grows the UI too, so the page fills
	## it instead of stopping two thirds across.
	if WebHost.on():
		# 1.9.3: a browser on a sharp screen (window pixels per CSS pixel).
		# 1.11.2: only that: the page is a window of any size, so the
		# screen's size says nothing (and it was never used before: a
		# browser's "automatic" was always 100%).
		return clampf(snappedf(WebHost.dpr(), 0.25), 1.0, 2.5)
	var scr := DisplayServer.window_get_current_screen()
	var dpi_k := 1.0
	if OS.has_feature("macos"):
		dpi_k = DisplayServer.screen_get_scale(scr)
	else:
		var dpi := DisplayServer.screen_get_dpi(scr)
		if dpi >= 72:
			dpi_k = float(dpi) / 96.0
	return scale_for_screen(dpi_k, Vector2(DisplayServer.screen_get_size(scr)))


static func scale_for_screen(dpi_k: float, screen: Vector2) -> float:
	## The automatic UI scale for a screen of `screen` pixels whose DPI gives
	## `dpi_k`: the DPI scale rounded to a quarter, or the screen's size over
	## 1920 x 1080 to the nearest 5%, whichever is larger; 1.0 to 2.5.
	## 1920 x 1080 and 1366 x 768 give 1.0, 2560 x 1440 1.35 (about the 1920
	## layout, so type isn't tiny and pages fill the screen), 3840 x 2160 2.0.
	## (Before 1.4's fix round it floored to a quarter: 2560 x 1440 was 1.25.)
	var size_k := 1.0
	if screen.x > 0.0 and screen.y > 0.0:
		size_k = snappedf(minf(screen.x / 1920.0, screen.y / 1080.0), 0.05)
	return clampf(maxf(snappedf(dpi_k, 0.25), size_k), 1.0, 2.5)


func set_ui_scale(v: float) -> void:
	_cfg.set_value("display", "ui_scale", v)
	_save()
	if managed:
		_apply_min_size.call_deferred()


func toggle_fullscreen() -> void:
	## F11 and Alt+Enter: windowed, or the full screen mode last chosen
	## (borderless unless Settings > Graphics says full screen).
	if web:
		set_web_full(not web_full())   # Alt+Enter in a browser: the page's own full screen
		return
	if window_mode() != "windowed":
		set_window_mode("windowed")
	else:
		set_window_mode(String(_cfg.get_value("graphics", "full_kind", "borderless")))


# ---- text size ----------------------------------------------------------------

func text_size(fallback: float) -> float:
	## Text size on this computer (85% to 150%). Before 1.4 it lived in the
	## save (Game.ui.text_size, 90% to 130%): that is the start value.
	return clampf(float(_cfg.get_value("display", "text_size", fallback)), TEXT_MIN, TEXT_MAX)


func set_text_size(v: float) -> void:
	_cfg.set_value("display", "text_size", clampf(snappedf(v, 0.05), TEXT_MIN, TEXT_MAX))
	_save()
	if managed:
		_apply_min_size.call_deferred()


# ---- graphics -------------------------------------------------------------------
# Kept with the window in user://window.cfg, never in the save. Only the real
# PC build applies them to the engine (`managed`); tests and renders keep the
# values in memory so the settings page can be driven.

func screen_hz() -> int:
	## The screen's refresh rate, or 60 when the system won't say.
	if DisplayServer.get_name() == "headless":
		return 60
	var hz := DisplayServer.screen_get_refresh_rate(DisplayServer.window_get_current_screen())
	return int(roundf(hz)) if hz > 1.0 else 60


func fps_pref() -> int:
	## The chosen limit: FPS_SCREEN (the screen's rate), 0 (none) or a number.
	return int(_cfg.get_value("graphics", "fps", FPS_SCREEN))


func fps_limit() -> int:
	## What Engine.max_fps gets: the chosen limit, the screen's rate by default.
	var v := fps_pref()
	return screen_hz() if v == FPS_SCREEN else maxi(v, 0)


func set_fps(v: int) -> void:
	_set_graphics("fps", v)


func vsync() -> bool:
	return bool(_cfg.get_value("graphics", "vsync", true))


func set_vsync(on: bool) -> void:
	_set_graphics("vsync", on)


func show_fps() -> bool:
	return bool(_cfg.get_value("graphics", "show_fps", false))


func set_show_fps(on: bool) -> void:
	_set_graphics("show_fps", on)


func fx() -> int:
	## Effects level: 0 Low, 1 Normal, 2 High (the default on a computer).
	return clampi(int(_cfg.get_value("graphics", "fx", 2)), 0, 2)


func set_fx(v: int) -> void:
	_set_graphics("fx", clampi(v, 0, 2))


func auto_update() -> bool:
	## Settings > Update automatically: a new Sol.exe downloads by itself;
	## it goes in on Restart. On by default.
	return bool(_cfg.get_value("update", "auto", true))


func set_auto_update(on: bool) -> void:
	_cfg.set_value("update", "auto", on)
	_save()


func stay_on() -> bool:
	## Settings > Game > Keep running when idle: a window left on screen
	## keeps earning live for as long as it stays open, instead of going
	## still after 5 minutes. On by default (1.10.x). Game reads it as Game.desk_stay_on.
	return bool(_cfg.get_value("game", "stay_on", true))


func set_stay_on(on: bool) -> void:
	_cfg.set_value("game", "stay_on", on)
	_save()


func window_mode() -> String:
	## "windowed", "borderless" (full screen without changing the screen's
	## mode) or "fullscreen" (exclusive). Before 1.4 only a full screen
	## yes or no was kept: that reads as borderless.
	var m := String(_cfg.get_value("window", "mode", ""))
	if m in MODES:
		return m
	return "borderless" if bool(_cfg.get_value("window", "fullscreen", false)) else "windowed"


func set_window_mode(m: String) -> void:
	if not m in MODES:
		return
	_cfg.set_value("window", "mode", m)
	_cfg.set_value("window", "fullscreen", m != "windowed")
	if m != "windowed":
		_cfg.set_value("graphics", "full_kind", m)
	_save()
	if managed:
		_apply_mode()
		_last = _state()
	graphics_changed.emit()


# ---- monitor and resolution ---------------------------------------------------
# Settings > Display. Godot never changes a screen's own video mode: full
# screen (borderless or exclusive) always runs at the screen's resolution,
# so the choice there is "Desktop"; a window offers sizes that fit.

const WINDOW_SIZES := [Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1440, 900), Vector2i(1600, 900),
	Vector2i(1680, 1050), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3200, 1800), Vector2i(3840, 2160)]

var test_screens: Array = []   # tests: pretend screen sizes ([Vector2i, ...]); empty = the real ones


func screen_sizes() -> Array:
	## Each screen's size in pixels, in the system's order.
	if not test_screens.is_empty():
		return test_screens.duplicate()
	var out: Array = []
	for i in DisplayServer.get_screen_count():
		out.append(DisplayServer.screen_get_size(i))
	return out


func screen_now() -> int:
	## The screen the window is on (or the one chosen, in tests and renders).
	if managed:
		return DisplayServer.window_get_current_screen()
	return clampi(int(_cfg.get_value("window", "screen", 0)), 0, maxi(0, screen_sizes().size() - 1))


static func screen_name(i: int, sz: Vector2i) -> String:
	return "Screen %d · %d x %d" % [i + 1, sz.x, sz.y]


func set_screen(i: int) -> void:
	## Moves the game to another screen, keeping its window mode.
	if i < 0 or i >= screen_sizes().size():
		return
	_cfg.set_value("window", "screen", i)
	_save()
	if managed and i != DisplayServer.window_get_current_screen():
		var m := window_mode()
		if m != "windowed":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		var area := DisplayServer.screen_get_usable_rect(i)
		var sz := DisplayServer.window_get_size()
		sz = Vector2i(mini(sz.x, area.size.x), mini(sz.y, area.size.y))
		DisplayServer.window_set_size(sz)
		DisplayServer.window_set_position(area.position + (area.size - sz) / 2)
		DisplayServer.window_set_current_screen(i)
		if m != "windowed":
			_apply_mode()
		_apply_min_size()
		_last = _state()
	graphics_changed.emit()


func window_size() -> Vector2i:
	## The window's size in pixels (the size kept for the next start in tests).
	if managed or not _cfg.has_section_key("window", "size"):
		return DisplayServer.window_get_size()
	return _cfg.get_value("window", "size", Vector2i(1440, 900))


func window_sizes() -> Array:
	## The window sizes that fit the screen the game is on (less the taskbar).
	var scr: Vector2i = screen_sizes()[screen_now()] if not screen_sizes().is_empty() else Vector2i(1920, 1080)
	var room := Vector2i(scr)
	if managed:
		room = DisplayServer.screen_get_usable_rect(screen_now()).size
	var least := Vector2i((MIN_UNITS * scale_now()).round())   # the window's minimum size
	var out: Array = []
	for v in WINDOW_SIZES:
		if v.x <= room.x and v.y <= room.y and v.x >= mini(least.x, room.x) and v.y >= mini(least.y, room.y):
			out.append(v)
	if out.is_empty():
		out.append(Vector2i(mini(room.x, 1280), mini(room.y, 720)))
	return out


func set_window_size(v: Vector2i) -> void:
	## A window of this size, centred on its screen (out of full screen or
	## maximised first).
	_cfg.set_value("window", "size", v)
	_cfg.set_value("window", "maximised", false)
	_save()
	if managed:
		if window_mode() != "windowed":
			set_window_mode("windowed")
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		var area := _usable()
		var sz := Vector2i(mini(v.x, area.size.x), mini(v.y, area.size.y))
		DisplayServer.window_set_size(sz)
		DisplayServer.window_set_position(area.position + (area.size - sz) / 2)
		_last = _state()
	graphics_changed.emit()


func _apply_mode() -> void:
	var m := window_mode()
	match m:
		"borderless":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		"fullscreen":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		_:
			var back := DisplayServer.WINDOW_MODE_MAXIMIZED if bool(_cfg.get_value("window", "maximised", false)) else DisplayServer.WINDOW_MODE_WINDOWED
			DisplayServer.window_set_mode(back)


func _set_graphics(key: String, v) -> void:
	_cfg.set_value("graphics", key, v)
	_save()
	apply_graphics()
	graphics_changed.emit()


func apply_graphics() -> void:
	## The frame rate limit and VSync, on the real PC build only. Away mode
	## (Game.desk_go_away) drops the rate and puts this value back on return.
	if web:
		Engine.max_fps = fps_limit()   # a browser has no VSync switch or window of its own
		return
	if not managed:
		return
	Engine.max_fps = fps_limit()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync() else DisplayServer.VSYNC_DISABLED)


func _unhandled_key_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if k != null and k.pressed and not k.echo and (k.keycode == KEY_F11 or (k.keycode == KEY_ENTER and k.alt_pressed)):
		toggle_fullscreen()
		get_viewport().set_input_as_handled()


func _usable() -> Rect2i:
	return DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())


func _apply_min_size() -> void:
	var area := _usable()
	var k := scale_now()
	var want := Vector2i((MIN_UNITS * k).round())
	DisplayServer.window_set_min_size(Vector2i(mini(want.x, area.size.x), mini(want.y, area.size.y)))


func _place_window() -> void:
	DisplayServer.window_set_title("Sol")
	_apply_min_size()
	var area := _usable()
	var sz: Vector2i = _cfg.get_value("window", "size", Vector2i.ZERO)
	var pos: Vector2i = _cfg.get_value("window", "position", Vector2i(-99999, -99999))
	if sz.x < 200 or sz.y < 200:
		# First start: 80% of the screen, no bigger than FIRST_MAX units, centred.
		var k := scale_now()
		var most := Vector2i((FIRST_MAX * k).round())
		sz = Vector2i(mini(int(area.size.x * 0.8), most.x), mini(int(area.size.y * 0.8), most.y))
		pos = area.position + (area.size - sz) / 2
	sz = Vector2i(mini(sz.x, area.size.x), mini(sz.y, area.size.y))
	# A saved place on a screen that is gone (a laptop off its monitor): centre it.
	var on_screen := false
	for i in DisplayServer.get_screen_count():
		if DisplayServer.screen_get_usable_rect(i).grow(-40).has_point(pos + Vector2i(80, 20)):
			on_screen = true
	if not on_screen:
		pos = area.position + (area.size - sz) / 2
	DisplayServer.window_set_size(sz)
	DisplayServer.window_set_position(pos)
	if window_mode() != "windowed":
		_apply_mode()
	elif bool(_cfg.get_value("window", "maximised", false)):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
	_last = _state()


func _state() -> Dictionary:
	var m := DisplayServer.window_get_mode()
	return {"mode": m, "size": DisplayServer.window_get_size(), "pos": DisplayServer.window_get_position()}


func _process(delta: float) -> void:
	## Twice a second: remember a moved, resized or maximised window.
	if not managed:
		return
	_poll += delta
	if _poll < 0.5:
		return
	_poll = 0.0
	var st := _state()
	if st == _last:
		return
	_last = st
	_remember(st)


func _remember(st: Dictionary) -> void:
	var m: int = st["mode"]
	var full := m == DisplayServer.WINDOW_MODE_FULLSCREEN or m == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	_cfg.set_value("window", "fullscreen", full)
	var mode := "windowed"
	if full:
		mode = "fullscreen" if m == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN else "borderless"
	_cfg.set_value("window", "mode", mode)
	if not full:
		_cfg.set_value("window", "maximised", m == DisplayServer.WINDOW_MODE_MAXIMIZED)
	if m == DisplayServer.WINDOW_MODE_WINDOWED:
		_cfg.set_value("window", "size", st["size"])
		_cfg.set_value("window", "position", st["pos"])
	_save()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and managed:
		_remember(_state())


func _save() -> void:
	if managed or web:   # a browser keeps window.cfg in its own storage
		_cfg.save(CFG)


# ---- full screen in a browser (1.11.2) -----------------------------------------
# A browser's page goes full screen only from a press (the browser's rule):
# Settings > Full screen calls this from its switch. Esc, or the browser's own
# exit, leaves it; WebHost.watch_full tells the page.

static func web_full() -> bool:
	return WebHost.full()


static func set_web_full(on: bool) -> void:
	if not WebHost.on():
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)
