class_name InputBuffer
extends RefCounted

const SIZE := 64
const A := 1
const B := 2
const C := 4
const D := 8
const BTN_SHIFT := 4

var history: PackedInt32Array = PackedInt32Array()
var device_prefix := "p1_"

func _init(prefix := "p1_") -> void:
	device_prefix = prefix
	history.resize(SIZE)
	history.fill(5)

func poll() -> void:
	push(read_raw())

func read_raw() -> int:
	var h := -1 if _down("left") else (1 if _down("right") else 0)
	var v := -1 if _down("down") else (1 if _down("up") else 0)
	var btn := 0
	if _down("a"): btn |= A
	if _down("b"): btn |= B
	if _down("c"): btn |= C
	if _down("d"): btn |= D
	if _down("e"):
		if e_mask == 0:
			e_mask = e_buttons(raw_to_numpad(h, v))
		btn |= e_mask
	else:
		e_mask = 0
	return raw_to_numpad(h, v) | (btn << BTN_SHIFT)

func _down(name: String) -> bool:
	var act := device_prefix + name
	return InputMap.has_action(act) and (Input.is_action_pressed(act) or Engine.is_in_physics_frame() and Input.is_action_just_pressed(act))

var e_mask := 0
static func e_buttons(raw_dir: int) -> int:
	return A | B | C if raw_dir == 5 else A | D

func push(raw_dir: int) -> void:
	history.insert(0, raw_dir)
	history.resize(SIZE)

static func raw_to_numpad(h: int, v: int) -> int:
	return 5 + h + v * 3

static func rel(raw: int, facing: int) -> int:
	var raw_dir := raw & 15
	var btn := raw & ~15
	if facing > 0:
		return raw
	var col := (raw_dir - 1) % 3
	var row := (raw_dir - 1) / 3
	return (row * 3 + (2 - col) + 1) | btn

func dir(facing: int, ago := 0) -> int:
	return rel(history[ago] & 15, facing)

func buttons(ago := 0) -> int:
	return history[ago] >> BTN_SHIFT

func held_mask(n: int) -> int:
	var m := 0
	for i in mini(n, SIZE):
		m |= history[i]
	return m >> BTN_SHIFT

func pressed_button(window := 3) -> int:
	for b in [C, B, A, D]:
		for i in range(window):
			if (buttons(i) & b) and not (buttons(i + 1) & b):
				return b
	return 0

func press_age(b: int, window := 3) -> int:
	for i in range(window):
		if (buttons(i) & b) and not (buttons(i + 1) & b):
			return i
	return -1

func fresh_buttons(window := 3) -> int:
	var m := 0
	for i in range(window):
		m |= buttons(i) & ~buttons(i + 1)
	return m

func consume_buttons(window := 4) -> void:
	var acc := 0
	for i in range(window):
		acc |= buttons(i)
		history[i + 1] = history[i + 1] | (acc << BTN_SHIFT)

func pressed_mask(mask: int, window := 3) -> bool:
	for i in range(window):
		if (buttons(i) & mask) & ~buttons(i + 1):
			return true
	return false

func motion(cmd: String, facing: int, window := 20, last_window := 8, start := 0) -> bool:
	var idx := cmd.length() - 1
	for i in range(start, mini(start + window, SIZE - 1)):
		var d := dir(facing, i)
		var want := int(cmd[idx])
		var ok := false
		if want == 0:
			var nb := int(cmd[idx + 1]) if idx + 1 < cmd.length() else 5
			ok = d != nb and not (nb == 2 and is_down(d))
		else:
			ok = d == want
		if ok:
			if idx == cmd.length() - 1 and i - start > last_window:
				return false
			idx -= 1
			if idx < 0:
				return _first_fresh(cmd, facing, i, start + window)
	return false

const CMD_GAP := 8
func command(cmd: String, btn: int, facing: int, ago := 0) -> bool:
	for t in ago + 1:
		if _command_at(cmd, btn, facing, t):
			return true
	return false

func motion_only(cmd: String, facing: int) -> bool:
	var at := 0
	while at <= 2 and dir(facing, at) != int(cmd[-1]):
		at += 1
	return at <= 2 and _dirs_back(cmd, facing, at)

func _command_at(cmd: String, btn: int, facing: int, t: int) -> bool:
	for s in range(t, mini(t + 3, SIZE - 2)):
		if buttons(s) & btn == btn and not _held_long(btn, s):
			return _dirs_back(cmd, facing, s)
	return false

func _dirs_back(cmd: String, facing: int, at: int) -> bool:
	for k in range(cmd.length() - 1, -1, -1):
		var want := int(cmd[k])
		if want == 0:
			want = 5
		var stop := mini(at + CMD_GAP, SIZE - 1)
		while at <= stop and dir(facing, at) != want:
			at += 1
		if at > stop:
			return false
	return true

func clear() -> void:
	for i in range(1, SIZE):
		history[i] = history[0]

func lever_button(cmd: String, btn: int, facing: int) -> bool:
	for s in (1 if cmd == "" else 3):
		var d := dir(facing, s)
		if buttons(s) & btn == btn and not _held_long(btn, s) \
				and (cmd == "" or (is_down(d) if cmd == "V" else str(d) == cmd)):
			return true
	return false

func _held_long(btn: int, s: int) -> bool:
	for b in [A, B, C, D]:
		if btn & b and buttons(s + 1) & b and buttons(s + 2) & b:
			return true
	return false

func _first_fresh(cmd: String, facing: int, at: int, window: int) -> bool:
	if not cmd.begins_with("62"):
		return true
	var first := int(cmd[0])
	var j := at
	while j < SIZE - 1 and dir(facing, j + 1) == first:
		j += 1
	return j < window

static func is_up(d: int) -> bool: return d >= 7
static func is_down(d: int) -> bool: return d <= 3
static func is_fwd(d: int) -> bool: return d == 3 or d == 6 or d == 9
static func is_back(d: int) -> bool: return d == 1 or d == 4 or d == 7

func dash_input(target: int, facing: int) -> bool:
	var at := 0
	while at <= 2 and dir(facing, at) != target:
		at += 1
	return at <= 2 and _dirs_back("0%d0" % target, facing, at)

const TAP_HOLD := 8
const TAP_FRESH := 2
func double_tap(target: int, facing: int, gap := 7, strict := false) -> bool:
	var matches := func(d: int) -> bool:
		if strict:
			return d == target
		return is_fwd(d) if target == 6 else is_back(d)
	if not matches.call(dir(facing, 0)):
		return false
	var at := 0
	while at < TAP_FRESH and matches.call(dir(facing, at + 1)):
		at += 1
	if matches.call(dir(facing, at + 1)):
		return false
	var released := false
	for i in range(at + 1, at + gap + 2):
		var d := dir(facing, i)
		if not matches.call(d):
			if not is_down(d):
				released = true
		elif released:
			return not matches.call(dir(facing, i + TAP_HOLD))
	return false

func up_pressed(facing: int) -> bool:
	return is_up(dir(facing, 0)) and not is_up(dir(facing, 1))

func high_jump(facing: int, window := 10) -> bool:
	if not is_up(dir(facing, 0)):
		return false
	for i in range(1, window + 1):
		if is_down(dir(facing, i)):
			return true
	return false
