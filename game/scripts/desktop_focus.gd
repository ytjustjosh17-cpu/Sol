class_name DeskFocus
extends Node
## Keyboard focus on a computer (Kit.desktop). The sidebar adds one.
## A mouse player sees nothing new: buttons keep FOCUS_NONE, so a click
## never leaves focus behind (Space still taps the tower, an amount box
## keeps its caret). Tab turns the keyboard on: every button that answers
## the mouse takes focus too, Tab, Shift+Tab and the arrows move it, Enter
## presses it, and a 1 px ring shows where it is. The first mouse press
## turns it off again and puts every button back. Phones never make one.
## main.gd's key function starts it when Tab finds nothing in focus
## (start()); see docs/LAYOUT.md "Keys".

const GROUP := "desk_key_focus"   # buttons this turned on (put back on a click)
const RING_PAD := 2.0

var on := false                   # the keyboard is in use: focus can move and the ring shows
var _ring: Control
var _last_at := Vector2.ZERO       # where the focus last was, and on which page
var _last_scope := 0
var _layer: CanvasLayer


func _ready() -> void:
	# Enter presses a button in focus; Space never does on a computer (it
	# taps the tower, and plays in the casino).
	for ev in InputMap.action_get_events("ui_accept"):
		var k := ev as InputEventKey
		if k != null and k.keycode == KEY_SPACE:
			InputMap.action_erase_event("ui_accept", ev)
	_layer = CanvasLayer.new()
	_layer.name = "FocusRing"
	_layer.layer = 30   # over Kit's dialogs (20)
	add_child(_layer)
	_ring = Ring.new()
	_ring.name = "Ring"
	_layer.add_child(_ring)
	get_tree().node_added.connect(_on_node_added)
	get_viewport().gui_focus_changed.connect(_on_focus_changed)
	set_process(false)


func _input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb != null and mb.pressed:
		if on and not mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
			stop()   # a click, not the wheel
		return
	var k := e as InputEventKey
	if k == null or not k.pressed:
		return
	var menu := _open_menu()
	if menu != null:
		_menu_key(menu, k)
		return
	var f := get_viewport().gui_get_focus_owner()
	if k.keycode == KEY_TAB and not k.ctrl_pressed and not k.alt_pressed:
		if not on and in_game() and f == null:
			return   # a casino game keeps Tab (roulette and sic bo use it)
		_enable()
	elif k.keycode in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT] and f != null and not (f is LineEdit or f is TextEdit):
		_enable()


func start(back := false) -> bool:
	## Tab with nothing in focus: focus the first button of what is on top
	## (a window, else the inspector or the section page; Shift+Tab: the
	## sidebar's open section). False when there is nothing to focus.
	if in_game():
		return false
	_enable()
	var c: Control = null
	if not back:
		c = _nearest() if _last_scope != 0 else null
		if c == null:
			c = _first_in(_scope())
	if c == null:
		var sb := get_parent() as DeskSidebar
		if sb != null:
			c = sb.button(sb.active())
	if c == null:
		return false
	c.grab_focus()
	return true


func _nearest() -> Control:
	## The focused button went away (Claim, once claimed): the next Tab goes on
	## from the live button nearest to it, not from the top of the page.
	var sc := _scope()
	if sc == null or sc.get_instance_id() != _last_scope:
		return null
	var best: Control = null
	var bd := INF
	for n in sc.find_children("*", "BaseButton", true, false):
		var b := n as BaseButton
		if b.focus_mode == Control.FOCUS_NONE or b.disabled or not b.is_visible_in_tree() or b.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			continue
		var d := b.get_global_rect().get_center().distance_squared_to(_last_at)
		if d < bd:
			bd = d
			best = b
	return best


func into_page() -> void:
	## Enter on a sidebar section: focus moves to the page it shows.
	await get_tree().process_frame
	await get_tree().process_frame
	if not on:
		return
	var c := _first_in(_scope())
	if c != null:
		c.grab_focus()


