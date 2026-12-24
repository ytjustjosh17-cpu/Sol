class_name TwoColMove
extends RefCounted
## A wide page area (Kit.wide) for a page with a picture or summary and a
## list: the summary stays in a left column and the list fills the right, so
## the list shows without scrolling past the picture first. In one column the
## same nodes go back into the page's column in their old order. Nothing is
## rebuilt. Pages call apply(Kit.wide) once after building.

var _body: VBoxContainer
var _left: Array
var _right: Array
var _order: Array = []   # body children in their upright order
var _split: HBoxContainer
var _lcol: VBoxContainer
var _rcol: VBoxContainer
## Side by side only when the content gets at least this many units across
## both columns; 0 = whenever Kit.wide.
var min_content := 0.0


func _init(body: VBoxContainer, left: Array, right: Array, left_ratio := 0.42) -> void:
	_body = body
	_left = left
	_right = right
	_split = HBoxContainer.new()
	_split.add_theme_constant_override("separation", 16)
	_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var gap := body.get_theme_constant("separation")
	_lcol = VBoxContainer.new()
	_lcol.add_theme_constant_override("separation", gap)
	_lcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lcol.size_flags_stretch_ratio = left_ratio
	_rcol = VBoxContainer.new()
	_rcol.add_theme_constant_override("separation", gap)
	_rcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rcol.size_flags_stretch_ratio = 1.0 - left_ratio
	_split.add_child(_lcol)
	_split.add_child(_rcol)
	# Upright the split waits hidden at the end of the page's column (1.11.2:
	# it used to wait outside the tree, 3 orphan nodes for as long as the
	# page lived); it goes with the page.
	_split.visible = false
	body.add_child(_split)
	Kit.layout_changed.connect(_on_layout)
	body.tree_exiting.connect(func():
		if Kit.moving_pages:
			return   # r6: moved on a turn: it keeps laying out
		if Kit.layout_changed.is_connected(_on_layout):
			Kit.layout_changed.disconnect(_on_layout))


func _on_layout(_l: bool) -> void:
	if is_instance_valid(_body) and is_instance_valid(_split):
		apply(Kit.wide if min_content <= 0.0 else Kit.two_cols_for(min_content))


func apply(land: bool) -> void:
	if not is_instance_valid(_split):
		return
	if land and not _split.visible:
		_order = _body.get_children()
		_order.erase(_split)
		var at := -1
		for n in _left + _right:
			if n != null and n.get_parent() == _body:
				var i := (n as Node).get_index()
				at = i if at < 0 else mini(at, i)
		if at < 0:
			return
		for n in _left:
			_move(n, _lcol)
		for n in _right:
			_move(n, _rcol)
		if _split.get_parent() != _body:
			_move(_split, _body)
		_body.move_child(_split, mini(at, _body.get_child_count() - 1))
		_split.visible = true
	elif not land and _split.visible:
		_split.visible = false
		for n in _left + _right:
			if n != null and is_instance_valid(n) and n.get_parent() != _body:
				n.get_parent().remove_child(n)
				_body.add_child(n)
		# Back in the upright order, the hidden split last.
		var i := 0
		for n in _order:
			if is_instance_valid(n) and n.get_parent() == _body:
				_body.move_child(n, i)
				i += 1
		_body.move_child(_split, -1)


func _move(n: Node, to: Container) -> void:
	if n == null or not is_instance_valid(n):
		return
	if n.get_parent() != null:
		n.get_parent().remove_child(n)
	to.add_child(n)
