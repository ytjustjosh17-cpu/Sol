extends SceneTree
## Reachability: every visible button on every screen can be scrolled into
## view and tapped (1.11.12). For each size it opens the five tabs, the main
## pushed pages and every PC app, and for each visible button: scrolls each
## ScrollContainer it sits in to show it, then asks the engine what control a
## finger at its centre would hit. It fails when the button stays cut off
## (no way to scroll to it), sits off the window, or something else is on top
## (the tab bar, the cash pill, an overlay). With explore on (the first sizes)
## it also taps every safe button with a real touch (a few px of wobble): a
## sheet or page it opens is audited the same way, then closed.
##
## Run: $G --headless --path . -s res://tests/reach_test.gd [-- --only=phone-s,land --text=1.3 --explore=all|none --early --desktop]
## A tap that spends money must have a price in sight (price_near); --early
## owns little, so the Buy buttons are there to tap.
## A price on a button must also read whole (price_cut).
## The owner's case (1.11.11): Landfall's "Start x2" under the Play bar with
## no way to scroll to it on a phone. Planted cases prove the detector first.

var fails := 0
var g
var kit
var main
var only: Array = []
var text := 1.0
var explore_all := false
var explore_none := false
var desktop := false
var touch := false
var spent := 0    # taps that took money (each must show a price)
var show_spends := false   # --spends: print each tap that took money, how much and the price in sight
var early := false   # --early: a rich game that owns little, so the Buy buttons show
var poor := false   # --poor: the rich game with no cash, so buttons grey out
var probs: Array = []
var checked := 0
var tapped := 0
var _seen_sheets := {}

const PHONE_SIZES := [
	{"name": "phone-s", "w": 320, "h": 568, "explore": true},
	{"name": "phone-360", "w": 360, "h": 640, "explore": false},
	{"name": "phone-390", "w": 390, "h": 844, "explore": true},
	{"name": "phone-430", "w": 430, "h": 932, "explore": false},
	{"name": "land", "w": 844, "h": 390, "explore": false},
	{"name": "tablet", "w": 768, "h": 1024, "explore": false},
]
const DESK_SIZES := [
	{"name": "desk-1024", "w": 1024, "h": 640, "explore": true},   # the smallest window (a browser under 900 gets the phone design)
	{"name": "desk-1366", "w": 1366, "h": 768, "explore": false},
	{"name": "desk-1920", "w": 1920, "h": 1080, "explore": false},
]
# Never tapped while exploring: they leave the game or wipe it.
const DENY := ["reset", "rebirth", "delete", "erase", "quit", "exit", "load", "restore", "update", "report",
	"copy", "paste", "open save", "folder", "sign ", "cloud", "backup", "back up", "licen", "text size",
	"interface", "resolution", "monitor", "full screen", "window", "replay guide", "start again", "wipe", "forget", "log out", "auto-rotate",
	"send this game"]   # 1.12 Move: Send saves to the real cloud
const MAX_TAPS := 40   # per screen while exploring


func _initialize() -> void:
	create_timer(1500.0).timeout.connect(func():
		print("FAIL  test timed out")
		quit(1))
	_run.call_deferred()


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _settle(t := 0.02) -> void:
	for i in 4:
		await process_frame
	await create_timer(t).timeout
	await process_frame


