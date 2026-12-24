class_name NextPair
extends HBoxContainer
## The Next row's two directions, side by side: what pays back quickest and
## what adds the most income, each with its gain and its wait
## (Game.next_step()["pair"]). Hidden while there is only one thing to say.

signal picked(target: String)

var _b: Array = []        # [Button, title, text, line] twice
var _at: Array = ["", ""]


func _init() -> void:
	name = "NextPair"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 8)
	for i in 2:
		var b := Button.new()
		b.name = "Pair%d" % i
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_stretch_ratio = 1.0
		b.clip_contents = true
		var r := Kit.radius() if Kit.desktop else 16
		for st in ["normal", "hover", "focus", "disabled", "pressed"]:
			var fill: Color = UI.PANEL
			if st == "hover" and Kit.desktop:
				fill = UI.hover_of(UI.PANEL)
			elif st == "pressed":
				fill = UI.PANEL.lerp(UI.RAISED, 0.7)
			b.add_theme_stylebox_override(st, UI.box(fill, r))
		b.pressed.connect(func(): picked.emit(String(_at[i])))
		Kit.press_fx(b)
		add_child(b)
		var m := MarginContainer.new()
		m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for side in ["left", "right"]:
			m.add_theme_constant_override("margin_" + side, 12)
		b.add_child(m)
		var v := VBoxContainer.new()
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_theme_constant_override("separation", 0)
		m.add_child(v)
		var ls: Array = [b]
		for k in 3:
			var l := UI.label("", Kit.fs_caption(), UI.TEXT if k == 1 else UI.sub(), k == 1)
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			l.clip_text = true
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			v.add_child(l)
			ls.append(l)
		_b.append(ls)


func set_pair(p: Array) -> bool:
	## Shows these two directions, or hides with []. True when it appeared or went.
	var on := p.size() == 2
	for i in (2 if on else 0):
		var d: Dictionary = p[i]
		var e: Array = _b[i]
		_at[i] = String(d["target"])
		var words := [String(d["title"]), String(d["text"]), Game.pair_line(d)]
		for k in 3:
			if (e[k + 1] as Label).text != words[k]:
				(e[k + 1] as Label).text = words[k]
		if Kit.desktop:
			(e[0] as Button).tooltip_text = "%s · %s\nClick to go there" % [words[1], Game.money_short(float(d["cost"]))]
	if on == visible:
		return false
	visible = on
	return true
