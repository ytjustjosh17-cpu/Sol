extends "res://tests/reach_test.gd"
## Double taps (round 13): the second tap of a double tap must never press
## something else that has just come under the finger. For every button on
## every tab, page, sheet, card, casino game and PC app: tap it, then tap the
## same spot again 0.45 s later (and 0.1 and 0.25 s later when what is under
## the finger had changed by then), as real presses. The second tap is watched
## on its own: the save is compared just before and just after it (no time
## passes in between), with the sheets, pages, tabs and PC windows open.
## Fails when that second tap did anything through a control that was not the
## one the first tap pressed, or through the same one once its words changed.
## The same button doing its own job twice is a repeat the player may mean:
## listed with --repeats, and _quick_repeats checks they stay quick.
## What the test could not press is printed (NOT REACHED), never counted.
##
## Run: $G --headless --path . -s res://tests/doubletap_test.gd [-- --desktop --save=new|early|rich --size=390x844 --part=1of2 --only=Bank,Goals --repeats --list]

const GAPS := [0.1, 0.25, 0.45]
# The same button paying again is what the player means here; anywhere else it is a bug.
const MEANT := ["+", "Buy  unit", "Buy unit", "Level up", "Level  £", "Drop", "Spin", "Deal", "Bet", "Roll", "Start", "Race"]
const WOBBLE := Vector2(3, 2)
# Keys of the save that move with any tap or by themselves, and pay nothing.
const QUIET := ["saved_at", "taps_at", "last_seen", "played_s", "ui", "log"]
# Never tapped: they leave the game, use the network or the computer's own windows.
const OUT := ["quit", "exit", "cloud", "send this game", "report", "folder", "full screen", "monitor", "resolution", "check for update", "open save", "auto-rotate"]

var save := "rich"
var size_s := ""
var part := Vector2i(1, 1)
var names: Array = []
var show_repeats := false
var listing := false
var steps := 2   # how many screens deep from the listed ones
var quick := false     # --quick (the lanes): two of each kind of row, and one step in from each screen
var bytes := PackedByteArray()
var tried := 0
var seconds := 0       # second taps sent
var bad := {}          # what went wrong, once each
var repeats := {}
var missed := {}
var shapes := {}
var rows_left := 0     # --quick: rows like two already tried
var done := {}         # buttons already tried (screen + words)
var queue: Array = []  # screens still to try: {name, open: Callable, via: [[path, words], ...]}
var seen_screens := {}
var pressed_now: Array = []
var _figures := RegEx.create_from_string("[0-9][0-9.,]*( ?(K|M|B|T|Q[a-z]|h|m|s|d)\\b)?")   # "1.2M", "3h", "40"


func _initialize() -> void:
	create_timer(7000.0, true, false, true).timeout.connect(func():
		print("FAIL  test timed out")
		quit(1))
	_run.call_deferred()


func _words(b_v) -> String:
	## The button's words without its numbers (a price that moved is the same job).
	if not is_instance_valid(b_v):
		return ""
	var t := ""
	if b_v is Button:
		t = String(b_v.text)
	if t == "":
		for l in b_v.find_children("*", "Label", true, false):
			if l.is_visible_in_tree() and String(l.text) != "":
				t += String(l.text) + " "
				if t.length() > 40:
					break
	if t == "":
		t = String(b_v.tooltip_text)
	if t == "":
		t = String(b_v.name).rstrip("0123456789@")
	return _figures.sub(t.replace("\n", " "), "", true).strip_edges().left(48)


func _look() -> Dictionary:
	## Everything a tap may change: each saved field, and what is open.
	var o := {}
	var d: Dictionary = g.to_dict()
	for k in d:
		if k not in QUIET:
			o[k] = hash(d[k])
	o["(sheets)"] = kit._stack.map(func(x): return x["root"].get_instance_id())
	o["(pages)"] = main._stack.map(func(x): return x.get_instance_id())
	o["(tab)"] = main._current
	var hg := _hosted()
	o["(game)"] = hg.get_instance_id() if hg != null else 0
	var sh: Node = main.find_child("PcShell", true, false)
	if sh != null:
		o["(windows)"] = sh._wins.map(func(x): return x.get_instance_id())
		o["(start menu)"] = is_instance_valid(sh.menu)
	return o


