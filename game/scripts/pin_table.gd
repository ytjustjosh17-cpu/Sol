class_name PinTable
extends DeskTable
## A DeskTable whose rows marked "pin": true stay on top in any sort (your
## holdings in a market), each group in the chosen order.
func _init(cols: Array, sort_by := "", ascending := true) -> void:
	super(cols, sort_by, ascending)

func _sorted(rows: Array) -> Array:
	var all: Array = super(rows)
	var top: Array = []
	var rest: Array = []
	for r in all:
		(top if bool((r as Dictionary).get("pin", false)) else rest).append(r)
	return top + rest
