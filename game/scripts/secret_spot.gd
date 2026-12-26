class_name SecretSpot
extends Control
## A hidden spot to tap: N taps in a row (each within GAP_MS of the last) find
## a secret (Game.find_secret). It never looks or reacts like a button: a spot
## that reacts would give the secret away. A press that moves more than SLOP is
## a scroll, not a tap. Put one over something with SecretSpot.over(); count
## taps by hand (a place inside a drawing) with SecretSpot.hit() and
## SecretSpot.reset().

const GAP_MS := 1500
const SLOP := 14.0

static var _n := {}      # secret id -> taps so far
static var _last := {}   # secret id -> time of the last tap (ms)

var id := ""
var taps := 5
var _down := Vector2.ZERO
var _armed := false


static func over(parent: Control, secret_id: String, count := 5) -> SecretSpot:
	## A spot filling `parent` (taps still reach what is under it).
	var s := SecretSpot.new()
	s.id = secret_id
	s.taps = count
	s.name = "Secret_" + secret_id
	s.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	s.mouse_filter = Control.MOUSE_FILTER_PASS
	Kit.watch(s)
	parent.add_child(s)
	return s


static func hit(secret_id: String, count: int, now_ms := -1) -> bool:
	## One tap on the spot. True on the tap that finds the secret.
	var ms := Time.get_ticks_msec() if now_ms < 0 else now_ms
	var n := int(_n.get(secret_id, 0))
	n = n + 1 if ms - int(_last.get(secret_id, -100000)) <= GAP_MS else 1
	_last[secret_id] = ms
	if n < count:
		_n[secret_id] = n
		return false
	_n[secret_id] = 0
	return Game.find_secret(secret_id)


static func reset(secret_id: String) -> void:
	_n[secret_id] = 0


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var e := event as InputEventMouseButton
		if e.pressed:
			_down = e.position
			_armed = true
		elif _armed:
			_armed = false
			if e.position.distance_to(_down) <= SLOP and not Kit.stray(self):
				hit(id, taps)
