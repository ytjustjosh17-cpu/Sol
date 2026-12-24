class_name MiniGame
extends Control
## A recording mini-game for the Camera app (1.7, PLAN_1.7.md section 7).
##
## The host makes one (MiniGames.make(id)), adds it to its window, calls
## setup(calm, bonus) and start(), and waits for `finished(score)` (0 to 100,
## the recording quality). The round is a 3-2-1 count, about 20 to 40 s of
## play and a short result card ("Great take", 86); `finished` fires once, as
## the card ends, and never later than MAX_S of game time after start().
##
## Pure: it knows nothing about Game. Everything runs on one simulated clock,
## advance(dt), called from _process unless `manual` is set (tests drive it
## frame by frame). Reduce motion, the seed, sounds and the input note are
## set by the host (reduced, seed_n, sound_hook, input_hook); with no hook a
## sound goes to Kit.sound().
##
## Calm (Settings or the Camera's switch) slows everything by about 40%
## (CALM_SPEED) and widens every window (CALM_WIDE).
##
## Looks like an old camcorder's viewfinder: corner marks, a red REC dot (the
## one red on screen), a timecode, a thin bar for the time left and one
## instruction line with an icon. A subclass draws its stage (and its control
## strip, if it has one) and reacts to presses, drags, releases, Space, the
## arrow keys and the mouse wheel.
##
## 1.8 (PLAN_1.8.md part 3): rounds are short (about 18 s of play); every
## input answers at once (hit() pops a word, rings and ticks; zone() counts
## time held in the green); a streak builds and shows; a twist turns up part
## way (announce()); a computer shows its keys (key_hint); and a tap's time
## is its press, not the next frame (press_pt()). The effects run on the
## game's own clock, so with Reduce motion they fade but never move or grow.

signal finished(score: int)

const COUNT_S := 3.0        # the 3-2-1
const RESULT_S := 1.8       # the result card, then `finished`
const MAX_S := 45.0         # hard cap from start() to `finished`, calm included
const CALM_SPEED := 0.6     # calm: everything moves at 60%
const CALM_WIDE := 1.4      # calm: every window 40% wider
const COUNT_FS := 88        # the 3-2-1 figure (off the scale, like Sic Bo's total)
const MIN_TAP := 48.0       # every control at least this, each way

enum { IDLE, COUNT, PLAY, RESULT, DONE }

var id := ""
var hint := ""              # the one instruction line (few words)
var hint_icon := "hand-tap" # an Icon kind beside it (a computer: never the hand)
var how := ""               # How to play, one line, shown over the 3-2-1
var uses_key := false       # Space acts as the tap (and hold) key
var chip_left := false      # the streak shows top left (the top right is the game's)
var uses_arrows := false    # the arrow keys steer (held: `arrows`, pressed: _arrow())
var key_hint := ""          # a computer: its keys at the stage's top left ("Space:hold"; caps split by |, < > ^ v draw arrow keys)
var play_len := 18.0        # seconds of play (games that end on their own may end sooner)

var calm := false
var bonus := 0.0            # webcam and mic: +10% is 0.1 (multiplies, so a blank take stays blank)
var spd := 1.0              # CALM_SPEED in calm
var wide := 1.0             # CALM_WIDE in calm
var manual := false         # tests: no _process, call advance()
var reduced := false        # Reduce motion: no blinking, pulsing or scaling (still playable)
var seed_n := -1            # -1: a random round
var sound_hook := Callable()   # func(name: String); none: Kit.sound(name)
var input_hook := Callable()   # func(event): called before Space is taken (the host's Game.note_input)

var state := IDLE
var t := 0.0                # game time since start()
var pt := 0.0               # play time
var raw := 0.0              # 0..1 when play ends
var score := 0
var finished_count := 0     # tests: `finished` fires exactly once
var rng := RandomNumberGenerator.new()
var test_lag := 0.0         # tests (manual clock): how long after the last frame a press lands

# Feedback (1.8): words that pop where you hit, rings, the streak, a banner.
const POP_S := 0.8          # a popped word's life
const RING_S := 0.45        # a hit's ring
const BANNER_S := 1.8       # a twist's banner
const PRESS_MAX := 0.034    # press_pt(): at most two frames after the last one (a hitch is not credit)
const STREAK_STEP := 2.0    # zone games: seconds in the green for each step of the streak
var streak := 0
var best_streak := 0
var hits := {}              # grade word -> count, for the result line
var arrows := Vector2.ZERO  # arrow keys held (x: left/right, y: up/down, screen way)
var _pops: Array = []       # [text, pos (game coords), t0, colour, big]
var _rings: Array = []      # [pos, t0, radius, colour]
var _banner := ""
var _banner_t := -10.0
var _zone_t := 0.0          # zone games: time in the green this stretch
var _out_t := 0.0           # and out of it
var _tick_us := 0           # wall clock of the last advance (a press lands after it)
var _arrow_keys := {}       # keycode -> held

