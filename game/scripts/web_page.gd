extends Node
## The game's half of tools/web_page.html (1.13), only in a browser
## (boot.gd adds it):
##   - tells the page where the box being typed in is, so the page can lift
##     the game above the on-screen keyboard (every box, no page's own code);
##   - passes on that text was typed there (typed());
##   - offers a reload to the computer design when a small window grows;
##   - notes whether this game is only in this browser (the loading page
##     says so quietly on the next visit).

const LOOK_S := 0.1
const HOME_S := 5.0

var _acc := 0.0
var _home_acc := HOME_S - 1.0
var _sent := Vector3(-1, -1, -1)
var _home := ""
var _relayout_cb: JavaScriptObject   # kept alive while the page runs
var _typed_cb: JavaScriptObject


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_relayout_cb = JavaScriptBridge.create_callback(func(_args: Array): relayout())
	_typed_cb = JavaScriptBridge.create_callback(func(_args: Array): _typed.call_deferred())
	var win := JavaScriptBridge.get_interface("window")
	win.solRelayout = _relayout_cb
	win.solTyped = _typed_cb
	if not WebHost.wide():
		JavaScriptBridge.eval("window.solOffer && window.solOffer(%d)" % WebHost.WIDE_MIN, true)


func _process(delta: float) -> void:
	_acc += delta
	if _acc < LOOK_S:
		return
	_home_acc += _acc
	_acc = 0.0
	var at := box_span(get_viewport().gui_get_focus_owner()) if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD) else Vector3(-1, -1, -1)
	if not at.is_equal_approx(_sent):
		_sent = at
		JavaScriptBridge.eval("window.solBox && window.solBox(%.4f,%.4f,%.4f)" % [at.x, at.y, at.z], true)
	if _home_acc >= HOME_S:
		_home_acc = 0.0
		_note_home()


func _typed() -> void:
	typed(get_viewport().gui_get_focus_owner())


static func typed(c: Control) -> void:
	## A phone browser's keyboard fills the box with set_text, which sends no
	## text_changed: a typed amount showed in the box while the Buy button kept
	## (and paid) the old one. Send it.
	if c is LineEdit and (c as LineEdit).editable:
		(c as LineEdit).text_changed.emit((c as LineEdit).text)
	elif c is TextEdit and (c as TextEdit).editable:
		(c as TextEdit).text_changed.emit()


func _note_home() -> void:
	## A fact about this browser, not the game: kept beside the update note,
	## never in the save.
	var now := "here" if CloudSave.on() and CloudSync.link().is_empty() else "cloud"
	if now != _home:
		_home = now
		JavaScriptBridge.eval("(function(){try{localStorage.setItem('solHome','%s');}catch(e){}})()" % now, true)


func relayout() -> void:
	## The bar's Reload: never in the middle of a bet or a match.
	if Updater.wait_said("Finish your %s first."):
		return
	Game.save_game()
	JavaScriptBridge.eval("location.reload()", true)


static func box_span(c: Control) -> Vector3:
	## Where the text box being typed in sits, as parts of the window's height
	## (0 to 1): its top, its bottom, and the bottom of the pop-up card it is
	## in (its own bottom outside one). -1s when `c` is no text box.
	var none := Vector3(-1, -1, -1)
	if c == null or not c.is_inside_tree() or not (c is LineEdit or c is TextEdit) or not c.is_visible_in_tree():
		return none
	var h := c.get_viewport_rect().size.y
	if h < 1.0:
		return none
	var r: Rect2 = c.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, c.size)
	var foot := r.end.y
	var n := c.get_parent()
	while n != null:
		if n is GlassPanel:
			var card: Rect2 = (n as Control).get_global_transform_with_canvas() * Rect2(Vector2.ZERO, (n as Control).size)
			foot = maxf(foot, card.end.y)
			break
		n = n.get_parent()
	return Vector3(r.position.y / h, r.end.y / h, foot / h)
