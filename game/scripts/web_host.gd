class_name WebHost
## Sol in a browser (1.9, the Web export). Phones, the PC and tests never use
## the browser: every check is false there, so nothing changes for them.
##   on():     running in a browser.
##   wide():   a wide window not driven by touch: the PC design (Kit.desktop).
##             Phones and tablets in a browser keep the phone design.
##   dpr():    window pixels per CSS pixel (a phone's sharp screen).
##   keep_storage(), download_text(), pick_text(): the browser's games kept
##             safe, and a game saved to or loaded from a file (1.10 D2).
##   hidden(): the tab is in the background; url_number(): a test's
##             setting from the address (1.10.5).
##   text_side(): Text size works in a short window too (1.13).
##   origin(): the page's own address (cloud save is at /api on the same
##             site, so no address is typed into the web build).

const WIDE_MIN := 900   # CSS pixels across (and not touch) for the PC design

static var _wide := -1


static func on() -> bool:
	return OS.has_feature("web")


static func calm() -> bool:
	## The visitor asked their device for less motion.
	if not on():
		return false
	var v = JavaScriptBridge.eval("window.matchMedia('(prefers-reduced-motion: reduce)').matches ? 1 : 0", true)
	return (v is int or v is float) and int(v) == 1


static func wide() -> bool:
	## Decided once, at start (a layout never switches while playing).
	if not on():
		return false
	if _wide < 0:
		# Not "a mouse is there" (a browser with none says neither), but "the
		# main pointer is not a finger": phones and tablets say coarse.
		# The bridge hands numbers back as numbers (a true/false may come
		# back as one too): ask for 1 or 0.
		var v = JavaScriptBridge.eval("(window.innerWidth >= %d && !window.matchMedia('(pointer: coarse)').matches) ? 1 : 0" % WIDE_MIN, true)
		_wide = 1 if (v is int or v is float) and int(v) == 1 else 0
	return _wide == 1


const TEXT_SIDE_LAND := 340.0   # units the height keeps in a sideways window at Extra text


static func text_side(t: float, win: Vector2, normal: float, large: float, extra: float) -> float:
	## 1.13: Text size works whatever the window's shape in a browser: its bars
	## make a phone's window short, and there Normal, Large and Extra all drew
	## the same size. The fewest units the shorter side keeps at text size `t`
	## in a window that isn't tall (Kit.min_side): upright, the phone's own
	## floors; sideways a little more, so Earn's three tiles stay on screen.
	## 0 outside a browser. Tests ask for it with `--web-text`.
	if t <= 1.0 or not (on() or OS.get_cmdline_user_args().has("--web-text")):
		return 0.0
	if win.x > win.y:
		return lerpf(normal, TEXT_SIDE_LAND, clampf((t - 1.0) / 0.3, 0.0, 1.0))
	if t <= 1.15:
		return lerpf(normal, large, (t - 1.0) / 0.15)
	return lerpf(large, extra, clampf((t - 1.15) / 0.15, 0.0, 1.0))


## 1.13: the quiet reminder (Saves and Profile), only in a browser and only
## while the open game has no cloud code.
const ONLY_HERE := "Only in this browser"
const ONLY_HERE_LONG := "Your game is only in this browser. Save to cloud to keep it safe."


static var _dpr := -1.0


static func dpr() -> float:
	## The browser's devicePixelRatio: window pixels per CSS pixel. A phone's
	## browser hands the game its screen's real pixels (3 per CSS pixel on
	## many phones), so the phone design must scale by this, as the app does
	## by Android's density. 1 outside a browser. Read once, at start.
	if not on():
		return 1.0
	if _dpr < 0.0:
		var v = JavaScriptBridge.eval("window.devicePixelRatio || 1", true)
		_dpr = clampf(float(v), 1.0, 4.0) if (v is int or v is float) else 1.0
	return _dpr


