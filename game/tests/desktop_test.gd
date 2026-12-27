extends SceneTree
## Desktop test: the Windows build's layout (Kit.desktop on), at every size in
## the "desktop" group of tests/devices.json (window pixels; "scale" is the UI
## scale the game picks for that screen, so 2560x1440 at 1.35 lays out as
## 1896x1067 units and 3840x2160 at 2 as 1920x1080).
##   godot --headless --path game -s res://tests/desktop_test.gd -- --desktop [--only=desk-1440,desk-1920]
##
## At every desktop size, in a rich late game:
##   - every section opens from the sidebar; the phone tab bar, rail and the
##     floating back pill are gone; the status bar is there, on screen,
##   - nothing (text, buttons, scroll views) sits off the page area or the
##     window, no text is cut off, nothing clickable is under 28 units,
##   - pop-ups are centred cards, never attached to the bottom.
## Once (1440x900): every button and row in every section and the sidebar has
## a hover state (its paint changes when the mouse enters).
## Once (1920x1080): Esc goes back and closes a pop-up; number keys switch
## sections; the mouse wheel scrolls lists; a resize to the smallest window
## and back keeps the open page and its scroll; and "not a mobile port": the
## bulk of the page spans at least 60% of the window's width, so no single
## narrow column holds the whole page.
## Every size also opens each of Profile's views (Achievements, Rivals ...).
## Once more: Space taps the tower once per press (never a held key or the
## button last clicked); tooltip numbers are the numbers paid (Level up, the
## status bar); the click that wakes the PC from away presses nothing; the
## status bar's Achievements and Rebirth open Profile's views; Bank opens
## full width; the context menu and Enter's default button work; a page
## shrinks with the window (no margins left from a wider one).
## Review 2: the automatic UI scale follows the screen's size (2560x1440 is
## 1.35); UI.dur's one style; Game's waits use it; empty progress tracks are
## 3:1; What's new and the guide keep phone words off a computer; a scan of
## every page for old duration shapes and plural slips (DUR_STRICT); and at
## 1366 with the inspector open nothing past either right edge (EDGE_1366_STRICT).
## 1.4: the sidebar's groups, order, keys 1 to 9, its fit at 1366x768 and its
## icon strip; switches drawn anti-aliased at 100%, 125% and 200%; the size
## sliders (preview, apply on release, Reset) and Graphics (kept off the
## save, Kit.fx_level(), the FPS counter); cash first on the status bar;
## no orphan nodes after 50 section switches; Quit saves before it quits.
## The test proves each detector first on planted problems (these always fail
## the suite). With DESK_STRICT true (the shell is done) the checks on the
## game's own desktop layout fail the suite too; false makes them warn.

const DESK_STRICT := true
## Review 1's content rule (every section starts at the same left edge and
## stops at Kit.DESK_CONTENT_MAX) and the 14 px text floor. They warn until
## every page has dropped its own centring and small sizes; then turn on.
const ONE_EDGE_STRICT := true
const TEXT_FLOOR_STRICT := true
## Review 2 (warn until the page fixers land): old duration shapes and plural
## slips on any page (_dur_scan), and at 1366 with the inspector open nothing
## past the inspector's or the window's right edge (_edge_1366).
const DUR_STRICT := true
const EDGE_1366_STRICT := true
## 1.4: Rebirth became a section; its map lays itself out (rebirth_page.gd,
## not the shell's file) and keeps no gutter yet. Turn off once it does.
const EDGE_REBIRTH_PENDING := true
const EDGE_GAP := 12.0         # the least room a section page keeps before the inspector
const TEXT_MIN := 14
const MIN_CLICK := 28.0        # desktop: a mouse, not a thumb (phones keep 48)
const MIN_WINDOW := Vector2(1024, 640)
const PORT_SPAN := 0.60        # the bulk of the page spans at least this share of the window width
const PORT_TRIM := 0.10        # the bulk: without the outermost 10% of edges on each side
const HOVER_CAP := 30          # buttons hovered per screen (time)

# ---- the shell's names (the desktop shell in main.gd; see docs/TESTING.md) ----
# The test finds the shell's parts by these names. Main exposes the property,
# or the node carries the name; the first match wins.
const SIDEBAR_PROPS := ["sidebar", "_sidebar"]
const SIDEBAR_NAMES := ["Sidebar", "DesktopSidebar"]
const SIDEBAR_BUTTONS := ["buttons", "_buttons", "_btns", "items", "_items"]   # its section buttons: an Array in order, or a Dictionary index -> button
const STATUS_PROPS := ["topbar", "status_bar", "_status_bar", "status", "_status"]
const STATUS_NAMES := ["TopBar", "StatusBar", "DesktopStatusBar", "DesktopStatus"]
const HOVER_PROPS := ["hover", "hovered", "_hover", "_hovered", "lit", "hot", "tint", "fill"]

var fails := 0
var warns := 0
var main
var g
var kit
var devices: Array = []
var only: Array = []
var checked := 0
var ran := 0
var hovered_total := 0
var hover_unknown := 0     # covered, or animating by themselves: not judged


func _initialize() -> void:
	create_timer(700.0).timeout.connect(func():
		print("FAIL  timed out")
		print("Failures: ", fails + 1)
		quit(1))
	_run.call_deferred()


func _ok(c: bool, what: String) -> void:
	print(("PASS  " if c else "FAIL  ") + what)
	if not c:
		fails += 1


func _soft(c: bool, what: String) -> void:
	## A check on the desktop layout: fails only once DESK_STRICT is on.
	if c:
		print("PASS  " + what)
	elif DESK_STRICT:
		_ok(false, what)
	else:
		warns += 1
		print("WARN  " + what)


func _rule(strict: bool, c: bool, what: String) -> void:
	## A review-1 rule: fails when `strict`, else warns.
	if c:
		print("PASS  " + what)
	elif strict:
		_ok(false, what)
	else:
		warns += 1
		print("WARN  " + what)


func _settle(t := 0.02) -> void:
	for i in 4:
		await process_frame
	await create_timer(t).timeout
	await process_frame


func _view() -> Vector2:
	return root.get_visible_rect().size


func _set_size(d: Dictionary) -> void:
	## A w x h pixel window at the given UI scale: the desktop
	## shell's Kit.ui_scale (px per unit) when it has one, and the phone
	## layout's px-per-dp override as well.
	var k := float(d.get("scale", 1.0))
	if kit.get("ui_scale") != null:
		kit.set("ui_scale", k)
	kit.set_dp_scale(k / float(kit.UNIT_DP))
	root.size = Vector2i(int(d["w"]), int(d["h"]))
	await _settle(0.05)


# ---- real input ---------------------------------------------------------------
func _mouse_move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	root.push_input(e, true)


