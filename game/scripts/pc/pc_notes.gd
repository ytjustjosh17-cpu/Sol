class_name PcNotes
extends AppWindow
## Notepad (free): a few short tips on ruled lines.

const TIPS := [
	"Buy apps in App Installer.",
	"Better parts mine faster.",
	"A hot PC slows down. Cooling helps.",
	"Faster internet, faster installs.",
	"%s a part in My Computer to upgrade it.",   # Tap (a phone) or Click (a computer)
]


func _init() -> void:
	super()
	pref_size = Vector2(380, 380)


func build_app() -> void:
	content.add_theme_constant_override("separation", 0)
	var head := AppWindow.heading("Tips")
	content.add_child(head)
	SecretSpot.over(head, "notes", 5)   # a secret
	for t in TIPS:
		var l := Ruled.new()
		var tx := String(t)
		if tx.contains("%s"):
			tx = tx % ("Click" if Kit.desktop else "Tap")
		var tl := AppWindow.line(tx, UI.TEXT, Kit.fs_body())
		l.add_child(tl)
		content.add_child(l)


## One ruled line of the pad: the words sit on a faint rule.
class Ruled:
	extends MarginContainer

	func _init() -> void:
		add_theme_constant_override("margin_top", 10)
		add_theme_constant_override("margin_bottom", 6)
		draw.connect(func(): draw_rect(Rect2(0, size.y - 1.0, size.x, 1.0), UI.RAISED, true))