# ---- input -------------------------------------------------------------------
func _ev_button(pos: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = pos
	e.global_position = pos
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(e, true)


func _ev_move(pos: Vector2, rel: Vector2, held := true) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.relative = rel
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(e, true)


func _wobble_tap(p: Vector2) -> void:
	_ev_button(p, true)
	await process_frame
	for d in [Vector2(2, 1), Vector2(3, 3)]:
		_ev_move(p + d, Vector2(1, 1))
		await process_frame
	_ev_button(p + Vector2(3, 3), false)
	await process_frame


# ---- the check -----------------------------------------------------------------
func _visible_part(c_v) -> Rect2:
	if not is_instance_valid(c_v):
		return Rect2()
	var c: Control = c_v
	## The control's rect cut by every clipping parent and the window.
	var r := c.get_global_rect()
	var n: Node = c.get_parent()
	while n != null:
		if n is Control and ((n as Control).clip_contents or n is ScrollContainer):
			r = r.intersection((n as Control).get_global_rect())
		n = n.get_parent()
	return r.intersection(root.get_visible_rect())


func _scrolls_of(c_v) -> Array:
	if not is_instance_valid(c_v):
		return []
	var c: Control = c_v
	var out: Array = []
	var n: Node = c.get_parent()
	while n != null:
		if n is ScrollContainer:
			out.append(n)
		n = n.get_parent()
	return out


func _label_of(b: Control) -> String:
	var t := ""
	if b is Button:
		t = (b as Button).text
	if t == "" and b.tooltip_text != "":
		t = b.tooltip_text
	if t == "":
		for l in b.find_children("*", "Label", true, false):
			if (l as Label).is_visible_in_tree() and (l as Label).text != "":
				t = (l as Label).text
				break
	if t == "":
		t = String(b.name)
	return t.replace("\n", " ").left(40)


func _buttons(r: Node) -> Array:
	var out: Array = []
	for b in r.find_children("*", "BaseButton", true, false):
		var c := b as BaseButton
		if not c.is_visible_in_tree() or c.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			continue
		if c.size.x < 2.0 or c.size.y < 2.0:
			continue
		if _faded(c):
			continue
		out.append(c)
	return out


func _faded(c: Control) -> bool:
	var n: Node = c
	while n != null and n is CanvasItem:
		if (n as CanvasItem).modulate.a < 0.05 or (n as CanvasItem).self_modulate.a < 0.0:
			return true
		n = n.get_parent()
	return false


func _hit(p: Vector2) -> Control:
	_ev_move(p, Vector2(1, 0), false)
	await process_frame
	return root.gui_get_hovered_control()


func bring(b_v) -> void:
	if not is_instance_valid(b_v):
		return
	var b: Control = b_v
	## Scrolls every list b sits in (inner first) to put it in the middle, as a
	## thumb would; the scroll's own limits decide how far it can go.
	for sc in _scrolls_of(b):
		if not is_instance_valid(b):
			return
		var s := sc as ScrollContainer
		var d := b.get_global_rect().get_center() - s.get_global_rect().get_center()
		var was := Vector2i(s.scroll_horizontal, s.scroll_vertical)
		if s.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
			s.scroll_vertical = int(s.scroll_vertical + d.y)
		if s.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
			s.scroll_horizontal = int(s.scroll_horizontal + d.x)
		if was != Vector2i(s.scroll_horizontal, s.scroll_vertical):
			kit._taps.clear()   # as the wheel does (doubletap_test checks it with a real one): the next tap isn't the last one's double
		await process_frame
	await process_frame


func reach(b_v, where: String) -> String:
	## "" when b can be scrolled into view and a tap at its centre lands on it.
	if not is_instance_valid(b_v) or not b_v.is_visible_in_tree():
		return ""
	var b: BaseButton = b_v
	await bring(b)
	if not is_instance_valid(b):
		return ""
	var full := b.get_global_rect()
	var vis := _visible_part(b)
	var need := minf(full.size.y, 24.0)
	if vis.size.y < need - 0.5 or vis.size.x < minf(full.size.x, 24.0) - 0.5:
		return "%s: '%s' can't be scrolled into view (%d of %d px showing at %s)" % [where, _label_of(b), int(maxf(0.0, vis.size.y)), int(full.size.y), str(full.position.round())]
	var p := vis.get_center()
	var h: Control = await _hit(p)
	if not is_instance_valid(b) or not b.is_visible_in_tree():
		return ""   # gone, or the page hid it meanwhile (a casino's speaker makes way when the cash pill grows)
	if h == null:
		return "%s: '%s' at %s: nothing takes the tap" % [where, _label_of(b), str(p.round())]
	if h != b and not b.is_ancestor_of(h):
		# A tap that lands on a parent button (a whole row) is the same tap.
		if h is BaseButton and h.is_ancestor_of(b):
			return ""
		# A computer: PC windows overlap each other and the desktop's icons
		# by design (move or minimise one); not a lost button.
		if desktop and _in_pc_windows(h) and _in_shell(b):
			return ""
		return "%s: '%s' at %s is covered by %s (%s)" % [where, _label_of(b), str(p.round()), h.get_class(), _path_tail(h)]
	return ""


func _in_pc_windows(n: Node) -> bool:
	while n != null:
		if n.name == "Windows" and n.get_parent() != null and n.get_parent().name == "PcShell":
			return true
		n = n.get_parent()
	return false


func _in_shell(n: Node) -> bool:
	while n != null:
		if n.name == "PcShell":
			return true
		n = n.get_parent()
	return false


func _path_tail(n) -> String:
	if not is_instance_valid(n):
		return "(gone)"
	var parts: Array = []
	var x: Node = n
	for i in 4:
		if x == null or x == root:
			break
		parts.push_front(String(x.name))
		x = x.get_parent()
	return "/".join(parts)


func _drag_moves(sc_v, p: Vector2) -> bool:
	if not is_instance_valid(sc_v):
		return true
	var sc: ScrollContainer = sc_v
	## A finger drag (a few px of wobble first) from p: did sc scroll?
	var bar := sc.get_v_scroll_bar()
	var up := sc.scroll_vertical < bar.max_value - bar.page - 4.0   # down at the top of a sheet closes it
	var v0 := sc.scroll_vertical
	var dy := -24.0 if up else 24.0
	_ev_button(p, true)
	await process_frame
	_ev_move(p + Vector2(2, 1), Vector2(2, 1))
	await process_frame
	for i in 6:
		_ev_move(p + Vector2(2, dy * (i + 1)), Vector2(0, dy))
		await process_frame
	_ev_button(p + Vector2(2, dy * 6), false)
	await _settle(0.03)
	if not is_instance_valid(sc):
		return true   # the page rebuilt under the finger: nothing to judge
	var moved := absi(sc.scroll_vertical - v0) >= mini(20, int(bar.max_value - bar.page) - 2)
	sc.scroll_vertical = v0
	await process_frame
	return moved


func _drag_blockers(sc_v) -> Array:
	if not is_instance_valid(sc_v):
		return []
	var sc: ScrollContainer = sc_v
	## Things in a list that take a touch for themselves (mouse_filter STOP):
	## a drag that starts on one may not scroll the list. Biggest first.
	var out: Array = []
	for c in sc.find_children("*", "Control", true, false):
		var k := c as Control
		if k.mouse_filter != Control.MOUSE_FILTER_STOP or not k.is_visible_in_tree():
			continue
		if k is ScrollContainer or k is Range or k is LineEdit or k is TextEdit or k is ScrollBar:
			continue
		if k.size.x < 24.0 or k.size.y < 20.0 or _faded(k):
			continue
		# Only the outermost: a stopper inside another stopper is the same spot.
		var inside := false
		var n: Node = k.get_parent()
		while n != null and n != sc:
			if n is Control and (n as Control).mouse_filter == Control.MOUSE_FILTER_STOP and not (n is ScrollContainer):
				inside = true
				break
			n = n.get_parent()
		if not inside:
			out.append(k)
	out.sort_custom(func(x, y): return x.size.x * x.size.y > y.size.x * y.size.y)
	return out


func drag_check(sc_v, where: String) -> Array:
	if not is_instance_valid(sc_v):
		return []
	var sc: ScrollContainer = sc_v
	## A list taller than its box moves under a finger, wherever the drag
	## starts: its middle and every kind of thing in it that takes touches
	## (the owner's "it doesn't let you scroll down").
	var bar := sc.get_v_scroll_bar()
	if bar == null or bar.max_value - bar.page <= 8.0 or sc.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED:
		return []
	var vis := _visible_part(sc)
	if vis.size.y < 60.0 or vis.size.x < 40.0:
		return []
	var out: Array = []
	var p := vis.get_center()
	var h: Control = await _hit(p)
	if h != null and h != sc and not sc.is_ancestor_of(h):
		return ["%s: the list %s is covered by %s (%s)" % [where, _path_tail(sc), h.get_class(), _path_tail(h)]]
	if not await _drag_moves(sc, p) and is_instance_valid(sc) and not await _drag_moves(sc, p):
		out.append("%s: the list %s doesn't scroll with a finger from its middle (%d of %d px; drag began on %s)" % [where, _path_tail(sc), int(bar.page), int(bar.max_value), _path_tail(h)])
	var kinds := {}
	for k in _drag_blockers(sc):
		if not is_instance_valid(k) or not is_instance_valid(sc):
			continue
		var kind: String = "%s:%s" % [k.get_class(), str(k.get_script().resource_path.get_file()) if k.get_script() else ""]
		if kinds.has(kind) or kinds.size() >= 12:
			continue
		kinds[kind] = true
		await bring(k)
		if not is_instance_valid(k):
			continue
		var kv := _visible_part(k).intersection(vis)
		if kv.size.y < 8.0 or kv.size.x < 8.0:
			continue
		var q := kv.get_center()
		var hk: Control = await _hit(q)
		if hk == null or (hk != k and not k.is_ancestor_of(hk)):
			continue
		if not is_instance_valid(sc):
			break
		if not await _drag_moves(sc, q) and is_instance_valid(sc) and not await _drag_moves(sc, q):
			out.append("%s: a drag that starts on %s '%s' (%s) doesn't scroll the list %s" % [where, k.get_class(), _label_of(k) if k is BaseButton else String(k.name), kind, _path_tail(sc)])
	return out


func price_cut(b: BaseButton) -> String:
	## A price on a button always reads whole ("" when it does): the words of
	## the button itself, and of any label in it.
	for n in [b] + b.find_children("*", "Label", true, false):
		if not (n is Button or n is Label) or not (n as Control).is_visible_in_tree():
			continue
		var t := String(n.get("text"))
		if not t.contains("£"):
			continue
		var c := n as Control
		if int(n.get("autowrap_mode")) != TextServer.AUTOWRAP_OFF or (n is Label and not ((n as Label).clip_text or (n as Label).text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING)):
			continue
		var room := c.size.x
		if n is Button:
			if not (n as Button).clip_text and (n as Button).text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING:
				continue
			room -= c.get_theme_stylebox("normal").get_minimum_size().x
		for line in t.split("\n"):
			if c.get_theme_font("font").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, c.get_theme_font_size("font_size")).x > room + 1.0 and line.contains("£"):
				return line
	return ""