func _mouse_button(p: Vector2, idx: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = idx
	e.pressed = down
	e.position = p
	e.global_position = p
	if down and idx == MOUSE_BUTTON_LEFT:
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(e, true)


func _sheet_panel_size() -> Vector2:
	var st: Array = kit._stack
	if st.is_empty() or not is_instance_valid(st.back().get("panel")):
		return Vector2.ZERO
	return (st.back()["panel"] as Control).size


func _bank_dialogs(bank) -> void:
	## Owner: "the Deposit window is sometimes really big and sometimes
	## normal". A frame that started before the new card was laid out (a click
	## on a fast PC, in a frame with no physics step: simulated here by a
	## process_frame with no layout pass before it) measured wrapped labels at
	## width 0 and the card filled the window. Deposit opens the same size
	## every time: in a row, after other dialogs, with the inspector open.
	var sizes: Array = []
	var want := Vector2(kit.sheet_width(true), 0.0)
	for step in ["in", "in", "in", "out", "term", "in", "loan", "in", "insp", "in", "in"]:
		match step:
			"in":
				bank._on_move("bank_in")
				process_frame.emit()   # a frame before the layout pass
			"out":
				bank._on_move("bank_out")
			"term":
				bank._open_term_sheet(1, float(Data.TERMS[0][1]))
			"loan":
				TradeSheet.open("loan", "", "loan")
			"insp":
				main.set("_last_push_ms", -100000)
				(bank as Page).push_page.emit(BusinessDetail.new("shop"))
				await _settle(0.5)
				continue
		await _settle(0.5)
		var sz := _sheet_panel_size()
		if step == "in":
			sizes.append(sz)
		while kit.close_top():
			await _settle(0.3)
	var same := not sizes.is_empty()
	for sz in sizes:
		same = same and (sz as Vector2).is_equal_approx(sizes[0])
	var first: Vector2 = sizes[0] if not sizes.is_empty() else Vector2.ZERO
	_ok(same and absf(first.x - want.x) < 1.0 and first.y < _view().y * 0.6, "Deposit opens the same normal size every time (%s; %s)" % [first, ", ".join(sizes.map(func(v): return "%dx%d" % [int(v.x), int(v.y)]))])
	await _close_all()
	# Auto deposit: the switch in the Savings panel turns the saved field on and off.
	var sw = bank.find_child("AutoDepositSwitch", true, false)
	_ok(sw is Switch and (sw as Control).is_visible_in_tree(), "Bank: the auto deposit switch is in the Savings panel")
	if sw is Switch:
		var was: bool = g.auto_deposit
		(sw as Switch).pressed.emit()
		await _settle(0.1)
		_ok(g.auto_deposit == (not was) and bool(JSON.parse_string(JSON.stringify(g.to_dict()))["auto_deposit"]) == (not was), "Bank: the switch sets the saved auto deposit field")
		bank.refresh()
		_ok(bank._auto_l.text == BankPage.auto_text(g.auto_deposit_status()), "Bank: the line by the switch reads the game's own status (%s)" % bank._auto_l.text)
		var tb = main.get("topbar")
		if tb != null and g.auto_deposit:
			var sv0: float = g.savings()
			g.withdraw(g.savings())
			g.flush_changes()
			tb.refresh()
			var ic = tb.cash_bank
			_ok(g.banking() == ic.visible and (not ic.visible or (ic.tooltip_text == "Earnings go to the bank" and ic.get_global_rect().position.x >= tb.cash.cap.get_global_rect().position.x)), "Bank: the status bar's cash shows the bank icon while earnings go to the bank, with its tooltip (%s)" % ic.visible)
			g.deposit(minf(sv0, g.cash))
		(sw as Switch).pressed.emit()
		await _settle(0.1)
		_ok(g.auto_deposit == was, "Bank: switched back")
	await _close_all()


func _click(p: Vector2) -> void:
	_mouse_move(p)
	await process_frame
	_mouse_button(p, MOUSE_BUTTON_LEFT, true)
	await process_frame
	_mouse_button(p, MOUSE_BUTTON_LEFT, false)
	await _settle(0.12)


func _wheel(p: Vector2, down := true, times := 3) -> void:
	_mouse_move(p)
	await process_frame
	var idx := MOUSE_BUTTON_WHEEL_DOWN if down else MOUSE_BUTTON_WHEEL_UP
	for i in times:
		_mouse_button(p, idx, true)
		_mouse_button(p, idx, false)
		await process_frame
	await _settle(0.1)


func _key(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		if k >= KEY_0 and k <= KEY_9:
			e.unicode = int(k)
		root.push_input(e, true)
		await process_frame
	await _settle(0.15)


# ---- the shell, found by name (never a script error if it isn't there) ---------
func _find(props: Array, names: Array) -> Control:
	for p in props:
		var v = main.get(p)
		if v is Control and is_instance_valid(v):
			return v
	for n in names:
		var c: Node = main.find_child(n, true, false)
		if c is Control:
			return c
	return null


func _sidebar() -> Control:
	return _find(SIDEBAR_PROPS, SIDEBAR_NAMES)


func _status_bar() -> Control:
	return _find(STATUS_PROPS, STATUS_NAMES)


func _sidebar_buttons(sb: Control) -> Array:
	if sb == null:
		return []
	for p in SIDEBAR_BUTTONS:
		var v = sb.get(p)
		if v is Dictionary and not (v as Dictionary).is_empty():
			var keys: Array = (v as Dictionary).keys()
			keys.sort()
			v = keys.map(func(k): return (v as Dictionary)[k])
		if v is Array and not (v as Array).is_empty():
			var out: Array = []
			for b in v:
				if b is BaseButton and is_instance_valid(b) and (b as Control).is_visible_in_tree():
					out.append(b)
			if not out.is_empty():
				return out
	var all: Array = []
	for b in sb.find_children("*", "BaseButton", true, false):
		if (b as Control).is_visible_in_tree() and not (b as BaseButton).disabled:
			all.append(b)
	return all


func _content() -> Control:
	var c = main.get("_content")
	return c if c is Control and is_instance_valid(c) else null


func _page_area() -> Rect2:
	## The page area, with the detail pane beside it when that is open.
	var c := _content()
	if c == null:
		return Rect2(Vector2.ZERO, _view())
	var r := c.get_global_rect()
	var pane = main.get("_pane")
	if pane is Control and (pane as Control).is_visible_in_tree():
		r = r.merge((pane as Control).get_global_rect())
	return r


func _stack_size() -> int:
	var st = main.get("_stack")
	return (st as Array).size() if st is Array else 0


func _current() -> int:
	var c = main.get("_current")
	return int(c) if c != null else -1


func _roots() -> Array:
	## What is on screen now: the top pop-up, or every page showing in the page area.
	var st = kit.get("_stack")
	if st is Array and not (st as Array).is_empty():
		return [(st as Array).back()["root"]]
	var out: Array = []
	var c := _content()
	var holders: Array = [c] if c != null else []
	var pane = main.get("_pane")
	if pane is Control and (pane as Control).visible:
		holders.append(pane)
	for h in holders:
		for ch in (h as Node).get_children():
			if ch is Control and (ch as Control).visible and (ch as Control).modulate.a > 0.5 and (ch as Control).size.x > 2.0:
				out.append(ch)
	return out


func _sig() -> String:
	## Which section and page are showing (to tell sections apart).
	var ids: Array = []
	for r in _roots():
		ids.append(str((r as Object).get_instance_id()))
	return "%d|%d|%s" % [_current(), _stack_size(), ",".join(ids)]


# ---- the audit (as devices_test, with the desktop click size) -------------------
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


func _in_scroll(n: Node) -> bool:
	var p := n.get_parent()
	while p != null:
		if p is ScrollContainer:
			return true
		p = p.get_parent()
	return false


static func _name(c: Control) -> String:
	if c is Label:
		return (c as Label).text.left(30)
	if c is Button and (c as Button).text != "":
		return (c as Button).text.left(30)
	for k in c.find_children("*", "Label", true, false):
		if (k as Label).text != "":
			return "%s '%s'" % [c.get_class(), (k as Label).text.left(24)]
	return "%s %s" % [c.get_class(), c.name]


func _audit_nodes(where: String, roots: Array, area: Rect2) -> Array:
	var out: Array = []
	for rc in roots:
		if not is_instance_valid(rc):
			continue
		var list: Array = [rc]
		list.append_array((rc as Node).find_children("*", "Control", true, false))
		for n in list:
			var c := n as Control
			if not (c is BaseButton or c is Label or c is ScrollContainer):
				continue
			if not c.is_visible_in_tree() or c.size.x < 2.0 or c.size.y < 2.0:
				continue
			if c is Label and (c as Label).text.strip_edges() == "":
				continue
			var r := _visible_part(c)
			if r.size.x < 1.0:
				continue
			checked += 1
			if r.position.x < area.position.x - 1.0 or r.end.x > area.end.x + 1.0:
				out.append("%s: off the area '%s' (x %d to %d, area %d to %d)" % [where, _name(c), int(r.position.x), int(r.end.x), int(area.position.x), int(area.end.x)])
				continue
			if c is BaseButton and not _in_scroll(c) and (r.position.y < area.position.y - 1.0 or r.end.y > area.end.y + 1.0):
				out.append("%s: button off screen, no scroll to reach it '%s'" % [where, _name(c)])
				continue
			if c is BaseButton and c.mouse_filter != Control.MOUSE_FILTER_IGNORE:
				var full := c.get_global_rect()
				if minf(full.size.x, full.size.y) < MIN_CLICK - 0.5:
					out.append("%s: click target %dx%d '%s'" % [where, int(full.size.x), int(full.size.y), _name(c)])
			if c is Label:
				var l := c as Label
				if l.autowrap_mode != TextServer.AUTOWRAP_OFF or l.modulate.a < 0.05:
					continue
				var f: Font = l.get_theme_font("font")
				var w := f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
				if w > l.size.x + 1.5 and (l.clip_text or l.text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING):
					out.append("%s: cut off '%s'" % [where, l.text.left(30)])
	return out


func _audit(where: String) -> Array:
	await _settle()
	var sheet_open: bool = kit.has_open()
	var area := Rect2(Vector2.ZERO, _view()) if sheet_open else _page_area()
	return _audit_nodes(where, _roots(), area)


# ---- pure judges (self-checked below) --------------------------------------------
static func _dialog_problems(r: Rect2, v: Vector2) -> Array:
	## A pop-up card on a computer: centred both ways, never a bottom sheet.
	var out: Array = []
	if absf(r.get_center().x - v.x * 0.5) > 12.0:
		out.append("not centred across (centre x %d of %d)" % [int(r.get_center().x), int(v.x)])
	if r.end.y >= v.y - 8.0:
		out.append("attached to the bottom (ends at %d of %d)" % [int(r.end.y), int(v.y)])
	elif r.size.y < v.y - 48.0 and absf(r.get_center().y - v.y * 0.5) > maxf(24.0, v.y * 0.08):
		out.append("not centred up and down (centre y %d of %d)" % [int(r.get_center().y), int(v.y)])
	return out


static func _port_problems(rects: Array, v: Vector2) -> Array:
	## "Not a mobile port": the bulk of the page (its text, buttons and drawn
	## art from the PORT_TRIM-th to the (1 - PORT_TRIM)-th left and right
	## edges, so one wide line can't stretch it) spans at least PORT_SPAN of
	## the window width. One phone column in the middle never does; two real
	## columns do, even when one is much longer than the other.
	if rects.is_empty():
		return ["nothing on the page to measure"]
	var starts: Array = []
	var ends: Array = []
	for r in rects:
		starts.append((r as Rect2).position.x)
		ends.append((r as Rect2).end.x)
	starts.sort()
	ends.sort()
	var n := rects.size()
	var lo: float = starts[floori(PORT_TRIM * float(n - 1))]
	var hi: float = ends[ceili((1.0 - PORT_TRIM) * float(n - 1))]
	var span := (hi - lo) / v.x
	if span < PORT_SPAN:
		return ["the page's bulk spans %d%% of the window width, x %d to %d (at least %d%%)" % [roundi(span * 100.0), int(lo), int(hi), roundi(PORT_SPAN * 100.0)]]
	return []


var _draw_cache := {}


func _draws(c: Control) -> bool:
	## Custom-drawn art (the tower, charts, the rebirth tree): a script with _draw.
	var sc: Script = c.get_script()
	if sc == null:
		return false
	if not _draw_cache.has(sc):
		var yes := false
		for m in sc.get_script_method_list():
			if String(m["name"]) == "_draw":
				yes = true
				break
		_draw_cache[sc] = yes
	return _draw_cache[sc]


func _page_rects() -> Array:
	## Text and buttons of the page (not the sidebar or status bar) on screen now.
	var out: Array = []
	var v := Rect2(Vector2.ZERO, _view())
	for rc in _roots():
		for n in (rc as Node).find_children("*", "Control", true, false):
			var c := n as Control
			if not (c is BaseButton or (c is Label and (c as Label).text.strip_edges() != "") or c is TextureRect or c is Range or _draws(c)):
				continue
			if not c.is_visible_in_tree() or c.size.x < 2.0 or c.size.y < 2.0:
				continue
			var r := _visible_part(c).intersection(v)
			if r.size.x >= 1.0 and r.size.y >= 1.0:
				out.append(r)
	return out


# ---- hover ---------------------------------------------------------------------
static func _box_sig(sb: StyleBox) -> String:
	if sb == null or sb is StyleBoxEmpty:
		return "empty"
	if sb is StyleBoxFlat:
		var f := sb as StyleBoxFlat
		if not f.draw_center and f.border_width_left + f.border_width_top + f.border_width_right + f.border_width_bottom == 0 and f.shadow_size == 0:
			return "empty"
		return "flat %s %s %s %d %d %d" % [f.bg_color if f.draw_center else Color(0, 0, 0, 0), f.border_color, f.shadow_color, f.border_width_left, f.border_width_top, f.shadow_size]
	if sb is StyleBoxTexture:
		return "tex %s %s" % [(sb as StyleBoxTexture).texture, (sb as StyleBoxTexture).modulate_color]
	if sb is StyleBoxLine:
		return "line %s %s" % [(sb as StyleBoxLine).color, (sb as StyleBoxLine).thickness]
	return "box %d" % sb.get_instance_id()


static func _native_hover(b: BaseButton) -> bool:
	## Godot paints this button differently while hovered (its own styles).
	if not b is Button:
		return false
	var bt := b as Button
	if not bt.flat and _box_sig(bt.get_theme_stylebox("hover")) != _box_sig(bt.get_theme_stylebox("normal")):
		return true
	if bt.text != "" and bt.get_theme_color("font_hover_color") != bt.get_theme_color("font_color"):
		return true
	if bt.icon != null and bt.get_theme_color("icon_hover_color") != bt.get_theme_color("icon_normal_color"):
		return true
	return false


static func _fingerprint(b: Control) -> String:
	## How the button and what it holds are painted (not their text).
	var parts: PackedStringArray = []
	var list: Array = [b]
	list.append_array(b.find_children("*", "CanvasItem", true, false))
	for i in mini(list.size(), 60):
		var n: CanvasItem = list[i]
		parts.append("%s %s %s %d" % [n.visible, n.modulate, n.self_modulate, n.get_child_count()])
		if n is Control:
			parts.append(str((n as Control).scale))
		if n is ColorRect:
			parts.append(str((n as ColorRect).color))
		elif n is Label:
			parts.append(str((n as Label).get_theme_color("font_color")))
		elif n is Panel or n is PanelContainer:
			parts.append(_box_sig((n as Control).get_theme_stylebox("panel")))
		if n is Button and not (n as Button).flat:
			parts.append(_box_sig((n as Button).get_theme_stylebox("normal")))
		for p in HOVER_PROPS:
			var v = n.get(p)
			if v != null and (v is bool or v is float or v is int or v is Color):
				parts.append("%s=%s" % [p, v])
	return "|".join(parts)


func _has_hover(b: BaseButton) -> int:
	## 1: the paint changes when the mouse moves onto it; 0: it doesn't;
	## -1: can't tell (it animates by itself, or something on top takes the mouse).
	_mouse_move(Vector2(-50, -50))
	await process_frame
	var before := _fingerprint(b)
	await create_timer(0.04).timeout
	if _fingerprint(b) != before:
		return -1
	_mouse_move(b.get_global_rect().get_center())
	await process_frame
	await process_frame
	if not b.is_hovered():
		return -1
	await create_timer(0.05).timeout
	var lit := _fingerprint(b) != before or _native_hover(b)
	_mouse_move(Vector2(-50, -50))
	await create_timer(0.03).timeout
	return 1 if lit else 0


func _hover_sweep(where: String, roots: Array) -> Array:
	## Buttons on screen without a hover state (names).
	var bad: Array = []
	var n := 0
	var v := Rect2(Vector2.ZERO, _view())
	for rc in roots:
		if not is_instance_valid(rc):
			continue
		var list: Array = []
		if rc is BaseButton:
			list.append(rc)
		list.append_array((rc as Node).find_children("*", "BaseButton", true, false))
		for b in list:
			if n >= HOVER_CAP:
				break
			var bb := b as BaseButton
			if not is_instance_valid(bb) or not bb.is_visible_in_tree() or bb.disabled or bb.mouse_filter == Control.MOUSE_FILTER_IGNORE:
				continue
			var vis := _visible_part(bb).intersection(v)
			if vis.size.x < 8.0 or vis.size.y < 8.0 or not vis.has_point(bb.get_global_rect().get_center()):
				continue
			var h: int = await _has_hover(bb)
			if h < 0:
				hover_unknown += 1
				continue
			n += 1
			if h == 0:
				bad.append(_name(bb))
	hovered_total += n
	if n == 0:
		print("NOTE  %s: no buttons to hover" % where)
	return bad


# ---- dialogs ---------------------------------------------------------------------
func _top_card() -> Control:
	var st = kit.get("_stack")
	if not (st is Array) or (st as Array).is_empty():
		return null
	var it: Dictionary = (st as Array).back()
	for k in ["panel", "card"]:
		if it.get(k) is Control and is_instance_valid(it.get(k)):
			return it.get(k)
	var best: Control = null
	var v := _view()
	var rt = it.get("root")
	if not rt is Control:
		return null
	for ch in (rt as Control).get_children():
		if ch is Control and (ch as Control).visible:   # not the full-screen dim behind it
			var s := (ch as Control).size
			if s.x < v.x - 1.0 or s.y < v.y - 1.0:
				if best == null or s.x * s.y > best.size.x * best.size.y:
					best = ch
	return best


func _check_dialog(where: String) -> void:
	await _settle(0.3)
	var card := _top_card()
	if card == null:
		_soft(false, "%s: a pop-up card is open" % where)
		return
	var p := _dialog_problems(card.get_global_rect(), _view())
	_soft(p.is_empty(), "%s: the pop-up is a centred card %s" % [where, ", ".join(p)])


# ---- one size ----------------------------------------------------------------------
func _close_all() -> void:
	while kit.close_top():
		await _settle(0.05)
	while _stack_size() > 0:
		main.pop()
		await _settle(0.02)
	await _settle(0.04)


func _profile(open: bool) -> Control:
	## Profile's page (section 4), shown when asked.
	if open:
		main.show_page(4)
		await _settle(0.1)
	var p = main.page(4)
	return p if p is Control and (p as Control).has_method("open_view") else null


func _profile_views(where: String) -> Array:
	## Each view Profile hosts on a computer, audited like a section.
	var probs: Array = []
	await _close_all()
	var prof: Control = await _profile(true)
	if prof == null:
		_soft(false, "%s: Profile hosts its views (open_view)" % where)
		return probs
	for it in ProfilePage.VIEWS:
		prof.call("open_view", String(it[0]))
		await _settle(0.1)
		probs.append_array(await _audit("%s profile %s" % [where, String(it[0])]))
	prof.call("open_view", "overview")
	await _settle(0.05)
	return probs


func _push(p: Control) -> void:
	main.set("_last_push_ms", -100000)   # pushes in a test come faster than a hand
	main.push(p)
	await _settle(0.05)


func _shell_checks(where: String) -> Array:
	var probs: Array = []
	var win := Rect2(Vector2.ZERO, _view())
	var sb := _sidebar()
	_soft(sb != null and sb.is_visible_in_tree(), "%s: a sidebar (%s or a node named %s)" % [where, "/".join(SIDEBAR_PROPS), "/".join(SIDEBAR_NAMES)])
	var st := _status_bar()
	var st_ok := st != null and st.is_visible_in_tree()
	if st_ok:
		var r := st.get_global_rect()
		st_ok = win.grow(1.0).encloses(r) and r.size.x >= win.size.x * 0.5 and (r.position.y <= 1.0 or r.end.y >= win.size.y - 1.0)
	_soft(st_ok, "%s: a status bar along the top or bottom edge (%s or a node named %s)" % [where, "/".join(STATUS_PROPS), "/".join(STATUS_NAMES)])
	var nav = main.get("_nav")
	var nav_on: bool = nav is Control and (nav as Control).is_visible_in_tree()
	_soft(not nav_on, "%s: no phone tab bar or rail" % where)
	var roots: Array = []
	if sb != null and sb.is_visible_in_tree():
		roots.append(sb)
	if st != null and st.is_visible_in_tree():
		roots.append(st)
	probs.append_array(_audit_nodes(where + " shell", roots, win))
	return probs


func _sections(where: String) -> Array:
	## Opens every section (from the sidebar when there is one) and audits it.
	var probs: Array = []
	var sb := _sidebar()
	var btns := _sidebar_buttons(sb)
	if btns.is_empty():
		for ti in NavBar.TABS.size():
			main.show_page(ti)
			probs.append_array(await _audit("%s tab %d" % [where, ti]))
		return probs
	var seen := {}
	var dead: Array = []
	for i in btns.size():
		var b: BaseButton = btns[i]
		if not is_instance_valid(b) or not b.is_visible_in_tree():
			continue
		await _close_all()
		var before := _sig()
		await _click(b.get_global_rect().get_center())
		var after := _sig()
		if after == before and i > 0:
			dead.append(_name(b))
		seen[_current()] = true
		probs.append_array(await _audit("%s section %d" % [where, i + 1]))
	var all_tabs := true
	for ti in _desk_sections():
		all_tabs = all_tabs and (seen.has(ti) or (ti == 6 and not g.casino_open()))
	_soft(dead.is_empty() and all_tabs, "%s: each of the %d sidebar items opens a section, every section among them %s" % [where, btns.size(), ", ".join(dead)])
	return probs


func _desk_sections() -> Array:
	## Every section in the sidebar's order (Invest's place is taken by
	## My PC and Property), then Settings.
	return DeskSidebar.order() + [7]


func _device(d: Dictionary) -> void:
	var where := "%s %dx%d@%s" % [d["name"], int(d["w"]), int(d["h"]), str(d.get("scale", 1))]
	var t0 := Time.get_ticks_msec()
	await _close_all()
	main.show_page(0)
	await _set_size(d)
	var v := _view()
	var want := Vector2(float(d["w"]), float(d["h"])) / float(d.get("scale", 1.0))
	_soft(absf(v.x - want.x) < 2.0 and absf(v.y - want.y) < 2.0, "%s: the window is %dx%d units (expected %dx%d)" % [where, int(v.x), int(v.y), int(want.x), int(want.y)])
	var probs: Array = []
	probs.append_array(_shell_checks(where))
	probs.append_array(await _sections(where))
	await _close_all()
	# 1.7: the PC's money apps as windows on My PC (Shares, Crypto, the Miner).
	for app in ["stocks", "wallet", "miner", "personalise"]:   # 1.8: and Personalise
		main.open_pc(app)
		await _settle(0.5)
		var pcp = main._pages[main.SEC_PC]
		probs.append_array(await _audit("%s app %s" % [where, app]))
		if pcp != null and pcp.shell != null:
			for w in pcp.shell.windows():
				pcp.shell.close_window(w)
	await _close_all()
	main.show_page(1)
	await _settle(0.05)
	var pill_seen := false
	for mk in [func(): return BusinessDetail.new("shop"), func(): return AssetDetail.new("coin", "SHIB"),
			func(): return load("res://scripts/settings_page.gd").new(),
			# 1.8: Saves as Settings opens it.
			func(): return load("res://scripts/saves_page.gd").new(),
			func(): return load("res://scripts/goals_page.gd").new(),
			func(): return load("res://scripts/casino_page.gd").new()]:
		var pg: Control = mk.call()
		var pname: String = main._screen_name(pg)   # before the push: a section page may take its place
		await _push(pg)
		probs.append_array(await _audit("%s %s" % [where, pname]))
		var bb = main.get("back_btn")
		if bb is Control and (bb as Control).is_visible_in_tree():
			pill_seen = true
		await _close_all()
	_soft(not pill_seen, "%s: no floating back pill on pushed pages" % where)
	probs.append_array(await _profile_views(where))
	TradeSheet.open("coin", "SHIB", "buy")
	probs.append_array(await _audit("%s trade sheet" % where))
	await _check_dialog("%s trade sheet" % where)
	await _close_all()
	kit.alert("Sell everything?", "A test question.", [{"text": "Sell", "style": "primary"}, {"text": "Keep", "style": "plain"}])
	await _check_dialog("%s alert" % where)
	await _close_all()
	for p in probs:
		print("  ", p)
	_soft(probs.is_empty(), "%s: nothing off screen, cut off or under %d units (%d problems, %.1f s)" % [where, int(MIN_CLICK), probs.size(), (Time.get_ticks_msec() - t0) / 1000.0])


# ---- once: hover, keys, wheel, resize, "not a mobile port" -----------------------------
func _dev(name: String) -> Dictionary:
	for d in devices:
		if d["name"] == name:
			return d
	return {}


func _hover_all() -> void:
	var d := _dev("desk-1440")
	await _close_all()
	await _set_size(d)
	var bad: Array = []
	var sb := _sidebar()
	if sb != null and sb.is_visible_in_tree():
		for x in await _hover_sweep("sidebar", [sb]):
			bad.append("sidebar '%s'" % x)
	for ti in _desk_sections():
		if ti == 6 and not g.casino_open():
			continue
		main.show_page(ti)
		await _settle(0.1)
		for x in await _hover_sweep("section %d" % ti, _roots()):
			bad.append("section %d '%s'" % [ti, x])
	main.show_page(1)
	await _push(BusinessDetail.new("shop"))
	for x in await _hover_sweep("company", _roots()):
		bad.append("company '%s'" % x)
	await _close_all()
	var prof: Control = await _profile(true)
	if prof != null:
		for it in ProfilePage.VIEWS:
			if String(it[0]) == "overview":
				continue   # tab 4 above
			prof.call("open_view", String(it[0]))
			await _settle(0.1)
			for x in await _hover_sweep("profile " + String(it[0]), _roots()):
				bad.append("profile %s '%s'" % [String(it[0]), x])
		prof.call("open_view", "overview")
	await _close_all()
	for x in bad.slice(0, 12):
		print("  no hover: ", x)
	_soft(bad.is_empty(), "1440x900: every button and row has a hover state (%d of %d without; %d not judged)" % [bad.size(), hovered_total, hover_unknown])


func _keys() -> void:
	await _close_all()
	await _set_size(_dev("desk-1920"))
	main.show_page(0)
	await _settle(0.1)
	# Esc: back from a pushed page.
	main.show_page(1)
	await _settle(0.1)
	await _push(BusinessDetail.new("shop"))
	var had := _stack_size()
	await _key(KEY_ESCAPE)
	_soft(had == 1 and _stack_size() == 0, "Esc goes back from a pushed page (%d pages open, then %d)" % [had, _stack_size()])
	# Esc: closes the pop-up only, then the page.
	await _push(BusinessDetail.new("shop"))
	TradeSheet.open("coin", "SHIB", "buy")
	await _settle(0.3)
	await _key(KEY_ESCAPE)
	_soft(not kit.has_open() and _stack_size() == 1, "Esc closes a pop-up and leaves the page under it open (pop-up %s, %d pages)" % [kit.has_open(), _stack_size()])
	await _close_all()
	# Number keys: 1 to 5 each show a different section; 1 is Earn.
	main.show_page(2)
	await _settle(0.2)
	var sigs: Array = []
	var cur: Array = []
	for k in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5]:
		await _key(k)
		await _settle(0.3)   # past the tab debounce
		sigs.append(_sig())
		cur.append(_current())
	var distinct := {}
	for s in sigs:
		distinct[s] = true
	_soft(distinct.size() == 5 and cur[0] == 0, "number keys 1 to 5 switch sections, 1 is Earn (sections %s)" % str(cur))
	# Number keys while a pop-up is open must not switch the page under it.
	main.show_page(1)
	await _settle(0.3)
	# The run plan's rule sits on Business while one changes companies (1.12.13).
	var tw_was: float = float(g.counters.get("run_twist", 0.0))
	g.counters["run_twist"] = 2.0
	main._pages[1].refresh()
	var pn: Label = main._pages[1].find_child("PlanNote", true, false)
	_ok(pn != null and pn.visible and pn.text == g.plan_note("biz") and pn.text != "", "Business says the run plan's rule (%s)" % (pn.text if pn != null else "none"))
	g.counters["run_twist"] = 0.0
	main._pages[1].refresh()
	_ok(pn != null and not pn.visible, "and nothing on a Calm run")
	g.counters["run_twist"] = tw_was
	TradeSheet.open("coin", "SHIB", "buy")
	await _settle(0.3)
	await _key(KEY_3)
	_soft(_current() == 1 and kit.has_open(), "a number key with a pop-up open changes nothing (section %d)" % _current())
	await _close_all()


func _wheel_check() -> void:
	await _close_all()
	await _set_size(_dev("desk-1024"))
	var sc: ScrollContainer = null
	for ti in [1, 2, 3, 4]:
		main.show_page(ti)
		await _settle(0.3)
		var s = main._pages[_current()].get("scroll")
		if s is ScrollContainer and (s as ScrollContainer).is_visible_in_tree():
			var bar := (s as ScrollContainer).get_v_scroll_bar()
			if bar.max_value - bar.page > 120.0:
				sc = s
				break
	_soft(sc != null, "at 1024x640 a section is long enough to scroll")
	if sc == null:
		return
	sc.scroll_vertical = 0
	await _settle(0.1)
	var r := sc.get_global_rect()
	await _wheel(r.position + r.size * Vector2(0.5, 0.4), true, 4)
	await _settle(0.3)
	var down := sc.scroll_vertical
	await _wheel(r.position + r.size * Vector2(0.5, 0.4), false, 4)
	await _settle(0.3)
	_soft(down > 20 and sc.scroll_vertical < down, "the mouse wheel scrolls a list down and back up (%d, then %d)" % [down, sc.scroll_vertical])


func _resize() -> void:
	## 1920x1080 to the smallest window and back: the same page stays open at
	## the same scroll. Uses the first long page that still scrolls at 1920.
	await _close_all()
	await _set_size(_dev("desk-1920"))
	main.show_page(4)
	await _settle(0.2)
	var pg: Control = null
	var sc: ScrollContainer = null
	# 1.4: Achievements, Stats, Goals and Settings are sections now; these still push.
	for mk in [func(): return BusinessDetail.new("shop"), func(): return AssetDetail.new("coin", "SHIB"),
			func(): return NewsPage.new(), func(): return StartBusinessPage.new(), func(): return MergersPage.new()]:
		var p: Control = (mk as Callable).call()
		await _push(p)
		await _settle(0.2)
		if not is_instance_valid(p):
			continue   # the desktop shows it as a section instead
		var s = p.get("scroll")
		if s is ScrollContainer:
			var bar := (s as ScrollContainer).get_v_scroll_bar()
			if bar.max_value - bar.page >= 150.0:
				pg = p
				sc = s
				break
		await _close_all()
	# Pages may fit a desktop window one day: then there is no scroll to keep.
	if sc == null:
		# 1.4: the calmer pages (a company's tabs) fit a 1920 window, so
		# there may be no long pushed page left to hold a scroll position.
		print("NOTE  no pushed page scrolls at 1920x1080, so the scroll-keep check has nothing to keep")
		await _close_all()
		return
	sc.scroll_vertical = 150
	await _settle()
	var at := float(sc.scroll_vertical)
	_soft(at > 100.0, "scrolled the page down (%d)" % int(at))
	for name in ["desk-1024", "desk-1920"]:
		var d := _dev(name)
		await _set_size(d)
		await _settle(0.2)
		var st = main.get("_stack")
		_soft(is_instance_valid(pg) and st is Array and not (st as Array).is_empty() and (st as Array).back() == pg, "after %s: the same page is open" % name)
	_soft(is_instance_valid(sc) and absf(sc.scroll_vertical - at) <= 80.0, "1920 to 1024 and back: scroll kept (%d vs %d)" % [sc.scroll_vertical if is_instance_valid(sc) else -1, int(at)])
	await _close_all()


func _horizon_band() -> void:
	## 1.6: the horizon band behind the section headers of Goals, Stats,
	## Settings and Profile (title 40, the sun rising with the game done),
	## none on a page hosted in Profile; and those pages end near the
	## window's foot at 1920 x 1080 instead of leaving half of it empty.
	## 1.13: 72 high, not 120, and only Profile (88) says the share in words,
	## once: the title, the line and the roofs keep clear of each other.
	await _close_all()
	await _set_size(_dev("desk-1920"))
	var missing: Array = []
	for i in [5, 13, 7, 4]:   # Goals, Stats, Settings, Profile
		main.set("_last_tab_ms", -100000)
		main.tab_request(i)
		await _settle(0.3)
		var p = main._pages[i]
		var band: HorizonBand = (p as Node).get_node_or_null("HorizonBand") as HorizonBand
		var title_ok: bool = p._title_label != null and p._title_label.get_theme_font_size("font_size") == HorizonBand.TITLE_SIZE
		var share := "%d%% of the game done" % int(floor(clampf(g.completion(), 0.0, 1.0) * 100.0))
		var said := 0
		for n in (p as Node).find_children("*", "Label", true, false):
			var t: String = (n as Label).text
			if (n as Label).is_visible_in_tree() and (t.contains("of the game done") or t == "Done this run"):
				said += 1
		if band == null or not band.is_visible_in_tree() or not title_ok or absf(band.done - clampf(g.completion(), 0.0, 1.0)) > 0.001 \
				or absf(band.size.y - (HorizonBand.H_LINE if i == 4 else HorizonBand.H)) > 0.5:
			missing.append(main._tab_name(i))
		elif said != (1 if i == 4 else 0) or (i == 4 and band.line.text != share):
			missing.append("%s says the game done %d times" % [main._tab_name(i), said])
		elif band.strip().end.y > band.size.y or (band.line != null and band.line.position.y + band.line.size.y * 0.8 > band.strip().end.y - Art.horizon_roof(band.strip()) + 0.5):
			missing.append("%s: the roofs run into the line" % main._tab_name(i))
	_ok(missing.is_empty(), "Goals, Stats, Settings and Profile have the horizon band and a 40 title; only Profile says the game done, once %s" % str(missing))
	_ok(HorizonBand.H <= 72.0 and HorizonBand.H_LINE <= 88.0, "the band stays short (%d, %d with the line)" % [int(HorizonBand.H), int(HorizonBand.H_LINE)])
	main._open_profile_view("rivals")
	await _settle(0.3)
	var rp = main.page(4).get("_hosted")
	_ok(rp is RivalsPage and (rp as Node).get_node_or_null("HorizonBand") == null, "a page hosted in Profile has no band of its own")
	var strip: Rect2 = (main._pages[5].get_node("HorizonBand") as HorizonBand).strip()   # Goals' own
	var s0 := Art.horizon_sun(strip, 600.0, 0.0, HorizonBand.SUN_R)
	var s1 := Art.horizon_sun(strip, 600.0, 1.0, HorizonBand.SUN_R)
	var roof := strip.end.y - Art.horizon_roof(strip)
	_ok(s0.y - HorizonBand.SUN_R < roof and s0.y > s1.y and s1.y + HorizonBand.SUN_R < roof,
		"the band's sun shows over the roofs at 0%% and rises clear of them by 100%% (%d, %d, roofs %d)" % [int(s0.y), int(s1.y), int(roof)])
	# The pages use the height: their content ends in the lower part of the window.
	var short: Array = []
	for it in [[5, null], [13, null], [7, 3], [4, "rivals"]]:
		await _close_all()
		main.set("_last_tab_ms", -100000)
		main.tab_request(int(it[0]))
		await _settle(0.3)
		var pg: Control = main._pages[int(it[0])]
		if it[1] is int:
			pg.call("show_tab", int(it[1]))
		elif it[1] is String:
			main._open_profile_view(String(it[1]))
		await _settle(0.4)
		var low := 0.0
		for n in pg.find_children("*", "PanelContainer", true, false):
			if (n as Control).is_visible_in_tree():
				low = maxf(low, (n as Control).get_global_rect().end.y)
		if low < _view().y * 0.8:
			short.append("%s ends at %d" % [main._tab_name(int(it[0])) if it[1] == null else str(it[1]), int(low)])
	(main._pages[7] as Control).call("show_tab", 0)
	main._open_profile_view("overview")
	_ok(short.is_empty(), "1920x1080: Goals, Stats, Settings > Game and Rivals end in the lower fifth, not halfway %s" % str(short))
	await _close_all()


func _not_a_port() -> void:
	await _close_all()
	# A typical game, not the rich one: owning every share and coin leaves
	# Invest's Market column empty, and the page is one column for that reason.
	var k := 0
	for st in Data.STOCKS:
		if k % 2 == 0:
			g.sell_asset("share", st[0], 1.0)
		k += 1
	k = 0
	for c in Data.COINS:
		if k % 2 == 0:
			g.sell_asset("coin", c[0], 1.0)
		k += 1
	g.recalc()
	await _set_size(_dev("desk-1920"))
	var v := _view()
	var bad: Array = []
	var secs := [0, 1, 3, 4, 8, 9, 10]
	for ti in secs:
		main.show_page(ti)
		await _settle(0.3)
		var p := _port_problems(_page_rects(), v)
		if not p.is_empty():
			bad.append("%s: %s" % [main._tab_name(ti), "; ".join(p)])
	for x in bad:
		print("  ", x)
	_soft(bad.is_empty(), "1920x1080 is not a mobile port: every section uses the width (%d of %d look like a phone column)" % [bad.size(), secs.size()])


func _small_text(roots: Array) -> Array:
	## Labels and buttons on screen with text under TEXT_MIN px.
	var out: Array = []
	var v := Rect2(Vector2.ZERO, _view())
	for rc in roots:
		for n in (rc as Node).find_children("*", "Control", true, false):
			var c := n as Control
			var t := ""
			if c is Label:
				t = (c as Label).text
			elif c is Button:
				t = (c as Button).text
			if t.strip_edges() == "" or not c.is_visible_in_tree():
				continue
			if not v.intersects(c.get_global_rect()):
				continue
			var fs := c.get_theme_font_size("font_size")
			if fs < TEXT_MIN:
				out.append("%s %d px '%s'" % [_name(c), fs, t.left(24)])
	return out


func _page_edges(where: String) -> Array:
	## Every section page's header and content start at the sidebar plus
	## Kit.DESK_GUTTER and its content is at most Kit.DESK_CONTENT_MAX wide.
	var bad: Array = []
	var small: Array = []
	var want: float = kit.nav_space() + kit.DESK_GUTTER
	for i in _desk_sections():
		if i == 6 and not g.casino_open():
			continue
		await _close_all()
		main.set("_last_tab_ms", -100000)
		main.tab_request(i)
		await _settle(0.3)
		var p = main._pages[main._current] if main._current < main._pages.size() else null
		if not (p is Control) or not (p as Control).is_visible_in_tree():
			continue
		var pg := p as Control
		var label := "%s section %d (%s)" % [where, i + 1, str(pg.get("title")) if pg.get("title") != null else String(pg.name)]
		if pg is RebirthPage and EDGE_REBIRTH_PENDING:
			print("NOTE  %s: the map runs edge to edge until rebirth_page.gd applies Kit.desk_sides() as a section" % label)
			continue
		if pg is Page:
			var pp := pg as Page
			var body_r := pp.body.get_global_rect()
			if not pp.body.is_visible_in_tree():
				# A page that lays itself out (Profile's list and view) hides
				# the scroll: measure its visible content instead.
				for ch in pp.get_children():
					if ch is Control and ch != pp.header and (ch as Control).is_visible_in_tree() and (ch as Control).size.y > 200.0:
						body_r = (ch as Control).get_global_rect()
						break
			var hx := pp._title_label.get_global_rect().position.x if pp._title_label != null else want
			if pp.header != null and pp._back_b != null and pp._back_b.visible:
				hx = pp.header.get_global_rect().position.x
			if absf(body_r.position.x - want) > 1.0 or absf(hx - want) > 1.0:
				bad.append("%s starts at %d (title %d), not %d" % [label, int(body_r.position.x), int(hx), int(want)])
			if body_r.size.x > kit.DESK_CONTENT_MAX + 1.0:
				bad.append("%s is %d wide (most %d)" % [label, int(body_r.size.x), int(kit.DESK_CONTENT_MAX)])
		var right := 0.0
		for n in pg.find_children("*", "Control", true, false):
			var c := n as Control
			if (c is BaseButton or (c is Label and (c as Label).text.strip_edges() != "")) and c.is_visible_in_tree():
				right = maxf(right, c.get_global_rect().end.x)
		if right > want + kit.DESK_CONTENT_MAX + 1.0:
			bad.append("%s reaches x %d (most %d)" % [label, int(right), int(want + kit.DESK_CONTENT_MAX)])
		for x in _small_text([pg]):
			small.append("%s: %s" % [label, x])
	return [bad, small]


func _one_edge() -> void:
	## Review 1: one left edge and one content width for every section, at
	## 1920 and 2560, and no text under 14 px on any section.
	var bad: Array = []
	var small: Array = []
	for dn in ["desk-1920", "desk-2560"]:
		var d := _dev(dn)
		if d.is_empty():
			continue
		await _set_size(d)
		var r: Array = await _page_edges(dn)
		bad.append_array(r[0])
		small.append_array(r[1])
	var sh: Array = _small_text([_sidebar(), _status_bar()].filter(func(x): return x != null))
	small.append_array(sh)
	for x in bad:
		print("  ", x)
	_rule(ONE_EDGE_STRICT, bad.is_empty(), "every section starts at the same left edge and is at most %d wide (%d off)" % [int(kit.DESK_CONTENT_MAX), bad.size()])
	for x in small.slice(0, 30):
		print("  ", x)
	_rule(TEXT_FLOOR_STRICT, small.is_empty(), "no text under %d px on the sections, the sidebar or the status bar (%d found)" % [TEXT_MIN, small.size()])
	_ok(sh.is_empty(), "the sidebar and status bar have no text under %d px" % TEXT_MIN)
	# With the inspector open the section page keeps its edge, and the
	# inspector page starts 16 in (Settings has no centring of its own).
	await _set_size(_dev("desk-1920"))
	await _close_all()
	main.tab_request(7)
	await _settle(0.2)
	var sp = main._pages[7] if main._pages.size() > 7 else null
	await _push(BusinessDetail.new("shop"))
	await _settle(0.3)
	var insp = main._stack[-1] if main.get("_stack") is Array and not (main._stack as Array).is_empty() else null
	if sp is Page and insp is Page and bool(kit.pane_open):
		var sx: float = (sp as Page).body.get_global_rect().position.x
		var ix: float = (insp as Page).body.get_global_rect().position.x - (insp as Control).get_global_rect().position.x
		_ok(absf(sx - want_edge()) <= 1.0, "with the inspector open a section keeps its left edge (%d, want %d)" % [int(sx), int(want_edge())])
		_ok(absf(ix - kit.DESK_GUTTER_INSPECTOR) <= 1.0, "an inspector page starts %d in (%d)" % [int(kit.DESK_GUTTER_INSPECTOR), int(ix)])
		# Beside the table the upgrade steps fold away while none can be bought.
		var fold_keep: Dictionary = (g.biz["shop"] as Dictionary).duplicate(true)
		for fold_stage in [1, Data.MAX_STAGE]:
			g.biz["shop"]["stage"] = fold_stage
			g.biz["shop"]["ups"] = 1
			insp.refresh()
			var up_ready: bool = bool(g.biz_up_next("shop")["ready"])
			# 1.13: the next step's name and one fact, always; the whole table behind its button.
			_ok(up_ready == (fold_stage > 1) and not insp._d_up_table.visible and insp._d_up_all.visible and insp._up_name.is_visible_in_tree() and insp._up_name.text == String(g.biz_up_next("shop")["name"]), "company panel at stage %d: the next step only (%s)" % [fold_stage, insp._up_name.text])
			insp._d_up_all.pressed.emit()
			_ok(insp._d_up_table.visible, "Show all steps opens them")
			insp._d_up_all.pressed.emit()
		g.biz["shop"] = fold_keep
		insp.refresh()
	else:
		_soft(false, "Settings with a company in the inspector beside it")
	await _close_all()
	await _set_size(_dev("desk-1440"))


func want_edge() -> float:
	return kit.nav_space() + kit.DESK_GUTTER


func _steady_bar() -> void:
	## The status bar's figures keep their place whatever the cash: Income
	## starts at the same x for pennies, thousands and quadrillions.
	var bar = main.get("topbar")
	if bar == null:
		_soft(false, "a status bar to check")
		return
	var keep: float = g.cash
	var xs: Array = []
	for c in [12.34, 256078.07, 4.56789e15]:
		g.cash = c
		bar.refresh()
		await _settle(0.05)
		xs.append(int(round((bar.get("income") as Control).get_global_rect().position.x)))
	g.cash = keep
	bar.refresh()
	_ok(xs[0] == xs[1] and xs[1] == xs[2], "the status bar holds still as cash grows (Income at x %s)" % str(xs))


func _update_chip() -> void:
	## A waiting update: a quiet chip on the status bar at the smallest
	## window, with the FPS counter on, inside the bar; a click restarts
	## (here through the updater's seams, so nothing really quits). Settings
	## > Update automatically flips the window.cfg setting.
	var bar = main.get("topbar")
	var up = root.get_node_or_null("Updater")
	if bar == null or up == null or not up.has_method("chip_text"):
		_soft(false, "an update chip to check")
		return
	await _close_all()
	await _set_size(_dev("desk-1024"))
	var w = kit.window
	var fps_was: bool = w != null and w.show_fps()
	if w != null:
		w.set_show_fps(true)
	var calls := [0, 0]
	var spawn_was: Callable = up.spawn_fn
	var quit_was: Callable = up.quit_fn
	up.spawn_fn = func(_p, _a) -> int:
		calls[0] += 1
		return 4321
	up.quit_fn = func(): calls[1] += 1
	var dir := ProjectSettings.globalize_path("user://chip_test")
	DirAccess.make_dir_recursive_absolute(dir)
	up.exe_path_override = dir.path_join("Sol.exe")
	var fa := FileAccess.open(dir.path_join("Sol.exe.new"), FileAccess.WRITE)
	fa.store_string("new")
	fa.close()
	up._want_sha = FileAccess.get_sha256(dir.path_join("Sol.exe.new")).to_lower()   # Restart checks the file again
	up.latest_version = "999.0.0"
	up._in_place = true
	up._handed_over = false
	up.saved_path = dir.path_join("Sol.exe.new")
	up._set_state(up.State.READY)
	bar.refresh()
	await _settle(0.2)
	var chip: Button = bar.get("upd")
	var br: Rect2 = (bar as Control).get_global_rect()
	var cr: Rect2 = chip.get_global_rect() if chip != null else Rect2()
	_ok(chip != null and chip.visible and chip.text == "Update ready · Restart" and br.encloses(cr) and cr.size.x > 40.0,
		"at 1024x640 with FPS on, the status bar shows \"%s\" inside it (%s in %s)" % [chip.text if chip else "", str(cr), str(br)])
	var nx: Control = bar.get("_next")
	_ok(nx == null or not nx.visible or not nx.get_global_rect().intersects(cr), "the update chip never covers the next step")
	_ok(chip != null and chip.tooltip_text.contains("restart") and not chip.tooltip_text.contains("close Sol"), "the chip's tooltip says a click restarts into it (never on close)")
	if chip != null:
		await _click(cr.get_center())
	_ok(calls[0] == 1 and calls[1] == 1 and up.state == up.State.INSTALLING, "a click on the chip saves and restarts into the new version (helper %d, quit %d)" % [calls[0], calls[1]])
	# Put everything back.
	up.spawn_fn = spawn_was
	up.quit_fn = quit_was
	up.exe_path_override = ""
	up._in_place = false
	up._handed_over = false
	up.saved_path = ""
	up.latest_version = ""
	up._set_state(up.State.IDLE)
	for f in ["Sol.exe.new", "Sol-update.ps1"]:
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)
	await _settle(0.1)
	_ok(chip == null or not chip.visible, "no update: no chip")
	if w != null:
		w.set_show_fps(fps_was)
	# Settings > Update automatically.
	main.set("_last_tab_ms", -100000)
	main.tab_request(7)
	await _settle(0.3)
	if (main._pages[7] as Control).has_method("show_tab"):
		(main._pages[7] as Control).call("show_tab", 3)   # Settings > Game
		await _settle(0.2)
	var sw = (main._pages[7] as Control).find_child("AutoUpdate", true, false)
	if w == null or sw == null:
		_ok(sw != null, "Settings has Update automatically")
		return
	(main._pages[7] as Page).scroll.ensure_control_visible(sw)
	await _settle(0.3)
	var before: bool = w.auto_update()
	await _click((sw as Control).get_global_rect().get_center())
	var after: bool = w.auto_update()
	await _click((sw as Control).get_global_rect().get_center())
	_ok(before == true and after == false and w.auto_update() == true, "Settings > Update automatically is on at first and a click turns it off and on (%s, %s)" % [before, after])
	if (main._pages[7] as Control).has_method("show_tab"):
		(main._pages[7] as Control).call("show_tab", 0)
	await _close_all()
	await _set_size(_dev("desk-1440"))


