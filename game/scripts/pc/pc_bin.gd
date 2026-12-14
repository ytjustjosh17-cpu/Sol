class_name PcBin
extends AppWindow
## The Bin: two harmless joke files. Tap one to read it. Empty does nothing:
## the files like it there.

const FILES := [
	["diet_plan_FINAL_v7.txt", "Monday: salad.\nTuesday: salad.\nWednesday: pizza (a salad was nearby)."],
	["get_rich_quick.txt", "Step 1: tap the tower.\nStep 2: keep tapping.\nStep 3: wait a few weeks.\nThat's it. That's the trick."],
]


func _init() -> void:
	super()
	pref_size = Vector2(380, 360)


func build_app() -> void:
	content.add_child(AppWindow.line("2 files", UI.sub()))
	for f in FILES:
		var b := UI.flat_button()
		b.name = "File_" + String(f[0]).get_basename()
		b.custom_minimum_size = Vector2(0, 40 if Kit.desktop else 52)
		var row := HBoxContainer.new()
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 6
		row.add_theme_constant_override("separation", 10)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(row)
		var pic := Page_.new()
		row.add_child(pic)
		var n := UI.label(String(f[0]), Kit.fs_secondary(), UI.TEXT)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n.size_flags_vertical = Control.SIZE_FILL
		n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.add_child(n)
		var body := String(f[1])
		var title := String(f[0])
		b.pressed.connect(func():
			Kit.tick()
			Kit.sheet(title, body, [{"text": "Close", "style": "plain"}]))
		content.add_child(b)
	var empty := UI.secondary_btn("Empty bin")
	empty.name = "EmptyBin"
	empty.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	empty.custom_minimum_size.x = 140
	empty.pressed.connect(func():
		Kit.tick()
		Motion.shake(empty)
		SecretSpot.hit("bin", 5)   # a secret: it never leaves
		Kit.toast("They won't go. They like it here."))
	content.add_child(empty)


## A little text file picture.
class Page_:
	extends Control

	func _init() -> void:
		custom_minimum_size = Vector2(22, 28)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2(2, 1), Vector2(18, 24))
		draw_rect(r.grow(1.0), UI.BG, true)
		draw_rect(r, UI.TEXT, true)
		draw_colored_polygon(PackedVector2Array([Vector2(14, 1), Vector2(20, 7), Vector2(20, 1)]), UI.BG)
		for k in 4:
			draw_rect(Rect2(5, 9 + k * 4, 12, 1), UI.DIM, true)