var stage_rect := Rect2()   # where the game is shown (local coords)
var ctrl_rect := Rect2()    # a control strip (empty for tap-anywhere games)
var _down := false
var _down_pos := Vector2.ZERO
var _stage: Control
var _ctrl: Control
var _over: Control
var _hint_row: HBoxContainer
var _hint_icon: Icon
var _hint_lbl: Label
var _count_lbl: Label
var _card: PanelContainer
var _card_word: Label
var _card_score: Label
var _card_bar: Control
var _card_note: Label
var _how: Control            # How to play, drawn (a wrapped label sized itself to the whole stage)
var _top_h := 40.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	clip_contents = true
	_stage = _layer(func(): _draw_stage(_stage, Rect2(Vector2.ZERO, _stage.size)))
	_stage.clip_contents = true
	_ctrl = _layer(func(): _draw_ctrl(_ctrl, Rect2(Vector2.ZERO, _ctrl.size)))
	_over = _layer(_draw_over)
	resized.connect(_layout)


func _layer(f: Callable) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(f)
	add_child(c)
	return c


func _ready() -> void:
	_hint_row = HBoxContainer.new()
	_hint_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_hint_row.add_theme_constant_override("separation", 8)
	_hint_icon = Icon.new(hint_icon, UI.TEXT, 22.0)
	_hint_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hint_row.add_child(_hint_icon)
	_hint_lbl = UI.label(hint, Kit.fs_body(), UI.TEXT, true)
	_hint_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint_row.add_child(_hint_lbl)
	add_child(_hint_row)
	_count_lbl = UI.display("3", COUNT_FS, UI.TEXT)
	_count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_count_lbl.visible = false
	add_child(_count_lbl)
	# How to play: one line over the stage while the 3-2-1 runs.
	_how = Control.new()
	_how.name = "HowToPlay"
	_how.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_how.draw.connect(_draw_how)
	_how.visible = false
	add_child(_how)
	_card = PanelContainer.new()
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_theme_stylebox_override("panel", UI.box(UI.PANEL, Kit.radius(), 28, 20))
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 6)
	_card_word = UI.label("", Kit.fs_body(), UI.SUB, true)
	_card_word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_card_word)
	_card_score = UI.display("0", Kit.fs_title() * 2 if not Kit.desktop else 56, UI.TEXT)   # desktop-ok
	_card_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_card_score)
	_card_bar = Control.new()
	_card_bar.custom_minimum_size = Vector2(160, 3)
	_card_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_bar.draw.connect(func():
		var w := _card_bar.size.x
		_card_bar.draw_rect(Rect2(0, 0, w, 3), UI.TRACK)
		_card_bar.draw_rect(Rect2(0, 0, w * clampf(score / 100.0, 0.0, 1.0), 3), UI.TEXT))
	v.add_child(_card_bar)
	_card_note = UI.label("", Kit.fs_caption(), UI.SUB)
	_card_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card_note.visible = false
	v.add_child(_card_note)
	_card.add_child(v)
	_card.visible = false
	add_child(_card)
	_layout()


# ---- the host's side --------------------------------------------------------

func setup(is_calm: bool, bonus_frac: float) -> void:
	## Calm slows the game and widens its windows; the bonus (webcam and mic,
	## 0.1 = +10%) multiplies the score, capped at 100.
	calm = is_calm
	bonus = maxf(0.0, bonus_frac)
	spd = CALM_SPEED if calm else 1.0
	wide = CALM_WIDE if calm else 1.0
	reduced = Motion.reduced()   # read once here; the host or a test may set it after


func start() -> void:
	if seed_n >= 0:
		rng.seed = seed_n
	else:
		rng.randomize()
	state = COUNT
	t = 0.0
	pt = 0.0
	raw = 0.0
	score = 0
	streak = 0
	best_streak = 0
	hits = {}
	_pops = []
	_rings = []
	_banner = ""
	_banner_t = -10.0
	_zone_t = 0.0
	_out_t = 0.0
	arrows = Vector2.ZERO
	_arrow_keys = {}
	_reset()
	_layout()
	_sync_overlay()
	queue_redraw()


func _process(delta: float) -> void:
	if _key_held and not key_ok():
		_let_key_go()   # its window went behind another: Space is let go
	if not _arrow_keys.is_empty() and not key_ok():
		_arrow_keys = {}
		_sync_arrows()
	if not manual and state != IDLE and state != DONE:
		advance(minf(delta, 0.1))   # a long hitch never skips a whole take


func advance(dt: float) -> void:
	## One step of the round's clock.
	if state == IDLE or state == DONE:
		return
	_tick_us = Time.get_ticks_usec()
	t += dt
	match state:
		COUNT:
			if t >= COUNT_S:
				state = PLAY
				_begin()
				if _down:
					_press(_down_pos)   # held through the count (Sound check)
		PLAY:
			pt += dt
			_step(dt)
			if _over_now() or pt >= play_len or pt >= MAX_S - COUNT_S - RESULT_S - 0.5:
				_end_play()
		RESULT:
			if t - _result_at >= RESULT_S:
				_finish()
	_sync_overlay()
	queue_redraw()
	_stage.queue_redraw()
	_ctrl.queue_redraw()
	_over.queue_redraw()


var _result_at := 0.0


func _end_play() -> void:
	raw = clampf(_quality(), 0.0, 1.0)
	score = final_score(raw)
	state = RESULT
	_result_at = t
	_card_word.text = word_for(score)
	_card_score.text = str(score)
	_card_note.text = result_note()
	_card_note.visible = _card_note.text != ""
	_card_bar.queue_redraw()
	_sfx("buy" if score >= 65 else "tap")


