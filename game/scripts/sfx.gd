class_name Sfx
extends Node
## Small sound effects made in code: soft taps, a purchase
## chime, a fanfare, the golden sun alert. Volume lives in Game.ui: "vol"
## is the master (0 = off), "vol_fx" the effects (buys, wins, the sun) and
## "vol_ui" the interface clicks ("tap"), each 0 to 1. Phones set only the
## master (the other two stay 1, so phones sound as before); a computer has a
## slider for each (Settings > Sound). The game has no music. Silent on
## headless test runs.
##
## The casino adds recorded sounds (CC0 files in assets/sounds/casino, see its
## LICENSE.txt) under the names in CASINO, a few variants each picked at
## random with a slight pitch change, and a soft room murmur made in code
## (ambience()). They load the first time the casino wants a sound, not at
## start. Game.ui["cas_mute"] silences all of them, and while a casino page
## is open (ambience on) it silences every other sound too; elsewhere the six
## synth sounds above never follow it. The murmur fades out when the window
## loses focus, the app pauses or you are away, and fades back in after.

const RATE := 22050
const POOL := 8
const CASINO_DIR := "res://assets/sounds/casino/"
# name: [files, gain in dB (evens out the sources), pitch spread]
const CASINO := {
	"chip": [["chip_1", "chip_2", "chip_3", "chip_4"], 0.0, 0.06],
	"chip_stack": [["stack_1", "stack_2", "stack_3", "stack_4"], 0.0, 0.05],
	"chip_pay": [["pay_1", "pay_2"], 0.0, 0.04],
	"card_deal": [["deal_1", "deal_2", "deal_3", "deal_4"], 0.0, 0.05],
	"card_flip": [["flip_1", "flip_2", "flip_3"], 0.0, 0.05],
	"shuffle": [["shuffle"], 0.0, 0.0],
	"dice_shake": [["shake_1", "shake_2"], 0.0, 0.04],
	"dice_land": [["land_1", "land_2", "land_3"], 0.0, 0.06],
	"wheel_spin": [["wheel"], -2.0, 0.03],
	"ball_tick": [["tick_1", "tick_2"], -10.0, 0.12],
	"ball_drop": [["drop"], 0.0, 0.05],
	"reel_spin": [["reel_spin"], -5.0, 0.03],
	"reel_stop": [["reel_stop_1", "reel_stop_2"], -6.0, 0.06],
	"win_small": [["win_1", "win_2", "win_3"], -7.0, 0.0],
	"win_big": [["win_big"], -7.0, 0.0],
	"coin": [["coin"], -5.0, 0.08],
	"click": [["click_1", "click_2"], -6.0, 0.04],
}
const AMB_DB := -24.0      # the murmur under everything, at full volume
const AMB_SECONDS := 8.0
const AMB_FADE := 0.5      # the loop's crossfade
const AMB_RAMP := 0.4      # seconds the murmur takes to fade in or out
const AMB_SILENT_DB := -60.0

var _streams := {}
var _players: Array = []
var _next := 0
var _last_ms := {}
var _last_pick := {}
var _rng := RandomNumberGenerator.new()   # its own, so tests and shots keep the global one
var _amb: AudioStreamPlayer
var _amb_stream: AudioStreamWAV
var _amb_want := false
var _amb_building := false
var _amb_task := -1
var _amb_timer: Timer
var _amb_tw: Tween
var _amb_out := false          # fading out (then stops)
var _focused := true           # the window has focus and the app runs
var _casino_loaded := false
var _loops: Array = []         # loop_player()s: they follow mute, focus and away like the murmur


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_streams = {
		"tap": _tone([[1046.0, 0.035]], 0.25, 0.0),
		"crit": _tone([[1318.0, 0.03], [1760.0, 0.06]], 0.35, 0.0),
		"buy": _tone([[659.0, 0.07], [988.0, 0.12]], 0.35, 0.0),
		"fanfare": _tone([[523.0, 0.09], [659.0, 0.09], [784.0, 0.09], [1046.0, 0.25]], 0.4, 0.0),
		"sun": _tone([[1568.0, 0.08], [2093.0, 0.08], [1568.0, 0.08], [2349.0, 0.2]], 0.25, 6.0),
		"error": _tone([[220.0, 0.06], [174.0, 0.1]], 0.35, 0.0),
		"boot": _tone([[392.0, 0.12], [587.0, 0.12], [784.0, 0.14], [1175.0, 0.45]], 0.3, 0.0),   # the PC starting up (Helios OS)
	}
	_rng.seed = Time.get_ticks_usec()
	for i in POOL:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)