func _tree_labels() -> void:
	## The rebirth map's branch names never touch a node or the map's edge,
	## at every size, zoom and pan a player can reach. Needs the map's label
	## API (label_rects, label_clearance, LABEL_INSET, LABEL_CLEAR); skipped
	## without it.
	var probe = RebirthPage.TreeView.new(true)
	var has_api: bool = probe.has_method("label_clearance") and probe.get("label_rects") != null
	probe.free()
	if not has_api:
		print("NOTE  the rebirth map has no label API yet: its label check is skipped")
		return
	var keep_rb: Dictionary = g.rebirth.duplicate(true)
	g.rebirth = {"count": 2, "earned": 260, "nodes": {}}
	for id in ["emp_g", "emp_t1", "emp_t2", "emp_t3", "hand_g", "soul_g", "est_g", "est_t1", "bridge_1", "hand_t1"]:
		g.rebirth["nodes"][id] = true
	g._rb_cache = {}
	var bad: Array = []
	var cases := 0
	for sz in [Vector2(486, 355), Vector2(486, 490), Vector2(660, 790), Vector2(900, 790), Vector2(1600, 1300), Vector2(400, 300)]:
		var tv = RebirthPage.TreeView.new(true)
		root.add_child(tv)
		tv.custom_minimum_size = Vector2(0, 100)
		tv.size = sz
		await process_frame
		for z in [tv.home_zoom, tv.fit_zoom(), 0.35, 0.62, 1.0, 1.6]:
			for pan in [Vector2.ZERO, Vector2(120, -80), Vector2(-200, 150)]:
				tv.zoom = z
				tv.pan = pan
				tv.queue_redraw()
				await process_frame
				await process_frame
				cases += 1
				var inset: float = tv.LABEL_INSET
				var inner := Rect2(Vector2(inset, inset), tv.size - Vector2(inset, inset) * 2.0)
				for r in tv.label_rects:
					var clr: float = tv.label_clearance(r)
					if not inner.encloses(r) or clr < tv.LABEL_CLEAR - 0.01:
						bad.append("size %s zoom %.2f pan %s: %s (clear %.1f)" % [sz, z, pan, r, clr])
		tv.queue_free()
	g.rebirth = keep_rb
	g._rb_cache = {}
	for x in bad.slice(0, 12):
		print("  ", x)
	_ok(bad.is_empty(), "the rebirth map's names keep clear of nodes and the edge (%d cases, %d bad)" % [cases, bad.size()])


func _min_window() -> void:
	if DisplayServer.get_name() == "headless":
		print("NOTE  the smallest window size can't be read without a display (DisplayServer.window_set_min_size)")
		return
	var m := Vector2(root.min_size).max(Vector2(DisplayServer.window_get_min_size()))
	_soft(m.x >= MIN_WINDOW.x - 1.0 and m.y >= MIN_WINDOW.y - 1.0, "the window can't shrink below %dx%d (min size %dx%d)" % [int(MIN_WINDOW.x), int(MIN_WINDOW.y), int(m.x), int(m.y)])


func _logo_egg_desk() -> void:
	## A secret: ten quick clicks on the sidebar's Sol mark offer the
	## one-time gift in a sheet (nothing paid until Claim).
	await _close_all()
	var egg: Control = _sidebar().find_child("LogoEgg", true, false) if _sidebar() != null else null
	_ok(egg != null and egg.is_visible_in_tree(), "Sidebar: the Sol mark hides a secret")
	if egg == null:
		return
	var p := egg.get_global_rect().get_center()
	for i in Data.EGG_LOGO_TAPS:
		await _click(p)
	var st: Array = kit.get("_stack")
	var title := String(st.back().get("title", "")) if not st.is_empty() else ""
	_ok(title == "You found a secret" and g.logo_egg_ready(), "Sidebar: ten clicks on the mark offer the gift (%s)" % title)
	await _close_all()


func _tile_spam_desk() -> void:
	## Spam-clicking a tile that says "not yet" shakes it each time, and the
	## row stays put: a shake that read its home mid-shake once walked the
	## tiles off screen.
	await _set_size(_dev("desk-1920"))
	await _close_all()
	main.show_page(0)
	await _settle(0.3)
	var ep: Control = main._pages[0]
	var tile: Control = ep.get("_dk_auto")
	if tile == null:
		_ok(false, "Earn: the Auto clicker tile is there")
		return
	var keep_cash: float = g.cash
	var keep_rm: bool = g.reduce_motion
	g.reduce_motion = false
	g.cash = 0.0
	await _settle(0.1)
	var x0: float = tile.position.x
	for i in 40:
		ep.call("_on_auto_desk")
		await create_timer(0.015).timeout
	await _settle(0.8)
	_ok(absf(tile.position.x - x0) < 0.5, "Earn: a spam-clicked tile shakes and comes back (%.1f to %.1f)" % [x0, tile.position.x])
	g.cash = keep_cash
	g.reduce_motion = keep_rm


func _smart_spend_desk() -> void:
	## Earn > Spend smart on a computer: the first click opens its settings
	## (a small sheet), right-click and the gear open them too, and once
	## saved a click spends at once with no pop-up and a toast says what.
	await _set_size(_dev("desk-1920"))
	await _close_all()
	main.show_page(0)
	await _settle(0.3)
	var ep: Control = main._pages[0]
	if g.biz.is_empty():
		g.open_business("shop", "Desk Spend")
	g.cash = 1.0e6
	g.smart_spend = g.smart_defaults()
	await _settle(0.3)
	var sb: Button = ep.get("_dk_spend")
	var gear: Button = ep.get("_dk_spend_set")
	_ok(sb != null and gear != null and sb.is_visible_in_tree() and gear.is_visible_in_tree(), "Earn: Spend smart has a gear beside it")
	if sb == null or gear == null:
		return
	var c0: float = g.cash
	await _click(sb.get_global_rect().get_center())
	await _settle(0.3)
	_ok(kit.has_open() and String(kit._stack.back().get("title", "")) == "Spend smart" and g.cash >= c0, "Earn: the first click on Spend smart opens its settings and spends nothing")
	await _close_all()
	await _settle(0.6)   # the sheet slides away first
	var rp: Vector2 = sb.get_global_rect().get_center()
	_mouse_move(rp)
	await process_frame
	_mouse_button(rp, MOUSE_BUTTON_RIGHT, true)
	await process_frame
	_mouse_button(rp, MOUSE_BUTTON_RIGHT, false)
	await _settle(0.3)
	_ok(kit.has_open() and String(kit._stack.back().get("title", "")) == "Spend smart" and g.cash >= c0, "Earn: right-click on Spend smart opens its settings")
	await _close_all()
	await _settle(0.6)
	await _click(gear.get_global_rect().get_center())
	await _settle(0.3)
	var form = kit.find_child("SmartSpendForm", true, false)
	_ok(form != null and kit.has_open(), "Earn: the gear opens the Smart spend settings")
	if form != null:
		await _click(form.row_of("bank").get_global_rect().get_center())
		await _click(form.seg.button(0).get_global_rect().get_center())
		var save_b: Button = null
		for n in kit.find_children("*", "Button", true, false):
			if n.is_visible_in_tree() and String(n.text) == "Save":
				save_b = n
		if save_b != null:
			await _click(save_b.get_global_rect().get_center())
		await _settle(0.3)
	_ok(g.smart_spend_set() and bool(g.smart_spend["bank"]) and float(g.smart_spend["frac"]) == 0.25 and not kit.has_open(), "Earn: Save keeps the Smart spend settings")
	await _settle(3.5)   # the "Saved" toast goes
	var pm: Node.ProcessMode = g.process_mode
	g.process_mode = Node.PROCESS_MODE_DISABLED   # no income while it is measured
	var c1: float = g.cash
	await _click(sb.get_global_rect().get_center())
	await _settle(0.2)
	var spent: float = c1 - g.cash
	g.process_mode = pm
	var tl := ""
	for q in [[String(kit._toast.get_meta("text", ""))] if kit._toast != null and is_instance_valid(kit._toast) else []] + [kit._toast_q]:
		for x in q:
			var tx: String = String(x[0]) if x is Array else String(x)
			if tx.begins_with("Spent"):
				tl = tx
	_ok(spent > 0.0 and spent <= c1 * 0.25 + 0.01 and not kit.has_open() and tl.begins_with("Spent %s: " % g.money_short(spent)), "Earn: a set-up click spends at once with a toast (%s)" % tl)
	# Settings section: the Smart spend panel's switches save at once.
	main.tab_request(7)
	await _settle(0.3)
	var spg = main._pages[7] if main._pages.size() > 7 else null
	if spg != null and spg.has_method("show_tab"):
		spg.call("show_tab", 3)   # Smart spend sits in Settings > Game
		await _settle(0.2)
	var sf = spg.get("_smart") if spg != null else null
	var p0: bool = bool(g.smart_spend["prop"])
	if sf != null:
		(spg as Page).scroll.ensure_control_visible(sf.row_of("prop"))
		await _settle(0.3)
		await _click(sf.row_of("prop").get_global_rect().get_center())
	_ok(sf != null and (sf as Control).is_visible_in_tree() and bool(g.smart_spend["prop"]) != p0, "Settings: the Smart spend panel's Property switch saves at once")
	await _close_all()


# ---- self-checks: each detector catches what it claims to (always strict) ------------
func _self_checks() -> void:
	await _close_all()
	await _set_size(_dev("desk-1920"))
	main.show_page(0)
	await _settle()
	var v := _view()
	var page: Control = main._pages[0]
	var tiny := Label.new()
	tiny.text = "Tiny words"
	tiny.add_theme_font_size_override("font_size", 10)
	tiny.position = Vector2(300, 300)
	page.add_child(tiny)
	await _settle()
	_ok(_small_text([page]).any(func(x): return String(x).contains("Tiny words")), "the text floor check catches 10 px text")
	tiny.queue_free()
	var floor_l := UI.label("Floored", 9)
	_ok(floor_l.get_theme_font_size("font_size") >= TEXT_MIN, "UI.label never makes text under %d px on a computer" % TEXT_MIN)
	floor_l.free()
	var small := UI.flat_button()
	small.position = Vector2(100, 200)
	small.size = Vector2(20, 20)
	page.add_child(small)
	var off := Button.new()
	off.text = "Far away"
	off.position = Vector2(v.x + 40.0, 260)
	off.custom_minimum_size = Vector2(120, 40)
	page.add_child(off)
	var probs: Array = await _audit("probe")
	var joined := "\n".join(probs)
	_ok(joined.contains("click target 20x20"), "the audit catches a 20 unit button")
	_ok(joined.contains("off the area 'Far away'"), "the audit catches a button off the window")
	# Hover: a bare flat button has none; a styled one and a scripted one do.
	var bare := UI.flat_button()
	bare.position = Vector2(300, 300)
	bare.size = Vector2(120, 40)
	page.add_child(bare)
	var styled := Button.new()
	styled.text = "Styled"
	styled.position = Vector2(300, 360)
	styled.size = Vector2(120, 40)
	styled.add_theme_stylebox_override("normal", UI.box(Color(1, 1, 1, 0.05), 8))
	styled.add_theme_stylebox_override("hover", UI.box(Color(1, 1, 1, 0.12), 8))
	styled.add_theme_color_override("font_hover_color", styled.get_theme_color("font_color"))
	page.add_child(styled)
	var scripted := UI.flat_button()
	scripted.position = Vector2(300, 420)
	scripted.size = Vector2(120, 40)
	var glow := ColorRect.new()
	glow.color = Color(1, 1, 1, 0.0)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scripted.add_child(glow)
	scripted.mouse_entered.connect(func(): glow.color.a = 0.08)
	scripted.mouse_exited.connect(func(): glow.color.a = 0.0)
	page.add_child(scripted)
	await _settle()
	_ok((await _has_hover(bare)) == 0, "the hover check catches a button with no hover state")
	_ok((await _has_hover(styled)) == 1, "the hover check sees a hover style")
	_ok((await _has_hover(scripted)) == 1, "the hover check sees a hover drawn on mouse_entered")
	for n in [small, off, bare, styled, scripted]:
		n.queue_free()
	await _settle()
	# Pop-ups: centred passes, a bottom sheet and an off-centre card don't.
	_ok(_dialog_problems(Rect2(Vector2(700, 340), Vector2(520, 400)), v).is_empty(), "a centred card passes the pop-up check")
	_ok(not _dialog_problems(Rect2(Vector2(16, v.y - 420), Vector2(v.x - 32, 420)), v).is_empty(), "the pop-up check catches a sheet attached to the bottom")
	_ok(not _dialog_problems(Rect2(Vector2(80, 340), Vector2(520, 400)), v).is_empty(), "the pop-up check catches an off-centre card")
	# Not a mobile port: one 400 wide column fails; two wide columns pass.
	var phone: Array = []
	var desk: Array = []
	for i in 12:
		phone.append(Rect2(Vector2(760, 80 + i * 70), Vector2(400, 56)))
		desk.append(Rect2(Vector2(240, 80 + i * 70), Vector2(760, 56)))
		desk.append(Rect2(Vector2(1040, 80 + i * 70), Vector2(820, 56)))
	_ok(not _port_problems(phone, v).is_empty(), "the mobile-port check catches one 400 unit column at 1920")
	_ok(_port_problems(desk, v).is_empty(), "the mobile-port check passes two wide columns")
	var uneven: Array = []   # a short card on the left, a long list on the right (Invest)
	for i in 3:
		uneven.append(Rect2(Vector2(430, 120 + i * 60), Vector2(600, 48)))
	for i in 24:
		uneven.append(Rect2(Vector2(1060, 120 + i * 40), Vector2(620, 36)))
	_ok(_port_problems(uneven, v).is_empty(), "the mobile-port check passes a short column beside a long one")
	var lone := phone.duplicate()
	lone.append(Rect2(Vector2(240, 40), Vector2(1600, 24)))   # one full-width line over a phone column
	_ok(not _port_problems(lone, v).is_empty(), "one wide line over a phone column is still a phone column")


# ---- once: Earn's keys and tooltips, the waking click, the shell's APIs ---------------
func _key_ev(k: Key, down: bool, echo := false) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	e.echo = echo
	root.push_input(e, true)


func _earn_keys() -> void:
	## Space taps the tower once per press: a held key (echo) and a release
	## pay nothing, and after a click on a panel button Space still taps the
	## tower, not that button (DP1's key check).
	await _close_all()
	await _set_size(_dev("desk-1440"))
	main.show_page(0)
	await _settle(0.4)
	await create_timer(1.2).timeout   # the tap allowance fills again
	var t0: int = g.taps
	var c0: float = g.cash
	_key_ev(KEY_SPACE, true)
	await process_frame
	_key_ev(KEY_SPACE, false)
	await process_frame
	_ok(g.taps == t0 + 1 and g.cash > c0, "one Space press is one paid tap (%d)" % (g.taps - t0))
	var t1: int = g.taps
	_key_ev(KEY_SPACE, true)
	await process_frame
	for i in 5:
		_key_ev(KEY_SPACE, true, true)
		await process_frame
	_key_ev(KEY_SPACE, false)
	await process_frame
	_ok(g.taps == t1 + 1, "a held Space (key repeat) and its release pay nothing more (%d taps for one hold)" % (g.taps - t1))
	var earn: Control = main._pages[0]
	var ab = earn.get("_auto_btn")
	if not (ab is Button and (ab as Button).is_visible_in_tree()):
		_soft(false, "Earn has its Auto clicker button on a computer")
		return
	await create_timer(0.7).timeout   # past Earn's own guard after the last wake
	var lv: int = g.auto_level
	await _click((ab as Button).get_global_rect().get_center())
	_ok(g.auto_level == lv + 1, "a click on Auto clicker buys it in place (%d to %d)" % [lv, g.auto_level])
	var t2: int = g.taps
	var lv2: int = g.auto_level
	await create_timer(0.3).timeout
	_key_ev(KEY_SPACE, true)
	await process_frame
	_key_ev(KEY_SPACE, false)
	await _settle(0.1)
	_ok(g.taps == t2 + 1 and g.auto_level == lv2, "after that click, Space taps the tower, not the button (%d taps, auto %d to %d)" % [g.taps - t2, lv2, g.auto_level])


