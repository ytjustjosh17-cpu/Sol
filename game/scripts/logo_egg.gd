class_name LogoEgg
extends Control
## The Sol logo as a quiet easter egg: ten taps in a row (each within
## GAP_MS of the last) find a secret and offer a gift of 5% of net worth,
## once per rebirth run (Data.EGG_LOGO_*). Put one over a logo: the PC sidebar's mark, the
## phone's mark at the foot of Settings. It is not a button (no hover, no
## press look): a logo that reacts would give the secret away.

const GAP_MS := 1200
const SLOP := 14.0   # a press that moves further is a scroll, not a tap

static var _n := 0
static var _last_ms := -100000

var _down := Vector2.ZERO
var _armed := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS   # a scroll list under it still scrolls


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var e := event as InputEventMouseButton
		if e.pressed:
			_down = e.position
			_armed = true
		elif _armed:
			_armed = false
			if e.position.distance_to(_down) <= SLOP:
				tap()


static func tap() -> void:
	var ms := Time.get_ticks_msec()
	_n = _n + 1 if ms - _last_ms <= GAP_MS else 1
	_last_ms = ms
	if _n < Data.EGG_LOGO_TAPS:
		return
	_n = 0
	if not Game.logo_egg_ready():
		Kit.toast("Already claimed this run")
		return
	var v := Game.logo_egg_amount()
	Kit.sheet("You found a secret", "A gift once a run: %d%% of your net worth." % int(roundf(Data.EGG_LOGO_SHARE * 100.0)), [
		{"text": "Claim %s" % Game.money_short(v), "style": "primary", "call": func():
			var got := Game.claim_logo_egg(v)
			if got > 0.0:
				Kit.sound("buy")
				Kit.toast("+%s · Secret gift" % Game.money_short(got), true)
				Game.flush_changes()},
		{"text": "Later", "style": "plain"}])
