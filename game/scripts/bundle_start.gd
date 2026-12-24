extends RefCounted
## What the first screen needs, in one load (boot.gd). Not named anywhere
## else, and holds no code.
const PARTS := [preload("res://scripts/game_log.gd"), preload("res://scripts/game_save.gd"),
	preload("res://scripts/ui_kit.gd"), preload("res://scripts/updater.gd"), preload("res://scripts/main.gd")]