func audit(r: Node, where: String) -> void:
	## Every button on this screen: reachable and tappable.
	await _settle(0.05)
	if not is_instance_valid(r):
		return
	for pb in _buttons(r):
		var cutp := price_cut(pb)
		if cutp != "":
			probs.append("%s: the price is cut on a button: '%s'" % [where, cutp])
	if touch:
		var scs: Array = r.find_children("*", "ScrollContainer", true, false)
		if r is ScrollContainer:
			scs.push_front(r)
		for sc in scs:
			if is_instance_valid(sc) and (sc as ScrollContainer).is_visible_in_tree():
				probs.append_array(await drag_check(sc, where))
	if not is_instance_valid(r):
		return
	for b in _buttons(r):
		checked += 1
		var e: String = await reach(b, where)
		if e != "":
			probs.append(e)


func _denied(b: BaseButton) -> bool:
	var t := _label_of(b).to_lower() + " " + String(b.name).to_lower()
	for d in DENY:
		if t.contains(d):
			return true
	return false


func _top_root() -> Node:
	var st: Array = kit.get("_stack")
	if not st.is_empty():
		return st.back()["root"]
	if not main._stack.is_empty():
		return main._stack.back()
	return main._pages[main._current] if main.get("_current") != null else null


func price_near(b: Control) -> String:
	## The price a player sees with this button: on it, in its row or card, or
	## anywhere on the sheet it sits on. "" when there is none.
	var n: Node = b
	var sheet: Node = null
	var st: Array = kit.get("_stack")
	if not st.is_empty():
		sheet = st.back()["root"]
	while n != null and not (n is ScrollContainer and sheet == null) and n != root:
		for l in [n] + n.find_children("*", "", true, false):
			if (l is Label or l is Button) and (l as Control).is_visible_in_tree() and String(l.get("text")).contains("£"):
				return String(l.get("text")).replace("\n", " ")
		if n is PanelContainer and sheet == null or n == sheet:
			break
		n = n.get_parent()
	return ""