func stop() -> void:
	## A mouse press: the keyboard is put away, buttons go back to how they were.
	on = false
	_last_scope = 0
	var f := get_viewport().gui_get_focus_owner()
	if f != null and f.is_in_group(GROUP):
		f.release_focus()
	for n in get_tree().get_nodes_in_group(GROUP):
		(n as Control).focus_mode = Control.FOCUS_NONE
		n.remove_from_group(GROUP)
	_ring.visible = false
	set_process(false)


func _enable() -> void:
	if on:
		return
	on = true
	_walk(get_tree().root)
	set_process(true)


func _walk(n: Node) -> void:
	# Hidden pages too: Godot never focuses a hidden control, and a section
	# or tab shown later must be reachable at once.
	_wake(n)
	for c in n.get_children():
		_walk(c)


static func wants_focus(n: Node) -> bool:
	## A button that answers the mouse but takes no focus of its own.
	if not n is BaseButton:
		return Lazy.is_inner(n, Lazy.SETTINGS_PAGE, "DeskSlider") and (n as Control).focus_mode == Control.FOCUS_NONE
	var b := n as BaseButton
	return b.focus_mode == Control.FOCUS_NONE and b.mouse_filter != Control.MOUSE_FILTER_IGNORE \
		and not b.has_meta("no_key_focus")


func _wake(n: Node) -> void:
	if wants_focus(n):
		(n as Control).focus_mode = Control.FOCUS_ALL
		n.add_to_group(GROUP)


func _on_node_added(n: Node) -> void:
	if on and n is Control:
		_wake_later.call_deferred(n)   # after its maker has set it up (a switch in a row stops taking the mouse)
		if n is ContextMenu:
			_focus_menu.call_deferred(n)


func _wake_later(n) -> void:   # untyped: a node freed in the same frame can't be passed as a Node
	if on and is_instance_valid(n) and n.is_inside_tree():
		_wake(n)


func _on_focus_changed(c: Control) -> void:
	if not on or c == null:
		return
	# Keep it in view: the nearest scroll view moves to show it.
	var p := c.get_parent()
	var seen := false
	while p != null:
		if p is ScrollContainer and not seen:
			(p as ScrollContainer).ensure_control_visible(c)
			seen = true
		if p.has_method("set_covered"):
			p.emit_signal("drag_started")   # a My PC window behind others comes to the front, as on a click
			break
		p = p.get_parent()


func _process(_d: float) -> void:
	if in_game():
		stop()   # a casino game opened: its keys (arrows, Enter) are its own
		return
	var f := get_viewport().gui_get_focus_owner()
	if on and f != null and f.is_visible_in_tree():
		var sc := _scope()
		_last_at = f.get_global_rect().get_center()
		_last_scope = sc.get_instance_id() if sc != null and sc.is_ancestor_of(f) else 0
	var show := on and f != null and f.is_visible_in_tree() and not has_own_ring(f)
	if _ring.visible != show:
		_ring.visible = show
		if show:
			_ring.queue_redraw()
	if show:
		var ct := f.get_global_transform_with_canvas()
		var r := Rect2(ct.origin, f.size * ct.get_scale())
		var pos := (r.position - Vector2(RING_PAD, RING_PAD)).round()
		var sz := (r.size + Vector2(RING_PAD, RING_PAD) * 2.0).round()
		# Only when it moved or changed size: a redraw every frame kept a
		# still computer drawing at 60 a second while the keyboard was on.
		if _ring.position != pos or _ring.size != sz:
			_ring.position = pos
			_ring.size = sz
			_ring.queue_redraw()


static func has_own_ring(c: Control) -> bool:
	## A button styled by UI.paint draws its own focus ring (UI.focus_ring).
	if not c.has_theme_stylebox("focus"):
		return false
	var sb := c.get_theme_stylebox("focus") as StyleBoxFlat
	return sb != null and not sb.draw_center and sb.border_width_top > 0