func _diff(a: Dictionary, b: Dictionary) -> Array:
	var out: Array = []
	for k in b:
		if a.get(k) != b[k]:
			if k in ["(sheets)", "(pages)", "(windows)"] and (b[k] as Array).size() < (a.get(k, []) as Array).size():
				continue   # it only closed something: Back twice is no harm
			if k in ["(start menu)", "(game)"] and not b[k]:
				continue
			out.append(k)
	return out


func _hook(n: Node) -> void:
	if n is BaseButton and not n.has_meta("dt_hook"):
		n.set_meta("dt_hook", true)
		(n as BaseButton).pressed.connect(func(): pressed_now.append(n))


func _press(p: Vector2) -> void:
	_ev_button(p, true)
	_ev_button(p, false)


func _wait_from(t0: int, s: float) -> void:
	while Time.get_ticks_msec() - t0 < int(s * 1000.0):
		await process_frame


func _restore_game() -> void:
	var f := FileAccess.open(g.SAVE_PATH, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()
	g.load_game()


const KEPT := [["achievements_page", "_filter"], ["achievements_page", "desk_sort"], ["profile_page", "desk_view"], ["profile_page", "desk_range"],
	["rivals_page", "desk_sort"], ["rivals_page", "desk_all"], ["settings_page", "_last_tab"], ["stats_page", "desk_range"], ["news_page", "desk_sort"]]
var kept := {}
const FAST := 10.0   # screens open and settle this much faster; the double tap itself runs at the real speed
var at := ""          # the screen that is open and untouched ("" when a tap changed something)
var slow := false     # wait the real time (a first tap that did nothing gets a second go this way)


func _pass_time(s: float) -> void:
	## Lets the screen settle, then lets every "just opened" guard run out.
	if slow:
		await create_timer(s).timeout
		return
	Engine.time_scale = FAST
	await create_timer(s).timeout
	Engine.time_scale = 1.0
	for n in root.find_children("*", "", true, false):
		if n.has_meta("once_ms"):
			n.remove_meta("once_ms")
		for k in ["_hold_until", "_spot_until", "_shown_ms", "_claim_ms", "_away_shut_ms"]:   # the pages' own guards
			if k in n:
				n.set(k, -100000)
	if "_taps" in kit:
		kit._taps.clear()
	kit._new_page_ms = -100000
	main.set("_last_push_ms", -100000)
	main.set("_last_back_ms", -100000)
	for it in kit._stack:
		it["root"].set_meta("opened_ms", -100000)


func _home() -> void:
	while kit.close_top():
		await process_frame
	while not main._stack.is_empty():
		main.pop()
		await process_frame
	var sh: Node = main.find_child("PcShell", true, false)
	if desktop and sh != null:
		for w in sh._wins.duplicate():
			sh.close_window(w)
	await _pass_time(0.4)


func _open(sc: Dictionary) -> Node:
	## The screen from scratch, on the starting save. null when it won't open.
	if at == sc["name"] and not slow:
		return _layer()
	at = ""
	await _home()
	_restore_game()
	for k in KEPT:   # sections and sorts a page keeps while the game runs
		var scr: Script = load("res://scripts/%s.gd" % k[0])
		if not kept.has(k):
			var v = scr.get(k[1])
			kept[k] = v.duplicate() if v is Array else v
		scr.set(k[1], kept[k].duplicate() if kept[k] is Array else kept[k])
	if main._current != 0:
		main.show_page(0)
		await _pass_time(0.5)
	main.set("_last_push_ms", -100000)
	await (sc["open"] as Callable).call()
	await _pass_time(0.75)
	await _built()
	for v in sc["via"]:
		var b := _find(_layer(), v)
		if b == null:
			return null
		await bring(b)
		await _pass_time(0.3)
		if not is_instance_valid(b):
			return null
		_press(_visible_part(b).get_center())
		await _pass_time(0.9)
		await _built()
	at = sc["name"]
	return _layer()


func _built() -> void:
	## A page is built while it slides in: looking too soon saw only the tab
	## behind it, and counted the page as tried. Waits until the tab behind is
	## gone and the number of buttons stands still (3 s at most).
	var n := -1
	var still := 0
	for i in 60:
		var bs := _buttons(_layer())
		if bs.size() == n and not bs.any(_under_page):
			still += 1
			if still >= 3:
				break
		else:
			still = 0
		n = bs.size()
		await create_timer(0.05, true, false, true).timeout
	await _pass_time(0.05)


func _hosted() -> Control:
	## The casino game a computer shows inside its Casino section.
	var pg = main._pages[main._current] if main._current < main._pages.size() else null
	return pg.hosted_game() if desktop and pg is CasinoPage else null


func _layer() -> Node:
	## What the finger can reach now: the top sheet, or the whole game.
	if not kit._stack.is_empty():
		return kit._stack.back()["root"]
	return main


func _id(r: Node, b: Control) -> Array:
	var all := _buttons(r)
	return [String(r.get_path_to(b)), _words(b), all.find(b), all.size()]


func _find(r: Node, id: Array) -> BaseButton:
	var b := r.get_node_or_null(String(id[0])) as BaseButton
	if b != null and _words(b) == id[1] and b.is_visible_in_tree():
		return b
	for x in _buttons(r):   # rebuilt under another made-up name: the same words
		if _words(x) == id[1]:
			return x
	if b != null and b.is_visible_in_tree():
		return b   # the same place, its words moved on (a price now out of reach)
	var all := _buttons(r)
	return all[id[2]] if all.size() == id[3] else null


func _screen_key() -> String:
	if not kit._stack.is_empty():
		var t := ""
		for l in kit._stack.back()["root"].find_children("*", "Label", true, false):
			if String(l.text) != "":
				t = String(l.text)
				break
		return "sheet " + t
	if not main._stack.is_empty():
		var top: Node = main._stack.back()   # (every PC app on a phone is one page script)
		return "page " + String(top.get_script().resource_path.get_file()) + (String(top.app_id) if "app_id" in top else "")
	var sh: Node = main.find_child("PcShell", true, false)
	if desktop and sh != null and sh.is_visible_in_tree() and not sh._wins.is_empty():
		return "window " + _words(sh._wins.back())
	if _hosted() != null:
		return "game " + String(_hosted().get_script().resource_path.get_file())
	return "tab %d" % main._current


func _owner_of(b: Node, name: String) -> String:
	## Bars (tabs, Back, the cash pill, the PC's sidebar) are the same on
	## every screen: tried once each.
	var n := b
	while n != null and n != main:
		if n is Page or n in main._pages or n in main._stack:
			return name
		n = n.get_parent()
	return name if n == null else "bars"


func _under_page(b: Node) -> bool:
	if main._stack.is_empty() or not kit._stack.is_empty():
		return false
	if main._stack.slice(0, -1).any(func(x): return x.is_ancestor_of(b)):
		return true
	return not desktop and main._pages.any(func(x): return x != null and x.is_ancestor_of(b))


func _try(sc: Dictionary, id: Array, gaps: Array) -> Dictionary:
	## One tap, then a second at each gap where something else is under the
	## finger, and at the last one whatever is there (a tap that does nothing
	## leaves the next one as good as new: Kit asks about every tap before it).
	var out := {}
	var r := await _open(sc)
	if r == null:
		out["miss"] = "the screen didn't open again"
		return out
	var b := _find(r, id)
	if b == null:
		out["miss"] = "gone when the screen opened again"
		return out
	await bring(b)
	await _pass_time(0.1)
	if not is_instance_valid(b):
		out["miss"] = "gone while scrolling to it"
		return out
	var vis := _visible_part(b)
	var p := vis.get_center()
	var h := await _hit(p)
	if not is_instance_valid(b) or vis.size.y < 4.0 or h == null or (h != b and not b.is_ancestor_of(h)):
		var why := "covered by %s" % _path_tail(h) if h != null else "nothing there takes a tap"
		out["miss"] = why
		return out
	var w0 := _words(b)
	var bid := b.get_instance_id()
	var face := _face()
	pressed_now.clear()
	var before := _look()
	var t0 := Time.get_ticks_msec()
	_press(p)
	out["pressed"] = not pressed_now.is_empty()
	var first := _diff(before, _look())
	var last := before
	for q in gaps:
		await _wait_from(t0, q - 0.06)
		pressed_now.clear()
		var under := await _hit(p + WOBBLE)
		if q != gaps.back() and under != null and is_instance_valid(b) and (under == b or b.is_ancestor_of(under)) and _words(b) == w0:
			continue   # still the same button: the last tap tries it
		var a := _look()
		last = a
		OS.delay_msec(maxi(0, int(q * 1000.0) - (Time.get_ticks_msec() - t0)))
		if Time.get_ticks_msec() - t0 - int(q * 1000.0) > (LATE_MS + tries * 6 if q == gaps.back() else (LATE_EARLY_MS if tries < 3 else 330)):
			out["late"] = true
			at = ""
			return out
		var purse: float = g.cash + g.chips()
		_press(p + WOBBLE)
		seconds += 1
		var d := _diff(a, _look())
		if pressed_now.is_empty() and _on_tower(p + WOBBLE):
			d = []   # the tower: a tap on it is always meant (one tap's pay)
		if d.is_empty():
			continue
		var same := not pressed_now.is_empty()
		for x in pressed_now:
			if not is_instance_valid(x) or _words(x) != w0 or (x.get_instance_id() != bid and is_instance_valid(b)):   # (built again: "New name" makes its sheet anew)
				same = false
		out["gap"] = q
		out["did"] = d
		out["same"] = same
		out["paid"] = purse - (g.cash + g.chips()) > 0.5
		out["who"] = " + ".join(pressed_now.map(func(x): return "'%s'" % _words(x) if is_instance_valid(x) else "(gone)")) if not pressed_now.is_empty() else "no button (%s)" % _path_tail(under)
		break
	for k in _diff(before, last):
		if String(k).begins_with("(") and k not in first:
			first.append(k)
	out["first"] = first
	if not first.is_empty() or out.has("did") or _face() != face:
		at = ""   # something changed: the next button starts from a fresh screen
	await process_frame
	return out


func _face() -> int:
	## The screen as its buttons read: the same again when a tap changed nothing.
	return hash(_buttons(_layer()).map(func(x): return _words(x)))


func _new_main() -> void:
	at = ""
	await _home()
	main.queue_free()
	await main.tree_exited
	_restore_game()
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await create_timer(0.6).timeout
	while kit.close_top():
		await process_frame


func _on_time(sc: Dictionary, id: Array, gaps: Array) -> Dictionary:
	var res := {}
	for i in 6:
		tries = i
		res = await _try(sc, id, gaps)
		if res.has("miss") and not slow:   # opened too fast, or a page kept its last section: a new game window, unhurried
			await _new_main()
			slow = true
			res = await _try(sc, id, gaps)
			slow = false
			at = ""
		if not res.get("late", false):
			return res
	return {"miss": "the machine was too busy to tap twice in time"}


const LATE_MS := 100         # a busy machine sent the second tap later than this: not the double tap we meant
const LATE_EARLY_MS := 140   # the quick ones: opening a big sheet holds a real tap up as well (every time: then as late as it comes)
var tries := 0


func _twice(sc: Dictionary, id: Array, gaps: Array) -> Dictionary:
	var res := await _on_time(sc, id, gaps)
	# Anything found, or a first tap that pressed nothing, or a price that took
	# nothing: tried once more at the real speed, every guard run out for real.
	if res.has("did") or (res.has("pressed") and (not res["pressed"] or (res["first"].is_empty() and String(id[1]).contains("£")))):
		if res.has("did"):
			gaps = [res["gap"]]
		slow = true
		res = await _on_time(sc, id, gaps)
		slow = false
		at = ""
		if res.has("pressed") and not res["pressed"]:
			res["miss"] = "takes no press"
	return res


func _on_top_window(b: Node) -> bool:
	if not _in_shell(b):
		return false
	var sh: Node = main.find_child("PcShell", true, false)
	return sh._wins.back().is_ancestor_of(b) or not _in_pc_windows(b)


func _on_tower(p: Vector2) -> bool:
	var card = main._pages[0].get("_card")
	return card != null and kit._stack.is_empty() and (card as Control).is_visible_in_tree() and (card as Control).get_global_rect().has_point(p)


func _screen(sc: Dictionary) -> void:
	var r := await _open(sc)
	if r == null:
		await _new_main()
		slow = true
		r = await _open(sc)
		slow = false
	if r == null:
		missed["%s: the whole screen didn't open" % sc["name"]] = true
		return
	_hook_all()
	var kind := _screen_key()   # one company's page is every company's: the same words are tried once
	var ids: Array = []
	for b in _buttons(r):
		var o := _owner_of(b, sc["name"])
		if _under_page(b):
			continue   # the tab behind an open page: tried on its own
		if desktop and kit._stack.is_empty() and kind.begins_with("window") and not _on_top_window(b):
			continue   # another window or section behind this one: tried on its own
		var w := _words(b)
		var k := (kind if o != "bars" else o) + "|" + w
		if done.has(k):
			continue
		done[k] = true
		if quick and o != "bars":
			# A list's rows are one thing many times over: the first two.
			var shape := "%s|%s|%s|%d" % [kind, b.get_script().resource_path if b.get_script() else "", b.get_parent().get_instance_id(), b.find_children("*", "Label", true, false).size()]
			shapes[shape] = int(shapes.get(shape, 0)) + 1
			if shapes[shape] > 2 and b.get_child_count() > 0:
				rows_left += 1
				continue
		var low := w.to_lower()
		var skip := false
		for x in OUT:
			if low.contains(x):
				skip = true
		if skip:
			missed["%s: '%s' leaves the game or uses the network" % [o, w]] = true
			continue
		if b.disabled:
			missed["%s: '%s' is greyed out here" % [o, w]] = true
			continue
		ids.append([_id(r, b), o])
	print("  %s: %d buttons" % [sc["name"], ids.size()])
	if ids.is_empty() and sc["via"].is_empty() and not _buttons(r).any(func(b): return not _under_page(b) and _owner_of(b, sc["name"]) != "bars"):
		missed["%s: opened with no buttons of its own" % sc["name"]] = true
	if listing:
		for i in ids:
			print("      ", i[0][1])
		return
	for i in ids:
		var id: Array = i[0]
		tried += 1
		var res := await _twice(sc, id, GAPS)
		if res.has("miss"):
			missed["%s: '%s' %s" % [i[1], id[1], res["miss"]]] = true
			continue
		_judge(i[1], id[1], res)
		# What the first tap opens is a screen of its own.
		var first: Array = res["first"]
		if sc["via"].size() < steps and ["(sheets)", "(pages)", "(windows)", "(game)"].any(func(x): return x in first):
			var via: Array = sc["via"].duplicate()
			via.append(id)
			queue.append({"name": "%s > %s" % [sc["name"], id[1]], "open": sc["open"], "via": via, "from": sc["name"]})


func _judge(where: String, w: String, res: Dictionary) -> void:
	if not res.has("did"):
		return
	var gap: float = res["gap"]
	if res["same"] and not (res["paid"] and not (MEANT.any(func(x): return w.begins_with(x)) or (w == "Buy" and where.begins_with("tab 1")))):   # (a computer's companies table: a unit)
		repeats["%s: '%s' (%s)" % [where, w, ", ".join(res["did"])]] = true
		return
	var k := "%s: '%s' twice, %.2f s apart: the second tap pressed %s and changed %s" % [where, w, gap, "it again, which paid again," if res["same"] else res["who"], ", ".join(res["did"])]
	if not bad.has(k):
		bad[k] = true
		print("    BAD ", k)


func _hook_all() -> void:
	for n in root.find_children("*", "BaseButton", true, false):
		_hook(n)


func _self_checks() -> void:
	## A button that swaps itself for one that spends, on the same spot: the
	## tap reaches the second one when nothing guards it, and does nothing as
	## the second tap of a double tap. The button beside it works at once.
	await _home()
	main.show_page(1)
	await _pass_time(0.5)
	var host := Control.new()
	host.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(host)
	var got := [0, 0]
	var made: Array = []
	for i in 3:
		var b := Button.new()
		b.text = ["First", "Spends", "Beside"][i]
		b.position = Vector2(100 if i < 2 else 160, 200)
		b.size = Vector2(56, 56)
		b.visible = i != 1
		host.add_child(b)
		made.append(b)
	made[0].pressed.connect(func():
		made[0].visible = false
		made[1].visible = true)
	made[1].pressed.connect(func(): got[0] += 1)
	made[2].pressed.connect(func(): got[1] += 1)
	await _settle(0.1)
	for guarded in [false, true]:
		made[0].visible = true
		made[1].visible = false
		got[0] = 0
		await create_timer(0.7).timeout
		_press(Vector2(150, 228))
		await create_timer(0.2).timeout
		if not guarded:
			kit._taps.clear()
		_press(Vector2(152, 229))
		await process_frame
		_ok(got[0] == (0 if guarded else 1), "self check: the button that came under the finger %s" % ("takes nothing" if guarded else "would spend with no guard"))
	_press(Vector2(166, 229))
	await process_frame
	_ok(got[1] == 1, "self check: the button beside it, there all along, works at once")
	# The wheel between two taps moves the page on purpose: the next tap counts.
	made[0].visible = true
	made[1].visible = false
	got[0] = 0
	await create_timer(0.7).timeout
	_press(Vector2(150, 228))
	await process_frame
	var wh := InputEventMouseButton.new()
	wh.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wh.pressed = true
	wh.position = Vector2(150, 228)
	root.push_input(wh)
	_press(Vector2(152, 229))
	await process_frame
	_ok(got[0] == 1, "self check: after a turn of the wheel the next tap on the same spot counts")
	host.queue_free()
	await process_frame


func _quick_repeats() -> void:
	## What a player means to tap again stays as quick as ever: a unit, a
	## bet's plus, the tower, a level.
	await _home()
	_restore_game()
	if desktop:
		main.show_page(1)
		main._pages[1].push_page.emit(BusinessDetail.new("shop"))
	else:
		main.push(BusinessDetail.new("shop"))
	await create_timer(1.0).timeout
	var d: Node = main.find_children("*", "", true, false).filter(func(n): return n is BusinessDetail)[0]
	g.biz["shop"]["units"] = 1
	g.recalc()
	await create_timer(0.3).timeout
	var b: BaseButton = _buttons(d).filter(func(x): return (_words(x).contains("unit") or _words(x).begins_with("+")) and _words(x).contains("£"))[0]
	await bring(b)
	await create_timer(0.7).timeout
	var u0 := int(g.biz["shop"]["units"])
	for i in 4:
		_press(_visible_part(b).get_center() + Vector2(i, 0))
		await create_timer(0.1).timeout
	_ok(int(g.biz["shop"]["units"]) == u0 + 4, "four quick taps on Buy one unit buy four, 0.1 s apart (%d, '%s')" % [int(g.biz["shop"]["units"]) - u0, _words(b)])
	await _home()
	main.show_page(0)
	await create_timer(1.0).timeout
	var card: Control = main._pages[0]._card
	var t0: int = g.taps
	for i in 5:
		_press(card.get_global_rect().get_center() + Vector2(0, 40))
		await create_timer(0.16).timeout
	_ok(g.taps == t0 + 5, "five quick taps on the tower all pay (%d)" % (g.taps - t0))


func _list() -> Array:
	var out: Array = []
	for t in (main._pages.size() if desktop else NavBar.TABS.size()):
		out.append({"name": "tab %d" % t, "open": func(): main.show_page(t), "via": []})
	if desktop:
		# Its other pages are sections, made the first time each is opened.
		var secs := {"Goals": main.SEC_GOALS, "Casino": main.SEC_CASINO, "Settings": main.SEC_SETTINGS, "My PC": main.SEC_PC, "Property": main.SEC_PROPERTY,
			"Bank": main.SEC_BANK, "Achievements": main.SEC_ACH, "Stats": main.SEC_STATS, "Rebirth": main.SEC_REBIRTH}
		for sec in secs:
			var no: int = secs[sec]
			out.append({"name": sec, "open": func(): main.show_page(no), "via": []})
	for it in ([] if desktop else _pages()):
		var mk: Callable = it[1]
		out.append({"name": String(it[0]), "open": func(): main.push(mk.call()), "via": []})
	if desktop:
		for a in Data.PC_APPS:
			var id := String(a["id"])
			out.append({"name": "app " + id, "open": func(): main.open_pc(id), "via": []})
	out.append({"name": "away card", "open": func():
		g.away_unseen = true
		g.away_parts = {"dividends": 1.2e6}
		main.show_page(0)
		main._pages[0]._refresh(), "via": []})
	return out


func _start() -> void:
	g.reset_game(true)
	g.ui["guide_done"] = true
	g.reduce_motion = false
	if save == "new":
		g.cash = 500.0
	else:
		early = save == "early"
		g.unlock_all()
		g._pc_grant(Data.PC_APPS.map(func(x): return String(x["id"])))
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
		g.lf["b_day"] = g._today()
		g.lf["b_used"] = false
		for id in g.biz.keys().slice(0, 2):
			g.biz[id]["svc"] = true
			g.biz[id]["cond"] = 0.3
		# One take to edit, one video to upload and one that is out.
		for i in 3:
			g.record_video(["crypto", "cars", "crypto"][i], 1, 80)
		for i in 2:
			g.edit_video(int(g.recordings[0]["id"]))
			g._tick_videos(24.0 * 3600.0)
		if not g.videos.is_empty():
			g.upload_video(int(g.videos[0]["id"]), 0, 0)
			g._tick_videos(3600.0)
	g.streak_unseen = []
	g.away_unseen = false
	g.recalc()
	g.save_game()
	bytes = FileAccess.get_file_as_bytes(g.SAVE_PATH)


func _run() -> void:
	Engine.max_fps = 0
	for a in OS.get_cmdline_user_args():
		var v := a.get_slice("=", 1)
		if a.begins_with("--save="):
			save = v
		elif a.begins_with("--size="):
			size_s = v
		elif a.begins_with("--part="):
			part = Vector2i(int(v.replace("/", "of").get_slice("of", 0)), int(v.replace("/", "of").get_slice("of", 1)))
		elif a.begins_with("--only="):
			names = Array(v.split(","))
		elif a == "--repeats":
			show_repeats = true
		elif a == "--quick":
			quick = true
		elif a == "--list":
			listing = true
		elif a == "--desktop":
			desktop = true
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	steps = 2 if not quick else (0 if desktop else 1)   # (a computer's sheets are the phone's: the full run opens them)
	if size_s == "":
		size_s = "1440x900" if desktop else "390x844"
	root.size = Vector2i(int(size_s.get_slice("x", 0)), int(size_s.get_slice("x", 1)))
	g.reset_game(true)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	load("res://scripts/pc/pc_boot.gd").shown = true
	await _settle(0.8)
	_start()
	node_added.connect(_hook)
	if part.x == 1 and names.is_empty() or names.has("self"):
		await _self_checks()
		if save != "new":
			await _quick_repeats()
	var t0 := Time.get_ticks_msec()
	var all := _list()
	for i in all.size():
		if (names.is_empty() or names.has(all[i]["name"])) and i % part.y == part.x - 1:
			queue.append(all[i])
	while not queue.is_empty():
		var sc: Dictionary = queue.pop_front()
		await _screen(sc)
	for k in missed:
		print("  NOT REACHED ", k)
	if show_repeats:
		for k in repeats:
			print("  REPEATS ", k)
	if quick:
		print("NOTE  quick: %d rows like others were left out, and what is over %d steps in (run without --quick for all)" % [rows_left, steps])
	print("NOTE  %s %s: %d buttons, %d second taps, %d repeats, %d not reached, %d s" % [save, size_s, tried, seconds, repeats.size(), missed.size(), (Time.get_ticks_msec() - t0) / 1000])
	_ok(bad.is_empty(), "no second tap pressed what had just come under the finger (%d did)" % bad.size())
	if listing:
		pass
	elif names.is_empty():
		_ok(tried - missed.size() >= 100, "tried enough buttons (%d of %d)" % [tried - missed.size(), tried])
	else:
		_ok(names.has("self") or tried > 0, "--only named a screen that has buttons (%d)" % tried)
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)