func explore(r: Node, where: String, depth: int, only_buy := false) -> void:
	## Taps each safe button once; audits what it opens (a sheet or a page), then closes it.
	await audit(r, where)
	if not is_instance_valid(r):
		return
	var paths: Array = []
	for b in _buttons(r):
		# Saves: "Open" switches to another game (one an earlier suite left in
		# this folder), and everything after would check that game instead.
		if not _denied(b) and not (where.contains(" Saves") and _label_of(b) == "Open") and (not only_buy or _label_of(b).begins_with("Buy")):
			paths.append(r.get_path_to(b))
	var n := 0
	for path in paths:
		if n >= MAX_TAPS or not is_instance_valid(r):
			break
		var b := r.get_node_or_null(path) as BaseButton
		if b == null or not b.is_visible_in_tree() or b.disabled:
			continue
		var sheets: int = (kit.get("_stack") as Array).size()
		var pages: int = main._stack.size()
		await bring(b)
		await _settle()
		if not is_instance_valid(b) or not b.is_visible_in_tree():
			continue
		var vis := _visible_part(b)
		if vis.size.y < 4.0:
			continue
		var lbl := _label_of(b)
		var greyed: bool = b.get_meta("blocked", false)
		var b_go: bool = b.get_meta("go", false)   # a casino's main button: busy means "hurry", the page's call
		var toasts0: int = kit.toasts_asked
		main.set("_last_push_ms", -100000)
		var hit0c: Control = await _hit(vis.get_center())
		var hit0: String = ("%s %s" % [hit0c.get_class(), _path_tail(hit0c)]) if is_instance_valid(hit0c) else "nothing"
		if not is_instance_valid(b):
			continue
		var fired := [false]
		# What this one press takes: the purse just before it, and again
		# once the button's own handlers have run (same frame, no income between).
		var purse := [NAN, 0.0]
		var priced := price_near(b)
		var on_up := func(_e): purse[0] = g.cash + g.chips()   # (gui_input comes before the press; button_up after it)
		var on_fire := func():
			fired[0] = true
			if not is_nan(purse[0]):
				purse[1] = purse[0] - (g.cash + g.chips())
		b.gui_input.connect(on_up)
		b.pressed.connect(on_fire, CONNECT_ONE_SHOT)
		await _wobble_tap(vis.get_center())
		if is_instance_valid(b) and b.gui_input.is_connected(on_up):
			b.gui_input.disconnect(on_up)
		if purse[1] > 0.5:
			spent += 1
			if show_spends:
				print("  SPEND %s: '%s' took %s, price shown: %s" % [where, lbl, g.money_short(purse[1]), priced if priced != "" else "NONE"])
			if priced == "":
				probs.append("%s: '%s' spends %s with no price in sight" % [where, lbl, g.money_short(purse[1])])
		n += 1
		tapped += 1
		await _settle(0.12)
		var st: Array = kit.get("_stack")
		# A greyed button (Page.set_enabled off) is still tappable so it can
		# say why: a toast, or a sheet or page that explains.
		if greyed and not b_go and kit.toasts_asked == toasts0 and st.size() <= sheets and main._stack.size() <= pages:
			probs.append("%s: greyed '%s' says nothing when tapped (%s, %s)" % [where, lbl, _path_tail(b) if is_instance_valid(b) else "gone", "pressed" if fired[0] else "the tap never pressed it; under the finger: %s" % hit0])
		if st.size() > sheets:
			var top: Node = st.back()["root"]
			var key := where + ">" + lbl
			if not _seen_sheets.has(key):
				_seen_sheets[key] = true
				if depth > 0:
					await explore(top, "%s > '%s' sheet" % [where, lbl], depth - 1)
				else:
					await audit(top, "%s > '%s' sheet" % [where, lbl])
			while (kit.get("_stack") as Array).size() > sheets:
				if not kit.close_top():
					break
				await _settle(0.05)
			await _settle(0.3)   # a closing sheet takes taps while it fades (the double-tap guard)
		elif main._stack.size() > pages:
			var pg: Control = main._stack.back()
			var key := where + ">" + lbl
			if not _seen_sheets.has(key):
				_seen_sheets[key] = true
				var nm: String = main._screen_name(pg) if main.has_method("_screen_name") else String(pg.name)
				if depth > 0:
					await explore(pg, "%s > %s" % [where, nm], depth - 1)
				else:
					await audit(pg, "%s > %s" % [where, nm])
			while main._stack.size() > pages:
				main.pop()
				await _settle(0.05)
			while (kit.get("_stack") as Array).size() > sheets:
				if not kit.close_top():
					break
				await _settle(0.05)


