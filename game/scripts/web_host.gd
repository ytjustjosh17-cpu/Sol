class_name WebHost
## Sol in a browser (1.9, the Web export). Phones, the PC and tests never use
## the browser: every check is false there, so nothing changes for them.
##   on():     running in a browser.
##   wide():   a wide window not driven by touch: the PC design (Kit.desktop).
##             Phones and tablets in a browser keep the phone design.
##   dpr():    window pixels per CSS pixel (a phone's sharp screen).
##   origin(): the page's own address (cloud save is at /api on the same
##             site, so no address is typed into the web build).

const WIDE_MIN := 900   # CSS pixels across (and not touch) for the PC design

static var _wide := -1


static func on() -> bool:
	return OS.has_feature("web")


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


static func origin() -> String:
	if not on():
		return ""
	var v = JavaScriptBridge.eval("window.location.origin", true)
	var s := str(v) if v != null else ""
	return s if s.begins_with("https://") or s.begins_with("http://") else ""
