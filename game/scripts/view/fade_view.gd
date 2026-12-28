class_name FadeView
extends Node2D

const COLORS := [Color.WHITE, Color.BLACK, Color(1, 0, 0)]
const SIZE := Vector2(640, 480)

var layer := 0
var list: Array = []   # {no, len, color, left, total}

func start(ev: Dictionary) -> void:
	list.append({"no": int(ev["no"]), "len": maxi(int(ev["len"]), 1), "color": int(ev["color"]),
		"left": int(ev["life"]), "total": int(ev["life"]), "new": true})
	queue_redraw()

func clear() -> void:
	list.clear()
	queue_redraw()

func tick(frozen: bool) -> void:
	if list.is_empty():
		return
	for e in list:
		if e["new"]:
			e["new"] = false
		elif not frozen:
			e["left"] -= 1
	list = list.filter(func(e): return e["left"] > 0)
	queue_redraw()

static func alpha(e: Dictionary) -> int:
	var left: int = e["left"]
	var n: int = e["len"]
	if e["no"] == 24:
		return mini((e["total"] - left) * 255 / n, 255)
	if left >= n:
		return 255
	return clampi(int(255.0 / maxi(e["total"] * 2 - n, 1) * left), 0, 255)

func _draw() -> void:
	for e in list:
		draw_rect(Rect2(Vector2.ZERO, SIZE), Color(COLORS[clampi(e["color"], 0, 2)], alpha(e) / 255.0))