# ---- screens -------------------------------------------------------------------
func _push(p: Control) -> void:
	main.set("_last_push_ms", -100000)
	main.push(p)
	await _settle(0.1)


func _pop_all() -> void:
	while kit.close_top():
		await _settle(0.03)
	while not main._stack.is_empty():
		main.pop()
		await _settle(0.03)
	await _settle(0.05)


func _pages() -> Array:
	## Pushed pages: [name, maker].
	var out: Array = [
		["Goals", func(): return load("res://scripts/goals_page.gd").new()],
		["Casino", func(): return load("res://scripts/casino_page.gd").new()],
		["Settings", func(): return load("res://scripts/settings_page.gd").new()],
		["Saves", func(): return load("res://scripts/saves_page.gd").new()],
		["Bank", func(): return load("res://scripts/bank_page.gd").new()],
		["Company", func(): return BusinessDetail.new("shop")],
		["Coin", func(): return AssetDetail.new("coin", "SHIB")],
		["PC", func(): return load("res://scripts/pc/pc_desktop_page.gd").new()],
	]
	if poor:
		return out   # --poor checks greyed buttons on the main pages only (time)
	# Every casino game as a phone page (a computer hosts them in the Casino section).
	for gm in ([] if desktop else CasinoPage.GAMES):
		var path := String(gm[3])
		var arg := String(gm[4])
		out.append(["game " + String(gm[0]), func(): return load(path).new(arg) if arg != "" else load(path).new()])
	for a in ([] if desktop else Data.PC_APPS):   # a computer opens apps as windows on the PC section
		var id := String(a["id"])
		out.append(["app " + id, func(): return load("res://scripts/pc/pc_app_page.gd").new(id)])
	return out


func _size(d: Dictionary) -> void:
	var where0 := "%s %dx%d" % [d["name"], int(d["w"]), int(d["h"])]
	var t0 := Time.get_ticks_msec()
	await _pop_all()
	root.size = Vector2i(int(d["w"]), int(d["h"]))
	await _settle(0.2)
	var ex: bool = (explore_all or bool(d["explore"])) and not explore_none
	var before := probs.size()
	var tabs: int = main._pages.size() if desktop else NavBar.TABS.size()
	for ti in tabs:
		if desktop and (main._pages[ti] == null):
			pass
		main.show_page(ti)
		await _settle(0.2)
		var pg = main._pages[ti] if ti < main._pages.size() else null
		if pg == null:
			continue
		var where := "%s tab %d" % [where0, ti]
		if ex:
			await explore(pg, where, 1)
		else:
			await audit(pg, where)
		await _pop_all()
	for it in _pages():
		await _push((it[1] as Callable).call())
		var top: Node = _top_root()
		var where := "%s %s" % [where0, it[0]]
		if ex and not String(it[0]).begins_with("game "):   # a casino game's taps play rounds: audited, not explored (time)
			await explore(top, where, 1)
		else:
			await audit(top, where)
			if ex and is_instance_valid(top):
				await explore(top, where, 1, true)   # a game's Buy and Buy bonus
		await _pop_all()
	_ok(g.node_owned("u_tables"), "%s: still the test's own game (its casino is open)" % where0)
	for p in probs.slice(before):
		print("  ", p)
	_ok(probs.size() == before, "%s: every button can be reached and tapped (%d problems, %d s)" % [where0, probs.size() - before, (Time.get_ticks_msec() - t0) / 1000])


func _sheet_springs_back() -> void:
	## A short swipe that starts on the Lock sheet's warning: let go, and the
	## sheet goes back to its place (each price tick hid the warning and showed
	## it again, the release was lost, and the sheet stayed half off the screen).
	await _pop_all()
	load("res://scripts/trade_sheet.gd").open("coin", "SHIB", "lock")
	await _settle(0.8)
	var it: Dictionary = kit._stack.back()
	var pan: Control = it["panel"]
	var ts: Node = (it["col"] as Node).find_children("*", "", true, false).filter(func(n): return "_warn_l" in n)[0]
	var y0 := pan.position.y
	var p: Vector2 = (ts._warn_l as Control).get_global_rect().get_center()
	_ok(ts._warn_l.is_visible_in_tree(), "the Lock sheet shows its warning")
	_ev_button(p, true)
	await process_frame
	for i in 6:
		_ev_move(p + Vector2(2, 8.0 * (i + 1)), Vector2(0, 8))
		await _settle(0.04)   # slow: a quick flick down closes a sheet
	ts._update()   # a price tick mid-swipe
	await process_frame
	_ok(pan.position.y > y0 + 30.0, "a swipe down moves the Lock sheet with the finger (%d)" % int(pan.position.y - y0))
	_ev_button(p + Vector2(2, 48), false)
	await _settle(0.8)
	_ok(is_instance_valid(pan) and absf(pan.position.y - y0) < 1.0, "let go, the Lock sheet springs back to its place (%.1f off)" % (pan.position.y - y0 if is_instance_valid(pan) else 999.0))
	await _pop_all()


