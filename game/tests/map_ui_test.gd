extends SceneTree
## Town map (1.8) screens: real taps with wobble, drags and pinches as a
## phone sends them, the chips, the pin card's Buy and Details (the price
## shown is the price paid), Re-centre and zoom, the first-time card, the
## picker's offline state, and a fit check (nothing off the page, cut off or
## under 48) at 320 x 568, 390 x 844 and sideways at 640 x 320 units.
## With --desktop: the map panel, wheel zoom at the pointer, drag, the keys
## (+, -, Home, arrows, F, Esc), hover, and the card in the side panel.
## Everything runs on the made-up town or on map_fixture's made-up tiles fed
## through MapNet's seams (a real area, the cache, the second map service,
## the backup town search): no network, ever (MapNet.total_requests is 0).
##   (touch: pointing/emulate_touch_from_mouse=true in override.cfg, as lane d)
##   godot --headless --path game -s res://tests/map_ui_test.gd [-- --desktop] [-- <shots dir>]
## With a folder (and a display, e.g. xvfb-run) it also saves screenshots.

const Fx = preload("res://tests/map_fixture.gd")
const CELL := Vector2i(1500, 1700)   # an invented cell

var fails := 0
var main
var g
var kit
var out := ""
var seen := {}   # event classes that reached the map (logged once)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if not String(a).begins_with("--"):
			out = String(a)
	create_timer(400.0).timeout.connect(func():
		print("FAIL  timed out")
		print("Failures: ", fails + 1)
		quit(1))
	_run.call_deferred()


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _settle(t := 0.05) -> void:
	for i in 4:
		await process_frame
	await create_timer(t).timeout
	await process_frame


func _shot(name: String) -> void:
	if out == "":
		return
	await _settle(0.2)
	root.get_texture().get_image().save_png(out + "/" + name + ".png")
	print("saved ", name)


# ---- input as a phone and a mouse send it -------------------------------------

func _ev_button(pos: Vector2, down: bool, button := MOUSE_BUTTON_LEFT) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = down
	e.position = pos
	e.global_position = pos
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down and button == MOUSE_BUTTON_LEFT else 0
	root.push_input(e, true)


func _ev_move(pos: Vector2, rel: Vector2, held := true) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.relative = rel
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(e, true)


func _wobble_tap(p: Vector2) -> void:
	## A thumb: down, 2 to 5 units of wobble, up (copied from scroll_test).
	_ev_button(p, true)
	await process_frame
	for d in [Vector2(2, 1), Vector2(4, 3), Vector2(3, 5)]:
		_ev_move(p + d, Vector2(1, 1))
		await process_frame
	_ev_button(p + Vector2(3, 5), false)
	await _settle(0.1)


func _drag(from: Vector2, by: Vector2, steps := 8) -> void:
	_ev_button(from, true)
	await process_frame
	var p := from
	for i in steps:
		p += by / float(steps)
		_ev_move(p, by / float(steps))
		await process_frame
	_ev_button(p, false)
	await _settle(0.1)


func _touch(i: int, p: Vector2, down: bool) -> void:
	## A real finger: Input turns finger 0 into the mouse as well, as a phone does.
	var t := InputEventScreenTouch.new()
	t.index = i
	t.pressed = down
	t.position = p
	Input.parse_input_event(t)


func _touch_drag(i: int, p: Vector2, rel: Vector2) -> void:
	var d := InputEventScreenDrag.new()
	d.index = i
	d.position = p
	d.relative = rel
	Input.parse_input_event(d)


func _finger_tap(p: Vector2) -> void:
	## A wobbly tap from a real touch screen (touch events, not the mouse).
	_touch(0, p, true)
	await process_frame
	for d in [Vector2(2, 2), Vector2(4, 3), Vector2(3, 5)]:
		_touch_drag(0, p + d, Vector2(1, 1))
		await process_frame
	_touch(0, p + Vector2(3, 5), false)
	await _settle(0.1)


func _pinch(c: Vector2, spread: float, first_up: int) -> void:
	## Two fingers: one on `c`, the other beside it; they move apart, then
	## lift, finger `first_up` first.
	var a := c
	var b := c + Vector2(30, 0)
	_touch(0, a, true)
	await process_frame
	_touch(1, b, true)
	await process_frame
	for i in 6:
		var na := a + Vector2(-spread / 6.0, 0)
		var nb := b + Vector2(spread / 6.0, 0)
		_touch_drag(0, na, na - a)
		_touch_drag(1, nb, nb - b)
		a = na
		b = nb
		await process_frame
	_touch(first_up, a if first_up == 0 else b, false)
	await process_frame
	# The other finger moves a little on its own, then lifts.
	var other := 1 - first_up
	var o := b if other == 1 else a
	_touch_drag(other, o + Vector2(6, 4), Vector2(6, 4))
	await process_frame
	_touch(other, o + Vector2(6, 4), false)
	await _settle(0.1)


# ---- fit ------------------------------------------------------------------------

func _visible_part(c: Control) -> Rect2:
	var r := c.get_global_rect()
	var p := c.get_parent()
	while p != null and p is CanvasItem:
		if p is ScrollContainer:
			r = r.intersection((p as ScrollContainer).get_global_rect())
			if r.size.x < 1.0 or r.size.y < 1.0:
				return Rect2()
		p = p.get_parent()
	return r