const TOP := 0.98   # 1.9.2: play this good (or better) is a 100: a near-perfect take reads as perfect


func final_score(r: float) -> int:
	## 0..100 from the play's 0..1, the bonus included.
	return clampi(roundi(clampf(r / TOP, 0.0, 1.0) * 100.0 * (1.0 + bonus)), 0, 100)


func _finish() -> void:
	if state == DONE:
		return
	state = DONE
	finished_count += 1
	finished.emit(score)


static func word_for(s: int) -> String:
	if s >= 85:
		return "Great take"
	if s >= 65:
		return "Good take"
	if s >= 40:
		return "Fair take"
	return "Rough take"


func result_note() -> String:
	## The card's small line under the score: the best streak, and calm.
	var bits: Array = []
	if best_streak >= 2:
		bits.append("Best streak %d" % best_streak)
	var note := _note()
	if note != "":
		bits.push_front(note)
	if calm:
		bits.append("Calm")
	return " · ".join(bits)


func _note() -> String:
	## A game's own words for the card ("4 of 5 takes perfect"); none by default.
	return ""


# ---- feedback ---------------------------------------------------------------

static func grade_word(q: float) -> String:
	if q >= 0.97:
		return "Perfect"
	if q >= 0.75:
		return "Great"
	if q >= 0.45:
		return "Good"
	if q > 0.0:
		return "Close"
	return "Miss"


func hit(q: float, at: Vector2, why := "") -> void:
	## One judged tap: a word pops where it landed (game coords), a ring on
	## a great one, a tick, and the streak grows (Great or better) or ends
	## (under Good).
	var w := grade_word(q)
	hits[w] = int(hits.get(w, 0)) + 1
	if q >= 0.75:
		streak += 1
		best_streak = maxi(best_streak, streak)
	elif q < 0.45:
		streak = 0
	var col := UI.UP if q >= 0.75 else (UI.TEXT if q >= 0.45 else UI.SUB)
	var txt := w
	if streak >= 3 and q >= 0.75:
		txt = "%s ×%d" % [w, streak]
	elif why != "" and q < 0.97:
		txt = "%s · %s" % [w, why]   # "Good · late": which way to fix it
	pop(txt, at, col, q >= 0.97)
	if q >= 0.75:
		ring(at, 26.0 if q >= 0.97 else 18.0, col)
	if q >= 0.97:
		_sfx("crit")
	elif q > 0.0:
		_sfx("tap")
	if q >= 0.75:
		_buzz("light" if q >= 0.97 else "selection")   # felt too, on a muted phone


func zone(in_now: bool, dt: float, at: Vector2) -> void:
	## A hold-it-there game, every frame: time in the green builds the
	## streak a step every STREAK_STEP seconds (a word and a tick each), and
	## a short slip (under 0.4 s) keeps it.
	if in_now:
		if _out_t >= 0.4 and pt > 0.5:
			pop("In", at, UI.TEXT, false)
		_out_t = 0.0
		_zone_t += dt
		if _zone_t >= STREAK_STEP:
			_zone_t -= STREAK_STEP
			streak += 1
			best_streak = maxi(best_streak, streak)
			pop("Steady" if streak < 3 else "Steady ×%d" % streak, at, UI.UP, streak >= 5)
			ring(at, 22.0, UI.UP)
			_sfx("crit" if streak % 5 == 0 else "tap")
	else:
		_out_t += dt
		if _out_t >= 0.4 and (streak > 0 or _zone_t > 0.0):
			if streak > 0:
				pop("Lost it", at, UI.SUB, false)
			streak = 0
			_zone_t = 0.0


func pop(txt: String, at: Vector2, col: Color, big := false) -> void:
	## A word where something landed. A phone: a new word in the same spot
	## takes the old one's place, so two never stack ("Miss" over "Miss").
	if not Kit.desktop:   # a computer keeps its own look
		at = word_at(at)
		for i in range(_pops.size() - 1, -1, -1):
			if ((_pops[i][1] as Vector2) - at).length() < 40.0:
				_pops.remove_at(i)
	_pops.append([txt, at, t, col, big])
	if _pops.size() > 6:
		_pops.pop_front()


func word_at(at: Vector2) -> Vector2:
	## Where a popped word for a hit at `at` sits; a game moves it off its
	## play (Cut on the beat: above the timeline, off the playhead).
	return at


func ring(at: Vector2, r: float, col: Color) -> void:
	_rings.append([at, t, r, col])
	if _rings.size() > 6:
		_rings.pop_front()


func announce(txt: String) -> void:
	## A twist turns up: a banner across the top of the stage for a moment.
	_banner = txt
	_banner_t = t
	_sfx("buy")


func banner_low() -> bool:
	## The stage has no room above its play (short, or a wide sideways phone,
	## pt2 6: the banner covered the VU meter at 844x390): a twist's banner
	## sits over the instruction line instead.
	return stage_rect.size.y < 300.0 or stage_rect.size.x > stage_rect.size.y * 1.6