static func hidden() -> bool:
	## The tab is in the background (1.10.5: update checks wait for it).
	if not on():
		return false
	var v = JavaScriptBridge.eval("document.hidden ? 1 : 0", true)
	return (v is int or v is float) and int(v) == 1


static func url_number(key: String) -> float:
	## A number from the page's address (?key=12), -1 when there is none.
	## Only tests use one (tools/web_update_test.js: short update timings).
	if not on() or not key.is_valid_identifier():
		return -1.0
	var v = JavaScriptBridge.eval("(function(){var x=parseFloat(new URLSearchParams(location.search).get('%s'));return isFinite(x)?x:-1;})()" % key, true)
	return float(v) if (v is int or v is float) else -1.0


static func keep_storage() -> void:
	## 1.10 D2: asks the browser to keep this site's storage (the games)
	## when space runs low. Browsers decide quietly; nothing is shown.
	if on():
		JavaScriptBridge.eval("navigator.storage && navigator.storage.persist && navigator.storage.persist()", true)


static func download_text(file_name: String, text: String) -> void:
	## Hands the browser a small text file to save (Downloads).
	if on():
		JavaScriptBridge.download_buffer(text.to_utf8_buffer(), file_name, "text/plain")


static var _pick_cb: JavaScriptObject   # kept alive while the file picker is open


static func pick_text(done: Callable) -> void:
	## Opens the browser's file picker; `done` gets the chosen file's text
	## (at most 2 MB), or nothing if no file was picked.
	if not on():
		return
	_pick_cb = JavaScriptBridge.create_callback(func(args: Array):
		_pick_cb = null
		done.call(String(args[0]) if args.size() > 0 and args[0] != null else ""))
	var win := JavaScriptBridge.get_interface("window")
	win.solPickDone = _pick_cb
	JavaScriptBridge.eval("""(function(){var i=document.createElement('input');i.type='file';i.accept='.txt,text/plain';
i.onchange=function(){var f=i.files&&i.files[0];if(!f||f.size>2000000){window.solPickDone('');return;}
var r=new FileReader();r.onload=function(){window.solPickDone(String(r.result));};r.onerror=function(){window.solPickDone('');};r.readAsText(f);};
i.click();})()""", true)


static func can_share() -> bool:
	## A phone browser's own Share sheet (navigator.share). Never on a PC page.
	if not on() or wide():
		return false
	return str(JavaScriptBridge.eval("(navigator.share ? 1 : 0)", true)) == "1"


static func share_text(text: String) -> void:
	## From a press (the browser's rule). Text only, nothing else is sent.
	if not on():
		return
	JavaScriptBridge.eval("navigator.share && navigator.share({text: %s}).catch(function(){})" % JSON.stringify(text), true)


static func can_full() -> bool:
	## The page can go full screen (an iPhone's browser can't).
	return on() and str(JavaScriptBridge.eval("(document.documentElement.requestFullscreen || document.documentElement.webkitRequestFullscreen) ? 1 : 0", true)) == "1"


static var _hide_cb: JavaScriptObject   # kept alive while the page runs
static var _show_cb: JavaScriptObject


static func watch_hide(cb: Callable, back: Callable) -> void:
	## 1.12: the tab hidden or the page closing (a phone switching apps, a
	## swipe away): `cb` saves, so a phone browser loses no play. `back` runs
	## when the tab shows again (r13).
	## The engine only copies the save to the browser's storage on a later
	## frame, which a reload or a closed tab never has, so solFlush (added to
	## index.js by tools/web_engine_fixes.sh) writes it there at once.
	if not on() or _hide_cb != null:
		return
	_hide_cb = JavaScriptBridge.create_callback(func(_args: Array): cb.call())
	var win := JavaScriptBridge.get_interface("window")
	win.solHidden = _hide_cb
	_show_cb = JavaScriptBridge.create_callback(func(_args: Array): back.call())
	win.solShown = _show_cb
	JavaScriptBridge.eval("""(function(){var f=function(){if(window.solFlush)window.solFlush();};
var h=function(){window.solHidden();f();}, s=function(){window.solShown();f();};
document.addEventListener('visibilitychange', function(){ if (document.hidden) h(); else s(); });
window.addEventListener('pagehide', h);
window.addEventListener('pageshow', function(e){ if (e.persisted) s(); });})();""", true)