func _audit(pg: Control, where: String) -> void:
	## devices_test's checks on the map page: nothing off the page area, no
	## text cut off, no tap target under 48.
	await _settle(0.1)
	var probs: Array = []
	# The page's own slot: the content area, or the pane beside it on a big screen.
	var area: Rect2 = (pg.get_parent() as Control).get_global_rect() if pg.get_parent() is Control else main._content.get_global_rect()
	var n := 0
	for node in pg.find_children("*", "Control", true, false):
		var c := node as Control
		if not (c is BaseButton or c is Label or c is ScrollContainer or c is LineEdit):
			continue
		if not c.is_visible_in_tree() or c.size.x < 2.0 or c.size.y < 2.0:
			continue
		if c is Label and (c as Label).text.strip_edges() == "":
			continue
		var r := _visible_part(c)
		if r.size.x < 1.0:
			continue
		n += 1
		if r.position.x < area.position.x - 1.0 or r.end.x > area.end.x + 1.0 or r.position.y < area.position.y - 1.0 or r.end.y > area.end.y + 1.0:
			probs.append("off the page '%s' %s" % [_name(c), r])
			continue
		if c is BaseButton and c.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			var full := c.get_global_rect()
			var least := 28.0 if kit.desktop else 47.5
			if minf(full.size.x, full.size.y) < least:
				probs.append("tap target %dx%d '%s'" % [int(full.size.x), int(full.size.y), _name(c)])
		if c is Label:
			var l := c as Label
			if l.autowrap_mode != TextServer.AUTOWRAP_OFF:
				continue
			var f: Font = l.get_theme_font("font")
			var w := f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
			if w > l.size.x + 1.5 and (l.clip_text or l.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING):
				probs.append("cut off '%s'" % l.text.left(30))
	for p in probs:
		print("  ", p)
	_ok(probs.is_empty() and n > 0, "%s: nothing off the page, cut off or too small (%d checked, %d problems)" % [where, n, probs.size()])


static func _name(c: Control) -> String:
	if c is Label:
		return (c as Label).text.left(30)
	if c is Button and (c as Button).text != "":
		return (c as Button).text.left(30)
	return "%s %s" % [c.get_class(), c.name]


# ---- setup ------------------------------------------------------------------------

func _size(w: float, h: float, px_per_dp: float) -> void:
	kit.set_dp_scale(px_per_dp)
	root.size = Vector2i(int(w), int(h))
	await _settle(0.3)


func _push(p: Control) -> void:
	main.set("_last_push_ms", -100000)   # pushes in a test come faster than a thumb
	main.push(p)
	await _settle(0.6)


func _pop_all() -> void:
	while kit.close_top():
		await _settle(0.05)
	while not main._stack.is_empty():
		main.pop()
		await _settle(0.05)
	await _settle(0.3)


func _map() -> GDScript:
	## Loaded at run time: naming the class here would compile it before the
	## autoloads exist.
	return load("res://scripts/map_page.gd")


func _global(pg, p: Vector2) -> Vector2:
	return (pg.view as Control).global_position + p


func _on_screen_pin(pg, state: String, avoid := "") -> String:
	## A pin in this state whose disc is well inside the map's free part.
	var v: Control = pg.view
	var free := Rect2(Vector2.ZERO, v.size - Vector2(float(v.get("inset_right")) + 64.0, float(v.get("inset_bottom")))).grow(-30.0)
	for pin in pg.view.pins:
		var id := String(pin["id"])
		if id == avoid or String(pin["state"]) != state:
			continue
		if free.has_point(pg.view.pin_screen(id)):
			return id
	# None in sight: bring the first one to the middle.
	for pin in pg.view.pins:
		var id := String(pin["id"])
		if id != avoid and String(pin["state"]) == state:
			pg.view.pan_by(free.get_center() - pg.view.pin_screen(id))
			return id
	return ""


func _clear_pins_near(pg, id: String) -> bool:
	## True when no other pin's tap circle covers this one's centre.
	var at: Vector2 = pg.view.pin_screen(id)
	for pin in pg.view.pins:
		var o := String(pin["id"])
		if o != id and pg.view.pin_screen(o).distance_to(at) < 22.0:
			return false
	return true


func _run() -> void:
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	g.reset_game()
	g.map_set_mode("")   # a reset keeps the map choice: start from the first time
	g.ui["guide_done"] = true   # the first-time guide's ring and line stay out of the way
	g.reduce_motion = true   # glides land at once, so positions can be read
	g.cash = 5000.0           # the Shop (2,899) can be bought; Food trucks (7,199) can't
	MapStore.dir_override = "user://map_ui_test"   # a folder of its own
	MapStore.forget()
	MapNet.busy_until = 0.0
	MapNet.search_busy = {}
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _settle(0.5)
	if kit.desktop:
		await _desktop()
	else:
		await _phone()
	_ok(MapNet.total_requests == 0, "no real request left in the whole suite (%d)" % MapNet.total_requests)
	MapStore.forget()
	DirAccess.remove_absolute(MapStore.dir())
	MapStore.dir_override = ""
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


# ---- phone ----------------------------------------------------------------------------

func _phone() -> void:
	await _size(390, 844, 1.0 / 1.055)
	_ok(absf(kit.units.x - 390.0) < 1.5 and absf(kit.units.y - 844.0) < 1.5, "the window is 390 x 844 units (%s)" % kit.units)
	var pg = _map().new()
	await _push(pg)
	pg.view.gui_input.connect(func(e: InputEvent):
		var k := e.get_class()
		if not seen.has(k):
			seen[k] = true
			print("INFO  the map got a %s" % k))
	# The first time: the choice, before anything is fetched.
	_ok(pg.first_showing(), "the first time, the map asks: your area or a made-up town")
	_ok(pg.view.mouse_filter == Control.MOUSE_FILTER_IGNORE, "the map behind the first-time card takes no taps")
	await _audit(pg, "390x844 first-time card")
	await _shot("map_first")
	var mu: Button = pg.first_card().find_child("MadeUp", true, false)
	await _wobble_tap(mu.get_global_rect().get_center())
	_ok(not pg.first_showing() and pg.map_mode() == "made", "Use a made-up town opens the map at once")
	_ok(pg.view.pins.size() == g.businesses().size() and pg.view.pos.size() == g.businesses().size(), "one pin per company (%d)" % pg.view.pos.size())
	_ok(pg.view.credit_text == "", "the made-up town shows no map credit (no map data in it)")
	_ok(pg.view.area != null and String(pg.view.area.get("kind")) == "made", "the made-up town is drawn")
	_ok(not pg.offline_line().visible and not pg.loading_view().visible, "no spinner or offline line on the made-up town")
	await _shot("map_all")
	for spec in [[390.0, 844.0, 1.0 / 1.055, "390x844"], [320.0, 568.0, 1.2, "320x568"], [640.0, 320.0, 1.2, "640x320 sideways"]]:
		await _size(float(spec[0]), float(spec[1]), float(spec[2]))
		_ok(absf(kit.units.x - float(spec[0])) < 1.5 and absf(kit.units.y - float(spec[1])) < 1.5, "%s: the window is %s units" % [spec[3], kit.units])
		await _design(pg, String(spec[3]))
		await _gestures(pg, String(spec[3]))
	await _devices(pg)
	await _size(390, 844, 1.0 / 1.055)
	await _chips(pg)
	await _card(pg)
	await _picker(pg)
	await _pop_all()
	await _first_real()
	await _real_area()
	await _search()