func _load_casino(only := "") -> void:
	## The casino's recorded sounds, read the first time one is wanted (the
	## lobby's ambience(true) reads them all; a lone play() just its own).
	if _casino_loaded or _players.is_empty():
		return
	for key in CASINO:
		if (only != "" and key != only) or _streams.has(key):
			continue
		var list: Array = []
		for f in CASINO[key][0]:
			var path: String = CASINO_DIR + str(f) + ".ogg"
			if ResourceLoader.exists(path):
				list.append(load(path))
		if not list.is_empty():
			_streams[key] = list
	if only == "":
		_casino_loaded = true


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED:
			_focused = false
			_amb_update()
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED:
			_focused = true
			_amb_update()
		NOTIFICATION_PREDELETE:
			if _amb_task >= 0:   # never leave the murmur's worker running
				WorkerThreadPool.wait_for_task_completion(_amb_task)
				_amb_task = -1


func volume() -> float:
	## The master volume.
	return clampf(float(Game.ui.get("vol", 0.5)), 0.0, 1.0)


static func group_of(name: String) -> String:
	## "ui" for interface clicks, "fx" for the rest.
	return "ui" if name == "tap" or name == "click" else "fx"


static func casino_muted() -> bool:
	## The casino's speaker button (Game.ui["cas_mute"], off unless chosen).
	return bool(Game.ui.get("cas_mute", false))


static func is_casino(name: String) -> bool:
	return CASINO.has(name)


static func level(name: String) -> float:
	## How loud this sound plays: the master times its group, 0 to 1.
	var g := clampf(float(Game.ui.get("vol_" + group_of(name), 1.0)), 0.0, 1.0)
	return clampf(float(Game.ui.get("vol", 0.5)), 0.0, 1.0) * g


func play(name: String) -> void:
	if _players.is_empty() or level(name) <= 0.0:
		return
	var casino := CASINO.has(name)
	# The speaker mutes the casino's sounds anywhere, and every sound (a
	# tap, a fanfare, the sun) while a casino page is open.
	if casino_muted() and (casino or _amb_want):
		return
	if casino and not _streams.has(name):
		_load_casino(name)
	if not _streams.has(name):
		return
	# The same sound at most every 45 ms (casino 30 ms, so a fan of chips
	# still clicks), so fast tapping doesn't turn to buzz.
	var now := Time.get_ticks_msec()
	if now - int(_last_ms.get(name, -1000)) < (30 if casino else 45):
		return
	_last_ms[name] = now
	var p := _free_player()
	if casino:
		var list: Array = _streams[name]
		var k := _rng.randi_range(0, list.size() - 1)
		if list.size() > 1 and k == int(_last_pick.get(name, -1)):
			k = (k + 1) % list.size()   # never the same take twice in a row
		_last_pick[name] = k
		var spec: Array = CASINO[name]
		p.stream = list[k]
		p.pitch_scale = 1.0 + _rng.randf_range(-1.0, 1.0) * float(spec[2])
		p.volume_db = linear_to_db(level(name)) + float(spec[1])
	else:
		p.stream = _streams[name]
		p.pitch_scale = 1.0
		p.volume_db = linear_to_db(level(name) * (0.5 if name == "tap" else 1.0))
	p.play()


func _free_player() -> AudioStreamPlayer:
	## An idle player if there is one (so a long sound isn't cut off), else
	## the next in turn.
	for i in _players.size():
		var q: AudioStreamPlayer = _players[(_next + i) % _players.size()]
		if not q.playing:
			_next = (_next + i + 1) % _players.size()
			return q
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	return p


# ---- the casino murmur ----------------------------------------------------------

