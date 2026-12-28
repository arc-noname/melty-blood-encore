class_name MenuNav
extends RefCounted

const DIRS := {"ui_up": "up", "ui_down": "down", "ui_left": "left", "ui_right": "right"}
const FIRST := 0.35
const REPEAT := 0.08

var _held := ""
var _t := 0.0

func poll(dt: float) -> Array:
	var out := []
	var cur := ""
	for a in DIRS:
		if Input.is_action_pressed(a):
			cur = a
			if Input.is_action_just_pressed(a):
				out.append(DIRS[a])
				_held = a
				_t = FIRST
	if cur == "" or not Input.is_action_pressed(_held):
		_held = ""
	elif _held != "":
		_t -= dt
		if _t <= 0.0:
			_t += REPEAT
			out.append(DIRS[_held])
	if Input.is_action_just_pressed("ui_accept") and not Input.is_key_pressed(KEY_ALT): out.append("accept")
	if Input.is_action_just_pressed("ui_cancel"): out.append("cancel")
	if InputMap.has_action("ui_page_up") and Input.is_action_just_pressed("ui_page_up"): out.append("prev")
	if InputMap.has_action("ui_page_down") and Input.is_action_just_pressed("ui_page_down"): out.append("next")
	return out