static func _between(text: String, before: String, after: String) -> String:
	var i := text.find(before)
	if i < 0:
		return ""
	i += before.length()
	var j := text.find(after, i)
	return text.substr(i, j - i) if j >= 0 else ""


func _tip_numbers() -> void:
	## A number in a tooltip is the number paid (CLAUDE.md lessons): Level up's
	## price and the per tap it gives, the status bar's level price and income.
	await _close_all()
	await _set_size(_dev("desk-1440"))
	main.show_page(0)
	await _settle(0.5)
	g.cash = 4.56789e15
	g.recalc()
	await _settle(0.4)
	var earn: Control = main._pages[0]
	var lb = earn.get("_level_btn")
	if not (lb is Button and (lb as Button).is_visible_in_tree()) or g.level >= Data.MAX_LEVEL:
		_soft(false, "Earn has its Level up button on a computer, below the top level")
		return
	var tip: String = (lb as Button).tooltip_text
	var cost: float = g.level_cost()
	var next_lv: int = g.level + 1
	_ok(tip.contains("Level %d costs %s." % [next_lv, g.money_short(cost)]), "Level up's tooltip gives the price (%s): %s" % [g.money_short(cost), tip.get_slice("\n", 0)])
	var shown_next := _between(tip, "now, ", " at level %d" % next_lv)
	var promised: float = earn._tap_at(next_lv)   # what the tooltip was built from, read at the same moment
	var bar = main.get("topbar")
	if bar != null and bar.get("level") is Control:
		var lvl_tip: String = (bar.get("level") as Control).tooltip_text
		_ok(lvl_tip.contains(g.money_short(cost)), "the status bar's level tooltip gives the same price (%s)" % lvl_tip)
		var inc_tip: String = (bar.get("income") as Control).tooltip_text
		_ok(inc_tip.contains(g.money_short(g.income_per_hour)), "the status bar's income tooltip is Game.income_per_hour (%s)" % inc_tip)
	await create_timer(0.7).timeout
	var lv0: int = g.level
	# Income would land during the click: Game stands still for it, so the
	# cash moves by exactly what the level cost.
	var pm: Node.ProcessMode = g.process_mode
	g.process_mode = Node.PROCESS_MODE_DISABLED
	g.cash = cost * 3.0   # a small sum, so the difference is exact
	var c_before: float = g.cash
	await _click((lb as Button).get_global_rect().get_center())
	var paid: float = c_before - g.cash
	g.process_mode = pm
	_ok(g.level == lv0 + 1, "a click on Level up buys the level (%d to %d)" % [lv0, g.level])
	_ok(is_equal_approx(paid, cost), "Level up paid the price its tooltip showed (%s, paid %s)" % [g.money_short(cost), g.money_short(paid)])
	# Income moves a little each second (a busy CI machine took a second
	# between the tooltip and the click), so the tap now is within 1% of
	# the promise; the words were the promise itself.
	_ok(shown_next != "" and shown_next in [g.money_short(promised), g.money_short(promised * 0.995), g.money_short(promised * 1.005)] and absf(g.tap_value() - promised) <= promised * 0.01, "the per tap it promised is the per tap now (%s, now %s)" % [shown_next, g.money_short(g.tap_value())])


func _table_cell(t: DeskTable, id, key: String) -> String:
	## The text a table shows in one cell ("" when the row or column isn't there).
	var b := t.row_button(id)
	if b == null:
		return ""
	for i in t.columns.size():
		if str(t.columns[i].get("key", "")) == key:
			var h: HBoxContainer = (b.get_child(0) as Control).get_child(0)
			var l := (h.get_child(i + 1) as Control).get_child(0) as Label
			return l.text if l != null else ""
	return ""


func _menu_item(prefix: String) -> Button:
	## The open context menu's line that starts with these words, or null.
	var st = kit.get("_stack")
	if not (st is Array) or (st as Array).is_empty():
		return null
	var m = (st as Array).back()["root"]
	if not m is ContextMenu:
		return null
	for b in (m as Node).find_children("*", "Button", true, false):
		if (b as Button).text.begins_with(prefix):
			return b
	return null


func _one_payback() -> void:
	## One buy, one payback: Business's table and its best next step and the
	## company's page say what Compare says, also just before a milestone (the
	## table said 8h 52m for a unit Compare gave 3h 32m).
	await _close_all()
	await _set_size(_dev("desk-1440"))
	main.show_page(1)
	await _settle(0.4)
	var t = main._pages[1].get("_d_table")
	var keep: Dictionary = g.biz.duplicate(true)
	var cash0: float = g.cash
	var pm: Node.ProcessMode = g.process_mode
	g.biz["shop"]["stage"] = 5
	g.biz["shop"]["units"] = 23
	g.biz["shop"]["exp_until"] = 0.0
	g.cash = 1.0e15
	g.recalc()
	g.process_mode = Node.PROCESS_MODE_DISABLED   # income holds still while the screens are compared
	main.page(1).refresh()
	await _settle(0.2)
	var checked := 0
	var run_seen := false
	var seen := {}
	var best := ""
	for d in g.compare_options(60):
		var o: Array = d["o"]
		if not String(o[1]) in ["unit", "expand"]:
			continue
		var id := String(o[2])
		var want: String = UI.dur(float(d["hours"]) * 3600.0)
		var got := _table_cell(t, id, "pay")
		if best == "":
			best = want
		if not seen.has(id):
			seen[id] = want
			checked += 1
			run_seen = run_seen or (id == "shop" and d.has("run_n"))
			_ok(got == want, "one payback: Business's table says what Compare says for %s (%s, %s)" % [id, got, want])
	_ok(checked >= 1 and run_seen, "one payback: a unit just before a milestone was compared (%d companies)" % checked)
	_ok(main.page(1)._d_next_pay.text.ends_with("back in " + best), "one payback: the best next step says Compare's quickest (%s, %s)" % [main.page(1)._d_next_pay.text, best])
	await _push(BusinessDetail.new("shop"))
	await _settle(0.3)
	var bd = main._stack.back()
	bd.refresh()
	_ok(bd._d_main_pay.text.ends_with("back in " + String(seen.get("shop", "?"))), "one payback: the company's page says it too (%s, %s)" % [bd._d_main_pay.text, seen.get("shop", "?")])
	await _close_all()
	# A new company too: its own page and Compare count the same first units.
	var shut: Dictionary = g.biz["taxi"]
	g.biz.erase("taxi")
	g.recalc()
	await _push(StartBusinessPage.new())
	await _settle(0.3)
	var sp = main._stack.back()
	var said := ""
	for d in g.compare_options(60):
		if String(d["o"][1]) == "open" and String(d["o"][2]) == "taxi":
			said = UI.dur(float(d["hours"]) * 3600.0)
			_ok(String(d["what"]).contains("with %d units" % Data.UNITS_PER_STAGE), "one payback: Compare names the units it counts (%s)" % d["what"])
	# The side pane has it in the row's tip, a wide page in a column too.
	var hint: String = (sp._d_table as DeskTable).row_button("taxi").tooltip_text
	_ok(said != "" and hint.contains("With %d units" % Data.UNITS_PER_STAGE) and hint.contains("paid back in %s\n" % said), "one payback: New company's tip says what Compare says (%s, %s)" % [hint.replace("\n", " / "), said])
	sp._d_make("full")   # read at once: the narrow pane puts its own columns back
	var own := _table_cell(sp._d_table, "taxi", "pay")
	var head := ""
	for c in sp._d_table.columns:
		if String(c["key"]) == "pay":
			head = String(c["title"])
	_ok(said != "" and own == said, "one payback: New company says what Compare says (%s, %s)" % [own, said])
	_ok(head.contains("%d units" % Data.UNITS_PER_STAGE), "one payback: New company names the units it counts (%s)" % head)
	await _close_all()
	g.biz["taxi"] = shut
	g.process_mode = pm
	for id in keep:
		g.biz[id].merge(keep[id], true)
	g.cash = cash0
	g.recalc()
	main.page(1).refresh()
	await _settle(0.2)


func _next_buy_paid() -> void:
	## Business's table: the Next buy shown is what a unit or an expansion
	## costs when bought from the row's right-click menu.
	await _close_all()
	await _set_size(_dev("desk-1440"))
	main.show_page(1)
	await _settle(0.4)
	var t = main._pages[1].get("_d_table")
	if not t is DeskTable:
		_soft(false, "Business has its company table on a computer")
		return
	var id := "shop"
	var cap: int = g.capacity(id)
	g.biz[id]["units"] = cap - 2
	g.recalc()
	await _settle(0.4)
	var cost: float = g.bulk_cost(id, 1)
	var shown := _table_cell(t, id, "next")
	_ok(shown == g.money_short(cost), "Business's Next buy is the next unit's price (%s, Game.bulk_cost %s)" % [shown, g.money_short(cost)])
	var pm: Node.ProcessMode = g.process_mode
	g.process_mode = Node.PROCESS_MODE_DISABLED
	g.cash = cost * 3.0
	var row: Button = (t as DeskTable).row_button(id)
	var at := row.get_global_rect().get_center()
	_mouse_move(at)
	await process_frame
	_mouse_button(at, MOUSE_BUTTON_RIGHT, true)
	await process_frame
	_mouse_button(at, MOUSE_BUTTON_RIGHT, false)
	await _settle(0.2)
	var item := _menu_item("Buy 1 unit")
	var found := item != null   # (the item is freed once clicked)
	var u0: int = int(g.biz[id]["units"])
	var c0: float = g.cash
	if found:
		await _click(item.get_global_rect().get_center())
	_ok(found and int(g.biz[id]["units"]) == u0 + 1 and is_equal_approx(c0 - g.cash, cost), "the right-click Buy 1 unit charged that price (paid %s of %s, units %d to %d)" % [str(c0 - g.cash), str(cost), u0, int(g.biz[id]["units"])])
	await _close_all()
	# w4: the row's own Buy button buys, and the row under it doesn't open
	# the company in the inspector too (a click passed on pressed both).
	g.cash = g.bulk_cost(id, 1) * 3.0
	await _settle(0.4)
	row = (t as DeskTable).row_button(id)
	var inner: BaseButton = null
	for n in row.find_children("RowBuy", "BaseButton", true, false):
		if (n as Control).is_visible_in_tree():
			inner = n
			break
	if inner == null:
		_soft(false, "Business's row has its own Buy button")
	else:
		var st0 := _stack_size()
		var u1: int = int(g.biz[id]["units"])
		await _click(inner.get_global_rect().get_center())
		_ok(int(g.biz[id]["units"]) == u1 + 1, "the row's Buy button buys a unit (%d to %d)" % [u1, int(g.biz[id]["units"])])
		_ok(_stack_size() == st0, "the row's Buy button doesn't open the company too (%d pages, was %d)" % [_stack_size(), st0])
	await _close_all()
	# w4: a home card's own upgrade button doesn't open the home too.
	main.show_page(main.SEC_PROPERTY)
	await _settle(0.4)
	var hc = null
	for n in main.find_children("*", "PanelContainer", true, false):
		if n.get_script() != null and n.get("_btn") is Button and n.is_visible_in_tree() and (n.get("_btn") as Button).is_visible_in_tree():
			hc = n
			break
	if hc == null:
		_soft(false, "Property has a home card with an upgrade button")
	else:
		g.cash = 1.0e18
		var hs0 := _stack_size()
		await _click((hc.get("_btn") as Button).get_global_rect().get_center())
		_ok(_stack_size() == hs0, "a home card's upgrade button doesn't open the home too (%d pages, was %d)" % [_stack_size(), hs0])
	await _close_all()
	# r5: Business at 1024 with a company in the inspector fits its pane
	# (its table ran 34 px under the inspector).
	await _set_size(_dev("desk-1024"))
	main.show_page(1)
	await _settle(0.4)
	await _push(BusinessDetail.new("shop"))
	await _settle(0.6)
	var bpw = main._pages[1]
	var bp_in: Control = (bpw.scroll as ScrollContainer).get_child(0) if bpw.scroll.get_child_count() > 0 else null
	var pane_x: float = (main._pane as Control).get_global_rect().position.x if main.get("_pane") is Control and (main._pane as Control).visible else 1.0e9
	var bp_end: float = bp_in.get_global_rect().end.x if bp_in != null else 1.0e9
	_ok(bp_in != null and bp_in.get_combined_minimum_size().x <= bpw.scroll.size.x + 1.0 and bp_end <= pane_x + 1.0, "Business at 1024 beside the inspector ends before it (content to %d, inspector at %d)" % [int(bp_end), int(pane_x)])
	await _close_all()
	# r7: a double click on the Buy that fills a company doesn't start its build too:
	# the table's button, then the company page's (fully expanded: nor its upgrade step).
	for way in ["table", "page", "step"]:
		g.biz["shop"]["stage"] = 1 if way != "step" else Data.MAX_STAGE
		g.biz["shop"]["exp_until"] = 0.0
		g.biz["shop"]["ups"] = 0
		g.biz["shop"]["units"] = g.capacity("shop") - 1
		g.cash = 1.0e15
		g.recalc()
		var bdw: BusinessDetail = null
		if way != "table":
			await _push(BusinessDetail.new("shop"))
			bdw = main._stack.back()
			bdw.refresh()
		await _settle(0.7)
		var next_is: String = String(BusinessPage.next_buy("shop")["what"]) if way == "table" else String(bdw._d_next()["what"])
		for n in 2:
			if way == "table":
				bpw._d_buy_next("shop")
			else:
				bdw._d_on_main()
		var filled: bool = int(g.biz["shop"]["units"]) == g.capacity("shop")
		_ok(next_is == "unit" and filled and not g.expanding("shop") and g.biz_up_level("shop") == 0, "r7: a double click on the last unit doesn't also expand or upgrade (%s: %s, filled %s, expanding %s, steps %d)" % [way, next_is, filled, g.expanding("shop"), g.biz_up_level("shop")])
		await _close_all()
	# r7: Service all sits left of the boost, so its going can't slide the boost under a double click.
	_ok(bpw._d_svc_btn.get_index() < bpw._d_boost_btn.get_index(), "Service all sits left of the boost")
	# r7: Items too, with your home open beside it (its buttons ran under it).
	main.show_page(3)
	await _settle(0.4)
	await _push(HomePage.new())
	await _settle(0.6)
	var ipw = main._pages[3]
	var ip_in: Control = (ipw.scroll as ScrollContainer).get_child(0)
	pane_x = (main._pane as Control).get_global_rect().position.x if (main._pane as Control).visible else -1.0
	_ok(ipw is ItemsPage and pane_x > 0.0 and ip_in.get_global_rect().end.x <= pane_x + 1.0 and (ipw._dk_buy as Control).get_global_rect().end.x <= pane_x, "Items at 1024 beside the side panel ends before it (content to %d, panel at %d)" % [int(ip_in.get_global_rect().end.x), int(pane_x)])
	await _close_all()
	await _set_size(_dev("desk-1440"))
	# r6: a dialog with no main button takes the keyboard: Enter can't press
	# the page's own Buy behind it, and Tab stays inside the dialog.
	main.show_page(1)
	await _settle(0.4)
	await _push(BusinessDetail.new("shop"))
	await _settle(0.5)
	var bd_buy: BaseButton = null
	for n in (main._stack.back() as Node).find_children("*", "BaseButton", true, false):
		if (n as BaseButton).is_visible_in_tree() and String(n.get("text")).begins_with("Buy") and not (n as BaseButton).disabled:
			bd_buy = n
			break
	if bd_buy != null:
		g.cash = 1.0e15
		bd_buy.grab_focus()
		var u_k: int = int(g.biz["shop"]["units"])
		var shk: Control = kit.sheet("Sell?", "A test question.", [{"text": "Keep", "style": "secondary"}, {"text": "Sell", "style": "plain"}])
		await _settle(0.3)
		var fo: Control = get_root().gui_get_focus_owner()
		_ok(fo != null and shk.is_ancestor_of(fo), "a dialog with no main button takes the keyboard focus (%s)" % (str(fo.name) if fo != null else "none"))
		await _key(KEY_TAB)
		await _key(KEY_TAB)
		await _key(KEY_TAB)
		fo = get_root().gui_get_focus_owner()
		_ok(fo != null and shk.is_ancestor_of(fo), "Tab goes round the dialog's own buttons (%s)" % (str(fo.name) if fo != null else "none"))
		_ok(int(g.biz["shop"]["units"]) == u_k, "Enter or Tab under a dialog never buys on the page behind (%d to %d)" % [u_k, int(g.biz["shop"]["units"])])
	else:
		_soft(false, "the company page has a Buy button")
	await _close_all()
	# r5: on My PC with a coin's Details in the side panel, Esc closes the
	# panel first and leaves the app's window open.
	main.open_pc("wallet")
	await _settle(0.5)
	var pcq = main._pages[main.SEC_PC]
	if pcq != null and pcq.shell != null and not pcq.shell.windows().is_empty():
		var nwin: int = pcq.shell.windows().size()
		await _push(AssetDetail.new("coin", "SHIB"))
		var st1 := _stack_size()
		await _key(KEY_ESCAPE)
		_ok(st1 >= 1 and _stack_size() == st1 - 1 and pcq.shell.windows().size() == nwin, "Esc on My PC closes the side panel first, the window stays (%d to %d pages, %d windows)" % [st1, _stack_size(), pcq.shell.windows().size()])
		for w in pcq.shell.windows():
			pcq.shell.close_window(w)
	else:
		_soft(false, "My PC opens the Coin Wallet")
	await _close_all()
	main.show_page(1)
	await _settle(0.4)
	t = main._pages[1].get("_d_table")   # (the sizes above rebuilt the table)
	# Full: the Next buy is the expansion, and that is what Expand charges
	# (a company not already building one).
	# Game stays still, or a manager starts the expansion on its own.
	for b in Data.BUSINESSES:
		var bid := String(b["id"])
		if g.biz.has(bid) and not g.expanding(bid) and int(g.biz[bid]["stage"]) < Data.MAX_STAGE:
			id = bid
			break
	g.biz[id]["units"] = g.capacity(id)
	g.recalc()
	main.show_page(1)
	await _settle(0.2)
	main._pages[1].refresh()
	await _settle(0.2)
	if int(g.biz[id]["stage"]) < Data.MAX_STAGE and not g.expanding(id):
		var ec: float = g.expansion_cost(id)
		var shown_e := _table_cell(t, id, "next")
		_ok(shown_e == g.money_short(ec), "a full company's Next buy is the expansion (%s, Game.expansion_cost %s)" % [shown_e, g.money_short(ec)])
		g.process_mode = Node.PROCESS_MODE_DISABLED
		g.cash = ec * 3.0
		row = (t as DeskTable).row_button(id)
		at = row.get_global_rect().get_center()
		_mouse_move(at)
		await process_frame
		_mouse_button(at, MOUSE_BUTTON_RIGHT, true)
		await process_frame
		_mouse_button(at, MOUSE_BUTTON_RIGHT, false)
		await _settle(0.2)
		item = _menu_item("Expand")
		found = item != null
		c0 = g.cash
		if found:
			await _click(item.get_global_rect().get_center())
		_ok(found and g.expanding(id) and is_equal_approx(c0 - g.cash, ec), "the right-click Expand charged that price (paid %s)" % g.money_short(c0 - g.cash))
	else:
		_soft(false, "a full company can expand for the check (stage %d, expanding %s)" % [int(g.biz[id]["stage"]), g.expanding(id)])
	g.process_mode = pm
	g.cash = 4.56789e15
	g.recalc()
	await _close_all()


func _waking_click() -> void:
	## The click that brings the player back from away presses nothing: not a
	## section in the sidebar, not Level up on Earn, not the mouse's back.
	await _close_all()
	await _set_size(_dev("desk-1440"))
	main.show_page(0)
	await _settle(0.3)
	if not g.has_method("desk_go_away"):
		_soft(false, "Game.desk_go_away exists")
		return
	var btns := _sidebar_buttons(_sidebar())
	g.desk_go_away()
	await _settle(0.1)
	_ok(g.desk_away(), "the PC can be left (away)")
	if btns.size() > 2:
		await _click((btns[2] as Control).get_global_rect().get_center())
		_ok(not g.desk_away(), "a click brings the player back")
		_ok(_current() == 0, "the waking click on a sidebar item opened nothing (section %d)" % _current())
	var lb = main._pages[0].get("_level_btn")
	if lb is Button:
		g.desk_go_away()
		await _settle(0.1)
		var lv0: int = g.level
		await _click((lb as Button).get_global_rect().get_center())
		_ok(not g.desk_away() and g.level == lv0, "the waking click on Level up bought nothing (%d to %d)" % [lv0, g.level])
		await create_timer(0.8).timeout
		await _click((lb as Button).get_global_rect().get_center())
		_ok(g.level == lv0 + 1, "a later click levels up (%d to %d)" % [lv0, g.level])
	main.show_page(1)
	await _settle(0.2)
	await _push(BusinessDetail.new("shop"))
	var had := _stack_size()
	g.desk_go_away()
	await _settle(0.1)
	var p := _view() * 0.5
	_mouse_button(p, MOUSE_BUTTON_XBUTTON1, true)
	await process_frame
	_mouse_button(p, MOUSE_BUTTON_XBUTTON1, false)
	await _settle(0.2)
	_ok(not g.desk_away() and had == 1 and _stack_size() == had, "the mouse's back button only wakes the PC (%d pages, then %d)" % [had, _stack_size()])
	await _close_all()
	# a4 #14: when Expand is the next step, the summary's button is the only Expand on the page.
	_ok(g.owns("shop"), "a shop to fill")
	if g.owns("shop"):
		var ex_keep: Dictionary = (g.biz["shop"] as Dictionary).duplicate(true)
		g.biz["shop"]["stage"] = mini(int(ex_keep["stage"]), Data.MAX_STAGE - 1)   # room to expand, nothing building (it was skipped at the last stage)
		g.biz["shop"]["exp_until"] = 0.0
		g.biz["shop"]["mgr_off"] = true   # a working manager would start the expansion itself
		g.recalc()
		g.biz["shop"]["units"] = g.capacity("shop")
		g.recalc()
		var bdx = BusinessDetail.new("shop")
		await _push(bdx)
		bdx.refresh()
		await _settle(0.1)
		var ex_what := String(BusinessPage.next_buy("shop")["what"])
		_ok(ex_what == "expand" and not bdx._exp_btn.visible and String(bdx._d_main.text).begins_with("Expand"), "one Expand on a full company's page, the summary's (%s, card button shown %s)" % [ex_what, bdx._exp_btn.visible])
		await _close_all()
		g.biz["shop"] = ex_keep
		g.recalc()
	# a4 #7: on a tall window a chart fills Business's spare foot, and never makes the page scroll.
	main.show_page(1)
	await _settle(0.4)
	var bpg = main._pages[1]
	var spc = bpg.find_child("SpareChart", true, false)
	var sp_need: float = bpg.body.get_combined_minimum_size().y + float(bpg._margin.get_theme_constant("margin_top") + bpg._margin.get_theme_constant("margin_bottom"))
	_ok(spc != null and (not spc.visible or sp_need <= bpg.scroll.size.y + 2.0), "Business: the spare-room chart (shown %s at %dx%d) never makes the page scroll (%d of %d)" % [spc.visible if spc != null else false, int(_view().x), int(_view().y), int(sp_need), int(bpg.scroll.size.y)])
	# A page's own _input (the casino's mouse back closes a game) never sees it either.
	main.set("_last_tab_ms", -100000)
	main.show_page(6)
	await _settle(0.4)
	var lobby = main._pages[6] if main._pages.size() > 6 else null
	if lobby != null and lobby.has_method("hosted_game"):
		lobby._on_game("plinko")
		await _settle(0.4)
		g.desk_go_away()
		await _settle(0.1)
		_mouse_button(p, MOUSE_BUTTON_XBUTTON1, true)
		await process_frame
		_mouse_button(p, MOUSE_BUTTON_XBUTTON1, false)
		await _settle(0.2)
		_ok(not g.desk_away() and lobby.hosted_game() != null, "the waking mouse back leaves a casino game open (open %s)" % [lobby.hosted_game() != null])
		lobby.close_game()
	await _close_all()
	main.show_page(0)
	await _settle(0.2)


