class_name AssetTile
extends Control
## A mark for a company or coin. Coins show their real logo (assets/coins, CC0);
## shares show their company's own made-up mark (assets/logos): a bare flat
## shape in its sector's tone (1.6), no tile, disc or gloss behind it.
## Anything without one falls back to a plain disc with its first letter.

var sym := ""
var col := UI.TEXT
var cut := UI.PANEL   # colour of the fallback disc's letter


func _init(s := "", side := 40.0) -> void:
	sym = s
	col = UI.asset_color(s)
	custom_minimum_size = Vector2(side, side)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


static var _logos := {}
const RED_LOGOS := ["AVAX", "TRX"]   # coin logos whose own colour is red


static func _is_share(s: String) -> bool:
	for st in Data.STOCKS:
		if st[0] == s:
			return true
	return false


static func logo(sym: String) -> Texture2D:
	## The coin's real logo (CC0 set in assets/coins), the company's own made-up
	## logo (assets/logos), or null if there isn't one.
	if not _logos.has(sym):
		_logos[sym] = null
		for path in ["res://assets/coins/%s.svg" % sym, "res://assets/logos/%s.svg" % sym]:
			if ResourceLoader.exists(path):
				_logos[sym] = load(path)
				break
	return _logos[sym]


func _draw() -> void:
	var w := size.x
	var c := size * 0.5
	var r := w * 0.36
	var tex := logo(sym)
	if tex != null:
		# A share's mark has no disc round it, so it fills the box a little
		# more than a coin's round logo to weigh the same.
		var d := r * (2.5 if _is_share(sym) else 2.3)
		draw_texture_rect(tex, Rect2(c - Vector2(d, d) * 0.5, Vector2(d, d)), false)
		if RED_LOGOS.has(sym):
			# A red logo gets a thin ring, so the sun stays the only big red.
			draw_arc(c, d * 0.5 - 0.75, 0.0, TAU, 40, UI.SUB, 1.5, true)
		return
	match sym:
		"SHIB":
			# Orange disc with a simple dog face: two ears and a light muzzle.
			draw_colored_polygon(UI.circle_poly(c, r * 1.15, 40), col)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.75, -r * 0.2), c + Vector2(-r * 0.55, -r * 0.95), c + Vector2(-r * 0.15, -r * 0.45)]), UI.INK)
			draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.75, -r * 0.2), c + Vector2(r * 0.55, -r * 0.95), c + Vector2(r * 0.15, -r * 0.45)]), UI.INK)
			draw_circle(c + Vector2(0, r * 0.3), r * 0.42, UI.SHIB_FACE)
			draw_circle(c + Vector2(0, r * 0.18), r * 0.12, UI.INK)
			return
		"PEPE":
			# Green disc with two big frog eyes.
			draw_colored_polygon(UI.circle_poly(c, r * 1.15, 40), col)
			for sx in [-1.0, 1.0]:
				draw_circle(c + Vector2(sx * r * 0.42, -r * 0.2), r * 0.34, UI.TEXT)
				draw_circle(c + Vector2(sx * r * 0.42 + r * 0.08, -r * 0.18), r * 0.15, UI.INK)
			draw_arc(c + Vector2(0, r * 0.25), r * 0.45, 0.2, PI - 0.2, 16, UI.INK, r * 0.12, true)
			return
	# Anything without its own logo (every share and coin has one today): a
	# plain disc with the first letter, so a new symbol never shows blank.
	draw_colored_polygon(UI.circle_poly(c, r * 1.1, 40), col)
	var initial := sym.substr(0, 1)
	for st in Data.STOCKS:
		if st[0] == sym:
			initial = String(st[1]).substr(0, 1)
	var font: Font = UI.DISPLAY
	var fs := int(r * 1.3)
	var tw := font.get_string_size(initial, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	draw_string(font, Vector2(c.x - tw.x * 0.5, c.y + fs * 0.36), initial, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, cut)