func _design(pg, where: String) -> void:
	## The 1.8 design fixes: an upright map is filled (no bands above and
	## below the square), the start zoom keeps every disc clear of the next,
	## the small phone's card is compact, and the sideways card a column.
	await _settle(0.3)
	pg.close_card()
	pg.view.recentre()
	await _settle(0.1)
	var v: MapView = pg.view
	if v.size.y > v.size.x:
		var tl := v.to_screen(Vector2.ZERO)
		var br := v.to_screen(Vector2.ONE)
		_ok(tl.y <= 0.5 and br.y >= v.size.y - 0.5 and tl.x <= 0.5 and br.x >= v.size.x - 0.5, "%s: the square fills the upright map, no empty bands (%d..%d of %d tall)" % [where, int(tl.y), int(br.y), int(v.size.y)])
	var closest := INF
	var ids: Array = v.pos.keys()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			closest = minf(closest, v.pin_screen(ids[i]).distance_to(v.pin_screen(ids[j])))
	_ok(closest >= MapView.PIN_R * 2.0, "%s: at the start zoom no pin's disc covers another (closest %d apart)" % [where, int(closest)])
	var id: String = _on_screen_pin(pg, "buyable")
	pg.open_card(id)
	await _settle(0.1)
	var card: Rect2 = pg.card_view().get_global_rect()
	var seen: Rect2 = pg._view_rect()
	if where.begins_with("320x568"):
		_ok(pg.compact and card.size.y < seen.size.y * 0.45, "%s: the small phone's card is compact (%d of the map's %d)" % [where, int(card.size.y), int(seen.size.y)])
	elif where.begins_with("390x844"):
		_ok(not pg.compact, "%s: a tall phone keeps the full card" % where)
	if pg.sideways():
		_ok(card.size.x >= pg.CARD_SIDE_MIN - 0.5 and card.size.x <= pg.CARD_SIDE_W + 0.5 and card.size.x <= seen.size.x * 0.5 and card.size.y >= seen.size.y - 17.0, "%s: the sideways card is a column down the map's side (%dx%d of %dx%d)" % [where, int(card.size.x), int(card.size.y), int(seen.size.x), int(seen.size.y)])
	pg.close_card()


func _gestures(pg, where: String) -> void:
	await _settle(0.3)
	pg.close_card()
	pg.set_filter("all")
	pg.view.recentre()
	await _settle(0.1)
	var v: Control = pg.view
	_ok(v.size.x > 200.0 and v.size.y >= 190.0, "%s: the map gets the room (%dx%d)" % [where, int(v.size.x), int(v.size.y)])
	var content: Rect2 = (pg.get_parent() as Control).get_global_rect()
	_ok(v.get_global_rect().end.y <= content.end.y - (0.0 if kit.rail else 96.0) + 1.0, "%s: the map ends above the bottom bar" % where)
	if not kit.short:
		var cs: Control = pg._chips_scroll
		_ok(pg._chips.get_combined_minimum_size().x <= cs.size.x + 0.5, "%s: the four chips fit in one row unscrolled (%d of %d)" % [where, int(pg._chips.get_combined_minimum_size().x), int(cs.size.x)])
	else:
		_ok(pg._chips is VBoxContainer and pg._chips.is_visible_in_tree(), "%s: the chips run down a column on the left" % where)
	for f in pg._chip:
		var ch = pg._chip[f]
		_ok(ch.size.y >= 47.5 and ch.size.x >= ch.want_w() - 0.5, "%s: chip %s is 48 tall and wide enough for its words (%dx%d, wants %d)" % [where, f, int(ch.size.x), int(ch.size.y), int(ch.want_w())])
	_ok(pg._chip["locked"].word == "Save up", "%s: the unaffordable filter says Save up, not Locked" % where)
	# Back closes an open card first, then the page.
	var bid: String = String(pg.map_pins()[0]["id"])
	pg.open_card(bid)
	await _settle(0.1)
	_ok(pg.card_open() and pg.back_first() and not pg.card_open() and not pg.back_first(), "%s: Back closes the pin card first" % where)
	await _audit(pg, where)
	# A wobbly tap on a pin opens its card.
	var id: String = _on_screen_pin(pg, "buyable")
	await _settle(0.05)
	_ok(id != "", "%s: a buyable pin is on the map" % where)
	if id == "":
		return
	var at := _global(pg, pg.view.pin_screen(id))
	await _wobble_tap(at)
	_ok(pg.picked == id and pg.card_view().visible, "%s: a wobbly tap on a pin opens its card" % where)
	var cr: Rect2 = pg.card_view().get_global_rect()
	_ok(Rect2(content).grow(1.0).encloses(cr), "%s: the card sits on the page" % where)
	_ok(not cr.has_point(_global(pg, pg.view.pin_screen(id))), "%s: the picked pin stays in sight beside the card" % where)
	await _audit(pg, where + " card open")
	await _shot("map_card_" + where.get_slice(" ", 0))
	pg.close_card()
	for i in 20:   # a loaded machine: let the card finish closing before the drag
		await _settle(0.05)
		if not pg.card_open() and (pg._card == null or not pg._card.visible):
			break
	# A drag that starts on a pin pans and opens nothing.
	at = _global(pg, pg.view.pin_screen(id))
	var pan0: Vector2 = pg.view.pan
	# Towards the middle of what the map allows, so the drag never pushes on its
	# edge (a pan already at its right limit gave "0 units" now and then).
	await _drag(at, Vector2(-40.0 if pan0.x > 0.0 else 40.0, 0.0))
	_ok(not pg.card_open(), "%s: a drag that starts on a pin opens nothing" % where)
	_ok(pg.view.pan.distance_to(pan0) > 20.0, "%s: the drag pans the map (%d units)" % [where, int(pg.view.pan.distance_to(pan0))])
	# The same with a real finger.
	pg.view.recentre()
	await _settle(0.05)
	_on_screen_pin(pg, "buyable")   # a small phone starts closer in: the pin may be a drag away
	await _settle(0.05)
	at = _global(pg, pg.view.pin_screen(id))
	pan0 = pg.view.pan
	# Towards the middle of what the map allows, so the drag never pushes on its edge.
	var step := Vector2(-5.0 if pan0.x > 0.0 else 5.0, -3.0 if pan0.y > 0.0 else 3.0)
	_touch(0, at, true)
	await process_frame
	var fp := at
	for i in 8:
		fp += step
		_touch_drag(0, fp, step)
		await process_frame
	_touch(0, fp, false)
	await _settle(0.1)
	_ok(not pg.card_open() and pg.view.pan.distance_to(pan0) > 20.0, "%s: a finger's drag from a pin pans and opens nothing (%s to %s)" % [where, pan0, pg.view.pan])
	# A pinch that starts on a pin zooms and opens nothing, whichever finger lifts first.
	for first in [1, 0]:
		pg.view.recentre()
		await _settle(0.05)
		_on_screen_pin(pg, "buyable")
		await _settle(0.05)
		at = _global(pg, pg.view.pin_screen(id))
		var z0: float = pg.view.zoom
		await _pinch(at, 60.0, first)
		_ok(pg.view.zoom > z0 * 1.2, "%s: a pinch zooms (finger %d lifts first, %.2f to %.2f)" % [where, first, z0, pg.view.zoom])
		_ok(not pg.card_open(), "%s: a pinch that starts on a pin opens nothing (finger %d lifts first)" % [where, first])
	# Right after a pinch, a finger's wobbly tap still opens a pin.
	pg.view.recentre()
	await _settle(0.05)
	id = _on_screen_pin(pg, "buyable")
	await _settle(0.05)
	await _finger_tap(_global(pg, pg.view.pin_screen(id)))
	_ok(pg.picked == id, "%s: after a pinch, a finger's wobbly tap opens the pin" % where)
	pg.close_card()
	# Re-centre and the zoom buttons: back home, and never a pin.
	pg.view.pan_by(Vector2(80, -60))
	await _settle(0.05)
	var rc: Button = pg.view.find_child("recentre", true, false)
	await _wobble_tap(rc.get_global_rect().get_center())
	_ok(pg.view.at_home(), "%s: Re-centre goes back home and to the start zoom" % where)
	var zi: Button = pg.view.find_child("zoom_in", true, false)
	var z1: float = pg.view.zoom
	await _wobble_tap(zi.get_global_rect().get_center())
	_ok(pg.view.zoom > z1 + 0.01 and not pg.card_open(), "%s: + zooms in and opens nothing" % where)
	var zo: Button = pg.view.find_child("zoom_out", true, false)
	await _wobble_tap(zo.get_global_rect().get_center())
	_ok(absf(pg.view.zoom - z1) < 0.01, "%s: - zooms back out" % where)
	# A tap on empty map closes the card.
	pg.open_card(id)
	await _settle(0.05)
	var empty := _empty_spot(pg)
	if empty.x < 0.0:
		pg.view.pan_by(Vector2(0, pg.view.size.y))   # the small phone: the band past the square's top edge
		await _settle(0.05)
		empty = _empty_spot(pg)
	_ok(empty.x >= 0.0, "%s: there is empty map to tap" % where)
	if empty.x >= 0.0:
		await _wobble_tap(_global(pg, empty))
		_ok(not pg.card_open(), "%s: a tap on the empty map closes the card" % where)


