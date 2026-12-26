class_name CountLabel
extends Label
## A money label that glides to new values instead of jumping. It never
## restarts: each frame it closes part of the gap to the target and lands
## exactly on it, however often the target moves (an auto clicker).

var target := 0.0
var shown := 0.0
var formatter: Callable
var source: Callable   # if set, read every frame for the target (the cash on Earn)
var fit_width := 0.0   # if set, the font shrinks so long numbers stay on one line
var caps_money := false   # r6: a display (all caps) figure: money with small letters (Qa, e14) switches to UI.caps_font
var _base_size := 0
var _poll := 0.0
var _jump := false   # r18: another game: its figure at once (a glide down from the last one's billions took 3 s)


func _init(fmt: Callable) -> void:
	formatter = fmt
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Game.game_reset.connect(_on_other_game)


func _on_other_game() -> void:
	_jump = true
	_poll = 0.0


func set_value(v: float, instant := false) -> void:
	target = v
	if instant or _jump or (text == "" and v == shown):   # r5: £0 at the start shows "£0", never a blank
		_jump = false
		shown = v
		_show(formatter.call(shown))


func _show(t: String) -> void:
	var grew := t.length() != text.length()
	text = t
	if caps_money:
		var cf := UI.caps_font(t)
		if get_theme_font("font") != cf:
			add_theme_font_override("font", cf)
	if fit_width <= 0.0 or not grew:
		return
	if _base_size == 0:
		_base_size = get_theme_font_size("font_size")
	var f := get_theme_font("font")
	var fs := _base_size
	while fs > 20 and f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > fit_width:
		fs -= 2
	add_theme_font_size_override("font_size", fs)


static func step(from: float, to: float, delta: float) -> float:
	## One frame of the glide: an eased chase that never overshoots and
	## lands exactly on `to` once close (half a penny, or 0.05%).
	if from == to:
		return to
	var v := lerpf(from, to, minf(1.0, delta * 12.0))
	if absf(to - v) < maxf(0.005, absf(to) * 0.0005):
		v = to
	return v


func _process(delta: float) -> void:
	if source.is_valid():
		if not is_visible_in_tree():
			return   # out of sight: nothing to show
		# D1: the source is read ten times a second (the cash itself moves in
		# slow ticks); the glide to the target still runs every frame.
		_poll -= delta
		if _poll <= 0.0:
			_poll = 0.1
			set_value(float(source.call()))
	if shown == target:
		if text == "" and formatter.is_valid():
			_show(formatter.call(shown))   # r5: a value that starts where it stands (£0) still shows
		return
	shown = step(shown, target, delta)
	_show(formatter.call(shown))
