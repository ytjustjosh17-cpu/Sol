class_name PcBoot
extends Control
## The start-up screen, the first time the PC opens each session: Sol's sun
## mark, the OS name in Tanker, a chunky bar of blocks filling up and a
## short rising chime (Kit.sound: it follows the sound setting). Under 1.5 s.
## A tap in its first moment (HOLD_S: the tap that opened My PC, doubled)
## only skips it; after that a tap skips it AND goes on to what was tapped
## (the desktop's icons are where they always are), so it never costs the
## first tap. With Less motion the bar fills in four steps, no glide.

const SECS := 1.2
const HOLD_S := 0.35   # the tap that opened My PC (a double tap) can't open an app under it
const BLOCKS := 14
static var shown := false   # once a session (a test can set it back)

var t := 0.0
var hold := -1.0            # shots: hold the bar at this share
var _closing := false


func _init() -> void:
	name = "Boot"
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	shown = true
	Kit.sound("boot")


func share() -> float:
	if hold >= 0.0:
		return hold
	var s := clampf(t / SECS, 0.0, 1.0)
	if Motion.reduced():
		return floorf(s * 4.0) / 4.0
	return s


func _process(delta: float) -> void:
	if hold >= 0.0:
		return
	t += delta
	if t >= HOLD_S and mouse_filter != Control.MOUSE_FILTER_IGNORE:
		mouse_filter = Control.MOUSE_FILTER_IGNORE   # from now a tap goes through
	queue_redraw()
	if t >= SECS + 0.15:
		finish()


static func _is_press(e: InputEvent) -> bool:
	var mb := e as InputEventMouseButton
	var st := e as InputEventScreenTouch
	return (mb != null and mb.pressed) or (st != null and st.pressed)


func _gui_input(e: InputEvent) -> void:
	## Its first moment: a tap only skips (see HOLD_S).
	if _is_press(e):
		accept_event()
		finish()


func _input(e: InputEvent) -> void:
	## After HOLD_S: a tap skips it and still reaches what it was on.
	if mouse_filter == Control.MOUSE_FILTER_IGNORE and _is_press(e) and is_visible_in_tree():
		finish()


func finish() -> void:
	if _closing:
		return
	_closing = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE   # fading out: never in the way
	set_process(false)
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, Motion.QUICK)
	tw.tween_callback(queue_free)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, UI.BG, true)
	var c := r.get_center() + Vector2(0, -size.y * 0.08)
	var rad := clampf(minf(size.x, size.y) * 0.09, 22.0, 48.0)
	var name_fs := UI.FS_FIGURE if not Kit.desktop else Kit.fs_figure()
	# A short screen: everything moves up, so "Tap to skip" stays whole.
	c.y = maxf(rad + 8.0, minf(c.y, size.y - 60.0 - rad * 1.6 - name_fs * 1.6))
	SunMark.paint(self, c, rad)
	var f: Font = UI.DISPLAY
	var txt := PcApi.os_name().to_upper()
	var tw := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, name_fs).x
	draw_string(f, Vector2(c.x - tw * 0.5, c.y + rad * 1.6 + name_fs * 0.8), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, name_fs, UI.TEXT)
	# The chunky bar: a sunken well of square blocks.
	var bw := minf(size.x - 64.0, 280.0)
	var bh := 22.0
	var bar := Rect2(c.x - bw * 0.5, c.y + rad * 1.6 + name_fs * 1.6, bw, bh)
	PcLook.sunken(self, bar, UI.BG)
	var inner := bar.grow(-4.0)
	var gap := 3.0
	var bk := (inner.size.x - gap * float(BLOCKS - 1)) / float(BLOCKS)
	var lit := int(floor(share() * float(BLOCKS) + 0.001))
	for i in lit:
		draw_rect(Rect2(inner.position.x + i * (bk + gap), inner.position.y, bk, inner.size.y), UI.TEXT, true)
	var cap_fs := UI.FS_CAPTION if not Kit.desktop else Kit.fs_caption()
	var hint := "Tap to skip" if not Kit.desktop else "Click to skip"
	var hw := (UI.REG as Font).get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, cap_fs).x
	draw_string(UI.REG, Vector2(c.x - hw * 0.5, bar.end.y + 30.0), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, cap_fs, UI.SUB)