func _shell_apis() -> void:
	await _close_all()
	await _set_size(_dev("desk-1440"))
	# The names the page forks reach through has_method guards: a wrong name
	# would fail quietly there, so they are pinned here.
	_ok(UI.per_h(9000.0) == "£9K/h" and UI.per_h(2500.0, true) == "+£2.5K/h" and UI.per_h_unit() == "/h", "UI.per_h gives £9K/h and +£2.5K/h on a computer (%s, %s)" % [UI.per_h(9000.0), UI.per_h(2500.0, true)])
	_ok(is_equal_approx(kit.content_max(), 1600.0) and is_equal_approx(kit.desk_content_max(), kit.content_max()) and is_equal_approx(kit.DESK_CONTENT_MAX, 1600.0), "Kit.content_max() and desk_content_max() are 1600")
	_ok(kit.has_method("desk_sides") and kit.has_method("desk_content_width") and UI.sub() == UI.SUB_DESK and UI.faint() == UI.DIM_DESK and UI.WARN.a > 0.0, "Kit.desk_sides, UI.sub() (SUB_DESK), UI.faint() (DIM_DESK) and UI.WARN are there")
	var probe_t := DeskTable.new([{"key": "a", "title": "A"}])
	var probe_s := Segmented.new(["One", "Two"], "tabs")
	_ok(probe_t.has_method("set_header_visible") and probe_s.has_method("set_label") and probe_s.has_method("button"), "DeskTable.set_header_visible and Segmented.set_label are there")
	probe_t.free()
	probe_s.free()
	main.show_page(1)
	await _settle(0.2)
	# The status bar's next step to Achievements, Rebirth or Bank opens that
	# section (1.4: they left Profile), and so does any page that pushes one.
	for v in [["achievements", 12], ["rebirth", 14], ["bank", 11]]:
		main.set("_last_tab_ms", -100000)
		main._open_target(String(v[0]))
		await _settle(0.3)
		_ok(_current() == int(v[1]) and _stack_size() == 0, "the next step '%s' opens its section (section %d, %d pages)" % [v[0], _current(), _stack_size()])
		main.show_page(1)
		await _settle(0.2)
	for mk in [[func(): return BankPage.new(), 11], [func(): return AchievementsPage.new(), 12], [func(): return StatsPage.new(), 13],
			[func(): return RebirthPage.new(), 14], [func(): return GoalsPage.new(), 5]]:
		await _push(BusinessDetail.new("shop"))
		main.set("_last_tab_ms", -100000)
		main.set("_last_push_ms", -100000)
		(main._stack.back() as Page).push_page.emit((mk[0] as Callable).call())
		await _settle(0.4)
		_ok(_current() == int(mk[1]) and _stack_size() == 0, "a link that pushes %s opens section %d instead (now %d, %d pages)" % [main._tab_name(int(mk[1])), int(mk[1]), _current(), _stack_size()])
		await _close_all()
		main.show_page(1)
		await _settle(0.2)
	# Stats: one table of totals; a zero stays out until it counts.
	var stp: Page = main._pages[13]
	var loans_was: int = int(g.counters.get("loans", 0))
	for n_loans in [0, 3]:
		g.counters["loans"] = n_loans
		stp.refresh()
		_ok((stp._cells["loans"].get_parent() as Control).visible == (n_loans > 0) and stp._cells["loans"].text == str(n_loans), "Stats: %d loans taken %s" % [n_loans, "shows" if n_loans > 0 else "stays out"])
	_ok(StatsPage.share_text(1.0, 1000.0) == "<1%" and StatsPage.share_text(0.0, 5.0) == "0%" and StatsPage.share_text(730.0, 1000.0) == "73%", "a small share says <1%, not 0%")
	g.counters["loans"] = loans_was
	stp.refresh()
	# Bank is a section: as wide as the section area; its picks open in the inspector.
	main.set("_last_tab_ms", -100000)
	main.tab_request(11)
	await _settle(0.4)
	var bank: Control = main._pages[11] if main._pages.size() > 11 else null
	var pane: Control = main.get("_pane")
	_ok(bank is BankPage and bank.is_visible_in_tree() and absf(bank.size.x - _content().size.x) < 2.0, "Bank is a section as wide as the section area (%s)" % ("%d of %d" % [int(bank.size.x), int(_content().size.x)] if bank != null else "missing"))
	if bank is Page:
		main.set("_last_push_ms", -100000)
		(bank as Page).push_page.emit(BusinessDetail.new("shop"))
		await _settle(0.5)
		_ok(_stack_size() == 1 and pane.visible and bank.is_visible_in_tree(), "a page opened from Bank shows in the inspector beside it (%d pages, pane %s)" % [_stack_size(), pane.visible])
		await _key(KEY_ESCAPE)
		await _settle(0.4)
		_ok(_stack_size() == 0 and bank.is_visible_in_tree(), "Esc closes it, Bank stays (%d pages)" % _stack_size())
		await _bank_dialogs(bank)
	await _close_all()
	# A table with number ids: sorts, selects, hides and shows a column.
	var t := DeskTable.new([{"key": "name", "title": "Name"}, {"key": "n", "title": "N", "width": 60, "align": "right"}], "n", false)
	(main._pages[1] as Page).body.add_child(t)
	t.set_rows([{"id": 2, "cells": {"name": "b", "n": "2"}, "sort": {"n": 2}}, {"id": 1, "cells": {"name": "a", "n": "1"}, "sort": {"n": 1}},
		{"id": 3, "cells": {"name": "c", "n": "1"}, "sort": {"n": 1}}])
	await _settle(0.1)
	t.select(3)
	_ok(t.row_count() == 3 and t.row_button(3) != null and t.row_button(2).get_index() < t.row_button(1).get_index(), "a table takes number ids and sorts them")
	t.set_column_visible("n", false)
	await _settle(0.05)
	var cell: Control = (t.row_button(1).get_child(0) as Control).get_child(0).get_child(2)
	_ok(not t.is_column_visible("n") and not cell.visible, "a table hides a column")
	t.set_rows([{"id": 4, "cells": {"name": "d", "n": "9"}, "sort": {"n": 9}}, {"id": 1, "cells": {"name": "a", "n": "1"}, "sort": {"n": 1}},
		{"id": 2, "cells": {"name": "b", "n": "2"}}, {"id": 3, "cells": {"name": "c", "n": "1"}}])
	await _settle(0.05)
	var cell4: Control = (t.row_button(4).get_child(0) as Control).get_child(0).get_child(2)
	_ok(not cell4.visible, "a new row keeps the column hidden")
	t.set_column_visible("n", true)
	await _settle(0.05)
	_ok(cell.visible and cell4.visible, "and shows it again")
	t.queue_free()
	await _close_all()
	# A context menu: on the pop-up stack, Esc closes it, a pick runs once.
	var hit := [0]
	ContextMenu.open(Vector2(400, 300), [{"text": "Open", "call": func(): hit[0] += 1}, {"sep": true}, {"text": "Other"}])
	await _settle(0.1)
	_ok(kit.has_open(), "a context menu is open (ContextMenu.open, on Kit's pop-up stack)")
	await _key(KEY_ESCAPE)
	_ok(not kit.has_open() and hit[0] == 0, "Esc closes the context menu, picking nothing")
	var root_m: Control = ContextMenu.open(_view() - Vector2(20, 20), [{"text": "Open", "call": func(): hit[0] += 1}])
	await _settle(0.1)
	var item: Button = null
	for b in root_m.find_children("*", "Button", true, false):
		item = b
	_ok(item != null and Rect2(Vector2.ZERO, _view()).encloses(item.get_global_rect()), "a menu opened at the corner stays on screen")
	if item != null:
		await _click(item.get_global_rect().get_center())
	_ok(hit[0] == 1 and not kit.has_open(), "a pick runs once and closes the menu (%d)" % hit[0])
	# The default button: Enter presses the one a dialog's content names.
	var pressed := [0]
	var mine := DeskUI.button("Lock", "primary")
	mine.pressed.connect(func(): pressed[0] += 1)
	var box := VBoxContainer.new()
	box.add_child(mine)
	var r: Control = kit.sheet("A test dialog", "", [{"text": "Close", "style": "plain"}], true, box)
	kit.set_default(r, mine)
	await _settle(0.45)
	_ok(kit.default_button(r) == mine, "Kit.default_button gives the button set with Kit.set_default")
	await _key(KEY_ENTER)
	_ok(pressed[0] == 1, "Enter presses the dialog's default button (%d)" % pressed[0])
	await _close_all()
	# Casino (7) during a game goes back to the lobby.
	main.set("_last_tab_ms", -100000)
	main.show_page(6)
	await _settle(0.4)
	var lobby = main._pages[6] if main._pages.size() > 6 else null
	if lobby != null and lobby.has_method("hosted_game"):
		lobby._on_game("plinko")
		await _settle(0.4)
		var opened: bool = lobby.hosted_game() != null
		await create_timer(0.4).timeout   # past the tab debounce
		var cb: Button = _sidebar().button(6)
		await _click(cb.get_global_rect().get_center())
		_ok(opened and lobby.hosted_game() == null and _current() == 6, "Casino in the sidebar during a game goes back to the lobby (game open %s, then %s)" % [opened, lobby.hosted_game() != null])
	await _close_all()
	main.show_page(1)
	await _settle(0.2)


func _shrinks() -> void:
	## 1920 to 1024: each section page (and Goals) is no wider than its slot,
	## so no margins kept from the wider window hold it open.
	await _close_all()
	var bad: Array = []
	for ti in [0, 1, 3, 4, 5, 8, 11, 12, 13]:
		await _set_size(_dev("desk-1920"))
		main.show_page(ti)
		await _settle(0.2)
		await _set_size(_dev("desk-1024"))
		await _settle(0.3)
		var pg = main._pages[ti]
		var sc = pg.get("scroll") if pg != null else null
		if sc is ScrollContainer and (sc as Control).is_visible_in_tree():
			var over := maxf((sc as Control).get_global_rect().end.x, (pg as Control).get_global_rect().end.x) - _content().get_global_rect().end.x
			if over > 1.0:
				bad.append("%s %d too wide" % [String(main._tab_name(ti)), int(over)])
	_soft(bad.is_empty(), "1920 to 1024: every page shrinks with the window %s" % ", ".join(bad))
	await _close_all()


# ---- review 2: scale, durations, words, tracks, the right edge at 1366 -----------------
func _auto_scale() -> void:
	## The automatic UI scale follows the screen: its DPI or its size over
	## 1920 x 1080 to the nearest 5%, whichever is larger
	## (DeskWindow.scale_for_screen; 2560x1440 is 1.35, near the 1920 layout,
	## not the quarter step 1.25 that left type tiny). And
	## every desktop size in devices.json renders at the scale it would get.
	var cases := [[1.0, Vector2(1366, 768), 1.0], [1.0, Vector2(1920, 1080), 1.0], [1.0, Vector2(2560, 1440), 1.35],
		[1.0, Vector2(3840, 2160), 2.0], [1.5, Vector2(2560, 1440), 1.5], [1.25, Vector2(1920, 1080), 1.25],
		[1.0, Vector2(3440, 1440), 1.35], [1.0, Vector2(2560, 1600), 1.35], [1.0, Vector2(2880, 1800), 1.5], [1.0, Vector2(7680, 4320), 2.5], [1.0, Vector2.ZERO, 1.0]]
	var bad: Array = []
	for c in cases:
		var got := DeskWindow.scale_for_screen(float(c[0]), c[1])
		if absf(got - float(c[2])) > 0.001:
			bad.append("dpi %s on %dx%d gives %s, not %s" % [str(c[0]), int(c[1].x), int(c[1].y), str(got), str(c[2])])
	_ok(bad.is_empty(), "the automatic UI scale: 2560x1440 at 100%% is 1.35, 3840x2160 is 2, DPI wins when larger %s" % ", ".join(bad))
	var off: Array = []
	for d in devices:
		var want := DeskWindow.scale_for_screen(float(d.get("dpi", 1.0)), Vector2(float(d["w"]), float(d["h"])))
		if absf(float(d.get("scale", 1.0)) - want) > 0.001:
			off.append("%s has %s, auto gives %s" % [d["name"], str(d.get("scale", 1.0)), str(want)])
	_ok(off.is_empty(), "every desktop size in devices.json renders at the scale its screen gets %s" % ", ".join(off))


func _dur_cases() -> void:
	## UI.dur: one style, two parts at most, no leading zeros.
	var cases := {0: "0s", 5: "5s", 59: "59s", 60: "1m", 61: "2m", 3599: "1h", 3600: "1h", 3660: "1h 1m",
		14340: "3h 59m", 86400: "1d", 93600: "1d 2h"}
	var one := RegEx.create_from_string("^[1-9]?\\d*[dhms]( [1-9]\\d*[dhms])?$")
	var bad: Array = []
	for s in cases:
		var got := UI.dur(float(s))
		if got != String(cases[s]) or one.search(got) == null:
			bad.append("%ds gives '%s', not '%s'" % [int(s), got, cases[s]])
	_ok(bad.is_empty(), "UI.dur: 0s, 5s, 59s, 1m, 2m, 1h, 1h, 1h 1m, 3h 59m, 1d, 1d 2h %s" % ", ".join(bad))
	# Game's own duration words follow it on a computer.
	_ok(g._wait_text(3660.0) == "1h 1m" and g._wait_text(30.0) == "30s" and g._hours_text(8.0) == "8h" and g.clock(7620.0) == "2h 7m" and g.clock(119.0) == "2m",
		"Game's waits, hours and clock use UI.dur on a computer (%s, %s, %s, %s, %s)" % [g._wait_text(3660.0), g._wait_text(30.0), g._hours_text(8.0), g.clock(7620.0), g.clock(119.0)])
	var at: String = g.afford_text(g.cash + g.income_per_hour * 3.0)
	_ok(at == "" or (not at.begins_with("~") and one.search(at.trim_suffix(" of tapping")) != null), "a wait reads like UI.dur on a computer, no ~ (%s)" % at)


static var _dur_res: Array = []


static func _dur_problems(t: String) -> Array:
	## Old duration shapes and plural slips in one text (warned by _dur_scan).
	if _dur_res.is_empty():
		for it in [["N h", "(?<![\\w.,/])\\d+(\\.\\d+)? h\\b"], ["N d", "(?<![\\w.,/])\\d+ d\\b"], ["N min", "(?<![\\w.,])\\d+ min\\b"], ["Nh 0Nm", "\\b\\d+h 0\\d+m\\b"],
				["N.N d", "\\b\\d+\\.\\d+ ?d(ays?)?\\b"], ["~N days", "~ ?\\d+ days?\\b"], ["N:NN countdown", "(?:(?<=in )|(?<=· )|(?<=for ))\\d{1,3}:\\d{2}\\b|\\b\\d{1,3}:\\d{2} left\\b"],
				["1 <word>s", "(?<![\\d.,])1 (unit|miner|minute|hour|day)s\\b"], ["<Plural name> units", "\\b[A-Za-z]+[a-z]s units\\b"],
				["1 <Name> units", "(?<![\\d.,])1 (?:[A-Za-z&']+ )+units\\b"]]:
			_dur_res.append([it[0], RegEx.create_from_string(String(it[1]))])
	var out: Array = []
	for r in _dur_res:
		var m: RegExMatch = (r[1] as RegEx).search(t)
		if m != null:
			out.append("%s '%s'" % [r[0], m.get_string()])
	return out


func _texts(roots: Array) -> Array:
	## Every visible label and button text under these roots.
	var out: Array = []
	for rc in roots:
		if not is_instance_valid(rc):
			continue
		var list: Array = [rc]
		list.append_array((rc as Node).find_children("*", "Control", true, false))
		for n in list:
			var c := n as Control
			var t := ""
			if c is Label:
				t = (c as Label).text
			elif c is Button:
				t = (c as Button).text
			if t.strip_edges() != "" and c.is_visible_in_tree():
				out.append(t)
	return out


func _scan_page(where: String, hits: Array) -> void:
	await _settle(0.15)
	for t in _texts(_roots()):
		for p in _dur_problems(String(t)):
			var h := "%s: %s in '%s'" % [where, p, String(t).replace("\n", " ").left(60)]
			if not hits.has(h):
				hits.append(h)


func _dur_scan() -> void:
	## Review 2: no old duration shapes ("21 h", "2h 05m", "~1708 days",
	## "17:45 left") and no plural slips ("1 miners", "Food trucks units") on
	## any section, Invest tab, Profile view or pushed page, at 1440.
	var planted := {"21 h": true, "1 h 4 min": true, "Away 2h 05m": true, "2.5 d": true, "~1708 days": true, "17:45 left": true,
		"1 miners": true, "15 Food trucks units": true, "1 Car dealer units": true, "1 days": true,
		"£9K/h": false, "Taxi company: 21 units": false, "3h 59m": false, "1,001 days": false, "2d 5h": false, "Pays 3:2": false, "1 unit": false,
		"Ready in 0:45": true, "6.5 h": true, "12 d": true, "Payback 40 min": true, "Tue 22:34": false, "22:34": false}
	var wrong: Array = []
	for t in planted:
		if (not _dur_problems(String(t)).is_empty()) != bool(planted[t]):
			wrong.append(String(t))
	_ok(wrong.is_empty(), "the duration and plural scan catches old shapes and passes good ones %s" % ", ".join(wrong))
	await _close_all()
	await _set_size(_dev("desk-1440"))
	var hits: Array = []
	for i in _desk_sections():
		if i == 6 and not g.casino_open():
			continue
		await _close_all()
		main.set("_last_tab_ms", -100000)
		main.tab_request(i)
		await _settle(0.25)
		await _scan_page("section %s" % main._tab_name(i), hits)
	await _close_all()
	var prof: Control = await _profile(true)
	if prof != null:
		for it in ProfilePage.VIEWS:
			prof.call("open_view", String(it[0]))
			await _scan_page("profile %s" % String(it[0]), hits)
		prof.call("open_view", "overview")
	var pushes := [[1, func(): return BusinessDetail.new("shop")], [1, func(): return BusinessDetail.new("taxi")],
		[1, func(): return load("res://scripts/head_office_page.gd").new()], [1, func(): return ComparePage.new()], [1, func(): return MergersPage.new()],
		[1, func(): return StartBusinessPage.new()], [2, func(): return AssetDetail.new("coin", "SHIB")],
		[2, func(): return AssetDetail.new("share", String(Data.STOCKS[0][0]))], [2, func(): return PropertyDetail.new(0)],
		[2, func(): return NewsPage.new()], [3, func(): return ItemsPage.CollectionPage.new("watches")],
		[3, func(): return HomePage.new()], [4, func(): return BankPage.new()], [4, func(): return RebirthPage.new()],
		[6, func(): return CasinoStatsPage.new()]]
	for it in pushes:
		await _close_all()
		if int(it[0]) == 6 and not g.casino_open():
			continue
		main.show_page(int(it[0]))
		await _settle(0.1)
		var pg: Control = (it[1] as Callable).call()
		var pname: String = main._screen_name(pg)
		await _push(pg)
		await _scan_page(pname, hits)
	await _close_all()
	for x in hits.slice(0, 60):
		print("  ", x)
	_rule(DUR_STRICT, hits.is_empty(), "no old duration shapes or plural slips on any page at 1440 (%d found)" % hits.size())


func _track_contrast() -> void:
	## An empty progress track reads on a computer: 3:1 or more on PANEL.
	var c := _contrast(UI.track(), UI.PANEL)
	_ok(c >= 3.0 and UI.track() == UI.TRACK_DESK, "an empty progress track is %.1f:1 on a panel (at least 3:1)" % c)


static func _lum(c: Color) -> float:
	var f := func(v: float) -> float: return v / 12.92 if v <= 0.03928 else pow((v + 0.055) / 1.055, 2.4)
	return 0.2126 * f.call(c.r) + 0.7152 * f.call(c.g) + 0.0722 * f.call(c.b)