# ---- buttons with no price of their own ------------------------------------------
func _took(b_v, what: String, says := "") -> float:
	## One finger tap on the button: what it took. `says` = the amount the
	## player must be able to read beside it; "live" = a price that moves by the second; "" = the tap may take nothing.
	if not is_instance_valid(b_v) or not (b_v as Control).is_visible_in_tree():
		_ok(false, "%s: the button is on screen to tap" % what)
		return 0.0
	var b: BaseButton = b_v
	await bring(b)
	await _settle(0.1)
	var fired := [false]
	var purse := [NAN, 0.0]
	var on_up := func(_e): purse[0] = g.cash + g.chips()
	var on_fire := func():
		fired[0] = true
		purse[1] = (purse[0] - (g.cash + g.chips())) if not is_nan(purse[0]) else NAN
	var near := price_near(b)
	b.gui_input.connect(on_up)
	b.pressed.connect(on_fire, CONNECT_ONE_SHOT)
	await _wobble_tap(_visible_part(b).get_center())
	if is_instance_valid(b):
		b.gui_input.disconnect(on_up)
	await _settle(0.8)
	if says == "live":
		var said := near.get_slice("£", 1).to_float()
		_ok(fired[0] and said > 0.0 and absf(purse[1] - said) <= said * 0.01, "%s: takes the price in sight, within 1%% (took %s, says %s)" % [what, g.money_short(purse[1]), near])
	elif says == "":
		_ok(fired[0] and purse[1] <= 0.0, "%s: the tap takes no money (fired %s, took %s)" % [what, fired[0], g.money_short(purse[1])])
	else:
		_ok(fired[0] and near.contains(says) and g.money_short(purse[1]) == says, "%s: takes the price in sight (took %s, says %s, wants %s)" % [what, g.money_short(purse[1]), near, says])
	return purse[1]


func _priceless() -> void:
	## Buttons that name no price and rarely show in the explored games: the
	## away card's Buy, how many to buy, Restock, Hire, Upgrade parts, Open in
	## My PC, and a computer's market, property and chips buttons.
	await _pop_all()
	root.size = Vector2i(1366, 768) if desktop else Vector2i(393, 873)
	await _settle(0.4)
	var kept: float = g.cash
	g.cash = 1.0e13
	g.biz["shop"]["units"] = clampi(g.capacity("shop") - 1, 1, 5)
	g.biz["shop"]["restock_at"] = 0.0
	g.biz["shop"]["tw"] = "gadgets"
	g.set_manager_on("shop", false)   # (a manager restocks by themselves, before the tap)
	g.recalc()
	g.away_unseen = true
	g.away_parts = {"dividends": 1.2e6}
	var rewards = g.rewards
	g.rewards = []
	main.show_page(0)
	var ep = main._pages[0]
	ep._refresh()
	await _settle(0.8)
	g.away_unseen = false   # 1.13: Buy stands on the card after Claim
	ep._away_kept = true
	ep._refresh()
	await _settle(0.8)
	if ep._away_buy_btn.is_visible_in_tree() and ep._away_open_id == "":
		await _took(ep._away_buy_btn, "Away card Buy", g.money_short(float(g.best_buy()[3])))
	else:
		_ok(false, "Away card Buy: the button is on screen to tap")
	g.away_unseen = false
	g.rewards = rewards
	ep._refresh()
	var d = load("res://scripts/business_detail.gd").new("shop")
	await _push(d)
	await _settle(0.6)
	if not desktop:
		await _took(d._qty, "Company Buy x1")
	var ask: float = g.restock_cost("shop")   # (a share of income, so it moves by the second: within 1%)
	var had: float = g.cash
	var was: String = d._tw_btn.text
	await _took(d._tw_btn, "Restock", "live")
	_ok(was.begins_with("Restock · £") and g.restock_left("shop") > 0.0 and g.cash >= had - ask * 1.01, "Restock: the button says its price (%s) and the tap restocks" % was)
	await _pop_all()
	if desktop:
		# A computer's sections: 9 Property, 6 Casino; the markets are PC windows.
		var homes: Dictionary = g.props.duplicate(true)
		g.props.erase("0")
		main.show_page(9)
		await _settle(0.8)
		(_buttons(main._pages[9]).filter(func(b): return _label_of(b) == "Buy")[0] as BaseButton).pressed.emit()   # the Buy tab (it opens on My properties)
		await _settle(0.4)
		var est = main._pages[9].find_child("BuyButton", true, false)
		var next_price := String(est.text).get_slice("£", 1) if est != null else ""
		await _took(est, "Property Buy", "£" + next_price)
		await _pop_all()
		g.props = homes
		for app in ["stocks", "wallet"]:
			main.open_pc(app)
			await _settle(0.8)
			var shell: Node = main.find_child("PcShell", true, false)
			shell._wins.back().set_max(true)
			await _settle(0.4)
			await _took(shell._wins.back().find_child("BuyButton", true, false), "Markets Buy (%s)" % app)
			await _pop_all()
		main.show_page(6)
		await _settle(0.8)
		for b in _buttons(main._pages[6]):
			if _label_of(b) == "Buy chips":
				await _took(b, "Casino Buy chips")
				break
		await _pop_all()
	else:
		main.show_page(2)
		await _settle(0.8)
		var open := (main._pages[2] as Node).find_child("OpenApp", true, false)
		await _took(open, "Open in My PC")
		await _pop_all()
	for app in ["miner", "studio"]:
		var pg = load("res://scripts/pc/pc_app_page.gd").new(app)
		await _push(pg)
		await _settle(0.8)
		if app == "miner":
			await _took(pg.find_child("UpgradeParts", true, false), "Upgrade parts")
		else:
			var st = pg.find_children("*", "", true, false).filter(func(n): return n.has_method("_editor_card"))
			_ok(not st.is_empty(), "VidTube Studio is open")
			if not st.is_empty():
				g.fire_editor()
				st[0].show_tab(3)
				await _settle(0.8)
				await _took(st[0].find_child("Hire", true, false), "Hire")
				_ok(g.editor_tier() >= 0, "and the tap hired (the card says the wage an hour; there is no fee)")
				g.fire_editor()
		await _pop_all()
	g.cash = kept
	g.set_manager_on("shop", true)
	g.recalc()