func _devices(pg) -> void:
	## Every phone, fold, tablet, sideways and split size in devices.json
	## (dp, as devices_test): the map plain, with a card open and with the
	## first-time card; then the picker.
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://tests/devices.json"))
	var list: Array = parsed["devices"] if parsed is Dictionary else parsed
	var pk = MapPicker.new()
	for d in list:
		if String(d["group"]) == "desktop":
			continue
		await _size(float(d["w"]), float(d["h"]), 1.0)
		var where := "%s %dx%d" % [d["name"], int(d["w"]), int(d["h"])]
		pg.close_card()
		await _audit(pg, where)
		var id: String = _on_screen_pin(pg, "buyable")
		pg.open_card(id if id != "" else "shop")
		await _settle(0.1)
		var v: Control = pg.view
		var slot: Rect2 = (pg.get_parent() as Control).get_global_rect()
		var seen_h := minf(v.get_global_rect().end.y, slot.end.y - (0.0 if kit.rail else 104.0)) - maxf(v.global_position.y, slot.position.y)
		_ok(not pg.card_view().get_global_rect().has_point(_global(pg, pg.view.pin_screen(pg.picked))) or seen_h < 260.0, "%s: the picked pin shows beside its card (or the map shows too little of itself: a short split screen)" % where)
		await _audit(pg, where + " card")
		pg.close_card()
		pg._set_first(true)
		await _audit(pg, where + " first time")
		pg._set_first(false)
	await _push(pk)
	for d in list:
		if String(d["group"]) == "desktop":
			continue
		await _size(float(d["w"]), float(d["h"]), 1.0)
		await _settle(0.2)
		await _audit(pk, "picker %s" % d["name"])
	main.pop()
	await _settle(0.5)


func _empty_spot(pg) -> Vector2:
	## A point on the map far from every pin, the buttons and the card.
	var v: Control = pg.view
	for y in range(30, int(v.size.y) - 30, 8):
		for x in range(20, int(v.size.x) - 20, 8):
			var p := Vector2(x, y)
			if pg.card_view().visible and pg.card_view().get_global_rect().grow(8.0).has_point(_global(pg, p)):
				continue
			if pg.view._btns.get_rect().grow(16.0).has_point(p) or pg.view._credit_box.get_rect().grow(16.0).has_point(p):
				continue
			var ok := true
			for pin in pg.view.pins:
				if pg.view.pin_screen(String(pin["id"])).distance_to(p) < 34.0:
					ok = false
					break
			if ok:
				return p
	return Vector2(-1, -1)


