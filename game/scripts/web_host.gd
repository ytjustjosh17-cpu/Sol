class_name WebHost
## Sol in a browser (1.9, the Web export). Phones, the PC and tests never use
## the browser: every check is false there, so nothing changes for them.
##   on():     running in a browser.
##   wide():   a wide window with a mouse: the PC design (Kit.desktop).
##             Phones and tablets in a browser keep the phone design.
##   origin(): the page's own address (cloud save is at /api on the same
##             site, so no address is typed into the web build).

const WIDE_MIN := 900   # CSS pixels across, with a mouse, for the PC design

static var _wide := -1


static func on() -> bool:
	return OS.has_feature("web")


static func wide() -> bool:
	## Decided once, at start (a layout never switches while playing).
	if not on():
		return false
	if _wide < 0:
		var v = JavaScriptBridge.eval("window.innerWidth >= %d && window.matchMedia('(pointer: fine)').matches" % WIDE_MIN, true)
		_wide = 1 if v == true else 0
	return _wide == 1


static func origin() -> String:
	if not on():
		return ""
	var v = JavaScriptBridge.eval("window.location.origin", true)
	var s := str(v) if v != null else ""
	return s if s.begins_with("https://") or s.begins_with("http://") else ""