# ---- the owner's case: Landfall's x2, by finger only -----------------------------
func _x2_by_finger() -> void:
	## 320 x 568: drag Landfall's home up with a finger (no scrolling by code)
	## until "Start x2" shows, tap it, and the x2 is on.
	await _pop_all()
	root.size = Vector2i(320, 568)
	g.lf["b_day"] = g._today()
	g.lf["b_used"] = false
	g.lf["b_until"] = 0.0
	await _push(load("res://scripts/pc/pc_app_page.gd").new("landfall"))
	await _settle(0.2)
	var top: Node = _top_root()
	var b: BaseButton = top.find_child("BoostStart", true, false)
	_ok(b != null and b.is_visible_in_tree(), "Landfall shows Start x2 when one is earned today")
	if b == null:
		return
	var home: ScrollContainer = top.find_child("Home", true, false)
	var tries := 0
	var shown := false
	while tries < 10:
		var vis := _visible_part(b)
		if vis.size.y >= b.size.y - 1.0:
			var h: Control = await _hit(vis.get_center())
			if h == b or (h != null and b.is_ancestor_of(h)):
				shown = true
				break
		var p := _visible_part(home).get_center()
		_ev_button(p, true)
		await process_frame
		for i in 6:
			_ev_move(p + Vector2(2, -25.0 * (i + 1)), Vector2(0, -25))
			await process_frame
		_ev_button(p + Vector2(2, -150), false)
		await _settle(0.1)
		tries += 1
	_ok(shown, "a finger scrolls Landfall's home to Start x2 at 320x568 (%d drags)" % tries)
	if shown:
		await _wobble_tap(_visible_part(b).get_center())
		await _settle(0.1)
	_ok(g.lf_boost_active(), "tapping Start x2 starts the x2")
	await _pop_all()


func _start_menu_stays() -> void:
	## A tap on the Start menu's own header (not a row) keeps it open; a tap
	## outside closes it. (Panels inside a page let drags through since
	## 1.11.12; the menu's panel must still keep its taps.)
	await _pop_all()
	root.size = Vector2i(390, 844)
	await _settle(0.1)
	if desktop:
		main.open_pc("")
	else:
		await _push(load("res://scripts/pc/pc_desktop_page.gd").new())
	await _settle(0.3)
	var shell: Node = main.find_child("PcShell", true, false)
	if shell == null:
		_ok(false, "the PC desktop opens")
		return
	shell.toggle_menu()
	await _settle(0.2)
	var m = shell.menu
	var head: Vector2 = (m.panel as Control).get_global_rect().position + Vector2(60, 12)
	await _wobble_tap(head)
	await _settle(0.2)
	_ok(is_instance_valid(m) and not m.is_queued_for_deletion(), "a tap on the Start menu's header keeps it open")
	if is_instance_valid(m) and not m.is_queued_for_deletion():
		var out: Vector2 = root.get_visible_rect().size * Vector2(0.9, 0.3)
		await _wobble_tap(out)
		await _settle(0.2)
		_ok(not is_instance_valid(m) or m.is_queued_for_deletion(), "a tap outside the Start menu closes it")
	await _pop_all()


func _max_window_close() -> void:
	## A computer: a maximised PC window's Close (top right) takes the click
	## (the corner secret used to sit over it and swallow it).
	root.size = Vector2i(1366, 768)
	await _settle(0.2)
	main.open_pc("stocks")
	await _settle(0.3)
	var shell: Node = main.find_child("PcShell", true, false)
	var w = shell._wins.back() if shell != null and not shell._wins.is_empty() else null
	_ok(w != null, "a PC window opens on a computer")
	if w == null:
		return
	w.set_max(true)
	await _settle(0.2)
	var e: String = await reach(w.close_b, "maximised window")
	_ok(e == "", "a maximised window's Close takes the click " + e)
	w.set_max(false)
	await _pop_all()