func banner_rect() -> Rect2:
	## Where a twist's banner sits (before its small slide in): across the top
	## of the stage, or (banner_low) over the instruction line, never the play.
	var fs := Kit.fs_body()
	var bw := UI.SEMI.get_string_size(_banner, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 36.0
	if banner_low():
		var bx := size.x * 0.5 - minf(bw, size.x - 24.0) * 0.5
		if _pair_x() >= 0.0:
			bx = _pair_x() + _hint_row.size.x + PAIR_GAP   # beside the instruction, which stays
		bw = minf(bw, size.x - 24.0)
		return Rect2(bx, _hint_row.position.y + _hint_row.size.y * 0.5 - (fs + 14.0) * 0.5, bw, fs + 14.0)
	bw = minf(bw, stage_rect.size.x - 16.0)
	return Rect2(stage_rect.get_center().x - bw * 0.5, stage_rect.position.y + 8.0, bw, fs + 22.0)


const PAIR_GAP := 16.0
const PAIR_EDGE := 130.0   # REC on the left and the timecode on the right keep this much


func _pair_x() -> float:
	## A low banner on a wide top line (a phone on its side): where the
	## instruction starts when it and the banner fit side by side between
	## REC and the timecode, or -1 (a phone upright: the line steps aside).
	if Kit.desktop or _hint_row == null or _banner == "":
		return -1.0   # a computer keeps its own layout
	var bw := UI.SEMI.get_string_size(_banner, HORIZONTAL_ALIGNMENT_LEFT, -1, Kit.fs_body()).x + 36.0
	var total := _hint_row.size.x + PAIR_GAP + bw
	if total > size.x - PAIR_EDGE * 2.0:
		return -1.0
	return (size.x - total) * 0.5


func banner_on() -> bool:
	return _banner != "" and t - _banner_t < BANNER_S


func press_pt() -> float:
	## The play time a press happened at: its frame's time plus how long
	## after that frame it landed (a tap is timed from the press, not from
	## the next frame). Tests set test_lag on their manual clock.
	if manual:
		return pt + test_lag
	if _tick_us <= 0:
		return pt
	return pt + clampf(float(Time.get_ticks_usec() - _tick_us) / 1000000.0, 0.0, PRESS_MAX)


func stage_pt(p: Vector2) -> Vector2:
	## A point on the stage (its own coords) in the game's coords.
	return p + stage_rect.position


func _buzz(kind: String) -> void:
	## A short buzz (Settings > Buzz decides); none under a test's sound hook.
	if not sound_hook.is_valid() and is_inside_tree():
		Kit.haptic(kind)


func _sfx(name: String) -> void:
	if sound_hook.is_valid():
		sound_hook.call(name)
	elif is_inside_tree():
		Kit.sound(name)


func playing() -> bool:
	return state == PLAY


const HOW_PAD := Vector2(14, 8)


func how_h(w: float) -> float:
	## The How to play card's height at width `w`, from its words.
	var fs := Kit.fs_secondary()
	var cs := Kit.fs_caption()
	var body := UI.REG.get_multiline_string_size(how, HORIZONTAL_ALIGNMENT_LEFT, w - HOW_PAD.x * 2.0, fs).y
	return ceilf(UI.SEMI.get_height(cs) + body + HOW_PAD.y * 2.0 + 2.0)


func _draw_how() -> void:
	var r := Rect2(Vector2.ZERO, _how.size)
	rrect(_how, r, Kit.radius(), Color(UI.PANEL, 0.94))
	var cs := Kit.fs_caption()
	var fs := Kit.fs_secondary()
	var y := HOW_PAD.y + UI.SEMI.get_ascent(cs)
	_how.draw_string(UI.SEMI, Vector2(HOW_PAD.x, y), "How to play", HORIZONTAL_ALIGNMENT_LEFT, -1, cs, UI.SUB)
	y += UI.SEMI.get_descent(cs) + 2.0 + UI.REG.get_ascent(fs)
	_how.draw_multiline_string(UI.REG, Vector2(HOW_PAD.x, y), how, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - HOW_PAD.x * 2.0, fs, -1, UI.TEXT)


static func tap_word() -> String:
	## The tap, in the build's words: a phone taps, a computer clicks (or
	## presses Space).
	return "Click or press Space" if Kit.desktop else "Tap"


# ---- for a subclass ---------------------------------------------------------

func _reset() -> void:
	pass


func _begin() -> void:
	pass


func _step(_dt: float) -> void:
	pass


func _over_now() -> bool:
	return false


func _quality() -> float:
	return 0.0


func _press(_p: Vector2) -> void:
	pass


func _drag(_p: Vector2, _rel: Vector2) -> void:
	pass


func _release(_p: Vector2) -> void:
	pass


func _key(_down_now: bool) -> void:
	pass


func _arrow(_d: Vector2i) -> void:
	## An arrow key pressed (repeats too): x -1 left, 1 right; y -1 up, 1 down.
	pass


func _wheel(_steps: float) -> void:
	## The mouse wheel: + up, - down.
	pass


func _split(area: Rect2) -> Array:
	## [stage, control strip]; tap-anywhere games keep the whole area.
	return [area, Rect2()]


func tap_targets() -> Array:
	## The rects a finger aims at (local coords), each at least MIN_TAP each
	## way; a tap-anywhere game has none beyond its stage.
	return []


func _draw_stage(_cv: Control, _r: Rect2) -> void:
	pass


func _draw_ctrl(_cv: Control, _r: Rect2) -> void:
	pass


static func q_band(err: float, flat: float, fall: float) -> float:
	## 1 inside the flat top, down to 0 over `fall` past it.
	if err <= flat:
		return 1.0
	return maxf(0.0, 1.0 - (err - flat) / fall)


# ---- input ------------------------------------------------------------------

func _gui_input(e: InputEvent) -> void:
	## Mouse only: a phone's touch arrives as the mouse (emulate_mouse_from_touch).
	var b := e as InputEventMouseButton
	if b != null:
		accept_event()   # no click, wheel or right button falls through to the window or page behind
		if b.button_index == MOUSE_BUTTON_WHEEL_UP or b.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if b.pressed and state == PLAY:
				_wheel((1.0 if b.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0) * maxf(1.0, b.factor))
			return
		if b.button_index != MOUSE_BUTTON_LEFT:
			return
		if b.pressed:
			_down = true
			_down_pos = b.position
			if state == PLAY:
				_press(b.position)
		elif _down:
			_down = false
			if state == PLAY:
				_release(b.position)
		return
	var m := e as InputEventMouseMotion
	if m != null and _down and Kit.let_go(m):
		_down = false
		if state == PLAY:
			_release(m.position)
	elif m != null and _down:
		accept_event()
		_down_pos = m.position
		if state == PLAY:
			_drag(m.position, m.relative)


var _key_held := false


func _input(e: InputEvent) -> void:
	## Space taps (and holds) where the game has a tap; a held key's repeats
	## do nothing. Only while its window is in front and no text box has
	## the keys (a computer: Space typed in another window is that window's).
	var k := e as InputEventKey
	if k != null and uses_arrows and ARROWS.has(k.keycode) and is_visible_in_tree():
		_arrow_key(k)
		return
	if k == null or k.keycode != KEY_SPACE or not uses_key or not is_visible_in_tree():
		return
	if state != COUNT and state != PLAY:
		return
	if not k.pressed and _key_held:
		_let_key_go()   # let go wherever the keys went meanwhile
		return
	if not key_ok():
		return
	if input_hook.is_valid():
		input_hook.call(e)
	get_viewport().set_input_as_handled()
	if k.echo:
		return
	if state == PLAY:
		_key_held = k.pressed
		_key(k.pressed)


const ARROWS := {KEY_LEFT: Vector2i(-1, 0), KEY_RIGHT: Vector2i(1, 0), KEY_UP: Vector2i(0, -1), KEY_DOWN: Vector2i(0, 1)}


func _arrow_key(k: InputEventKey) -> void:
	## The arrows: held ones steer (`arrows`), each press and repeat calls
	## _arrow(). Let go wherever the keys went meanwhile.
	if not k.pressed:
		_arrow_keys.erase(k.keycode)
		_sync_arrows()
		return
	if state != COUNT and state != PLAY or not key_ok():
		return
	if input_hook.is_valid():
		input_hook.call(k)
	get_viewport().set_input_as_handled()
	if state != PLAY:
		return
	_arrow_keys[k.keycode] = true
	_sync_arrows()
	_arrow(ARROWS[k.keycode])


func _sync_arrows() -> void:
	var a := Vector2.ZERO
	for kc in _arrow_keys:
		a += Vector2(ARROWS[kc])
	arrows = a.clamp(Vector2(-1, -1), Vector2(1, 1))


func key_ok() -> bool:
	## Space is this game's: its window is in front (a computer) and no text
	## box has focus.
	var f := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if f != null and (f is LineEdit or f is TextEdit) and f.is_visible_in_tree():
		return false
	var n := get_parent()
	while n != null:
		if n is PcWindow:
			return (n as PcWindow).active
		n = n.get_parent()
	return true


func _let_key_go() -> void:
	_key_held = false
	if state == PLAY:
		_key(false)


# ---- layout and look --------------------------------------------------------

func _layout() -> void:
	if _hint_row == null:
		return
	var s := size
	var pad := 12.0
	var wide_top := s.x >= 560.0
	_top_h = 44.0
	var hint_h := 0.0 if wide_top else 36.0
	var area := Rect2(pad, _top_h + hint_h + 6.0, maxf(0.0, s.x - pad * 2.0), maxf(0.0, s.y - _top_h - hint_h - 6.0 - pad))
	var parts := _split(area)
	stage_rect = parts[0]
	ctrl_rect = parts[1]
	_stage.position = stage_rect.position
	_stage.size = stage_rect.size
	_ctrl.position = ctrl_rect.position
	_ctrl.size = ctrl_rect.size
	_over.position = Vector2.ZERO
	_over.size = s
	_hint_row.reset_size()
	var hs := _hint_row.get_combined_minimum_size()
	if wide_top:
		_hint_row.position = Vector2((s.x - hs.x) * 0.5, (_top_h - hs.y) * 0.5)
	else:
		_hint_row.position = Vector2((s.x - hs.x) * 0.5, _top_h + (hint_h - hs.y) * 0.5)
	_hint_row.size = hs
	_count_lbl.size = Vector2(stage_rect.size.x, COUNT_FS * 1.3)
	_count_lbl.position = stage_rect.get_center() - _count_lbl.size * 0.5
	# How to play: across the top of the stage, over the game (the count
	# below it in the middle).
	var hw := maxf(120.0, minf(stage_rect.size.x - 24.0, 460.0))
	_how.size = Vector2(hw, how_h(hw))
	_how.queue_redraw()
	_how.position = Vector2(stage_rect.position.x + (stage_rect.size.x - hw) * 0.5, stage_rect.position.y + 10.0)
	# A short stage (320x568): the card at the top would cover the 3-2-1 in the
	# middle. Then it goes under the count, or is drawn tighter to fit above it.
	var count_r := Rect2(_count_lbl.position, _count_lbl.size)   # the count's real box (it was a guessed 80 high)
	if Rect2(_how.position, _how.size).intersects(count_r):
		var card_end := _how.position.y + _how.size.y
		var below := count_r.end.y + 8.0
		if card_end + 4.0 + _count_lbl.size.y <= stage_rect.end.y:
			_count_lbl.position.y = card_end + 4.0   # the count moves down, under the card (it shows only for the 3-2-1)
		elif below + _how.size.y <= stage_rect.end.y - 4.0:
			_how.position.y = below   # or the card goes under the count
		else:
			# Neither fits whole: the card keeps the top half, the count the rest.
			var half := (stage_rect.size.y - 14.0) * 0.5
			_how.size.y = minf(_how.size.y, maxf(24.0, half))
			_how.queue_redraw()
			_count_lbl.position.y = _how.position.y + _how.size.y + 4.0
			_count_lbl.size.y = maxf(24.0, stage_rect.end.y - _count_lbl.position.y)
	_card.reset_size()
	var cs := _card.get_combined_minimum_size()
	_card.size = cs
	_card.position = (s - cs) * 0.5
	queue_redraw()


func _sync_overlay() -> void:
	if _count_lbl == null:
		return
	_count_lbl.visible = state == COUNT
	_how.visible = state == COUNT and how != ""
	if state == COUNT:
		_count_lbl.text = str(clampi(ceili(COUNT_S - t), 1, 3))
	_hint_lbl.add_theme_color_override("font_color", UI.TEXT if state == COUNT else UI.SUB)
	# A short game's twist banner sits over the instruction line, so the line steps aside.
	var low := banner_on() and banner_low() and state == PLAY
	var px := _pair_x() if low else -1.0
	_hint_row.modulate.a = 0.0 if low and px < 0.0 else 1.0
	_hint_row.position.x = px if px >= 0.0 else (size.x - _hint_row.size.x) * 0.5
	_hint_icon.set_style(UI.TEXT if state == COUNT else UI.SUB)
	var show_card := state == RESULT or state == DONE
	if show_card and not _card.visible:
		_card.visible = true
		_layout()
	_card.visible = show_card
	if show_card:
		# Fades in (fades stay with Reduce motion).
		_card.modulate.a = 1.0 if reduced else clampf((t - _result_at) / Motion.QUICK, 0.0, 1.0)


func _draw() -> void:
	var s := size
	draw_rect(Rect2(Vector2.ZERO, s), UI.BG)
	# Corner marks, the viewfinder's frame.
	var m := 6.0
	var arm := 18.0
	var c := Color(UI.TEXT, 0.55)
	for corner in [Vector2(m, m), Vector2(s.x - m, m), Vector2(m, s.y - m), Vector2(s.x - m, s.y - m)]:
		var sx := 1.0 if corner.x < s.x * 0.5 else -1.0
		var sy := 1.0 if corner.y < s.y * 0.5 else -1.0
		draw_line(corner, corner + Vector2(arm * sx, 0), c, 2.0)
		draw_line(corner, corner + Vector2(0, arm * sy), c, 2.0)
	# REC dot and word, top left.
	var mid := _top_h * 0.5 + 2.0
	var rec_on := reduced or state != PLAY or fmod(t, 1.0) < 0.6
	if rec_on and state != IDLE:
		draw_circle(Vector2(22, mid), 6.0, UI.RED)
	else:
		draw_arc(Vector2(22, mid), 5.5, 0.0, TAU, 24, Color(UI.RED, 0.6), 1.0, true)
	var fs := Kit.fs_caption()
	var f := UI.SEMI
	draw_string(f, Vector2(34, mid + fs * 0.36), "REC", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.TEXT)
	# Timecode (25 frames a second, like a PAL tape), top right.
	var tc := timecode(pt)
	var tw := f.get_string_size(tc, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(f, Vector2(s.x - 20 - tw, mid + fs * 0.36), tc, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.SUB)
	# Time left, a thin bar under the top line.
	var bar := Rect2(20, _top_h - 2.0, maxf(0.0, s.x - 40), 2)
	draw_rect(bar, UI.TRACK)
	var left := 1.0
	if state == PLAY:
		left = 1.0 - clampf(_progress(), 0.0, 1.0)
	elif state == RESULT or state == DONE:
		left = 0.0
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * left, 2)), Color(UI.TEXT, 0.7))


