class_name PcApps
extends RefCounted
## Which window each app id opens. The built-in apps are listed here; other
## helpers add theirs without editing this file:
##   PcApps.register("stocks", func(): var w := AppWindow.new(); w.app_id = "stocks"; w.host_page(...); return w)
## An installed app with nothing registered yet shows a short "Opens soon".

static var _extra := {}   # id -> Callable returning an AppWindow


static func register(id: String, factory: Callable) -> void:
	_extra[id] = factory


static func make(id: String) -> AppWindow:
	if _extra.has(id):
		var w = (_extra[id] as Callable).call()
		if w is AppWindow:
			(w as AppWindow).app_id = id
			return w
	var a: AppWindow
	match id:
		"installer":
			a = PcInstaller.new()
		"computer":
			a = PcComputer.new()
		"speed":
			a = PcSpeedTest.new()
		"bin":
			a = PcBin.new()
		"notes":
			a = PcNotes.new()
		_:
			a = Soon.new()
	a.app_id = id
	return a


## An app whose screen lands later (helper D wires Stocks, Coin Wallet and the
## Miner into the PC).
class Soon:
	extends AppWindow

	func _init() -> void:
		super()
		pref_size = Vector2(360, 260)

	func build_app() -> void:
		var pic := PcIcons.View.new(app_id, 48.0, String(PcApi.app(app_id).get("icon", "")))
		pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		content.add_child(pic)
		var t := AppWindow.heading(PcApi.app_name(app_id))
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		content.add_child(t)
		var l := AppWindow.line("Opens soon.", UI.sub())
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		content.add_child(l)