func ambience(on: bool) -> void:
	## A soft room murmur under the casino: on while any casino page is open,
	## off when you leave. Safe to call again and again. It follows the
	## master and effects volume and the casino mute (checked twice a second,
	## so the speaker button and the sliders act at once). The sound is made
	## the first time it is wanted, on a worker thread.
	_amb_want = on
	if _players.is_empty():
		return   # headless: silent
	if on:
		_load_casino()
	if on and _amb_timer == null:
		_amb_timer = Timer.new()
		_amb_timer.wait_time = 0.5
		_amb_timer.timeout.connect(_amb_update)
		add_child(_amb_timer)
	if _amb_timer:
		if on:
			_amb_timer.start()
		else:
			_amb_timer.stop()
	_amb_update()


func ambience_on() -> bool:
	## True while the murmur is wanted (a casino page is open).
	return _amb_want


# ---- looping casino sounds (a reel's whirr) ----------------------------------------

func loop_player(name: String) -> AudioStreamPlayer:
	## A player that loops one casino sound (its first take) until
	## loop_stop(). It follows the speaker, the volume, the window losing
	## focus and you being away, like the murmur: silent then, back after.
	## null when silent (headless) or the name is unknown.
	if _players.is_empty() or not CASINO.has(name):
		return null
	_load_casino(name)
	if not _streams.has(name):
		return null
	var st: AudioStream = (_streams[name][0] as AudioStream).duplicate()
	if "loop" in st:
		st.set("loop", true)
	var p := AudioStreamPlayer.new()
	p.stream = st
	p.set_meta("snd", name)
	add_child(p)
	_loops.append(p)
	_loop_sync(p)
	return p


func loop_gain(p: AudioStreamPlayer, a: float) -> void:
	## A loop's own share of its level (0 to 1), e.g. a wheel quieter as it
	## slows.
	if p == null or not is_instance_valid(p):
		return
	p.set_meta("gain", clampf(a, 0.0, 1.0))
	_loop_sync(p)


func loop_stop(p: AudioStreamPlayer) -> void:
	if p == null or not is_instance_valid(p):
		return
	_loops.erase(p)
	p.stop()
	p.queue_free()


func _loop_sync(p: AudioStreamPlayer) -> void:
	var name := String(p.get_meta("snd", ""))
	var lv := 0.0 if (not _focused or casino_muted() or Game.desk_away()) else level(name) * float(p.get_meta("gain", 1.0))
	if lv <= 0.0:
		if p.get_meta("on", false):
			p.stream_paused = true
		return
	p.volume_db = linear_to_db(lv) + float(CASINO[name][1])
	if not p.get_meta("on", false):
		p.set_meta("on", true)
		p.play()
	elif p.stream_paused:
		p.stream_paused = false


func _sync_loops() -> void:
	for p in _loops.duplicate():
		if is_instance_valid(p):
			_loop_sync(p)
		else:
			_loops.erase(p)


func amb_level() -> float:
	## How loud the murmur should be now: 0 when the casino is shut, muted,
	## the window is in the background or you are away from the computer.
	if not _amb_want or not _focused or casino_muted() or Game.desk_away():
		return 0.0
	return level("ambience")


func _amb_update() -> void:
	_sync_loops()
	var lv := amb_level()
	if lv <= 0.0:
		_amb_fade_out()
		return
	if _amb_stream == null:
		if not _amb_building:
			_amb_building = true
			_amb_task = WorkerThreadPool.add_task(_amb_build)
		return
	if _amb == null:
		_amb = AudioStreamPlayer.new()
		_amb.stream = _amb_stream
		add_child(_amb)
	var db := AMB_DB + linear_to_db(lv)
	if not _amb.playing:
		_amb.volume_db = AMB_SILENT_DB
		_amb.play()
		_amb_ramp(db)
	elif _amb_out or (not (_amb_tw and _amb_tw.is_running()) and absf(_amb.volume_db - db) > 0.05):
		_amb_ramp(db)   # back from a fade out, or the volume moved


func _amb_ramp(db: float) -> void:
	_amb_out = false
	if _amb_tw:
		_amb_tw.kill()
	_amb_tw = create_tween()
	_amb_tw.tween_property(_amb, "volume_db", db, AMB_RAMP)