static func _contrast(a: Color, b: Color) -> float:
	var la := _lum(a)
	var lb := _lum(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


func _desk_words() -> void:
	## Phone-only words stay off a computer: What's new has no home screen
	## widget and a gap between notes; the guide and the next step say click.
	var t := Data.whats_new_text(true)
	var phone := Data.whats_new_text(false)
	var phone_lines: Array = Data.WHATS_NEW.filter(func(l): return not String(l).contains("on PC:") and not String(l).contains("PC:"))
	_ok(not t.to_lower().contains("widget") and t.contains("\n\n") and phone == "\n".join(phone_lines) and not phone.contains("PC:"),
		"What's new on a computer leaves out the widget and spaces its notes; phones keep their lines but the PC-only ones")
	_ok(g.tap_words() == "Click the tower or press Space", "the first step says click or Space on a computer (%s)" % g.tap_words())
	var gd := Guide.new()
	gd.main = main
	g.ui["guide_step"] = 0
	main.add_child(gd)
	await _close_all()
	main.show_page(0)
	await _settle(0.1)
	var gt: String = gd._step_text()
	main.show_page(1)
	await _settle(0.1)
	var gt1: String = gd._step_text()
	main.show_page(0)
	_ok(gt1 == "Back on Earn: click the tower or press Space", "r7: off Earn the guide says where the tower is (%s)" % gt1)
	g._ensure_daily()
	var dt0: Array = g.daily["tasks"]
	g.daily["tasks"] = [{"id": "taps", "text": "Tap 200 times", "goal": 200.0, "progress": 0.0, "done": false}]
	_ok(String(g._goal_step().get("text", "")).contains("Click 200 times"), "r7: the next step says click for a goal (%s)" % str(g._goal_step().get("text", "")))
	g.daily["tasks"] = dt0
	gd.queue_free()
	g.ui["guide_done"] = true
	_ok(gt == "Click the tower or press Space", "the guide's first step on a computer says click (%s)" % gt)
	# Rivals: the table shows the rivals near you, your row among them;
	# Show all lists every one.
	await _close_all()
	main._open_profile_view("rivals")
	await _settle(0.3)
	var rp = main.page(4).get("_hosted")
	if rp is RivalsPage:
		var keep_all: bool = RivalsPage.desk_all
		RivalsPage.desk_all = false
		rp.refresh()
		await _settle(0.1)
		var near: int = rp._dt.row_count()
		var me_near: bool = rp._dt.row_button("me") != null
		rp._all_b.pressed.emit()
		await _settle(0.2)
		var all_n: int = rp._dt.row_count()
		_ok(me_near and rp._dt.row_button("me") != null and near <= RivalsPage.NEAR_MAX and all_n == Data.RIVALS.size() + 1,
			"Rivals shows the ones near you with your row, Show all every one (%d, then %d)" % [near, all_n])
		RivalsPage.desk_all = keep_all
		rp.refresh()
	else:
		_ok(false, "Profile hosts the Rivals view")
	main.page(4).open_view("overview")
	await _settle(0.1)


func _rebirth_cards() -> void:
	## 1.13: Rebirth's column is two cards. The picked node takes the Rebirth
	## card's place, its X brings that back, and the states' key is on the map.
	await _close_all()
	await _set_size(_dev("desk-1366"))
	main.set("_last_tab_ms", -100000)
	main.tab_request(14)
	await _settle(0.4)
	var rp = main._pages[14]
	var cards := func() -> Array:
		return rp._d_side.get_children().filter(func(c): return c is DeskPanel and c.visible).map(func(c): return c.title_l.text)
	_ok(cards.call() == ["Rebirth", "Branches"], "Rebirth's column is two cards (%s)" % str(cards.call()))
	var id := String(RebirthTree.nodes()[1]["id"])
	rp._on_node(id)
	await _settle(0.1)
	_ok(cards.call() == [String(RebirthTree.node(id)["name"]), "Branches"], "a picked node takes the Rebirth card's place (%s)" % str(cards.call()))
	var shut: Button = rp._d_np.header_right.get_child(0)
	await _click(shut.get_global_rect().get_center())
	_ok(cards.call() == ["Rebirth", "Branches"], "its X brings the Rebirth card back (%s)" % str(cards.call()))
	_ok(rp.find_children("*", "", true, false).any(func(c): return c is RebirthPage.KeyBar and c.is_visible_in_tree()), "the key stands under the map")
	await _close_all()


func _edge_1366() -> void:
	## Review 2: at 1366 x 768 with the inspector open, nothing on the
	## section page runs under the inspector and nothing in the inspector
	## reaches the window's right edge (33b first rebirth, 36b casino stats).
	## Extents are measured unclipped, so a table cut off by its scroll
	## still counts.
	var d := _dev("desk-1366")
	if d.is_empty():
		return
	await _close_all()
	await _set_size(d)
	var bad: Array = []
	var keep_rb: Dictionary = g.rebirth.duplicate(true)
	var cases := [[4, "first rebirth (33b)", func():
			g.rebirth = {"count": 0, "earned": 0, "nodes": (keep_rb["nodes"] as Dictionary).duplicate()}
			g._rb_cache = {}
			return RebirthPage.new()],
		[6, "casino stats (36b)", func():
			# Rounds in a few games, so its By game table has rows (as in 36b).
			for gid in ["forge", "crash", "plinko", "roulette"]:
				g.casino_game = gid
				for k in 3:
					if g.casino_stake(500.0) and k == 0:
						g.casino_pay(1400.0)
			g.casino_game = ""
			return CasinoStatsPage.new()],
		[1, "a company", func(): return BusinessDetail.new("shop")],
		[2, "a coin", func(): return AssetDetail.new("coin", "SHIB")],
		[3, "a collection", func(): return ItemsPage.CollectionPage.new("watches")]]
	for c in cases:
		await _close_all()
		if int(c[0]) == 6 and not g.casino_open():
			continue
		main.show_page(int(c[0]))
		await _settle(0.15)
		if int(c[0]) == 4:
			# As 33b was shot: a newer version offered (its card is the
			# widest thing on the overview), Rebirth's view in Profile first,
			# then back to the overview.
			var up = root.get_node("Updater")
			var cur: PackedStringArray = String(up.current_version()).split(".")
			cur[cur.size() - 1] = str(int(cur[cur.size() - 1]) + 1)
			up.latest_version = ".".join(cur)
			up._set_state(up.State.AVAILABLE)
			main.page(4).open_view("rebirth")
			await _settle(0.3)
			main.page(4).open_view("overview")
			await _settle(0.2)
		await _push((c[2] as Callable).call())
		await _settle(0.3)
		if not bool(kit.pane_open):
			if int(c[0]) == 4:
				# The first rebirth opens as the full Rebirth page (desk_full),
				# not in the narrow inspector: check that page against the window.
				var full: Control = main._stack[-1] if not (main._stack as Array).is_empty() else main._pages[main._current]
				bad.append_array(_past_edge("%s, full page" % c[1], [full], _view().x))
			else:
				bad.append("%s: no inspector at 1366" % c[1])
			g.rebirth = keep_rb.duplicate(true)
			g._rb_cache = {}
			var upd0 = root.get_node("Updater")
			if upd0.state == upd0.State.AVAILABLE:
				upd0._set_state(upd0.State.IDLE)
			continue
		var sec: Control = main._pages[main._current]
		# The section page keeps a gutter before the inspector's line: text
		# within EDGE_GAP of it is under the page's own clip (33b's cut cards).
		var cut: float = _content().get_global_rect().end.x - EDGE_GAP
		bad.append_array(_past_edge("%s, section page" % c[1], [sec], cut))
		var win: float = minf(_view().x, (main._pane as Control).get_global_rect().end.x)
		bad.append_array(_past_edge("%s, inspector" % c[1], [main._stack[-1]], win))
		g.rebirth = keep_rb.duplicate(true)
		g._rb_cache = {}
		var upd = root.get_node("Updater")
		if upd.state == upd.State.AVAILABLE:
			upd._set_state(upd.State.IDLE)
	g.rebirth = keep_rb
	g._rb_cache = {}
	g.recalc()
	# The detector itself: a label planted past the inspector's edge is caught.
	await _close_all()
	main.show_page(1)
	await _push(BusinessDetail.new("shop"))
	await _settle(0.2)
	var top: Control = main._stack[-1] if not (main._stack as Array).is_empty() else null
	if top != null:
		var probe := Label.new()
		probe.text = "Planted edge"
		top.add_child(probe)
		probe.position = Vector2(top.size.x - 30.0, 120.0)
		await _settle()
		var pe := (main._pane as Control).get_global_rect().end.x
		_ok(_past_edge("probe", [top], pe).any(func(x): return String(x).contains("Planted edge")), "the right-edge check catches text past the inspector's edge")
		probe.queue_free()
	await _close_all()
	for x in bad.slice(0, 40):
		print("  ", x)
	_rule(EDGE_1366_STRICT, bad.is_empty(), "at 1366 with the inspector open nothing passes the inspector's edge or the window's (%d found)" % bad.size())


func _inspector_113() -> void:
	## 1.13: the bigger text still fits the two smallest windows (1024 x 640
	## and 1093 x 614 units): no table or panel in the inspector, nor the
	## page beside it, runs past its edge, and no table name is cut there.
	var bad: Array = []
	var g_cash: float = g.cash
	g.cash = 5.0e7
	var bought := false
	if not g.prop_owned(1):
		bought = g.buy_property(1)
	g.cash = g_cash
	for dn in ["desk-1024", "desk-1366-125"]:
		await _close_all()
		await _set_size(_dev(dn))
		for c in [
			[1, "the mergers", func(): return MergersPage.new()],
			[1, "head office", func(): return HeadOfficePage.new()],
			[1, "a new company", func(): return StartBusinessPage.new()],
			[1, "Compare", func(): return ComparePage.new()],
			[1, "a company", func(): return BusinessDetail.new("shop")],
			[2, "a home", func(): return PropertyDetail.new(1)],
			[2, "a coin", func(): return AssetDetail.new("coin", "SHIB")],
			[2, "the news", func(): return NewsPage.new()],
			[3, "a collection", func(): return ItemsPage.CollectionPage.new("watches")]]:
			await _close_all()
			main.show_page(int(c[0]))
			await _settle(0.1)
			await _push((c[2] as Callable).call())
			await _settle(0.25)
			var where := "%s, %s" % [dn, c[1]]
			if not bool(kit.pane_open):
				bad.append(where + ": no inspector")
				continue
			var sec: Control = main._pages[main._current]
			bad.append_array(_past_edge(where + ", the page beside it", [sec], _content().get_global_rect().end.x - EDGE_GAP))
			bad.append_array(_past_edge(where, [main._stack[-1]], minf(_view().x, (main._pane as Control).get_global_rect().end.x)))
			if String(c[1]) == "the mergers":   # each merger's own list of needs, inside the inspector's margin
				var side: Control = null
				for q in (main._stack[-1] as Control).find_children("*", "", true, false):
					if q.get("_chosen") != null and q.has_method("refresh"):
						side = q
				if side == null:
					bad.append(where + ": no merger panel")
				else:
					for m in Data.MERGERS:
						side.set("_chosen", String(m["id"]))
						side.call("refresh")
						await _settle(0.1)
						bad.append_array(_past_edge("%s, %s" % [where, m["id"]], [side], (main._pane as Control).get_global_rect().end.x - 12.0))
			for t in (main._stack[-1] as Control).find_children("*", "DeskTable", true, false):
				for l in (t as Control).find_children("*", "Label", true, false):
					var lb := l as Label
					if lb.is_visible_in_tree() and lb.autowrap_mode == TextServer.AUTOWRAP_OFF and lb.text != "" \
							and lb.get_theme_font("font").get_string_size(lb.text, HORIZONTAL_ALIGNMENT_LEFT, -1, lb.get_theme_font_size("font_size")).x > lb.size.x + 1.0:
						bad.append("%s: cut off '%s'" % [where, lb.text])
		await _close_all()
		main.tab_request(4)
		await _settle(0.2)
		main.page(4).open_view("rivals")
		await _settle(0.3)
		bad.append_array(_past_edge(dn + ", Rivals", [main._pages[4]], _view().x - EDGE_GAP))
		for rp in main._pages[4].find_children("*", "", true, false):
			if rp is RivalsPage.Podium and (rp as Control).is_visible_in_tree():
				for col in rp._cols:
					var nm := col[2] as Label
					for w in nm.text.split(" "):
						if nm.get_theme_font("font").get_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, -1, nm.get_theme_font_size("font_size")).x > nm.size.x + 0.5:
							bad.append("%s, Top three: '%s' breaks inside the word" % [dn, w])
		main.page(4).open_view("overview")
		await _settle(0.1)
	await _close_all()
	for x in bad.slice(0, 30):
		print("  ", x)
	_ok(bad.is_empty(), "at 1024 x 640 and 1093 x 614 nothing beside or in the inspector passes its edge, and no table name is cut (%d found)" % bad.size())
	if bought:
		g.sell_property(1)
		g.cash = g_cash


func _past_edge(where: String, roots: Array, edge: float) -> Array:
	## Text, buttons and cards whose unclipped right side passes `edge`
	## (within 2 units counts: a table touching the window's edge).
	var out: Array = []
	for rc in roots:
		if not is_instance_valid(rc):
			continue
		for n in (rc as Node).find_children("*", "Control", true, false):
			var c := n as Control
			if not (c is BaseButton or c is PanelContainer or (c is Label and (c as Label).text.strip_edges() != "")):
				continue
			if not c.is_visible_in_tree() or c.size.x < 2.0 or c.size.y < 2.0:
				continue
			var r := c.get_global_rect()
			if r.end.x > edge - 2.0:
				out.append("%s: '%s' reaches x %d (edge %d)" % [where, _name(c), int(r.end.x), int(edge)])
	return out


# ---- 1.4: the new sidebar, settings, crisp switches, cash first, orphans, Quit -----------
const ORPHAN_PAGES_STRICT := true   # inspector pages too (AssetDetail's spare news list leaks one node until fixed)


func _sidebar_14() -> void:
	## Three quiet headings, every section once in order, Settings and Quit
	## at the foot (Quit is not a section); keys 1 to 9 reach the first nine;
	## it fits at 1366x768 without scrolling and folds to icons under 1100.
	await _close_all()
	await _set_size(_dev("desk-1366"))
	var sb = _sidebar()
	if sb == null:
		_ok(false, "a sidebar to check")
		return
	var heads: Array = []
	for n in sb.find_children("Heading", "Label", true, false):
		heads.append((n as Label).text)
	_ok(heads == ["Play", "Money", "You"], "the sidebar groups its sections under Play, Money and You (%s)" % str(heads))
	var want := [0, 1, 5, 8, 9, 11, 3, 12, 13, 14, 6, 4, 7]
	var keys: Array = (sb.get("_btns") as Dictionary).keys()
	_ok(keys == want, "the sidebar lists Earn, Business, Goals, My PC, Property, Bank, Items, Achievements, Stats, Rebirth, Casino, Profile, then Settings (%s)" % str(keys))
	var q: Button = sb.get("quit_btn")
	_ok(q != null and q.is_visible_in_tree() and not (sb.get("_btns") as Dictionary).values().has(q), "a Quit button at the foot of the sidebar, not one of the sections")
	var win := Rect2(Vector2.ZERO, _view())
	var off: Array = []
	for i in want:
		var b: Button = sb.button(i)
		if b != null and b.is_visible_in_tree() and not win.encloses(b.get_global_rect()):
			off.append(main._tab_name(i))
	var lst: ScrollContainer = sb.get("_list")
	var bar := lst.get_v_scroll_bar()
	_ok(off.is_empty() and bar.max_value <= bar.page + 1.0 and q.get_global_rect().end.y <= win.end.y + 0.5, "at 1366x768 every sidebar item, Settings and Quit fit with no scrolling %s" % ", ".join(off))
	# Keys 1 to 9.
	var got: Array = []
	for n in 9:
		main.show_page(1 if n == 0 else 0)
		await _settle(0.4)
		await _key((KEY_1 + n) as Key)
		await _settle(0.3)
		got.append(_current())
	_ok(got == want.slice(0, 9), "keys 1 to 9 open the sidebar's first nine sections (%s)" % str(got))
	# A shut (locked) section takes no number: the icons showing and the keys agree.
	main.show_page(0)
	await _settle(0.3)
	sb.set_gate(9, false, true, "Opens later")
	var k_bank := DeskSidebar.key_of(11)
	var k_prop := DeskSidebar.key_of(9)
	var k_lab: String = (sb.get("_keys") as Dictionary)[11].text
	await _key(KEY_5)
	await _settle(0.3)
	var by5 := _current()
	sb.set_gate(9, true, true, "")
	_ok(k_prop == "" and k_bank == "5" and k_lab == "5" and by5 == 11, "a locked Property takes no number: Bank is 5, shown and pressed (%s, %s, %s, %d)" % [k_prop, k_bank, k_lab, by5])
	_ok(DeskSidebar.key_of(9) == "5" and DeskSidebar.key_of(11) == "6", "and it takes its number back when it opens")
	await _close_all()
	main.show_page(0)
	await _settle(0.3)
	# Under 1100 units wide: icons only, Quit's name in its tooltip.
	await _set_size(_dev("desk-1024"))
	var folded: bool = not bool(kit.sidebar_full) and not (sb.get("_labels")[0] as Label).is_visible_in_tree()
	_ok(folded and q.is_visible_in_tree() and q.tooltip_text == "Quit", "under 1100 wide the sidebar folds to icons, Quit keeps its icon and a Quit tooltip (%s)" % q.tooltip_text)
	await _set_size(_dev("desk-1440"))


func _switch_crisp() -> void:
	## Every switch on Settings draws its pill and knob anti-aliased, at the
	## UI scales a PC uses (pixels can't be read headless; tools/shots.sh
	## --devices renders them).
	await _close_all()
	var bad: Array = []
	var n := 0
	for k in [1.0, 1.25, 2.0]:
		await _set_size({"w": int(1440 * k), "h": int(900 * k), "scale": k})
		main.set("_last_tab_ms", -100000)
		main.tab_request(7)
		await _settle(0.3)
		for sw in (main._pages[7] as Control).find_children("*", "Switch", true, false):
			n += 1
			if not (sw as Switch).has_method("is_smooth") or not (sw as Switch).is_smooth():
				bad.append("%s at %.2f" % [sw.name, k])
	_ok(n >= 6 and bad.is_empty(), "every Settings switch is drawn anti-aliased at 100%%, 125%% and 200%% (%d switches, %s)" % [n, ", ".join(bad)])
	await _set_size(_dev("desk-1440"))


func _settings_14() -> void:
	## Settings > Display: Interface size and Text size sliders with a
	## preview and Reset; Settings > Graphics: frame rate, VSync, window
	## mode, Show FPS and Effects, kept on the computer (not the save), and
	## Kit.fx_level() reads the effects level.
	await _close_all()
	await _set_size(_dev("desk-1440"))
	main.set("_last_tab_ms", -100000)
	main.tab_request(7)
	await _settle(0.3)
	var sp: Control = main._pages[7]
	if sp.has_method("show_tab"):
		sp.call("show_tab", 0)   # Display
		await _settle(0.2)
	var names := ["Display", "Graphics", "InterfaceSize", "TextSize", "SizePreview", "ResetSizes", "FrameRate", "WindowMode", "Effects"]
	var missing: Array = []
	for nm in names:
		if sp.find_child(nm, true, false) == null:
			missing.append(nm)
	_ok(missing.is_empty(), "Settings has Display (two size sliders, a preview, Reset) and Graphics (frame rate, window, effects) %s" % ", ".join(missing))
	var w = kit.window
	if w == null or not missing.is_empty():
		return
	var ts_before = g.ui.get("text_size", null)
	# Interface size: dragging previews, letting go applies.
	var isl = sp.find_child("InterfaceSize", true, false)
	var prev: Label = sp.get("_prev_fig")
	var fs0 := prev.get_theme_font_size("font_size")
	var r: Rect2 = (isl as Control).get_global_rect()
	_mouse_move(r.position + Vector2(r.size.x * 0.1, r.size.y * 0.5))
	await process_frame
	_mouse_button(r.position + Vector2(r.size.x * 0.1, r.size.y * 0.5), MOUSE_BUTTON_LEFT, true)
	await process_frame
	var to := r.position + Vector2(r.size.x * 0.9, r.size.y * 0.5)
	var mm := InputEventMouseMotion.new()
	mm.position = to
	mm.global_position = to
	mm.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(mm, true)
	await _settle(0.05)
	var mid_scale: float = kit.ui_scale
	var fs1 := prev.get_theme_font_size("font_size")
	_mouse_button(to, MOUSE_BUTTON_LEFT, false)
	await _settle(0.3)
	var applied: float = kit.ui_scale
	_ok(is_equal_approx(mid_scale, 1.0) and fs1 > fs0 and applied > 1.5 and applied <= 2.0, "dragging Interface size grows the preview (%d to %d) and applies on release (%.2f, then %.2f)" % [fs0, fs1, mid_scale, applied])
	# Text size, then Reset puts both back.
	sp = main._pages[7]
	var tsl = sp.find_child("TextSize", true, false)
	tsl.committed.emit(1.25)
	await _settle(0.2)
	_ok(is_equal_approx(kit.text_scale(), 1.25), "Text size applies from its slider (%.2f)" % kit.text_scale())
	var rb: Button = sp.find_child("ResetSizes", true, false)
	rb.pressed.emit()
	await _settle(0.3)
	_ok(is_equal_approx(kit.ui_scale, 1.0) and is_equal_approx(kit.text_scale(), 1.0) and w.scale_pref() <= 0.0, "Reset puts Interface size on Automatic and text at 100%% (%.2f, %.2f)" % [kit.ui_scale, kit.text_scale()])
	# Graphics, kept in window.cfg.
	w.set_fps(144)
	w.set_vsync(false)
	w.set_window_mode("borderless")
	w.set_show_fps(true)
	w.set_fx(1)
	await _settle(0.7)
	var tb = _status_bar()
	var fps_l: Label = tb.get("fps") if tb != null else null
	_ok(w.fps_pref() == 144 and w.fps_limit() == 144 and not w.vsync() and w.window_mode() == "borderless" and kit.fx_level() == 1, "Graphics keeps the frame rate limit, VSync, window mode and effects (Kit.fx_level() %d)" % kit.fx_level())
	_ok(fps_l != null and fps_l.is_visible_in_tree() and fps_l.text.ends_with("FPS"), "Show FPS puts a counter in the status bar (%s)" % (fps_l.text if fps_l != null else "none"))
	_ok(sp.get("_fps_row").value_l.text == "144" and sp.get("_mode_row").value_l.text == "Borderless full screen" and sp.get("_fx_row").value_l.text == "Normal", "the Graphics rows say what is set")
	_ok(g.ui.get("text_size", null) == ts_before and not g.ui.has("fps") and not g.ui.has("vsync"), "sizes and Graphics never touch the save")
	w.set_fps(DeskWindow.FPS_SCREEN)
	_ok(w.fps_limit() == w.screen_hz() and w.screen_hz() > 0, "the default limit is the screen's refresh rate (%d)" % w.fps_limit())
	w.set_vsync(true)
	w.set_window_mode("windowed")
	w.set_show_fps(false)
	w.set_fx(2)
	await _settle(0.6)
	_ok(not fps_l.is_visible_in_tree() and kit.fx_level() == 2, "Show FPS off hides the counter; High effects is the PC default")
	_ok(kit.has_method("frame_rate") and kit.has_method("redraw_step") and kit.redraw_step(0.1) == 0.0, "scene code reads Kit.frame_rate() and Kit.redraw_step() (every frame on a PC)")
	await _close_all()


func _sizes_113() -> void:
	## 1.13: the computer's sizes. No text token is under 14 and body is 16;
	## rows and controls hold their text; the focus ring is 2 px; the status
	## bar's cash stands clear of the bar's edge, with no box round it.
	var fonts := {"secondary": kit.fs_secondary(), "caption": kit.fs_caption(), "body": kit.fs_body(), "section": kit.fs_section(), "figure": kit.fs_figure(),
		"title": kit.fs_title(), "least": UI.DESK_TEXT_MIN, "label asked for 9": UI.label("x", 9).get_theme_font_size("font_size"),
		"tooltip": root.theme.get_font_size("font_size", "TooltipLabel") if root.theme != null else 0}
	var under := fonts.keys().filter(func(k): return int(fonts[k]) < 14)
	_ok(under.is_empty() and kit.fs_body() == 16, "no computer text token is under 14 and body text is 16 (%s)" % str(fonts))
	_ok(kit.fs_section() > kit.fs_body() and kit.fs_figure() == 28, "a section title is a step over the body (%d), a figure 28 (%d)" % [kit.fs_section(), kit.fs_figure()])
	_ok(kit.row_h() == 44 and kit.row_h(true) == 52 and kit.ctrl_h() == 36 and kit.primary_h() == 40,
		"rows are 44 and 52, controls 36 and 40 (%d, %d, %d, %d)" % [kit.row_h(), kit.row_h(true), kit.ctrl_h(), kit.primary_h()])
	var ring := UI.focus_ring(8)
	_ok(ring.border_width_top == 2 and ring.border_width_left == 2 and ring.border_color.a > 0.99, "the keyboard focus ring is 2 px and solid (%d, %.2f)" % [ring.border_width_top, ring.border_color.a])
	var sb = _sidebar()
	var tb = _status_bar()
	if sb == null or tb == null:
		_ok(false, "a sidebar and a status bar to measure")
		return
	# Sidebar rows: 40 where all of them fit, less on a short window, never under 30.
	var hs: Array = []
	for dn in ["desk-1920", "desk-1366", "desk-1024", "desk-1366-125"]:
		await _set_size(_dev(dn))
		await _settle(0.1)
		hs.append(int((sb.call("button", 0) as Control).size.y))
	_ok(hs[0] == 40 and hs[1] == 40 and hs[2] >= 32 and hs[3] >= 30, "sidebar rows are 40 high at 1080 and 768, and as tall as fits at 640 and 614 (%s)" % str(hs))
	await _close_all()
	main.set("_last_tab_ms", -100000)
	main.tab_request(1)
	await _settle(0.3)
	var v: Label = (tb.get("cash") as DeskPanel.Stat).val
	var f: Font = v.get_theme_font("font")
	var fs := v.get_theme_font_size("font_size")
	var base := v.get_global_rect().position.y + f.get_ascent(fs)   # the digits stand on this line
	var cap: Label = (tb.get("cash") as DeskPanel.Stat).cap
	var cap_base := cap.get_global_rect().position.y + cap.get_theme_font("font").get_ascent(cap.get_theme_font_size("font_size"))
	var bar := (tb as Control).get_global_rect()
	_ok(base - 0.72 * fs - cap_base >= 4.0 and bar.end.y - base >= 10.0, "the status bar's cash has room round it (%d under its name, %d over the bar's edge)" % [int(base - 0.72 * fs - cap_base), int(bar.end.y - base)])
	_ok((tb.get("cash_block") as Control).get_theme_stylebox("panel") is StyleBoxEmpty, "and no box round it")


func _cash_first() -> void:
	## Cash is the first thing on the status bar, with income beside
	## it, and its figure is the biggest text on the bar.
	var tb = _status_bar()
	if tb == null:
		_ok(false, "a status bar to check")
		return
	var block: Control = tb.get("cash_block")
	var cash: Control = tb.get("cash")
	var inc: Control = tb.get("income")
	var biggest := 0
	for n in tb.find_children("*", "Label", true, false):
		var l := n as Label
		if l.is_visible_in_tree() and l != (cash.get("val") as Label):
			biggest = maxi(biggest, l.get_theme_font_size("font_size"))
	var cs: int = (cash.get("val") as Label).get_theme_font_size("font_size")
	var first := block != null and block.get_index() == 0 and block.is_ancestor_of(cash) and block.is_ancestor_of(inc)
	_ok(first and cs > biggest and cs >= 28 and cash.get_global_rect().position.x < inc.get_global_rect().position.x, "cash comes first on the status bar, biggest (%d against %d), income beside it" % [cs, biggest])