func _chips(pg) -> void:
	await _settle(0.1)
	pg.view.recentre()
	var cs: Dictionary = pg.chips()
	await _wobble_tap((cs["owned"] as Control).get_global_rect().get_center())
	_ok(pg.filter == "owned" and pg.view.filter == "owned" and String(g.ui.get("map_filter", "")) == "owned", "a wobbly tap on Owned filters the pins and is remembered")
	var all_ok := true
	for pin in pg.view.pins:
		var id := String(pin["id"])
		if pg.view._matches(id) != (String(pin["state"]) == "owned"):
			all_ok = false
	_ok(all_ok, "Owned: only owned pins stay bright; the rest fade (none vanish: %d pins)" % pg.view.pins.size())
	await _shot("map_owned")
	for f in ["buyable", "locked", "all"]:
		await _wobble_tap((cs[f] as Control).get_global_rect().get_center())
		var good: bool = pg.filter == f
		for pin in pg.view.pins:
			if pg.view._matches(String(pin["id"])) != pg.map_pin_matches(String(pin["id"]), f):
				good = false
		_ok(good, "the %s chip fades the right pins" % f)
	# The counts on the chips are the game's own (Game.map_count).
	var counted := true
	for f in cs.keys():
		var c = cs[f]
		if int(c.n) >= 0 and int(c.n) != pg.map_count(String(f)):
			counted = false
	_ok(counted and int(cs["all"].n) == g.businesses().size(), "the chips' counts match the game's (All %d)" % int(cs["all"].n))
	var sum: int = pg.map_count("owned") + pg.map_count("buyable") + pg.map_count("locked")
	_ok(sum == pg.map_count("all"), "Owned, Buyable and Locked add up to All (%d)" % sum)


func _card(pg) -> void:
	# Buy on a buyable pin opens the company: the cash drops by the price shown.
	pg.view.recentre()
	g.cash = 5000.0
	pg.refresh()
	await _settle(0.1)
	var id: String = _on_screen_pin(pg, "buyable")
	await _settle(0.05)
	var pin: Dictionary = pg.map_pin(id)
	await _wobble_tap(_global(pg, pg.view.pin_screen(id)))
	_ok(pg.picked == id, "the Shop's pin opens its card")
	var shown: String = pg.buy_button().text
	_ok(shown == "Buy · " + g.money_short(float(Data.business(id)["cost"])), "the card's Buy says the price from Data (%s)" % shown)
	_ok(pg._c_facts.text.contains(UI.per_h(g.open_income_preview(id))), "the card says what it pays an hour, as Choose a company does")
	# Something under the Buy button: bring another pin right under it.
	var buy: Button = pg.buy_button()
	var other := ""
	for p in pg.view.pins:
		if String(p["id"]) != id:
			other = String(p["id"])
			break
	var under: Vector2 = buy.get_global_rect().get_center() - pg.view.global_position
	pg.view.pan_by(under - pg.view.pin_screen(other))
	await _settle(0.05)
	var cash0: float = g.cash
	# A fast double tap: one company, one charge.
	var c := buy.get_global_rect().get_center()
	_ev_button(c, true)
	await process_frame
	_ev_button(c, false)
	await create_timer(0.05).timeout
	_ev_button(c, true)
	await process_frame
	_ev_button(c, false)
	await _settle(0.2)
	_ok(g.owns(id) and is_equal_approx(cash0 - g.cash, float(Data.business(id)["cost"])), "Buy opens the company; the cash drops by exactly the price shown (%s)" % g.money_short(cash0 - g.cash))
	_ok(int(g.biz[id]["units"]) == 1, "a double tap on Buy opens it once and buys nothing more")
	_ok(String(g.biz[id]["name"]) == String(pin["name"]) and String(pin["name"]) == String((Data.business(id)["names"] as Array)[0]), "it opens under the pin's name, Choose a company's first name (%s)" % pin["name"])
	_ok(pg.picked == id, "a tap on Buy never reaches the pin under it")
	await _settle(0.3)
	pg.refresh()
	await _settle(0.1)
	_ok(pg.map_pin(id)["state"] == "owned" and pg.buy_button().text.begins_with("+1 unit"), "the card now offers the next step (%s)" % pg.buy_button().text)
	# Owned: Buy takes the next step's price.
	g.cash = 1.0e6
	pg.refresh()
	await _settle(0.1)
	var nb: Dictionary = BusinessPage.next_buy(id)
	cash0 = g.cash
	var u0 := int(g.biz[id]["units"])
	await create_timer(0.5).timeout   # past the one-tap guard
	await _wobble_tap(buy.get_global_rect().get_center())
	# (the company earns a few pennies while the tap lands)
	_ok(int(g.biz[id]["units"]) == u0 + 1 and absf((cash0 - g.cash) - float(nb["cost"])) < 1.0, "an owned pin's Buy adds a unit at the price shown (%s, paid %s)" % [g.money_short(float(nb["cost"])), g.money(cash0 - g.cash)])
	await _shot("map_card_owned")
	# Locked: the button says what is missing, and does nothing.
	g.cash = 100.0
	pg.refresh()
	await _settle(0.1)
	var lid := ""
	for p in pg.view.pins:
		if String(p["state"]) == "locked":
			lid = String(p["id"])
			break
	pg.open_card(lid)
	await _settle(0.1)
	cash0 = g.cash
	_ok(pg.buy_button().text.begins_with("Need ") and pg.buy_button().get_meta("blocked", false), "a locked pin's button reads \"%s\" and is greyed" % pg.buy_button().text)
	await create_timer(0.5).timeout
	await _wobble_tap(pg.buy_button().get_global_rect().get_center())
	_ok(not g.owns(lid) and g.cash >= cash0 - 0.001, "Buy on a locked pin buys nothing")
	await _shot("map_card_locked")
	# Details: the company's own page.
	pg.open_card(id)
	await _settle(0.1)
	var n0: int = main._stack.size()
	main.set("_last_push_ms", -100000)
	await _wobble_tap(pg.details_button().get_global_rect().get_center())
	await _settle(0.5)
	_ok(main._stack.size() == n0 + 1 and main._stack.back() is BusinessDetail, "Details opens the company's page")
	main.pop()
	await _settle(0.5)
	# Details on a pin not owned yet: Choose a company, where it can be opened
	# under another name (its own page needs the company).
	pg.open_card(lid)
	await _settle(0.1)
	n0 = main._stack.size()
	main.set("_last_push_ms", -100000)
	await _wobble_tap(pg.details_button().get_global_rect().get_center())
	await _settle(0.5)
	_ok(main._stack.size() == n0 + 1 and main._stack.back() is StartBusinessPage, "Details on a pin not owned opens Choose a company")
	main.pop()
	await _settle(0.5)
	g.cash = 5000.0
	pg.refresh()
	# The spinner while an area loads (forced here: there is no network).
	pg._set_loading(true)
	await _settle(0.1)
	_ok(pg.loading_view().is_visible_in_tree() and pg.loading_view().get_global_rect().is_equal_approx(pg.view.get_global_rect()), "loading: the sun turns over the map, with \"Loading map\"")
	await _shot("map_loading")
	pg._set_loading(false)
	# With motion on, Re-centre glides home.
	g.reduce_motion = false
	pg.close_card()
	pg.view.pan_by(Vector2(90, 70))
	await _settle(0.05)
	pg.view.recentre()
	await process_frame
	var mid: bool = not pg.view.at_home()
	await _settle(0.6)
	_ok(mid and pg.view.at_home(), "with motion on, Re-centre glides back home")
	g.reduce_motion = true