func _amb_fade_out() -> void:
	## A soft fade, then stop (never a hard cut).
	if _amb == null or not _amb.playing or _amb_out:
		return
	_amb_out = true
	if _amb_tw:
		_amb_tw.kill()
	_amb_tw = create_tween()
	_amb_tw.tween_property(_amb, "volume_db", AMB_SILENT_DB, AMB_RAMP)
	_amb_tw.tween_callback(func():
		_amb_out = false
		_amb.stop())


func _amb_build() -> void:
	var w := murmur(AMB_SECONDS, AMB_FADE, 7)
	call_deferred("_amb_ready", w)


func _amb_ready(w: AudioStreamWAV) -> void:
	if _amb_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_amb_task)
		_amb_task = -1
	_amb_stream = w
	_amb_building = false
	_amb_update()


static func murmur(seconds: float, fade: float, seed_n: int) -> AudioStreamWAV:
	## A distant crowd: white noise through two soft low-passes (about 600
	## Hz), swelling with three slow sines, a few single voices (short noise
	## bumps around 250 to 500 Hz) and two far-off chip clicks. The last
	## `fade` seconds are mixed into the start so the loop has no seam.
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_n
	var n := int(seconds * RATE)
	var x := int(fade * RATE)
	var total := n + x
	var buf := PackedFloat32Array()
	buf.resize(total)
	var y1 := 0.0
	var y2 := 0.0
	for i in total:
		var t := float(i) / RATE
		y1 += 0.15 * (rng.randf_range(-1.0, 1.0) - y1)
		y2 += 0.15 * (y1 - y2)
		var wob := 1.0 + 0.3 * (sin(TAU * 0.3 * t) + sin(TAU * 0.7 * t + 1.3) + sin(TAU * 1.3 * t + 2.1)) / 3.0
		buf[i] = y2 * wob
	# Voices: band noise riding a low carrier under a soft bell envelope.
	for v in 10:
		var start := int(rng.randf_range(0.0, seconds) * RATE)
		var dur := int(rng.randf_range(0.22, 0.5) * RATE)
		var hz := rng.randf_range(250.0, 500.0)
		var amp := rng.randf_range(0.25, 0.5)
		var z := 0.0
		for j in dur:
			var k := start + j
			if k >= total:
				break
			z += 0.3 * (rng.randf_range(-1.0, 1.0) - z)
			var env := sin(PI * float(j) / float(dur))
			buf[k] += z * sin(TAU * hz * float(j) / RATE) * env * env * amp
	# Two far-off chips: a short high tick that dies quickly.
	for c in 2:
		var start := int(rng.randf_range(0.5, seconds - 0.5) * RATE)
		var hz := rng.randf_range(3200.0, 4200.0)
		for j in int(0.06 * RATE):
			var t := float(j) / RATE
			buf[start + j] += sin(TAU * hz * t) * exp(-t * 90.0) * 0.08
	var peak := 0.001
	for i in total:
		peak = maxf(peak, absf(buf[i]))
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var v := buf[i]
		if i < x:   # crossfade the tail into the head
			var a := float(i) / float(x)
			v = buf[i] * a + buf[n + i] * (1.0 - a)
		var q := clampi(int(v / peak * 0.6 * 32767.0), -32768, 32767)
		data.encode_s16(i * 2, q)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	return w


static func _tone(notes: Array, gain: float, vibrato: float) -> AudioStreamWAV:
	## notes: [[hz, seconds], ...] played one after another, each with a soft
	## attack and decay. A touch of a fifth above gives a glassy ring.
	var data := PackedByteArray()
	var phase := 0.0
	var phase2 := 0.0
	for n in notes:
		var hz: float = n[0]
		var count := int(float(n[1]) * RATE)
		for i in count:
			var t := float(i) / RATE
			var env := minf(1.0, t / 0.004) * exp(-t * 18.0 / maxf(0.05, float(n[1]) * 4.0))
			var f := hz * (1.0 + 0.01 * sin(t * TAU * vibrato)) if vibrato > 0.0 else hz
			phase += TAU * f / RATE
			phase2 += TAU * f * 1.5 / RATE
			var v := (sin(phase) * 0.8 + sin(phase2) * 0.2) * env * gain
			var q := clampi(int(v * 32767.0), -32768, 32767)
			data.append(q & 0xff)
			data.append((q >> 8) & 0xff)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w