func _scope() -> Control:
	## Where Tab starts: the top window, else the inspector's top page or the
	## open section page.
	var stack: Array = Kit.get("_stack")
	if stack != null and not stack.is_empty():
		var top = stack.back().get("root", null)
		if top is Control and is_instance_valid(top):
			return top
	var m := get_parent().get_parent() if get_parent() != null else null
	if m != null:
		var st = m.get("_stack")
		if st is Array and not (st as Array).is_empty() and (st.back() as Control).is_visible_in_tree():
			return st.back()
		var pages = m.get("_pages")
		var cur = m.get("_current")
		if pages is Array and cur is int and int(cur) < (pages as Array).size() and pages[cur] is Control:
			return pages[cur]
	return null


static func _first_in(root: Control) -> Control:
	## The first visible, live button under root, in tree order.
	if root == null or not root.is_visible_in_tree():
		return null
	for c in root.get_children():
		if not c is Control or not (c as Control).visible:
			continue
		var cc := c as Control
		if cc.focus_mode != Control.FOCUS_NONE and not (cc is BaseButton and (cc as BaseButton).disabled) \
				and cc.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			return cc
		var deeper := _first_in(cc)
		if deeper != null:
			return deeper
	return null


func in_game() -> bool:
	## A casino game is showing: its keys are its own.
	return Lazy.casino_game_shown(get_tree())


# ---- the drop-down and right-click menu (ContextMenu) ---------------------------
# ContextMenu keeps every key to itself (Esc closes it). With the keyboard on,
# Up, Down and Tab move through its lines and Enter picks one; this runs
# first, so the menu never sees those keys.

func _open_menu() -> ContextMenu:
	var stack: Array = Kit.get("_stack")
	if stack == null or stack.is_empty():
		return null
	var top = stack.back().get("root", null)
	return top if top is ContextMenu and is_instance_valid(top) else null


static func _menu_items(menu: ContextMenu) -> Array:
	var out: Array = []
	for b in menu.find_children("*", "Button", true, false):
		if (b as Button).is_visible_in_tree() and not (b as Button).disabled:
			out.append(b)
	return out


func _focus_menu(menu: Node) -> void:
	if not on or not is_instance_valid(menu):
		return
	var items := _menu_items(menu as ContextMenu)
	if items.is_empty():
		return
	var pick: Button = items[0]
	for b in items:
		if (b as Button).has_meta("current"):
			pick = b
	pick.focus_mode = Control.FOCUS_ALL
	pick.add_to_group(GROUP)
	pick.grab_focus()


func _menu_key(menu: ContextMenu, k: InputEventKey) -> void:
	var items := _menu_items(menu)
	var step := 0
	match k.keycode:
		KEY_UP:
			step = -1
		KEY_DOWN:
			step = 1
		KEY_TAB:
			step = -1 if k.shift_pressed else 1
		KEY_ENTER, KEY_KP_ENTER:
			var f := get_viewport().gui_get_focus_owner()
			if f is Button and items.has(f) and not k.echo:
				Game.note_input(k)
				get_viewport().set_input_as_handled()
				(f as Button).pressed.emit()
			return
		_:
			return
	if items.is_empty():
		return
	Game.note_input(k)
	get_viewport().set_input_as_handled()
	_enable()
	var f := get_viewport().gui_get_focus_owner()
	var i := items.find(f)
	var j := 0 if i < 0 and step > 0 else (items.size() - 1 if i < 0 else (i + step + items.size()) % items.size())
	var b: Button = items[j]
	b.focus_mode = Control.FOCUS_ALL
	b.add_to_group(GROUP)
	b.grab_focus()


class Ring:
	extends Control
	## The keyboard's ring: 1 px of TEXT just outside the button in focus.
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false

	func _draw() -> void:
		var sb := UI.focus_ring(6)
		sb.expand_margin_left = 0
		sb.expand_margin_right = 0
		sb.expand_margin_top = 0
		sb.expand_margin_bottom = 0
		draw_style_box(sb, Rect2(Vector2.ZERO, size))