func _picker(pg) -> void:
	main.set("_last_push_ms", -100000)
	pg.choose_area()
	await _settle(0.8)
	var pk = main._stack.back()
	_ok(pk is MapPicker, "Choose my area opens the picker")
	if not (pk is MapPicker):
		return
	await _settle(0.3)
	_ok(pk._offline.visible, "offline, the picker says so and offers the made-up town")
	_ok(pk._use.get_meta("blocked", false), "Use this area waits until the map can be reached")
	_ok(pk._privacy.text.contains("OpenFreeMap") and pk._privacy.text.contains("VersaTiles") and pk._privacy.text.contains("never in backups"), "the privacy line names the services and what Sol keeps")
	pk._search.text = "Port Ellis"
	await _settle(0.05)
	_ok(not pk._note.visible, "typing searches nothing")
	pk._search.text = "x".repeat(81)
	pk.search()
	await _settle(0.1)
	_ok(pk._note.visible and pk._note.text != "", "a search over 80 characters says so, not silence")
	pk._search.text = "Port Ellis"
	pk._note.visible = false
	await _wobble_tap(pk._search_b.get_global_rect().get_center())
	_ok(pk._note.visible, "Search, offline, says it needs the internet")
	await _audit(pk, "picker 390x844")
	await _shot("map_picker")
	for spec in [[320.0, 568.0, 1.2, "picker 320x568"], [640.0, 320.0, 1.2, "picker 640x320"]]:
		await _size(float(spec[0]), float(spec[1]), float(spec[2]))
		await _settle(0.3)
		await _audit(pk, String(spec[3]))
	await _size(390, 844, 1.0 / 1.055)
	await _settle(0.3)
	var mu: Button = pk._offline.find_child("MadeUp", true, false)
	await _wobble_tap(mu.get_global_rect().get_center())
	await _settle(0.6)
	_ok(main._stack.back() == pg and pg.map_mode() == "made", "Use a made-up town in the picker goes back to the map")


func _first_real() -> void:
	# Choosing a real area with no network: the made-up town and a quiet line.
	var mp = _map()
	g.map_set_mode("")
	var pg = mp.new()
	await _push(pg)
	main.set("_last_push_ms", -100000)
	pg.choose_area()
	await _settle(0.8)
	var pk = main._stack.back()
	pk.view.look_at_cell(Vector2i(1234, 2345))
	await _settle(0.1)
	_ok(pk.view.cell() == Vector2i(1234, 2345) and pk.view.square_px() >= 40.0, "the square covers one cell when zoomed in")
	MapPicker.set_place(pk.view.cell())   # what Use this area keeps once online
	_ok(MapStore.place() == Vector2i(1234, 2345), "the square goes to the map's own file (MapStore)")
	pk.chosen.emit()
	pk.pop_page.emit()
	await _settle(0.8)
	_ok(pg.map_mode() == "real" and not pg.first_showing(), "a chosen area opens the map")
	_ok(pg.offline_line().visible and pg.view.area != null, "offline, the made-up town shows with \"Couldn't load your area\"")
	await _audit(pg, "390x844 offline line")
	await _shot("map_offline")
	var ta: Button = pg.offline_line().find_child("TryAgain", true, false)
	await _wobble_tap(ta.get_global_rect().get_center())
	await _settle(0.3)
	_ok(pg.offline_line().visible, "Try again tries again (still offline here)")
	MapStore.forget()
	g.map_set_mode("")
	await _pop_all()


func _wait(c: Callable, frames := 300) -> void:
	for i in frames:
		if c.call():
			return
		await process_frame