static var _taken_cb: JavaScriptObject   # kept alive while the page runs


static func watch_tabs(cb: Callable) -> void:
	## Sol opened in another tab: only the newest one plays and saves (each tab
	## holds its own copy of the files, and an old one overwrote newer play).
	## `cb` gets true when this tab may save a last time (it has just been
	## taken over). The page covers this tab itself (export preset "Web").
	if not on() or _taken_cb != null:
		return
	_taken_cb = JavaScriptBridge.create_callback(func(args: Array):
		cb.call(args.size() > 0 and int(args[0]) == 1))
	var win := JavaScriptBridge.get_interface("window")
	win.solTaken = _taken_cb
	var gone = JavaScriptBridge.eval("(window.solGone && window.solGone()) ? 1 : 0", true)
	if (gone is int or gone is float) and int(gone) == 1:
		cb.call(false)   # taken over while still loading


static var _no_save_cb: JavaScriptObject


static func watch_no_save(cb: Callable) -> void:
	## `cb` runs when the browser refuses to keep the game: at start (storage
	## blocked) or on a later copy (storage full).
	if not on() or _no_save_cb != null:
		return
	_no_save_cb = JavaScriptBridge.create_callback(func(_args: Array): cb.call())
	var win := JavaScriptBridge.get_interface("window")
	win.solNoSave = _no_save_cb
	if not OS.is_userfs_persistent():
		cb.call()


static func take_hash() -> String:
	## 1.12 Move: the "#..." part of the address (a backup code in a link),
	## then cleared from the address bar so history and bookmarks don't keep it.
	if not on():
		return ""
	# The page's head script moves it to sessionStorage before the game loads
	# (so a reload on the way, an update or the offline copy, keeps it).
	var v = JavaScriptBridge.eval("""(function(){var h='';try{h=sessionStorage.getItem('solMove')||'';sessionStorage.removeItem('solMove');}catch(e){}
if(!h){h=decodeURIComponent((location.hash||'').substring(1));}
if(location.hash){try{history.replaceState(null,'',location.pathname+location.search);}catch(e){location.hash='';}}
return h.length<4000000?h:'';})()""", true)
	return str(v) if v != null else ""


static func origin() -> String:
	if not on():
		return ""
	var v = JavaScriptBridge.eval("window.location.origin", true)
	var s := str(v) if v != null else ""
	return s if s.begins_with("https://") or s.begins_with("http://") else ""


# ---- full screen (1.11.2) -------------------------------------------------------
# Settings > Full screen. The page asks through the engine (from a press: the
# browser's rule); whether it is full screen, and when that changes (Esc, the
# browser's own exit), come from the browser itself: one listener, no polling.

static var _fs_cb: JavaScriptObject   # kept alive while the page runs
static var full_changed := Callable()  # the open Settings page's handler (replaced by the next one)


static func full() -> bool:
	if not on():
		return false
	var v = JavaScriptBridge.eval("document.fullscreenElement ? 1 : 0", true)
	return (v is int or v is float) and int(v) == 1


static func watch_full(cb: Callable) -> void:
	## `cb` runs whenever the page goes in or out of full screen.
	if not on():
		return
	full_changed = cb
	if _fs_cb != null:
		return
	_fs_cb = JavaScriptBridge.create_callback(func(_args: Array):
		if full_changed.is_valid():
			full_changed.call())
	var win := JavaScriptBridge.get_interface("window")
	win.solFullChanged = _fs_cb
	JavaScriptBridge.eval("document.addEventListener('fullscreenchange', function(){ window.solFullChanged(); });", true)