func _earn_hero() -> void:
	## 1.6 Earn: the cash is the page's hero and the only cash on screen
	## there (the status bar shows it on every other section); a click on
	## the per-tap chip over the art still taps the tower; Next words
	## rewards "Claim" and points at the daily gift, never Goals.
	await _close_all()
	await _set_size(_dev("desk-1366"))
	main.set("_last_tab_ms", -100000)
	main.tab_request(0)
	await _settle(1.6)   # the figure glides to the cash first
	var tb = _status_bar()
	var ep: Control = main._pages[0]
	var hero: Label = ep.get("_worth")
	var want: String = g.cash_text(g.cash)
	var same := 0
	var biggest := 0
	for r in _roots():
		for n in (r as Node).find_children("*", "Label", true, false):
			var l := n as Label
			if not l.is_visible_in_tree():
				continue
			if l != hero:
				biggest = maxi(biggest, l.get_theme_font_size("font_size"))
			if l.text == want or l.text == DeskTopBar.bar_cash(g.cash) or (hero != null and l.text == hero.text):
				same += 1
	var hs: int = hero.get_theme_font_size("font_size") if hero != null else 0
	_ok(hero != null and hero.is_visible_in_tree() and hero.text.begins_with(String(g.CUR)) and same == 1 and hs > biggest and hs >= 46,
		"Earn: the cash is the hero, once on screen (%s; %d figures; %d against %d)" % [hero.text if hero != null else "none", same, hs, biggest])
	_ok(tb != null and not tb.cash_shown() and not (tb.get("cash_block") as Control).is_visible_in_tree(), "Earn: the status bar leaves its cash to the page")
	var aim = kit.cash_target.call() if kit.cash_target.is_valid() else null
	_ok(aim is Vector2 and hero.get_global_rect().grow(4.0).has_point(aim), "Earn: claimed money flies to Earn's own cash (%s)" % str(aim))
	main.tab_request(1)
	await _settle(0.3)
	_ok(tb != null and tb.cash_shown() and (tb.get("cash_block") as Control).is_visible_in_tree(), "another section: the status bar shows the cash again")
	main.set("_last_tab_ms", -100000)
	main.tab_request(0)
	await _settle(0.3)
	main.push(AssetDetail.new("coin", "AVAX"))
	await _settle(0.5)
	_ok(tb != null and tb.cash_shown() == not main.earn_shown(), "a page opened from Earn: the bar shows the cash exactly when Earn's own is out of sight (%s, %s)" % [str(tb.cash_shown()), str(main.earn_shown())])
	await _close_all()
	main.show_page(0)
	await _settle(0.3)
	# The chip over the art passes a click through to the tower.
	var chip: Control = (ep.get("_per_tap") as Control).get_parent()
	var t0: int = g.taps
	if chip != null and chip.is_visible_in_tree():
		await _click(chip.get_global_rect().get_center())
		await _settle(0.2)
	_ok(chip != null and chip.mouse_filter == Control.MOUSE_FILTER_PASS and g.taps > t0, "Earn: a click on the per-tap chip taps the tower (%d taps, was %d)" % [g.taps, t0])
	# Next: only the gift waits, so it says so and points at the gift.
	var keep: Array = g.rewards.duplicate(true)
	g.rewards.clear()
	g.add_reward("cal:test", "cal", "Day 1", 76500.0)
	ep.call("_refresh_next_desk")
	var nx: Control = ep.get("_dk_next")
	var words: String = EarnPage.claim_words(g.next_step())
	var tg := String(ep.get("_dk_next_target"))
	_ok(words.begins_with("Claim today's gift") and tg == "gift", "Next: only the gift waits, \"%s\" points at the gift (%s)" % [words, tg])
	g.add_reward("ach:test", "ach", "100 taps", 1000.0)
	ep.call("_refresh_next_desk")
	words = EarnPage.claim_words(g.next_step())
	tg = String(ep.get("_dk_next_target"))
	_ok((not words.begins_with("Collect")) and tg != "goals", "Next: rewards are claimed, never collected, and never sent to Goals (\"%s\", %s)" % [words, tg])
	if nx != null and nx.is_visible_in_tree() and tg == "gift":
		await _click(nx.get_global_rect().get_center())
		await _settle(0.2)
	_ok(main._current == 0 and main._stack.is_empty(), "Next: a click stays on Earn")
	g.rewards = keep
	var keep_why: String = g.smart_why
	g.smart_why = "Waiting for 5 expansions"
	_ok(EarnPage.smart_why([]) == "Waiting for 5 expansions", "Spend smart: a press that buys nothing says the game's reason")
	g.smart_why = keep_why
	await _settle(0.8)


func _guide_ring(gd: Guide, c: Control) -> bool:
	## The guide's ring is on screen and around this control.
	if c == null or not c.is_visible_in_tree() or gd._ring.size == Vector2.ZERO:
		return false
	var r := Rect2(c.get_global_rect().position - gd.global_position, c.size)
	return gd._ring.grow(2.0).encloses(r)


func _guide_rings_desk() -> void:
	## 1.6: the guide rings the thing to click on a computer too: "Choose a
	## company" (no company yet), the cheapest company in the pick list, a
	## company's row (buy units) and Goals in the sidebar wherever you are.
	await _close_all()
	await _set_size(_dev("desk-1366"))
	var keep_biz: Dictionary = g.biz.duplicate(true)
	var keep_cash: float = g.cash
	var keep_done = g.ui.get("guide_done", true)
	g.biz = {}
	g.cash = 1.0e6
	g.recalc()
	g.ui["guide_done"] = false
	g.ui["guide_step"] = 2   # "Open your first company"
	var gd := Guide.new()
	gd.main = main
	main.add_child(gd)
	main.set("_last_tab_ms", -100000)
	main.tab_request(1)
	await _settle(0.6)
	var bp = main._pages[1]
	_ok(_guide_ring(gd, bp.get("_d_first_btn")), "guide on a computer: no company yet, it rings Choose a company (%s)" % str(gd._ring))
	main.push(StartBusinessPage.new())
	await _settle(0.8)
	var sp = main._stack.back()
	var pick := Guide._cheapest_pick()
	var row: Control = (sp._d_table as DeskTable).row_button(pick) if sp.get("_d_table") != null and pick != "" else null
	_ok(_guide_ring(gd, row), "guide on a computer: in the pick list it rings the cheapest company (%s)" % pick)
	await _close_all()
	g.open_business("shop", "Guide Desk")
	g.biz["shop"]["units"] = 1
	g.biz["shop"]["stage"] = 1
	g.recalc()
	gd._step = 3   # "Buy units, expand when full"
	gd._show_step()
	main.set("_last_tab_ms", -100000)
	main.tab_request(1)
	await _settle(0.8)
	bp.refresh()
	await _settle(0.6)
	_ok(_guide_ring(gd, (bp._d_table as DeskTable).row_button("shop")), "guide on a computer: buy units rings the company's row (%s)" % str(gd._ring))
	g.cash = 0.0   # read at once: the company earns fast this late in the test
	_ok(gd._step_text().contains("then buy units") and gd._step_text().contains(g.money_short(Guide._first_unit_cost())), "guide: short of a unit, it says how much to click for (%s; cash %s, unit %s)" % [gd._step_text(), str(g.cash), str(Guide._first_unit_cost())])
	gd._step = 7   # Goals
	gd._show_step()
	await _settle(0.4)
	_ok(_guide_ring(gd, main.nav_button(5)), "guide on a computer: Goals rings the sidebar's Goals away from Earn")
	main.set("_last_tab_ms", -100000)
	main.tab_request(0)
	await _settle(0.6)
	_ok(_guide_ring(gd, main.nav_button(5)), "guide on a computer: and on Earn, where the Goals panel can be hidden")
	gd.finish()
	await _settle(0.5)
	g.ui["guide_done"] = keep_done
	g.biz = keep_biz
	g.cash = keep_cash
	g.recalc()
	await _close_all()


func _fix_14() -> void:
	## 1.4 fix round: the status bar's one cash rule; a coin opened from Earn
	## names Crypto in its crumb; pages in the inspector end at one right
	## edge, scrolling or not; Settings > Sound has three sliders that set
	## what plays; News is "News toasts"; Display has Monitor (two or more
	## screens) and Resolution ("Desktop" in full screen).
	var cases := [[1385.62, "1,385.62"], [240036.26, "240,036"], [999999.99, "999,999"], [999999.996, "1.00M"], [3.664e9, "3.66B"],
		[5.0e9, "5.00B"], [1.234e7, "12.3M"], [2.4e8, "240M"], [9.996e9, "10.0B"], [-2.5e6, "-£2.50M"]]
	var bad: Array = []
	var keep_sci: bool = g.sci
	g.sci = false
	for c in cases:
		var want: String = String(c[1]) if String(c[1]).begins_with("-") else String(g.CUR) + String(c[1])
		var got := DeskTopBar.bar_cash(float(c[0]))
		if got != want:
			bad.append("%s gives %s, not %s" % [str(c[0]), got, want])
	g.sci = keep_sci
	_ok(bad.is_empty(), "the status bar's cash: pennies under £100K, whole pounds to £1M (1.10), then three figures with their zeros %s" % ", ".join(bad))
	await _close_all()
	await _set_size(_dev("desk-1366"))
	main.set("_last_tab_ms", -100000)
	main.tab_request(0)
	await _settle(0.3)
	main.push(AssetDetail.new("coin", "AVAX"))
	await _settle(0.5)
	var coin: Control = main._stack[-1] if not main._stack.is_empty() else null
	var crumb: Label = coin.get("_crumb_l") if coin != null else null
	var wname := String(Data.pc_app("wallet")["name"])
	_ok(crumb != null and crumb.text.begins_with(wname), "a coin opened from Earn names its app (%s) in the crumb (%s)" % [wname, crumb.text if crumb != null else "none"])
	await _close_all()
	# One right edge in the inspector: a page that scrolls and one that doesn't.
	var ends: Array = []
	var modes: Array = []
	main.tab_request(1)
	await _settle(0.3)
	for mk in [func(): return BusinessDetail.new("shop"), func(): return PropertyDetail.new(0), func(): return AssetDetail.new("coin", "SHIB")]:
		main.set("_last_push_ms", -100000)
		main.push(mk.call())
		await _settle(0.6)
		var pg: Control = main._stack[-1]
		var sc: ScrollContainer = pg.get("scroll")
		var bd: Control = pg.get("body")
		modes.append(sc.vertical_scroll_mode)
		ends.append([int(round(bd.get_global_rect().end.x)), sc.get_v_scroll_bar().max_value > sc.size.y + 1.0])
		await _close_all()
	var same := true
	for e in ends:
		same = same and int(e[0]) == int(ends[0][0])
	_ok(same and modes.all(func(m): return m == ScrollContainer.SCROLL_MODE_RESERVE), "pages in the inspector keep the scroll bar's room and end at one right edge %s" % str(ends))
	# Settings.
	await _set_size(_dev("desk-1440"))
	main.set("_last_tab_ms", -100000)
	main.tab_request(7)
	await _settle(0.3)
	var sp: Control = main._pages[7]
	var keep_ui: Dictionary = g.ui.duplicate(true)
	var sls: Array = []
	for nm in ["VolMaster", "VolEffects", "VolInterface"]:
		var n = sp.find_child(nm, true, false)
		if n != null:
			sls.append(n)
	_ok(sls.size() == 3, "Settings > Sound has Master, Effects and Interface sliders (%d)" % sls.size())
	if sls.size() == 3:
		g.ui["vol"] = 0.8
		sls[1].committed.emit(0.0)
		sls[2].committed.emit(0.5)
		await _settle(0.1)
		_ok(is_equal_approx(Sfx.level("buy"), 0.0) and is_equal_approx(Sfx.level("tap"), 0.4) and float(g.ui.get("vol_fx", -1.0)) == 0.0, "the sliders set what plays: effects off, clicks at half of an 80%% master (%.2f, %.2f)" % [Sfx.level("buy"), Sfx.level("tap")])
		g.ui.erase("vol_fx")
		g.ui.erase("vol_ui")
		g.ui["vol"] = 0.5
		_ok(is_equal_approx(Sfx.level("tap"), 0.5) and is_equal_approx(Sfx.level("buy"), 0.5), "an old save (master only) sounds as before")
	if sp.has_method("show_tab"):
		sp.call("show_tab", 3)   # News toasts sits in Settings > Game
		await _settle(0.2)
	var words: Array = []
	for t in _texts([sp]):
		words.append(String(t))
	if sp.has_method("show_tab"):
		sp.call("show_tab", 0)
		await _settle(0.1)
	var joined := " | ".join(words)
	_ok(joined.contains("News toasts") and not joined.contains("News pop-ups"), "News is called News toasts on a computer (a corner note, never a window)")
	var w = kit.window
	var mon: Control = sp.find_child("Monitor", true, false)
	var res: Row = sp.find_child("Resolution", true, false)
	if w != null and mon != null and res != null:
		w.test_screens = [Vector2i(2560, 1440)]
		sp.refresh()
		var one := not mon.visible
		w.test_screens = [Vector2i(2560, 1440), Vector2i(1920, 1080)]
		sp.refresh()
		_ok(one and mon.visible, "Monitor shows only with two or more screens")
		w.set_screen(1)
		sp.refresh()
		var wsz: Array = w.window_sizes()
		_ok(w.screen_now() == 1 and not wsz.is_empty() and wsz.all(func(v): return v.x <= 1920 and v.y <= 1080), "a window size list fits the chosen screen (%d sizes)" % wsz.size())
		w.set_window_mode("borderless")
		sp.refresh()
		_ok(res.value_l.text == "Desktop · 1920 x 1080", "full screen's resolution is the screen's own (%s)" % res.value_l.text)
		w.set_window_mode("windowed")
		w.set_window_size(Vector2i(1600, 900))
		sp.refresh()
		_ok(res.value_l.text == "1600 x 900", "a window's resolution is its size (%s)" % res.value_l.text)
		w.set_screen(0)
		w.test_screens = []
		sp.refresh()
	else:
		_ok(false, "Settings > Display has Monitor and Resolution")
	g.ui = keep_ui
	await _close_all()


func _orphans() -> void:
	## Switching sections 50 times leaves no node behind outside the tree.
	await _close_all()
	await _set_size(_dev("desk-1440"))
	var secs: Array = _desk_sections()
	for s in secs:
		main.set("_last_tab_ms", -100000)
		main.show_page(s)
		await _settle(0.05)
	await _settle(0.8)
	var before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	for i in 50:
		main.set("_last_tab_ms", -100000)
		main.tab_request(int(secs[i % secs.size()]))
		await _settle(0.02)
	await _settle(0.8)
	var after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_ok(after <= before, "switching sections 50 times leaves no orphan nodes (%d before, %d after)" % [before, after])
	# Pages in the inspector, opened and closed.
	main.show_page(1)
	await _settle(0.2)
	before = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	for mk in [func(): return BusinessDetail.new("shop"), func(): return AssetDetail.new("coin", "SHIB"), func(): return PropertyDetail.new(0)]:
		await _push((mk as Callable).call())
		await _settle(0.2)
		await _close_all()
		await _settle(0.6)
	after = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_rule(ORPHAN_PAGES_STRICT, after <= before, "opening and closing inspector pages leaves no orphan nodes (%d before, %d after)" % [before, after])


func _quit_check() -> void:
	## The sidebar's Quit saves the game (to disk) before it quits. The quit
	## is stubbed; this runs last, as the close ends the visit.
	await _close_all()
	await _set_size(_dev("desk-1440"))
	var sb = _sidebar()
	var q: Button = sb.get("quit_btn") if sb != null else null
	if q == null:
		_ok(false, "a Quit button to press")
		return
	g.ui["quit_probe"] = "saved-%d" % Time.get_ticks_msec()
	var want: String = g.ui["quit_probe"]
	var seen := [false, false]   # [quit called, the save on disk had the probe then]
	main.quit_fn = func():
		seen[0] = true
		var f := FileAccess.open(g.SAVE_PATH, FileAccess.READ)
		seen[1] = f != null and f.get_as_text().contains(want)
	await _click(q.get_global_rect().get_center())
	await _settle(0.2)
	_ok(seen[0] and seen[1], "Quit saves the game to disk, then quits (quit %s, saved first %s)" % [seen[0], seen[1]])
	g.ui.erase("quit_probe")


# ---- full review (W4): every key, keyboard focus, Settings tabs, PC backup -----------
func _push_key(k: Key, shift := false, uni := 0) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		e.shift_pressed = shift
		e.unicode = uni
		root.push_input(e, true)
		await process_frame
	await _settle(0.15)


func _review_keys() -> void:
	## One key list (DeskKeys): every section has a key shown in the
	## sidebar, 0, R, C and P open the last four, F1 and ? show every key,
	## and Settings > Keys and Earn read the same list.
	await _close_all()
	await _set_size(_dev("desk-1440"))
	var sb = _sidebar()
	var nokey: Array = []
	for i in DeskSidebar.order():
		if DeskSidebar.key_of(int(i)) == "":
			nokey.append(main._tab_name(int(i)))
	_ok(nokey.is_empty(), "every section in the sidebar has a key %s" % str(nokey))
	var listed := " ".join(PackedStringArray(DeskKeys.all().map(func(p): return String(p[0]))))
	var miss: Array = []
	for i in DeskSidebar.order():
		var k := DeskSidebar.key_of(int(i))
		if not listed.contains(k) and not (k.is_valid_int() and listed.contains("1 to 9")):
			miss.append(k)
	_ok(miss.is_empty(), "the key sheet lists every sidebar key %s" % str(miss))
	g.grant_node("u_casino")   # (the casino edge check shuts it again)
	var t_open := Time.get_ticks_msec()   # the sidebar sees it open within a second (Main's 1 s timer): poll, with a generous deadline
	while sb.is_locked(6) and Time.get_ticks_msec() - t_open < 6000:
		await _settle(0.1)
	var opened: bool = not sb.is_locked(6)
	var got: Array = []
	for k in [KEY_4, KEY_9, KEY_R, KEY_C, KEY_P]:
		main.set("_last_tab_ms", -100000)
		main.show_page(0)
		await _settle(0.3)
		await _key(k)
		await _settle(0.3)
		got.append(_current())
	_ok(got == [8, 13, 14, 6, 4], "4, 9, R, C and P open My PC, Stats, Rebirth, Casino and Profile (%s; casino locked %s, in a game %s)" % [str(got), sb.is_locked(6), sb.key_focus.in_game()])
	var owners := {}
	var dup: Array = []
	for i in DeskSidebar.order() + [7]:
		var k := DeskSidebar.key_of(int(i))
		if k != "" and owners.has(k):
			dup.append(k)
		owners[k] = i
	_ok(dup.is_empty(), "every section has its own key %s" % str(dup))
	_ok(opened, "a Casino that opens mid-game shows open in the sidebar within a second")
	main.show_page(0)
	await _settle(0.3)
	await _key(KEY_F1)
	var f1: bool = kit.has_open() and String(kit._stack.back().get("title", "")) == "Keys"
	await _close_all()
	await _push_key(KEY_SLASH, true, 63)
	var q: bool = kit.has_open() and String(kit._stack.back().get("title", "")) == "Keys"
	await _close_all()
	_ok(f1 and q, "F1 and ? open the key sheet (F1 %s, ? %s)" % [f1, q])
	var earn: Control = main._pages[0]
	var ak = earn.find_child("AllKeys", true, false)
	_ok(ak != null and (ak as Control).is_visible_in_tree(), "Earn keeps its Keys button")
	main.show_page(4)
	await _settle(0.4)
	var bar_n: Node = main.find_child("CashBlock", true, false)
	var cash_cap: Label = (bar_n.find_child("Cash", true, false) as DeskPanel.Stat).cap
	var inc_cap: Label = (bar_n.find_child("Income", true, false) as DeskPanel.Stat).cap
	_ok(cash_cap.is_visible_in_tree() and absf(cash_cap.global_position.y - inc_cap.global_position.y) <= 0.5, "the bar: Cash sits level with Income (%s, %s)" % [cash_cap.global_position.y, inc_cap.global_position.y])
	main.show_page(0)
	await _settle(0.4)
	# 1.13: no key list on Earn (Settings > Keys has it), Recent only with
	# something in it, and one row for everything there is to claim.
	var elog: Control = earn._dk_log
	elog.clear()
	_ok(not elog.visible and not " | ".join(PackedStringArray(_texts([earn]).map(func(t): return String(t)))).contains("Sections"), "Earn: no key list, and an empty Recent is not there")
	elog.add("claim", "Something")
	elog.render()
	_ok(elog.visible, "Earn: Recent shows with its first line")
	var rw0: Array = g.rewards.duplicate(true)
	g.rewards = []
	for i in 7:
		g.add_reward("one_row_%d" % i, "goal", "Goal %d" % i, 100.0 * float(i + 1))
	g.away_unseen = false
	g.flush_changes()
	await _settle(0.7)
	var cl: Node = earn._dk_claims
	var rows: Array = cl._card.get_children().filter(func(c): return c is Row and not c.is_queued_for_deletion())
	_ok(rows.size() == 1 and rows[0].title_l.text == "7 rewards" and rows[0].sub_l.text.contains(g.money_short(2800.0)) and not earn._dk_next.visible, "Earn: one row for 7 rewards, with their total, said once (%d rows, %s, %s)" % [rows.size(), rows[0].title_l.text if not rows.is_empty() else "-", rows[0].sub_l.text if not rows.is_empty() else "-"])
	var c_cl: float = g.cash
	if not rows.is_empty():
		rows[0].pressed.emit()
	_ok(g.rewards.is_empty() and g.cash - c_cl >= 2799.0, "Earn: one click claims all seven (%s)" % g.money_short(g.cash - c_cl))
	g.rewards = rw0
	g.flush_changes()
	# Settings: five tabs, the Keys tab is the one list.
	main.set("_last_tab_ms", -100000)
	main.tab_request(7)
	await _settle(0.3)
	var sp: Control = main._pages[7]
	var tabs: Segmented = sp.get("tabs")
	_ok(tabs != null and tabs.get("_buttons").size() == 5, "Settings has five tabs: Display, Graphics, Sound, Game, Keys")
	if tabs != null:
		sp.call("show_tab", 4)
		await _settle(0.2)
		var words := " | ".join(PackedStringArray(_texts([sp]).map(func(t): return String(t))))
		var lost: Array = []
		for p in DeskKeys.all():
			if not words.contains(String(p[1])):
				lost.append(p[1])
		_ok(lost.is_empty(), "Settings > Keys shows every key in the list %s" % str(lost))
		var where := {}
		for nm in ["Display", "Graphics", "Sound", "CasinoSound", "GameData", "AutoUpdate", "SaveFile", "LoadFile", "OpenFolder", "Keys"]:
			where[nm] = sp.call("tab_of", nm)
		_ok(where == {"Display": 0, "Graphics": 1, "Sound": 2, "CasinoSound": 2, "GameData": 3, "AutoUpdate": 3, "SaveFile": 3, "LoadFile": 3, "OpenFolder": 3, "Keys": 4},
			"Settings puts each panel in its tab %s" % str(where))
		# Sound pairs the volumes with the casino's own switch (the same as its speaker).
		var cas_sw = sp.get("_cas_sw")
		var was_mute: bool = Sfx.casino_muted()
		if cas_sw != null:
			var cas_row: Node = (cas_sw as Node).get_parent()
			while cas_row != null and not (cas_row is Row):
				cas_row = cas_row.get_parent()
			if cas_row != null:
				(cas_row as Row).pressed.emit()
		_ok(cas_sw != null and Sfx.casino_muted() != was_mute and (cas_sw as Switch).on == not Sfx.casino_muted(), "Settings > Sound: the Casino switch mutes the casino as its speaker does")
		if Sfx.casino_muted() != was_mute:
			g.ui["cas_mute"] = was_mute
		# A drop-down, not a pick window.
		sp.call("show_tab", 1)
		await _settle(0.2)
		var fr: Control = sp.find_child("FrameRate", true, false)
		if fr != null and kit.window != null:
			await _click(fr.get_global_rect().get_center())
			var top = kit._stack.back().get("root", null) if kit.has_open() else null
			var ticked: bool = top is ContextMenu and (top as Control).find_children("*", "Button", true, false).any(func(b): return (b as Button).text.ends_with("✓"))
			_ok(ticked, "Frame rate limit opens a drop-down under its row with the choice ticked")
			await _close_all()
		sp.call("show_tab", 0)
	await _close_all()