# ---- self checks -------------------------------------------------------------
func _self_checks() -> void:
	## A button below a box that can't scroll, one under a cover, one that can scroll: caught, caught, passed.
	main.show_page(1)
	await _settle(0.1)
	var host := Control.new()
	host.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(host)
	var clip := VBoxContainer.new()
	clip.clip_contents = true
	clip.position = Vector2(10, 10)
	clip.size = Vector2(200, 100)
	host.add_child(clip)
	var inner := Control.new()
	inner.custom_minimum_size = Vector2(200, 300)
	clip.add_child(inner)
	var lost := Button.new()
	lost.text = "Lost"
	lost.position = Vector2(0, 200)
	lost.size = Vector2(100, 48)
	inner.add_child(lost)
	var sc := ScrollContainer.new()
	sc.position = Vector2(220, 10)
	sc.size = Vector2(150, 100)
	host.add_child(sc)
	var col := VBoxContainer.new()
	sc.add_child(col)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(100, 400)
	col.add_child(spacer)
	var found := Button.new()
	found.text = "Found"
	found.custom_minimum_size = Vector2(100, 48)
	col.add_child(found)
	var under := Button.new()
	under.text = "Under"
	under.position = Vector2(10, 200)
	under.size = Vector2(100, 48)
	host.add_child(under)
	var lid := Panel.new()
	lid.position = Vector2(0, 190)
	lid.size = Vector2(300, 80)
	host.add_child(lid)
	await _settle(0.05)
	_ok(String(await reach(lost, "self")) != "", "self check: a button in a box that can't scroll is caught")
	_ok(String(await reach(under, "self")) != "", "self check: a covered button is caught")
	_ok(String(await reach(found, "self")) == "", "self check: a button further down a scroll list passes")
	host.queue_free()
	await _settle(0.05)
	# Two buttons that spend: one alone, one beside its price.
	var shop := Control.new()
	shop.set_anchors_preset(Control.PRESET_FULL_RECT)
	shop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shop)
	for k in 2:
		var box := PanelContainer.new()
		box.position = Vector2(20, 100 + 120 * k)
		shop.add_child(box)
		var line := HBoxContainer.new()
		box.add_child(line)
		var b := Button.new()
		b.text = "Planted %d" % k
		b.custom_minimum_size = Vector2(120, 48)
		b.pressed.connect(func(): g.cash -= g.cash * 0.01)
		line.add_child(b)
		if k == 1:
			var pl := Label.new()
			pl.text = "£5"
			line.add_child(pl)
	await _settle(0.1)
	var had := probs.size()
	var cash_was: float = g.cash
	g.cash = 1.0e6
	await explore(shop, "self", 0)
	var told := " ".join(probs.slice(had))
	_ok(spent == 2 and told.contains("'Planted 0' spends") and not told.contains("'Planted 1' spends"), "self check: a tap that spends with no price is caught, one with a price passes (%d spent; %s)" % [spent, told])
	probs.resize(had)
	g.cash = cash_was
	shop.queue_free()
	await _settle(0.05)


# ---- set-up ------------------------------------------------------------------
func _run() -> void:
	Engine.max_fps = 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = Array(a.get_slice("=", 1).split(","))
		elif a.begins_with("--text="):
			text = clampf(float(a.get_slice("=", 1)), 0.9, 1.3)
		elif a == "--explore=all":
			explore_all = true
		elif a == "--explore=none":
			explore_none = true
		elif a == "--spends":
			show_spends = true
		elif a == "--early":
			early = true
		elif a == "--poor":
			poor = true
		elif a == "--desktop":
			desktop = true
	touch = bool(ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse", false))
	print("NOTE  touch emulation ", "on: lists are dragged" if touch else "off: no drag checks")
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	root.size = Vector2i(390, 844)
	g.reset_game(true)
	g.unlock_all()
	g._pc_grant(Data.PC_APPS.map(func(x): return String(x["id"])))
	g.ui["guide_done"] = true
	g.ui["text_size"] = text
	g.reduce_motion = true
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	load("res://scripts/pc/pc_boot.gd").shown = true
	await _settle(0.8)
	g.cash = 4.56789e15
	for b in (Data.BUSINESSES.slice(0, 4) if early else Data.BUSINESSES):
		g.open_business(b["id"], Data.business(b["id"])["names"][0])
		g.biz[b["id"]]["units"] = maxi(1, g.capacity(b["id"]) - 3)
		g.biz[b["id"]]["stage"] = 1 if early else 6
	g.hire_manager("shop")
	for s in (Data.STOCKS.slice(0, 2) if early else Data.STOCKS):
		g.buy_asset("share", s[0], 3.3e11)
	for c in (Data.COINS.slice(0, 2) if early else Data.COINS):
		g.buy_asset("coin", c[0], 3.3e11)
	for i in (1 if early else Data.PROPERTIES.size()):
		g.buy_property(i)
	for nid in ["u_casino", "u_tables", "u_frontier", "u_isles", "u_relics"]:
		g.grant_node(nid)
	g.buy_chips(9.87654e12)
	g.deposit(1.23456e13)
	g.buy_miner()
	g.streak_unseen = []
	g.away_unseen = false
	# The owner's case: a Landfall x2 earned today, waiting to be started.
	g.lf["b_day"] = g._today()
	g.lf["b_used"] = false
	if poor:
		g.cash = 0.0
	for id in g.biz.keys().slice(0, 2):   # worn, so the Service buttons show their price
		g.biz[id]["svc"] = true
		g.biz[id]["cond"] = 0.3
	g.recalc()
	while kit.close_top():
		await _settle(0.1)
	await _self_checks()
	if touch and not desktop:
		await _x2_by_finger()
	await _start_menu_stays()
	await _priceless()
	if not desktop:
		await _sheet_springs_back()
	if desktop:
		await _max_window_close()
	for d in (DESK_SIZES if desktop else PHONE_SIZES):
		if not only.is_empty() and not only.has(d["name"]):
			continue
		await _size(d)
	_ok(checked > 300, "looked at enough buttons (%d, %d tapped, %d spent money)" % [checked, tapped, spent])
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)