func _progress() -> float:
	## How far through the round (for the time bar). Games that end on their own override it.
	return pt / maxf(0.001, play_len)


static func timecode(sec: float) -> String:
	var fr := int(floor(sec * 25.0))
	return "00:%02d:%02d:%02d" % [int(fr / 1500.0) % 60, int(fr / 25.0) % 60, fr % 25]


func _draw_over() -> void:
	## Over everything: the 3-2-1 ring, then in play the hits' rings and
	## words, the streak, a twist's banner and (a computer) the keys.
	if stage_rect.size.x <= 0.0:
		return
	if state == COUNT:
		var c := stage_rect.get_center()
		var r := minf(70.0, minf(stage_rect.size.x, stage_rect.size.y) * 0.4)
		var part := fmod(t, 1.0)
		_over.draw_arc(c, r, 0.0, TAU, 64, Color(UI.TEXT, 0.12), 3.0, true)
		_over.draw_arc(c, r, -PI / 2.0, -PI / 2.0 + TAU * (1.0 - part), 64, Color(UI.TEXT, 0.8), 3.0, true)
	if state == COUNT or state == PLAY:
		_draw_keys()
	if state != PLAY and state != RESULT:
		return
	for rg in _rings:
		var age: float = (t - float(rg[1])) / RING_S
		if age < 0.0 or age > 1.0:
			continue
		var rr: float = float(rg[2]) * (1.3 if reduced else 1.0 + 0.9 * ease(age, 0.4))
		_over.draw_arc(rg[0], rr, 0.0, TAU, 40, Color(rg[3], 0.9 * (1.0 - age)), 3.0 if age < 0.5 else 2.0, true)
	for pp in _pops:
		var age: float = (t - float(pp[2])) / POP_S
		if age < 0.0 or age > 1.0:
			continue
		var big: bool = pp[4]
		var fs := Kit.fs_figure() if big else Kit.fs_body()
		var txt: String = pp[0]
		var w := UI.SEMI.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var rise := 0.0 if reduced else 26.0 * ease(age, 0.3)
		var at: Vector2 = pp[1]
		var x := clampf(at.x - w * 0.5, stage_rect.position.x + 4.0, stage_rect.end.x - w - 4.0)
		var y := clampf(at.y - 28.0 - rise, stage_rect.position.y + fs + 4.0, stage_rect.end.y - 6.0)
		var a := 1.0 if age < 0.55 else 1.0 - (age - 0.55) / 0.45
		_over.draw_string_outline(UI.SEMI, Vector2(x, y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(UI.BG, 0.8 * a))
		_over.draw_string(UI.SEMI, Vector2(x, y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(pp[3], a))
	if state != PLAY:
		return
	var fs2 := Kit.fs_caption()
	if streak >= 2:
		var st := "Streak %d" % streak
		var sw := UI.SEMI.get_string_size(st, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x
		var below := Kit.fs_body() + 30.0 if banner_on() and not banner_low() else 0.0   # under a twist's banner
		if chip_left:
			below = maxf(below, (fs2 + 18.0) if key_hint != "" and Kit.desktop else 0.0)   # under the keys
		var cx := stage_rect.position.x + 8.0 if chip_left else stage_rect.end.x - sw - 28.0
		var chip := Rect2(cx, stage_rect.position.y + 8.0 + below, sw + 20.0, fs2 + 12.0)
		rrect(_over, chip, chip.size.y * 0.5, Color(UI.BG, 0.72))
		rrect_line(_over, chip, chip.size.y * 0.5, Color(UI.UP, 0.8), 1.5)
		_over.draw_string(UI.SEMI, chip.position + Vector2(10.0, 6.0 + UI.SEMI.get_ascent(fs2)), st, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, UI.UP)
	if banner_on():
		var age := (t - _banner_t) / BANNER_S
		var a := clampf(age / 0.1, 0.0, 1.0) * clampf((1.0 - age) / 0.2, 0.0, 1.0)
		var fs := Kit.fs_body()
		var slide := 0.0 if reduced else -10.0 * (1.0 - ease(clampf(age / 0.15, 0.0, 1.0), 0.3))
		var band := banner_rect()
		band.position.y += slide
		var bw := band.size.x
		rrect(_over, band, 8.0, Color(UI.PANEL, 0.94 * a))
		rrect_line(_over, band, 8.0, Color(UI.WARN, a), 2.0)
		_over.draw_string(UI.SEMI, Vector2(band.position.x, band.get_center().y - UI.SEMI.get_height(fs) * 0.5 + UI.SEMI.get_ascent(fs)), _banner, HORIZONTAL_ALIGNMENT_CENTER, bw, fs, Color(UI.TEXT, a))


const ARROW_CAPS := {"<": Vector2.LEFT, ">": Vector2.RIGHT, "^": Vector2.UP, "v": Vector2.DOWN}


func _draw_keys() -> void:
	## A computer: the game's keys in small caps at the stage's top left.
	if key_hint == "" or not Kit.desktop:
		return
	var fs := Kit.fs_caption()
	var x := stage_rect.position.x + 10.0
	var y := stage_rect.position.y + 10.0
	for part in key_hint.split("|"):
		var bits := (part as String).split(":")
		var cap: String = bits[0]
		var arrow: bool = ARROW_CAPS.has(cap)   # < > ^ v: an arrow key, drawn (the fonts have no arrows)
		var w := (fs + 12.0) if arrow else UI.SEMI.get_string_size(cap, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 14.0
		var box := Rect2(x, y, maxf(w, fs + 12.0), fs + 12.0)
		rrect(_over, box, 4.0, Color(UI.BG, 0.8))
		rrect_line(_over, box, 4.0, Color(UI.TEXT, 0.55), 1.0)
		if arrow:
			var d: Vector2 = ARROW_CAPS[cap]
			var c := box.get_center()
			var sd := d.orthogonal() * 4.5
			_over.draw_colored_polygon(PackedVector2Array([c + d * 5.0, c - d * 3.5 + sd, c - d * 3.5 - sd]), UI.TEXT)
		else:
			_over.draw_string(UI.SEMI, Vector2(box.position.x, box.position.y + 6.0 + UI.SEMI.get_ascent(fs)), cap, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, fs, UI.TEXT)
		x = box.end.x + (3.0 if bits.size() == 1 else 6.0)
		if bits.size() > 1:
			var lw := UI.REG.get_string_size(bits[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			_over.draw_string_outline(UI.REG, Vector2(x, box.position.y + 6.0 + UI.REG.get_ascent(fs)), bits[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(UI.BG, 0.7))
			_over.draw_string(UI.REG, Vector2(x, box.position.y + 6.0 + UI.REG.get_ascent(fs)), bits[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UI.SUB)
			x += lw + 12.0


# ---- small drawing helpers for the games ------------------------------------

static func rrect(cv: CanvasItem, r: Rect2, radius: float, col: Color) -> void:
	if r.size.x <= 0.5 or r.size.y <= 0.5:
		return
	cv.draw_colored_polygon(UI.rounded_rect_poly(r, radius), col)


static func rrect_line(cv: CanvasItem, r: Rect2, radius: float, col: Color, w := 1.0) -> void:
	if r.size.x <= 0.5 or r.size.y <= 0.5:
		return
	var p := UI.rounded_rect_poly(r, radius)
	p.append(p[0])
	cv.draw_polyline(p, col, w, true)


static func person(cv: CanvasItem, p: Vector2, hr: float, a := 1.0) -> void:
	## The presenter: head (centre p, radius hr), hair, neck and jacket.
	var torso := Rect2(p.x - hr * 1.9, p.y + hr * 1.45, hr * 3.8, hr * 3.0)
	cv.draw_colored_polygon(UI.rounded_rect_poly(torso, hr * 1.2), Color(UI.RAISED, a))
	cv.draw_colored_polygon(PackedVector2Array([torso.position + Vector2(hr * 1.3, 0), torso.position + Vector2(hr * 2.5, 0),
		torso.position + Vector2(hr * 1.9, hr * 1.1)]), Color(UI.SUB, a))
	cv.draw_rect(Rect2(p.x - hr * 0.32, p.y + hr * 0.7, hr * 0.64, hr * 0.85), Color(UI.SUB, a))
	cv.draw_circle(p, hr, Color(UI.TEXT, a))
	cv.draw_arc(p + Vector2(0, -hr * 0.05), hr * 0.78, PI * 1.02, PI * 1.98, 20, Color(UI.DIM, a), hr * 0.5)
	cv.draw_circle(p + Vector2(-hr * 0.36, hr * 0.05), hr * 0.11, Color(UI.INK, a))
	cv.draw_circle(p + Vector2(hr * 0.36, hr * 0.05), hr * 0.11, Color(UI.INK, a))


static func skyline(cv: CanvasItem, r: Rect2, shift: float, seed_k: int, a := 1.0) -> void:
	## A far and a near row of blocks across the bottom of `r` (the city at
	## dusk behind every shot), a few windows lit; `shift` pans it. Each row
	## is a 320-unit strip that repeats, so panning never jumps.
	var far := RandomNumberGenerator.new()
	var base := r.end.y
	var tall := minf(r.size.y, r.size.x * 1.1)
	var tile := 320.0
	for layer in 2:
		far.seed = seed_k + layer * 7
		var blocks: Array = []
		var acc := 0.0
		while acc < tile:
			var w := minf(far.randf_range(26.0, 56.0), tile - acc)
			blocks.append([acc, w, far.randf_range(0.22, 0.5 if layer == 0 else 0.34), far.randi()])
			acc += w
		var col := Color(UI.FAR if layer == 0 else UI.HAZE, a)
		var x0 := r.position.x - tile + fposmod(shift * (0.5 + layer * 0.5), tile)
		while x0 < r.end.x:
			for b in blocks:
				var x: float = x0 + float(b[0])
				var w: float = b[1]
				if x > r.end.x or x + w < r.position.x:
					continue
				var h: float = float(b[2]) * tall
				cv.draw_rect(Rect2(x, base - h, maxf(1.0, w - 3.0), h), col)
				if layer == 1 and w > 20.0:
					var lit := int(b[3])
					var k := 0
					var wy := base - h + 10.0
					while wy < base - 12.0:
						if (lit >> (k % 24)) & 7 == 0:
							cv.draw_rect(Rect2(x + 6.0 + (k % 3) * 7.0, wy, 4.0, 5.0), Color(UI.TEXT, 0.22 * a))
						wy += 12.0
						k += 1
			x0 += tile