func _review_focus() -> void:
	## Keyboard focus: Tab starts it on the page, every button then takes
	## it, Enter presses, a ring shows; a mouse press puts it all back. Space
	## never presses a button.
	await _close_all()
	await _set_size(_dev("desk-1440"))
	var sb = _sidebar()
	var kf: DeskFocus = sb.get("key_focus") if sb != null else null
	_ok(kf != null, "the sidebar brings the keyboard focus helper")
	if kf == null:
		return
	var space_accepts := false
	for ev in InputMap.action_get_events("ui_accept"):
		if ev is InputEventKey and (ev as InputEventKey).keycode == KEY_SPACE:
			space_accepts = true
	_ok(not space_accepts, "Space never presses a button on a computer (it taps the tower)")
	main.set("_last_tab_ms", -100000)
	main.tab_request(7)
	await _settle(0.3)
	var sp: Control = main._pages[7]
	sp.call("show_tab", 3)
	await _settle(0.2)
	var row: Control = sp.find_child("OpenFolder", true, false)
	var before: int = row.focus_mode if row != null else -1
	_ok(root.gui_get_focus_owner() == null, "nothing has focus before Tab")
	await _key(KEY_TAB)
	var f1 := root.gui_get_focus_owner()
	await _key(KEY_TAB)
	var f2 := root.gui_get_focus_owner()
	var ring: Control = kf.get("_ring")
	await _settle(0.05)
	_ok(f1 != null and f2 != null and f1 != f2 and sp.is_ancestor_of(f1) and kf.on, "Tab starts on the page and moves on (%s, then %s)" % [f1, f2])
	_ok(ring != null and (ring.visible or DeskFocus.has_own_ring(f2)), "a focus ring shows on the button in focus")
	_ok(before == Control.FOCUS_NONE and row != null and row.focus_mode == Control.FOCUS_ALL, "rows take focus once the keyboard is on")
	# Enter presses: the Keys tab, from the tab row.
	var tabs: Segmented = sp.get("tabs")
	var kb: Button = tabs.get("_buttons")[4]
	kb.grab_focus()
	await _key(KEY_ENTER)
	_ok(int(sp.get("_last_tab")) == 4, "Enter presses the button in focus (the Keys tab)")
	# A mouse press puts it away.
	await _click(Vector2(_view().x - 40, _view().y - 40))
	_ok(root.gui_get_focus_owner() == null and row != null and row.focus_mode == Control.FOCUS_NONE and not kf.on and not ring.visible,
		"a mouse press ends the keyboard focus and buttons go back to how they were")
	# A table: Down moves to the next row.
	sp.call("show_tab", 0)
	main.set("_last_tab_ms", -100000)
	main.tab_request(1)
	await _settle(0.4)
	var tbl: DeskTable = null
	for t in (main._pages[1] as Control).find_children("*", "DeskTable", true, false):
		if (t as DeskTable).is_visible_in_tree() and (t as DeskTable).row_count() >= 2:
			tbl = t
			break
	if tbl != null:
		await _key(KEY_TAB)
		var rows: Array = tbl.get("_pool")
		(rows[0] as Control).grab_focus()
		await _key(KEY_DOWN)
		_ok(root.gui_get_focus_owner() == rows[1], "Down moves focus to the next table row")
		var hit := [null]
		var cb := func(id): hit[0] = id
		tbl.row_clicked.connect(cb)
		await _key(KEY_ENTER)
		if is_instance_valid(tbl) and tbl.row_clicked.is_connected(cb):
			tbl.row_clicked.disconnect(cb)
		_ok(hit[0] != null, "Enter on a table row opens it (%s)" % str(hit[0]))
		await _click(Vector2(_view().x - 40, _view().y - 40))
	else:
		_ok(false, "a table on Business to move through")
	await _close_all()
	# Enter on a sidebar section, then Tab: focus goes into the page shown.
	main.set("_last_tab_ms", -100000)
	main.show_page(0)
	await _settle(0.3)
	await _key(KEY_TAB)
	var sbb: Button = sb.button(1)
	sbb.grab_focus()
	await _key(KEY_ENTER)
	await _settle(0.4)
	var inside := false
	for i in 3:
		var fo := root.gui_get_focus_owner()
		if fo != null and (main._pages[1] as Control).is_ancestor_of(fo):
			inside = true
			break
		await _key(KEY_TAB)
	_ok(_current() == 1 and inside, "Enter on a sidebar section moves focus into the page it showed (section %d)" % _current())
	# Tab stays inside an open window.
	kit.sheet("Focus test", "", [{"text": "One", "style": "primary"}, {"text": "Two", "style": "secondary"}])
	await _settle(0.3)
	var sheet_root: Control = kit._stack.back()["root"]
	var kept := true
	for i in 8:
		await _key(KEY_TAB if i < 5 else KEY_DOWN)
		var fo := root.gui_get_focus_owner()
		kept = kept and fo != null and sheet_root.is_ancestor_of(fo)
	_ok(kept, "Tab and the arrows stay inside an open window")
	await _close_all()
	await _click(Vector2(_view().x - 40, _view().y - 40))
	main.show_page(0)
	await _settle(0.2)


func _review_tidy() -> void:
	## 1.12.x: zeros and doubles gone, each back when it has something to say.
	await _close_all()
	await _set_size(_dev("desk-1440"))
	var snap := {}
	for f in ["biz", "shares", "counters"]:
		snap[f] = g.get(f).duplicate(true)
	var cash0: float = g.cash
	# Business: Service all only when a company needs it; shares of income
	# are a column.
	main.show_page(1)
	await _settle(0.2)
	var bp = main.page(1)
	for worn in [false, true]:
		for id in g.biz.keys():
			g.biz[id]["svc"] = worn
			g.biz[id]["cond"] = 0.3 if worn else 1.0
		g.recalc()
		bp.refresh()
		_ok(bp._d_svc_btn.visible == worn and g.needs_service().is_empty() != worn, "Service all shows only when a company needs it (%d need it)" % g.needs_service().size())
	# 1.13: each company's share of the income is in its row's tooltip, not a column.
	var in_tip := true
	for id in g.biz.keys():
		in_tip = in_tip and (g.biz_income(String(id)) <= 0.0 or String(bp._d_row(String(id)).get("tip", "")).contains("% of company income"))
	_ok(in_tip and not BusinessPage._desk_columns("full").any(func(c): return c["key"] in ["share", "type"]), "the table drops Type and Share; the tooltip keeps the share")
	# A new player's Business has no empty chart.
	var biz_was: Dictionary = g.biz
	g.biz = {}
	g.recalc()
	bp.refresh()
	await _settle(0.1)
	var spare_c = bp.find_child("SpareChart", true, false)
	_ok(spare_c != null and not (spare_c as Control).is_visible_in_tree(), "no companies: no empty chart")
	g.biz = biz_was
	g.recalc()
	bp.refresh()
	# Compare's words for demand, from the game's own tag.
	_ok(ComparePage.demand_words("In demand") == "Earning more" and ComparePage.demand_words("Quiet") == "Earning less", "demand reads Earning more or less")
	# Items: the Casino card only for a free night, while the section is shut.
	main.show_page(3)
	await _settle(0.2)
	var ip = main.page(3)
	var cas_keep: Dictionary = g.casino.duplicate(true)
	var rb_keep: Dictionary = g.rebirth.duplicate(true)
	g.casino["night"] = 0
	ip.refresh()
	_ok(not ip._dk_casino.visible, "Items has no Casino card without a free night: the sidebar has the Casino")
	g.rebirth = {"nodes": {}, "earned": 0}
	g._rb_cache = {}
	g.casino["night"] = 1
	ip.refresh()
	_ok(g.night_offered() and not g.casino_open() and ip._dk_casino.is_visible_in_tree() and ip._dk_cas_btn.visible, "a Casino night on offer shows its card and its way in, with the section shut")
	g.casino = cas_keep
	g.rebirth = rb_keep
	g._rb_cache = {}
	g.recalc()
	# Stocks: no "+0%" and no "£0" figures.
	g.shares = {}
	g.counters["dividends_earned"] = 0.0
	g.buy_asset("share", "NRV", minf(g.cash * 0.1, 1000.0))
	var dm = DeskMarket.new("share")
	await _push(dm)
	var caps := func() -> Array: return dm._extra_nodes.filter(func(n): return n.visible).map(func(n): return n.cap.text)
	_ok(not g.shares.is_empty() and not dm._dk_stats[4].visible and not caps.call().has("Best hold bonus") and not caps.call().has("Sector bonus"), "new shares show no zero figures (%s)" % str(caps.call()))
	g.shares["NRV"]["held"] = Data.SHARE_HOLD_DAYS * 86400.0
	g.counters["dividends_earned"] = 500.0
	dm.refresh()
	var div_tip: String = dm._dk_stats[3].tooltip_text
	_ok(not dm._dk_stats[4].visible and div_tip.contains("Paid so far: ") and div_tip.contains("Best hold bonus: "), "paid so far and the hold bonus are in the Dividends tooltip (%s)" % div_tip.c_escape())
	_ok(dm._c_buy.get_parent().get_parent() == dm._c_chart.get_parent() and dm._c_buy.get_parent().get_index() < dm._c_chart.get_index(), "Buy sits above the chart")
	await _close_all()
	for f in snap.keys():
		g.set(f, snap[f])
	g.cash = cash0
	g.recalc()


func _review_quit_casino_backup() -> void:
	## Quit asks first only while a window is open; a shut Casino still
	## shows in the sidebar; a backup goes to a file and back.
	await _close_all()
	await _set_size(_dev("desk-1440"))
	var sb: DeskSidebar = _sidebar()
	var quits := [0]
	var cb := func(): quits[0] += 1
	sb.quit_pressed.connect(cb)
	kit.sheet("Test", "", [{"text": "OK", "style": "primary"}])
	await _settle(0.1)
	sb.call("_on_quit")
	await _settle(0.1)
	var asked: bool = kit.has_open() and String(kit._stack.back().get("alert", "")) == "Quit now?"
	_ok(asked and quits[0] == 0, "Quit with a window open asks first and quits nothing")
	await _close_all()
	sb.quit_pressed.disconnect(cb)
	sb.set_shown(6, false)
	var b6: Button = sb.button(6)
	_ok(b6.visible and not sb.is_shown(6) and sb.is_locked(6) and b6.tooltip_text.contains("Rebirth tree"), "a shut Casino shows in the sidebar, dim, with how it opens")
	sb.set_shown(6, true)
	_ok(sb.is_shown(6) and not sb.is_locked(6), "an open Casino is a section again")
	# Backup to a file and back.
	var dir := ProjectSettings.globalize_path("user://backup_test")
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join(SettingsPage.backup_name())
	var wrote := SettingsPage.save_backup_to(path)
	var f := FileAccess.open(path, FileAccess.READ)
	var text := f.get_as_text() if f != null else ""
	_ok(SettingsPage.backup_words() == "Last backup: today" and not SettingsPage.backup_old(), "a backup stamps the day: %s" % SettingsPage.backup_words())
	_ok(wrote and text.begins_with(g.BACKUP_PREFIX) and SettingsPage.newest_backup(dir) == path, "Save a backup file writes the code (%d chars) and Load finds it" % text.length())
	main.set("_last_tab_ms", -100000)
	main.tab_request(7)
	await _settle(0.3)
	var sp: SettingsPage = main._pages[7]
	sp.load_backup_from(path)
	await _settle(0.1)
	_ok(kit.has_open() and String(kit._stack.back().get("alert", "")) == "Restore?", "Load a backup file asks before it replaces the game")
	await _close_all()
	DirAccess.remove_absolute(path)
	_ok(not SettingsPage.REPORT_WORDS.contains("Claude") and not text.is_empty(), "Report a problem names no app or company")


func _load_devices() -> void:
	var f := FileAccess.open("res://tests/devices.json", FileAccess.READ)
	var data = JSON.parse_string(f.get_as_text()) if f != null else null
	var all: Array = data["devices"] if data is Dictionary else []
	devices = all.filter(func(d): return String(d.get("group", "")) == "desktop")
	var names := devices.map(func(d): return String(d["name"]))
	var need := ["desk-1024", "desk-1440", "desk-1920"]
	_ok(devices.size() >= 7 and need.all(func(n): return names.has(n)), "the desktop sizes load (%d: %s)" % [devices.size(), ", ".join(names)])


static func _longest(list: Array) -> String:
	## The symbol with the longest name in Data.STOCKS or Data.COINS.
	var best: Array = list[0]
	for a in list:
		if String(a[1]).length() > String(best[1]).length():
			best = a
	return String(best[0])


func _fx_meshes() -> void:
	## 1.10.5: Earn's moving scene (SceneFx) keeps its shapes as meshes
	## (FxMesh) and only moves them: once every wing beat has been seen, no
	## new shapes are made while it plays (it made about 40 a frame before).
	var sf = load("res://scripts/scene_fx.gd")
	var fm = load("res://scripts/fx_mesh.gd")
	var was_level: int = sf.force_level
	var was_rm: bool = g.reduce_motion
	sf.force_level = 2
	g.reduce_motion = false
	main.show_page(0)
	await _settle(0.1)
	var layers: Array = main.find_children("*", "Control", true, false).filter(func(c): return c.get_script() == sf)
	for c in layers:
		c._t = 14.2   # the flock is a third of the way across (it crosses 14 s of every 40)
	await _settle(3.0)
	var draws := [0]
	for c in layers:
		c.draw.connect(func(): draws[0] += 1)
	var n0: int = fm.size()
	await _settle(1.5)
	var n1: int = fm.size()
	# A bird entering for the first time may add a wing beat or two: a few
	# new shapes at most, against about 40 a redraw before.
	_ok(n0 > 10 and draws[0] >= 20 and n1 - n0 <= 8, "Earn's moving scene reuses its shapes: %d cached, %d new in %d redraws" % [n0, n1 - n0, draws[0]])
	sf.force_level = was_level
	g.reduce_motion = was_rm
	await _settle(0.1)


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	Engine.max_fps = 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = Array(a.get_slice("=", 1).split(","))
	g = root.get_node("Game")
	kit = root.get_node("Kit")
	_ok(bool(kit.desktop), "Kit.desktop is on (run with -- --desktop)")
	if not bool(kit.desktop):
		print("Failures: ", fails)
		quit(1)
		return
	_load_devices()
	if devices.is_empty():
		print("Failures: ", fails)
		quit(1)
		return
	root.size = Vector2i(1440, 900)
	g.reset_game(true)
	g.unlock_all()   # C1: everything open, as in a game past each unlock
	g._pc_grant(["stocks", "wallet", "miner"])   # 1.7: shares, coins and mining live in PC apps
	load("res://scripts/pc/pc_boot.gd").shown = true   # My PC opens without its start-up screen in the audits
	g.ui["guide_done"] = true
	g.reduce_motion = true
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _settle(0.8)
	# A rich, late game: long names and big numbers everywhere (like devices_test).
	g.cash = 4.56789e15
	for b in Data.BUSINESSES:
		g.open_business(b["id"], Data.business(b["id"])["names"][0])
		g.biz[b["id"]]["units"] = g.capacity(b["id"]) - 3
		g.biz[b["id"]]["stage"] = 6
	g.hire_manager("shop")
	for s in Data.STOCKS:
		g.buy_asset("share", s[0], 3.3e11)
	for c in Data.COINS:
		g.buy_asset("coin", c[0], 3.3e11)
	# The charts open on your biggest holding. Hold most of the longest-named
	# share and coin, so each chart always shows its longest name (with even
	# holdings, random prices picked the name and the fit check was a coin toss).
	g.buy_asset("share", _longest(Data.STOCKS), 3.3e11)
	g.buy_asset("coin", _longest(Data.COINS), 3.3e11)
	for i in Data.PROPERTIES.size():
		g.buy_property(i)
	for nid in ["u_casino", "u_tables", "u_frontier", "u_isles", "u_relics"]:
		g.grant_node(nid)
	g.cash = 4.56789e15
	g.buy_chips(9.87654e12)
	g.deposit(1.23456e13)
	g.buy_miner()
	g.counters["rivals"] = float(Data.RIVALS.size())
	g.streak_unseen = []
	g.away_unseen = false
	g.recalc()
	await _close_all()
	# The charts open on the longest names (the fit audit below relies on it).
	# 1.7: Shares and Crypto are the Stocks and Coin Wallet apps' windows on My PC.
	for sec in [["stocks", Data.STOCKS, "Shares"], ["wallet", Data.COINS, "Crypto"]]:
		main.open_pc(String(sec[0]))
		await _settle(0.6)
		var pcp = main._pages[main.SEC_PC]
		var win = pcp.shell.window_of(String(sec[0])) if pcp != null and pcp.shell != null else null
		var mp = win.app.hosted_page() if win != null else null
		_ok(win != null and win.size.x >= 900.0, "%s: its app opens as a window wide enough for the market (%s)" % [sec[2], str(win.size) if win != null else "none"])
		var want := ""
		for a in sec[1]:
			if String(a[0]) == _longest(sec[1]):
				want = String(a[1])
		var shown: String = String(mp._c_name.text) if mp != null and mp.get("_c_name") != null else ""
		_ok(want != "" and shown == want, "%s: the chart opens on the longest name ('%s', wants '%s')" % [sec[2], shown, want])
		if win != null:
			pcp.shell.close_window(win)
	main.show_page(0)
	await _close_all()
	_min_window()
	await _self_checks()
	for d in devices:
		if not only.is_empty() and not only.has(d["name"]):
			continue
		await _device(d)
		ran += 1
	# Once, whatever --only says (about 20 s).
	await _hover_all()
	await _keys()
	await _wheel_check()
	await _resize()
	await _not_a_port()
	await _one_edge()
	await _horizon_band()
	await _steady_bar()
	await _update_chip()
	await _tree_labels()
	await _shrinks()
	await _shell_apis()
	await _next_buy_paid()
	await _one_payback()
	await _waking_click()
	await _earn_keys()
	await _tip_numbers()
	_auto_scale()
	_dur_cases()
	_track_contrast()
	await _desk_words()
	await _dur_scan()
	await _edge_1366()
	await _rebirth_cards()
	await _sidebar_14()
	await _switch_crisp()
	await _settings_14()
	await _sizes_113()
	await _inspector_113()
	_cash_first()
	await _earn_hero()
	await _fx_meshes()
	await _guide_rings_desk()
	await _fix_14()
	await _orphans()
	await _casino_edge_desk()
	await _review_keys()
	await _map_gone()
	await _review_focus()
	await _review_quit_casino_backup()
	await _review_tidy()
	await _tile_spam_desk()
	await _logo_egg_desk()
	await _smart_spend_desk()   # near the end: it spends, which moves later checks' numbers
	await _quit_check()   # last: the close ends the visit
	_ok(checked > 150 * maxi(1, ran), "the audit looked at enough text and buttons (%d on %d sizes)" % [checked, ran])
	if kit.get("ui_scale") != null:
		kit.set("ui_scale", 1.0)
	kit.set_dp_scale(0.0)
	print("Warnings: %d (desktop layout; they fail once DESK_STRICT is on)" % warns)
	print("Time: %d s" % ((Time.get_ticks_msec() - t0) / 1000))
	print("Failures: ", fails)
	quit(1 if fails > 0 else 0)


func _map_gone() -> void:
	## The town map is gone (v44): no Map in the sidebar, no Map button on
	## Business, no Show on map on Choose a company, no Map panel in Settings,
	## and 0 opens nothing.
	await _close_all()
	await _set_size(_dev("desk-1440"))
	var sb = _sidebar()
	_ok(sb != null and not (sb.get("_btns") as Dictionary).has(15) and not DeskKeys.SECTION_KEYS.has(15) and main.SEC_LAST == 14, "no Map in the sidebar or the keys")
	main.set("_last_tab_ms", -100000)
	main.show_page(1)
	await _settle(0.3)
	_ok(main._pages[1].find_child("MapButton", true, false) == null, "Business: no Map button")
	main.show_page(0)
	await _settle(0.2)
	var cp := load("res://scripts/start_business_page.gd").new() as Page
	await _push(cp)
	_ok(cp.find_child("ShowOnMap", true, false) == null, "Choose a company: no Show on map")
	await _close_all()
	main.tab_request(main.SEC_SETTINGS)
	await _settle(0.3)
	var sp: Control = main._pages[main.SEC_SETTINGS]
	_ok(sp.find_child("MapPanel", true, false) == null and sp.find_child("MapArea", true, false) == null and sp.find_child("MapForget", true, false) == null, "Settings: no Map panel")
	main.set("_last_tab_ms", -100000)
	main.show_page(0)
	await _settle(0.3)
	await _key(KEY_0)
	await _settle(0.3)
	_ok(_current() == 0, "0 opens nothing now (%d)" % _current())
	await _close_all()
	main.show_page(0)
	await _settle(0.2)


static func _all_texts(n: Node, out: Array) -> void:
	if n is Label:
		out.append(String((n as Label).text))
	if n is Button:
		out.append(String((n as Button).text))
	if n is Control and String((n as Control).tooltip_text) != "":
		out.append(String((n as Control).tooltip_text))
	for c in n.get_children():
		_all_texts(c, out)


func _casino_edge_desk() -> void:
	## PC: the Casino company's house edge in its Extras tab: clicks step the
	## draft, Set makes it live, and no text points at the sweet spot.
	await _close_all()
	g.grant_node("u_casino")
	g.cash = 1.0e12
	g.biz.erase("gaming")
	g.open_business("gaming", "Test Casino")
	g.house_seed = 41
	var sweet := int(round(g.house_sweet() * 100.0))
	g.biz["gaming"]["edge"] = 1 if sweet > 20 else 30
	g.biz["gaming"]["ea"] = 0.0
	g.recalc()
	main.show_page(1)
	await _settle(0.2)
	var bd = BusinessDetail.new("gaming")
	await _push(bd)
	bd.show_group(2)
	await _settle(0.3)
	var up: Control = bd.find_child("EdgeUp", true, false)
	var down: Control = bd.find_child("EdgeDown", true, false)
	_ok(up != null and down != null and up.is_visible_in_tree(), "Casino: the house edge stepper shows in Extras")
	if up != null:
		var e0: int = g.house_edge()
		var btn: Control = up if e0 < 20 else down
		var step := 1 if e0 < 20 else -1
		await _click(btn.get_global_rect().get_center())
		await _click(btn.get_global_rect().get_center())
		_ok(bd._edge_l.text == "%d%%" % (e0 + 2 * step) and g.house_edge() == e0 and bd._edge_set.is_visible_in_tree(), "Casino: two clicks step the draft (%s)" % bd._edge_l.text)
		await _click(bd._edge_set.get_global_rect().get_center())
		_ok(g.house_edge() == e0 + 2 * step and g.edge_lock_left() > 0.0, "Casino: Set makes the edge live and locks it (%d%%)" % g.house_edge())
		var texts: Array = []
		_all_texts(bd, texts)
		var leak := ""
		for t in texts:
			var low := String(t).to_lower()
			for w in ["sweet", "best edge", "optimal", "ideal", "peak", "%d%%" % sweet]:
				if low.contains(w):
					leak = String(t)
		_ok(leak == "", "Casino: no text or tooltip hints the sweet spot (%s)" % leak)
	await _close_all()
	g.biz.erase("gaming")
	g.rebirth["nodes"].erase("u_casino")
	g._rb_cache = {}
	g.recalc()
