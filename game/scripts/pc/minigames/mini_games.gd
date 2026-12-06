class_name MiniGames
extends RefCounted
## The Camera's six recording mini-games (PLAN_1.7.md section 7): their ids,
## names, a random pick and a maker. Each is a MiniGame (mini_game.gd).

const IDS := ["steady", "focus", "take", "light", "sound", "beat"]
const NAMES := {
	"steady": "Steady shot",
	"focus": "Focus pull",
	"take": "Perfect take",
	"light": "Lighting",
	"sound": "Sound check",
	"beat": "Cut on the beat",
}
const SCRIPTS := {
	"steady": "res://scripts/pc/minigames/steady_shot.gd",
	"focus": "res://scripts/pc/minigames/focus_pull.gd",
	"take": "res://scripts/pc/minigames/perfect_take.gd",
	"light": "res://scripts/pc/minigames/lighting.gd",
	"sound": "res://scripts/pc/minigames/sound_check.gd",
	"beat": "res://scripts/pc/minigames/cut_beat.gd",
}
static var names: Dictionary = NAMES


static func pick(rng: RandomNumberGenerator, last_id := "") -> String:
	## A random game, never the one just played.
	var pool: Array = IDS.filter(func(x): return x != last_id)
	return String(pool[rng.randi_range(0, pool.size() - 1)])


static func make(id: String) -> MiniGame:
	## A fresh game, ready for setup() and start(); null for an unknown id.
	if not SCRIPTS.has(id):
		return null
	var s: GDScript = load(SCRIPTS[id])
	return s.new() as MiniGame
