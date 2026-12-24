class_name PlanCard
extends CityEventCard
## The run plan's step to do now, on Goals: one line, its bar and what it
## pays. Hides its whole panel on a Calm run and once every step is done.

var panel: Control   # what to hide with it


func _init(p: Control) -> void:
	super()
	name = "PlanCard"
	panel = p
	panel.visible = false


func refresh() -> void:
	var st := Game.plan_step()
	panel.visible = not st.is_empty()
	if st.is_empty():
		return
	_head.visible = true
	_title.text = String(Game.run_twist()["name"]) + ("" if Kit.desktop else " plan")   # the PC panel already says Run plan
	_right.text = "Step %d of 3" % (int(st["n"]) + 1)
	for i in range(1, _rows.size()):
		(_lines[i] as Control).visible = false
		(_rows[i][3] as Control).visible = false
	var r: Array = _rows[0]
	(r[0] as Label).text = String(st["text"])
	var have := float(st["have"])
	(r[1] as Label).text = Game.money_short(have) if bool(st["money"]) else "%s / %s" % [Game.group(int(have)), Game.group(int(st["need"]))]
	var bar: Control = r[3]
	(r[2] as ColorRect).size = Vector2(bar.size.x * clampf(have / maxf(1.0, float(st["need"])), 0.0, 1.0), bar.size.y)
	_foot.text = "Pays %s." % Game.money_short(float(st["pay"]))
