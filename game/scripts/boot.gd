extends Node
## The first autoload (speed round 2): it loads every script the first
## screen needs in ONE load. Godot forgets the scripts it has parsed after
## each load, so loading the autoloads and main one by one parsed
## game_state.gd (14 thousand lines) again each time. It draws and does
## nothing else. Test runs (-s) skip it: they load what they name.
## See docs/PERFORMANCE.md "Start-up".

static var held: Script = null   # keeps them loaded until the game has them


func _init() -> void:
	for a in OS.get_cmdline_args():
		if a == "-s" or a == "--script":
			return
	# Only a guess for speed: with the wrong one the rest loads when first named.
	held = load("res://scripts/bundle_start_desk.gd" if OS.has_feature("desktop") else "res://scripts/bundle_start.gd")
