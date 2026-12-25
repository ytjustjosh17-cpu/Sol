class_name PcApps
extends RefCounted
## Which window each app id opens. The built-in apps are listed here; other
## helpers add theirs without editing this file:
##   PcApps.register("stocks", func(): var w := AppWindow.new(); w.app_id = "stocks"; w.host_page(...); return w)
## An installed app with nothing registered yet shows a short "Opens soon".

static var _extra := {}   # id -> Callable returning an AppWindow
# The least each app's window can be resized to on a computer (1.8): below
# this its content stops reading well. Apps not listed keep AppWindow's.
const MIN_SIZE := {
	"stocks": Vector2(760, 480), "wallet": Vector2(760, 480), "miner": Vector2(420, 420),
	"camera": Vector2(420, 420), "editor": Vector2(440, 420), "tube": Vector2(420, 420), "mail": Vector2(400, 380),
	"pip": Vector2(400, 480), "installer": Vector2(380, 320), "computer": Vector2(440, 460), "personalise": Vector2(360, 360), "speed": Vector2(360, 420),
	"landfall": Vector2(520, 560), "studio": Vector2(410, 420),
}
static var _game_apps := false


static func register(id: String, factory: Callable) -> void:
	_extra[id] = factory


static func _register_game_apps() -> void:
	## Stocks and Coin Wallet host the game's own Shares and Crypto pages
	## (InvestPage.app_page: one market, no tabs); Crypto Miner is PcMiner.
	## Registered on the first make(), so the game, tests and shots all get them.
	if _game_apps:
		return
	_game_apps = true
	register("stocks", func() -> AppWindow: return market("share"))
	register("wallet", func() -> AppWindow: return market("coin"))
	register("miner", func() -> AppWindow: return PcMiner.new())


static func market(kind: String) -> AppWindow:
	## A window round the Shares ("share") or Crypto ("coin") page. A
	## computer's is wide enough for the market beside its chart.
	var w := AppWindow.new()
	w.app_id = PcRoute.app_for(kind)
	w.pref_size = Vector2(1120, 720) if Kit.desktop else Vector2(440, 640)
	w.host_page(InvestPage.app_page(kind))
	return w


static func make(id: String) -> AppWindow:
	var a: AppWindow = _make(id)
	if MIN_SIZE.has(id):
		a.min_size = a.min_size.max(MIN_SIZE[id])
	return a


static func _make(id: String) -> AppWindow:
	_register_game_apps()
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
		"camera":
			a = PcCamera.new()
		"editor":
			a = PcEditor.new()
		"tube":
			a = PcTube.new()
		"studio":
			a = PcStudio.new()
		"mail":
			a = PcMail.new()
		"personalise":
			a = PcPersonalise.new()
		"pip":
			a = PcPip.new()
		"landfall":
			a = PcLandfall.new()
		_:
			a = Soon.new()
	a.app_id = id
	return a


## An app whose screen lands later (the video apps in 1.7 step 2).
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