func _real_area() -> void:
	## A real area through the page's own MapNet: the spinner, the bake, the
	## right credit; the first service down, the second's credit; and after a
	## "restart" (a fresh page, offline) the cached area with its own credit.
	var mp = _map()
	MapStore.forget()
	MapStore.set_place(CELL)
	g.map_set_mode("real")
	var pg = mp.new()
	var net: MapNet = pg.map_net()
	net.capture = true
	await _push(pg)
	_ok(pg.loading_view().visible and net.sent.size() == 1 and net.sent[0]["kind"] == "tilejson", "an uncached area: the spinner, and the map service is asked")
	_ok(not " ".join(net.sent[0]["headers"]).contains("github") and " ".join(net.sent[0]["headers"]).contains("User-Agent: Sol-game/"), "the User-Agent is the game and its version only")
	await _shot("map_spinner")
	net._on_tilejson(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), JSON.stringify({"tiles": ["/planet/v1/{z}/{x}/{y}.pbf"]}).to_utf8_buffer())
	var tiles := Fx.town_tiles(CELL, "openmaptiles", 5, 1)
	for t in MapGeo.children(CELL):
		net._on_tile(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), tiles[t], t)
	await _wait(func(): return pg.view.area != null and String(pg.view.area.get("kind")) == "real")
	await _settle(0.1)
	_ok(String(pg.view.area.get("kind")) == "real" and not pg.loading_view().visible and not pg.offline_line().visible, "the area loads: no spinner, no offline line")
	_ok(pg.view.credit_text == String(MapNet.MAP_SOURCES[0]["credit"]), "the corner credit names the first map service's data (%s)" % pg.view.credit_text)
	_ok(pg.view.pos.size() == g.businesses().size(), "one pin per company on the real area too (%d)" % pg.view.pos.size())
	_ok(MapStore.area(CELL) != null and MapStore.area(CELL).source == "ofm", "the area is cached with its source")
	await _audit(pg, "390x844 real area")
	await _shot("map_real")
	await _pop_all()
	# The first service is down: the second draws it, and says so.
	MapStore.forget()
	MapStore.set_place(CELL)
	pg = mp.new()
	net = pg.map_net()
	net.capture = true
	await _push(pg)
	net._on_tilejson(HTTPRequest.RESULT_SUCCESS, 502, PackedStringArray(), PackedByteArray())
	_ok(net.source == 1 and String(net.sent.back()["url"]) == String(MapNet.MAP_SOURCES[1]["tilejson"]), "the first map service down: the second is asked")
	net._on_tilejson(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), JSON.stringify({"tiles": ["/tiles/osm-vector/{z}/{x}/{y}"]}).to_utf8_buffer())
	var sb := Fx.town_tiles(CELL, "shortbread", 5, 1)
	for t in MapGeo.children(CELL):
		net._on_tile(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), sb[t], t)
	await _wait(func(): return pg.view.area != null and String(pg.view.area.get("kind")) == "real")
	await _settle(0.1)
	_ok(pg.view.credit_text == String(MapNet.MAP_SOURCES[1]["credit"]), "the second service's area shows its own credit (%s)" % pg.view.credit_text)
	_ok(MapNet.credit_text("vt").contains("VersaTiles") and not MapNet.credit_text("vt").contains("OpenMapTiles") and MapNet.credit_text("ofm").contains("OpenMapTiles"), "the (i) credit names the service that drew the map")
	await _pop_all()
	# A "restart": a fresh page with no network opens the cached area at
	# once, with the credit of the service that drew it.
	MapNet.busy_until = 0.0
	pg = mp.new()
	await _push(pg)
	await _settle(0.2)
	_ok(String(pg.view.area.get("kind")) == "real" and not pg.offline_line().visible and not pg.loading_view().visible, "offline, the cached area opens straight away")
	_ok(pg.view.credit_text == String(MapNet.MAP_SOURCES[1]["credit"]) and pg.view.area.get("source") == "vt", "...and its credit still names the second service")
	await _pop_all()
	# No cache and no network: the made-up town with the quiet line.
	MapStore.forget()
	MapStore.set_place(CELL)
	pg = mp.new()
	await _push(pg)
	await _settle(0.2)
	_ok(String(pg.view.area.get("kind")) == "made" and pg.offline_line().visible and pg.view.credit_text == "", "no cache, no network: the made-up town and \"Couldn't load your area\"")
	await _pop_all()
	MapStore.forget()
	g.map_set_mode("")


func _search() -> void:
	## The picker online (its check answered through the seam), Search on
	## press only, VersaTiles then Photon once, the privacy line naming the
	## service that answered. Made-up towns only.
	MapNet.search_used = 0
	var pk := MapPicker.new()
	var net: MapNet = pk.map_net()
	net.capture = true
	await _push(pk)
	_ok(pk.checking() and not pk._offline.visible, "while the map service is asked, no offline panel flashes up")
	_ok(net.sent.size() == 1 and net.sent[0]["kind"] == "tilejson", "the picker's online check asks the map service")
	net._on_probe(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), JSON.stringify({"tiles": ["/planet/v1/{z}/{x}/{y}.pbf"]}).to_utf8_buffer())
	await _settle(0.1)
	_ok(pk.online() and not pk._offline.visible and pk.view.credit_text != "", "the service answers: the picker is online, with the map credit")
	_ok(pk._privacy.text.contains("from OpenFreeMap and search from VersaTiles"), "the privacy line names both services")
	net.sent.clear()
	pk._search.text = "Northbridge"
	await _settle(0.1)
	_ok(net.sent.is_empty(), "typing sends nothing")
	await _wobble_tap(pk._search_b.get_global_rect().get_center())
	_ok(net.sent.size() == 1 and String(net.sent[0]["url"]).begins_with(String(MapNet.MAP_SEARCHES[0]["url"])), "Search asks VersaTiles once")
	net._on_search(HTTPRequest.RESULT_TIMEOUT, 0, PackedStringArray(), PackedByteArray())
	_ok(net.sent.size() == 2 and String(net.sent[1]["url"]).begins_with(String(MapNet.MAP_SEARCHES[1]["url"])) and String(net.sent[1]["url"]).contains("layer=city"), "it timed out: the same press asks Photon once, for towns and cities")
	var body := {"type": "FeatureCollection", "features": [
		{"type": "Feature", "geometry": {"type": "Point", "coordinates": [-32.5, 20.25]}, "properties": {"osm_key": "place", "osm_value": "town", "type": "city", "name": "Northbridge", "country": "Nowhereland"}},
		{"type": "Feature", "geometry": {"type": "Point", "coordinates": [-31.25, 20.75]}, "properties": {"osm_key": "highway", "type": "street", "name": "Northbridge Lane"}}]}
	net._on_search(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), JSON.stringify(body).to_utf8_buffer())
	await _settle(0.1)
	_ok(pk._results.get_child_count() == 1 and net.sent.size() == 2, "Photon's town shows (its street doesn't); nothing more is sent")
	_ok(pk._privacy.text.contains("search from Photon") and MapNet.credit_text("ofm").contains("town search from Photon"), "the privacy line and the credit name Photon")
	await _audit(pk, "picker search results")
	await _shot("map_picker_search")
	var row := pk._results.get_child(0) as Control
	await _wobble_tap(row.get_global_rect().get_center())
	await _settle(0.1)
	var want := MapGeo.cell_of(MapGeo.lonlat_to_world(-32.5, 20.25))
	_ok(pk.view.cell().distance_to(want) <= 1.0 and pk._results.get_child_count() == 0, "a result moves the square there and closes the list (%s, %s)" % [pk.view.cell(), want])
	_ok(not FileAccess.file_exists(MapStore.dir().path_join("place.json")), "a search result keeps nothing until Use this area")
	MapNet.search_used = 0
	await _pop_all()


