class_name LfReplay
extends RefCounted
## Landfall's end-of-match replay (1.12): the frames LfSim.replay() kept (the
## owner of every land cell, one frame every HIST_S) played back on the map
## in about TARGET_S seconds, whatever the match's length. This is the
## clock and the scrubber; LfView paints a frame (replay_begin, replay_frame,
## replay_end). Skippable; with Reduce motion nothing plays: the last frame
## shows and the scrubber moves through the rest.

const TARGET_S := 11.0

var land := PackedInt32Array()
var frames: Array = []
var step_s := 5.0            # seconds of the match between two frames
var t := 0.0                 # seconds into the play
var end_s := INF              # the match's length: the last frame is rarely on a sample
var playing := false


func setup(d: Dictionary, hist_s := 5.0) -> bool:
	## Takes sim.replay(). False when there is nothing worth playing (under two frames).
	land = d.get("land", PackedInt32Array())
	frames = d.get("frames", [])
	step_s = hist_s
	end_s = float(d.get("end", INF))
	t = 0.0
	playing = false
	return frames.size() >= 2 and land.size() > 0


func count() -> int:
	return frames.size()


func progress() -> float:
	return clampf(t / TARGET_S, 0.0, 1.0)


func index() -> int:
	return clampi(int(round(progress() * float(frames.size() - 1))), 0, maxi(0, frames.size() - 1))


func frame(i: int) -> PackedByteArray:
	return frames[clampi(i, 0, frames.size() - 1)]


func match_time() -> float:
	## Seconds of the match the shown frame is from.
	return minf(float(index()) * step_s, end_s)


func start() -> void:
	t = 0.0
	playing = true


func advance(dt: float) -> int:
	## Moves the clock; returns the frame to show now. Stops at the end.
	if playing:
		t += dt
		if t >= TARGET_S:
			t = TARGET_S
			playing = false
	return index()


func skip() -> int:
	t = TARGET_S
	playing = false
	return index()


func seek(k: float) -> int:
	## The scrubber: 0 to 1. Pauses the play.
	t = clampf(k, 0.0, 1.0) * TARGET_S
	playing = false
	return index()


func finished() -> bool:
	return not playing and t >= TARGET_S


## The scrubber under the map while a replay shows: a thin track and a knob,
## tap or drag along it. 48 tall on a phone, 32 on a computer.
class Scrub:
	extends Control
	signal scrubbed(v: float)
	var value := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(80, 32 if Kit.desktop else 48)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if Kit.desktop else Control.CURSOR_ARROW

	func set_value(v: float) -> void:
		v = clampf(v, 0.0, 1.0)
		if not is_equal_approx(v, value):
			value = v
			queue_redraw()

	func track() -> Rect2:
		return Rect2(Vector2(8.0, size.y * 0.5 - 2.0), Vector2(maxf(8.0, size.x - 16.0), 4.0))

	func x_of(v: float) -> float:
		var tr := track()
		return tr.position.x + tr.size.x * v

	func _pick(x: float) -> void:
		var tr := track()
		var v := clampf((x - tr.position.x) / tr.size.x, 0.0, 1.0)
		value = v
		queue_redraw()
		scrubbed.emit(v)

	var _drag := false

	func _gui_input(e: InputEvent) -> void:
		var b := e as InputEventMouseButton
		if b != null:
			accept_event()
			if b.button_index == MOUSE_BUTTON_LEFT:
				_drag = b.pressed
				if b.pressed:
					_pick(b.position.x)
			return
		var m := e as InputEventMouseMotion
		if m != null and _drag and Kit.let_go(m):
			_drag = false
		elif m != null and _drag:
			accept_event()
			_pick(m.position.x)

	func _draw() -> void:
		var tr := track()
		draw_colored_polygon(UI.rounded_rect_poly(tr, 2.0), UI.TRACK)
		var x := x_of(value)
		draw_colored_polygon(UI.rounded_rect_poly(Rect2(tr.position, Vector2(maxf(4.0, x - tr.position.x), tr.size.y)), 2.0), LfLook.color(1))
		var kr := 7.0 if Kit.desktop else 10.0
		draw_circle(Vector2(x, size.y * 0.5), kr + 1.5, UI.BG)
		draw_circle(Vector2(x, size.y * 0.5), kr, UI.TEXT)
