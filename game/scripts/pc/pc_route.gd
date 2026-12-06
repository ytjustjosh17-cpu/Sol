class_name PcRoute
extends RefCounted
## One way into the PC from any screen: Earn's PC card, the Invest tab's
## Shares and Crypto cards, and every link that used to open Shares or
## Crypto. It asks main.gd (`open_pc`), which picks the page: My PC's buy
## screen with no PC yet, the app when it is installed, else App Installer
## at that app's row.


static func open(from: Node, app := "") -> void:
	if from == null or not from.is_inside_tree():
		return
	var main := from.get_tree().root.get_node_or_null("Main")
	if main != null and main.has_method("open_pc"):
		main.call("open_pc", app)


static func app_for(kind: String) -> String:
	## The app that holds shares ("share") or coins ("coin").
	return "wallet" if kind == "coin" else "stocks"