# ---- desktop ---------------------------------------------------------------------------

func _key(code: int, down := true) -> void:
	var k := InputEventKey.new()
	k.keycode = code
	k.physical_keycode = code
	k.pressed = down
	Input.parse_input_event(k)


func _press_key(code: int) -> void:
	_key(code, true)
	await process_frame
	_key(code, false)
	await _settle(0.05)


func _desktop() -> void:
	await _settle(0.3)
	var pg = _map().new()
	await _push(pg)
	_ok(pg.desk != null and pg.get_parent() == main._content, "a computer: the map opens over the whole section, not the inspector")
	_ok(pg.first_showing(), "the first time, the map asks: your area or a made-up town")
	await _shot("desk_map_first")
	var mu: Button = pg.first_card().find_child("MadeUp", true, false)
	_ev_button(mu.get_global_rect().get_center(), true)
	await process_frame
	_ev_button(mu.get_global_rect().get_center(), false)
	await _settle(0.2)
	_ok(not pg.first_showing() and pg.view.pos.size() == g.businesses().size(), "a click on Use a made-up town shows every pin")
	await _audit(pg, "desktop")
	# Wheel: zoom at the pointer (the point under it stays put).
	var v: Control = pg.view
	var at: Vector2 = v.global_position + v.size * Vector2(0.3, 0.4)
	var q0: Vector2 = pg.view.to_cell(at - v.global_position)
	var z0: float = pg.view.zoom
	_ev_move(at, Vector2.ZERO, false)
	for i in 3:
		_ev_button(at, true, MOUSE_BUTTON_WHEEL_UP)
		_ev_button(at, false, MOUSE_BUTTON_WHEEL_UP)
		await process_frame
	await _settle(0.05)
	var q1: Vector2 = pg.view.to_cell(at - v.global_position)
	_ok(pg.view.zoom > z0 * 1.25 and q0.distance_to(q1) < 0.002, "the wheel zooms at the pointer (%.2f to %.2f)" % [z0, pg.view.zoom])
	# Drag pans.
	var p0: Vector2 = pg.view.pan
	await _drag(v.global_position + v.size * 0.5, Vector2(-60, 30))
	_ok(pg.view.pan.distance_to(p0) > 40.0 and not pg.card_open(), "a drag pans and opens nothing")
	# Keys: Home, +, -, the arrows, F.
	await _press_key(KEY_HOME)
	_ok(pg.view.at_home(), "Home re-centres")
	var z2: float = pg.view.zoom
	await _press_key(KEY_EQUAL)
	_ok(pg.view.zoom > z2, "+ zooms in")
	await _press_key(KEY_MINUS)
	_ok(absf(pg.view.zoom - z2) < 0.01, "- zooms out")
	var p2: Vector2 = pg.view.pan
	_key(KEY_LEFT, true)
	await create_timer(0.25).timeout
	_key(KEY_LEFT, false)
	await _settle(0.05)
	_ok(pg.view.pan.x > p2.x + 20.0, "the left arrow pans the map")
	await _press_key(KEY_HOME)
	var f0: String = pg.filter
	await _press_key(KEY_F)
	_ok(pg.filter != f0, "F steps the filter (%s to %s)" % [f0, pg.filter])
	while pg.filter != "all":
		await _press_key(KEY_F)
	# Hover: the name and price, and a hand.
	var id: String = _on_screen_pin(pg, "buyable")
	await _settle(0.05)
	var pp: Vector2 = _global(pg, pg.view.pin_screen(id))
	_ev_move(pp, Vector2(1, 0), false)
	await _settle(0.05)
	_ok(pg.view._hover == id and pg.view.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND, "hovering a pin shows its name and price, with a hand")
	await _shot("desk_map_hover")
	# A click opens the card in the side panel; the map is never covered.
	_ev_button(pp, true)
	await process_frame
	_ev_button(pp, false)
	await _settle(0.1)
	_ok(pg.picked == id and pg.desk._card.visible, "a click on a pin shows its card in the side panel")
	_ok(not pg.view.get_global_rect().intersects(pg.desk._card.get_global_rect()), "the card never covers the map")
	await _audit(pg, "desktop card open")
	await _shot("desk_map_card")
	var cash0: float = g.cash
	var b: Button = pg.buy_button()
	_ev_button(b.get_global_rect().get_center(), true)
	await process_frame
	_ev_button(b.get_global_rect().get_center(), false)
	await _settle(0.2)
	_ok(g.owns(id) and is_equal_approx(cash0 - g.cash, float(Data.business(id)["cost"])), "Buy in the panel opens the company at the price shown")
	await _press_key(KEY_ESCAPE)
	_ok(not pg.card_open() and main._stack.back() == pg, "Esc closes the card and stays on the map")
	# The picker on a computer: it fits, and Esc goes back to the map.
	main.set("_last_push_ms", -100000)
	pg.choose_area()
	await _settle(0.8)
	var pk = main._stack.back()
	_ok(pk is MapPicker and pk.get_parent() == main._content, "a computer: Choose my area opens the picker over the section")
	await _audit(pk, "desktop picker")
	await _shot("desk_map_picker")
	await _press_key(KEY_ESCAPE)
	await _settle(0.5)
	_ok(main._stack.back() == pg, "Esc leaves the picker for the map")
	# The smallest window a computer lays out: the header still holds the chips.
	for sz in [Vector2i(1440, 900), Vector2i(1024, 640)]:
		root.size = sz
		await _settle(0.4)
		await _audit(pg, "desktop %dx%d" % [sz.x, sz.y])
		var hr: Rect2 = pg.header.get_global_rect()
		var inside := true
		for c in pg.desk.chips.values():
			if not hr.grow(1.0).encloses((c as Control).get_global_rect()):
				inside = false
		_ok(inside, "desktop %dx%d: the four chips sit in the header" % [sz.x, sz.y])
	await _shot("desk_map_small")
	await _press_key(KEY_ESCAPE)
	_ok(main._stack.is_empty() or main._stack.back() != pg, "a second Esc leaves the map")
	await _pop_all()
