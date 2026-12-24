extends "res://scripts/bundle_start.gd"
## bundle_start.gd and the computer's frame (sidebar, top bar, Earn dashboard).
const DESK_PARTS := [preload("res://scripts/desktop_sidebar.gd"), preload("res://scripts/desktop_top_bar.gd"),
	preload("res://scripts/desktop_keys.gd"), preload("res://scripts/earn_desk.gd")]
