extends Node
## The first autoload (speed round 2): it loads every script the first
## screen needs in ONE load. Godot forgets the scripts it has parsed after
## each load, so loading the autoloads and main one by one parsed
## game_state.gd (14 thousand lines) again each time. It draws nothing; in
## a browser it also adds web_page.gd (1.13). Test runs (-s) skip it: they load what they name.
## See docs/PERFORMANCE.md "Start-up".

static var held: Script = null   # keeps them loaded until the game has them


func _init() -> void:
	for a in OS.get_cmdline_args():
		if a == "-s" or a == "--script":
			return
	# Only a guess for speed: with the wrong one the rest loads when first named.
	held = load("res://scripts/bundle_start_desk.gd" if OS.has_feature("desktop") else "res://scripts/bundle_start.gd")


func _ready() -> void:
	if OS.has_feature("web"):   # 1.13: the page's keyboard lift and layout bar (by path: only a browser compiles it)
		_web_page.call_deferred()


func _web_page() -> void:
	add_child(load("res://scripts/web_page.gd").new())
