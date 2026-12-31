@abstract
class_name FighterMotion
extends FighterGrabs

var sine_x := []
var sine_y := []

func auto_face() -> void:
	if opponent == null or stance == "air":
		return
	if not cur().get("control", false):
		return
	if side_facing() == facing:
		return
	if pattern == "walk_back" and buffer.dir(facing) == 4 and buffer.fresh_buttons(1) == 0:
		return
	if pattern in ["stand", "crouch"]:
		facing = -facing
		vel_x = 0
		set_pattern("crouch_turn" if stance == "crouch" else "turn")
	elif pattern == "walk_fwd":
		facing = -facing
		set_pattern("walk_back")
	elif pattern not in ["turn", "crouch_turn"] and (buffer.dir(facing) != 5 or buffer.fresh_buttons(1) != 0 or pattern == "walk_back"):
		turn_dir = buffer.dir(facing)
		facing = -facing
		face_pre = pattern_time
		face_ser = pat_serial

func cancel_turn(name: String, always := false) -> bool:
	var fr := cur()
	if opponent == null or String(fr.get("stance", stance)) == "air" or fr.get("control", false) or side_facing() == facing:
		return false
	if not always and int(fr.get("cn", 0)) != 2 and not (has_pattern(name) and data["patterns"][name].get("weak", false)):
		return false
	turn_around()
	return true

func turn_around() -> void:
	facing = -facing
	vel_x = -vel_x; acc_x = -acc_x

func side_facing() -> int:
	if opponent == null:
		return facing
	var ox := opponent.start_x if opponent.tick_count >= tick_count else opponent.pos_x
	if ox == pos_x:
		return facing
	return 1 if ox > pos_x else -1

var face_pre := -1
var turn_dir := 0
var face_ser := -1

func face_restore() -> void:
	if face_pre >= 0 and face_ser == pat_serial:
		facing = -facing
	face_pre = -1
	turn_dir = 0

func air_jump(d: int) -> void:
	jumps_left -= 1
	if side_facing() != facing:
		turn_around()
		d = mirror_dir(d)
	air_neutral = false
	set_pattern("djump_fwd" if d == 9 else ("djump_back" if d == 7 else "djump_up"))

const WALL_SE := 25
const CORNER_PUSH := 520
const DOWN_SE := 37
const DOWN_SHAKE := 12
const WALL_SHAKE := 15
const WALL_FX_Y := 128
const ATF1_SCREEN_SHAKE := 64
const ATF1_NO_SELF_STOP := 0x400

const PROXY_TIME := 8                  # +0x179
const PROXY_RANGE := 0x6400
const ATGD_NO_PROXY := 0x4000
var proxy_t := 0

func proxy_threat() -> bool:
	if opponent == null or opponent.ko or cur().get("no_guard", false):
		return false
	return _proxy_from(opponent) or opponent.mate != null and _proxy_from(opponent.mate)

func _proxy_from(o: Fighter) -> bool:
	if absi(o.pos_x - pos_x) < PROXY_RANGE and o.held_by == null and not o.cur().get("hit", []).is_empty() \
			and o.cur().has("atk") and not int(o.cur()["atk"].get("guard", 0)) & ATGD_NO_PROXY and o.hits_remaining() > 0:
		return true
	for e in o.effects:
		if absi(int(e["x"]) - pos_x) >= PROXY_RANGE:
			continue
		var fr: Dictionary = o.data["patterns"][e["pat"]]["frames"][e["fi"]]
		if not fr.get("hit", []).is_empty() and fr.has("atk") and not int(fr["atk"].get("guard", 0)) & ATGD_NO_PROXY \
				and o._effect_hits_remaining(e) > 0:
			return true
	return false

func proxy_tick() -> void:
	if ground_dash(true) or try_attack():
		proxy_t = 0
		return
	var d := buffer.dir(facing)
	if d != 1 and d != 4:
		proxy_t = 0
	elif proxy_threat():
		proxy_t = PROXY_TIME
		var want := "guard_crouch" if d == 1 else "guard_stand"
		if pattern != want:
			set_pattern(want)
	if proxy_t > 0:
		proxy_t -= 1
	if proxy_t == 0:
		if stance == "crouch":
			set_pattern("crouch" if InputBuffer.is_down(d) else "stand_up")
		else:
			set_pattern("crouch_start" if InputBuffer.is_down(d) else "stand")

func ground_dash(macro := false) -> bool:
	var AB := InputBuffer.A | InputBuffer.B
	var ab: bool = macro and buffer.fresh_buttons(press_window()) & AB != 0 and buffer.buttons(0) & AB == AB
	for d: int in [6, 4]:
		var pat := "dash" if d == 6 else "backdash"
		if pattern != pat and has_pattern(pat) and (ab and buffer.dir(facing) == d or buffer.dash_input(d, facing)):
			if ab:
				buffer.consume_buttons(press_window() + 1)
			set_pattern(pat)
			return true
	return false

var _cw_data: Dictionary
var _cw := {}

func _crouch_walks() -> Dictionary:
	if not is_same(_cw_data, data):
		_cw_data = data
		_cw = {}
		for c in data.get("commands", []):
			if c.get("kind", "") == "crouch_walk" and has_pattern(c["pattern"]):
				_cw[int(c.get("dir", 3))] = [c["pattern"], c.get("stand", false)]
	return _cw

func _crouch_walk(d: int) -> String:
	var w: Array = _crouch_walks().get(d, [])
	return w[0] if not w.is_empty() and (stance == "crouch" or w[1]) else ""

func _is_crouch_walking() -> bool:
	return pattern != "" and _crouch_walks().values().any(func(w): return w[0] == pattern)

func ground_control() -> void:
	var d := turn_dir if turn_dir != 0 else buffer.dir(facing)
	if ground_dash():
		pass
	elif InputBuffer.is_up(d):
		start_jump()
	elif cur().get("no_walk", false):
		pass
	elif (d == 4 and stance == "stand" or d == 1 and stance == "crouch") and proxy_threat():
		proxy_t = PROXY_TIME
		set_pattern("guard_crouch" if stance == "crouch" else "guard_stand")
	elif _crouch_walk(d) != "":
		if pattern != _crouch_walk(d):
			set_pattern(_crouch_walk(d))
	elif InputBuffer.is_down(d) and not _is_crouch_walking():
		if pattern != "crouch" and pattern != "crouch_start" and pattern != "crouch_turn":
			set_pattern("crouch_start")
	elif d == 6:
		if pattern != "walk_fwd":
			set_pattern("walk_fwd")
	elif d == 4:
		if pattern != "walk_back":
			set_pattern("walk_back")
	else:
		if pattern == "crouch":
			set_pattern("stand_up")
		elif pattern == "walk_fwd" or pattern == "walk_back":
			set_pattern("stand")

var launch_hj := false
var bgm_off := false

func start_jump(cancel := 0) -> void:
	var d := cancel if cancel != 0 else (turn_dir if turn_dir != 0 else buffer.dir(facing))
	var kind := "up"
	if d == 9: kind = "fwd"
	elif d == 7: kind = "back"
	var high := cancel == 0 and buffer.high_jump(facing)
	jumps_left = int(data.get("air_jumps", 1))
	air_neutral = false
	air_count = 0
	var name := ("hjump_" if high else "jump_") + kind
	if cancel == 8 and launch_hj and has_pattern(String(data.get("cancel_hjump", ""))):
		name = data["cancel_hjump"]
	if not has_pattern(name):
		name = "jump_" + kind
	set_pattern(name)

var slide := 0
var slide_step := 0
var slide_from := 0
var slide_pat := ""
var slide_air := false

func _slide_enter(flags: int) -> void:
	if slide_from != 0 and slide_pat != pattern:
		slide += slide_from
		slide_step = slide / 10
		slide_from = 0
	if flags & 2:
		slide = 0
		slide_step = 0

func slide_reset() -> void:
	slide = 0; slide_step = 0; slide_from = 0

func _slide_tick() -> int:
	var air := stance == "air"
	if air and not slide_air:
		slide = slide / 3
	slide_air = air
	var out := slide
	if not air and slide != 0:
		var next := slide - slide_step
		slide = next if signi(next) == signi(slide) else 0
	return out

var land_pending := ""

func air_control() -> void:
	var ok := airdash_ok()
	if ok and pattern != "airdash_fwd" and buffer.dash_input(6, facing):
		set_pattern("airdash_fwd")
	elif ok and pattern != "airdash_back" and buffer.dash_input(4, facing):
		set_pattern("airdash_back")
	elif jumps_left > 0 and air_neutral and InputBuffer.is_up(buffer.dir(facing)):
		air_jump(buffer.dir(facing))

func airdash_ok() -> bool:
	return air_count < int(data.get("air_dash_limit", 1)) and -pos_y > AIRDASH_MIN_HEIGHT

func integrate() -> void:
	if int(cur().get("slide", 0)) & 1 and hitstun == 0 and blockstun == 0:
		slide_from = vel_x * facing
		slide_pat = pattern
	else:
		slide_from = 0
	var slid := _slide_tick()
	var vmax := 0 if max_vx == 1 else max_vx
	if has_max_vx and acc_x == 0:
		vel_x = clampi(vel_x, -absi(vmax), absi(vmax))
	elif has_max_vx and (acc_x < 0 and vel_x >= max_vx and vel_x + acc_x < max_vx \
			or acc_x > 0 and vel_x <= max_vx and vel_x + acc_x > max_vx):
		vel_x = vmax
		acc_x = 0
	elif acc_x != 0 and vel_x != 0 and signi(vel_x + acc_x) != signi(vel_x):
		vel_x = 0
		acc_x = 0
	else:
		vel_x += acc_x
	vel_y += acc_y
	if hitstun > 0 or blockstun > 0 or held_by != null:
		sine_x = []; sine_y = []
	var dx := vel_x * facing + slid + sine_step(sine_x)
	var dy := vel_y + sine_step(sine_y)
	if stance == "air" and (pos_y < GROUND_Y or pos_y == GROUND_Y and hitstun == 0) and dy > 0 and pos_y + dy >= GROUND_Y:
		pos_x += dx * (GROUND_Y - pos_y) / dy
	else:
		pos_x += dx
	pos_y += dy
	if stance != "air" and (vel_y < 0 or vel_y > 0 and pos_y - dy < GROUND_Y) and hitstun == 0 and held_by == null:
		stance = "air"
		air_from_vec = true
	elif stance != "air":
		pos_y = GROUND_Y
		vel_y = 0

func floor_hit() -> void:
	spawn_sys_effect(4, pos_x, pos_y)
	Fighter.start_shake(DOWN_SHAKE, 0)
	sys_events.append({"kind": "se", "bank": 0, "id": DOWN_SE, "n": 1, "prob": 0})

func check_landing() -> void:
	var below := tp_below
	tp_below = false
	if stance != "air" or pos_y < GROUND_Y or vel_y < 0:
		return
	if not below and pos_y == GROUND_Y and vel_y == 0 and acc_y <= 0 and (holding != null or hitstun == 0 and not KNOCK_PATS.has(pattern) and pattern != "down"):
		return
	if pos_y == GROUND_Y and vel_y > 0 and hitstun == 0:
		return
	var fall_v := [vel_y, acc_y]
	pos_y = GROUND_Y
	vel_y = 0
	acc_y = 0
	air_from_vec = false
	jumps_left = int(data.get("air_jumps", 1))
	air_count = 0
	var p: Dictionary = data["patterns"][pattern]
	stance = "stand"
	if hitstun != 0 and not bounce_vec.is_empty():
		var b: Array = bounce_vec
		bounce_vec = []
		ukemi = maxi(ukemi_all - 2, 0)
		slide_reset()
		floor_hit()
		if bounce_seq >= 0 and data.get("seq_map", {}).has(str(bounce_seq)):
			set_pattern(pat_for_seq(bounce_seq))
		bounce_seq = -1
		vel_x = int(b[0]) * bound_dir; acc_x = int(b[2]) * bound_dir
		vel_y = int(b[1]); acc_y = int(b[3])
		stance = "air"
		pos_y = GROUND_Y
		return
	if hitstun != 0:
		slide_reset()   # +0x1E (0x461700)
		bound_flags = 0
		hitstun = 0
		waking = true
		var slide_v := vel_x
		vel_x = 0
		acc_x = 0
		if not has_pattern("down"):
			combo_end()
		gtech_t = GTECH_WINDOW if can_gtech and not ko and has_gtech() else 0
		var lp: Dictionary = data["patterns"].get(pattern, {})
		if KNOCK_PATS.has(pattern) and int(lp.get("land_frame", -1)) >= 0:
			land_pending = pattern
			landed_in_pattern = false
			if lp["frames"][int(lp["land_frame"])].get("vec", {}).get("xm", "") == "add":
				vel_x = slide_v
		else:
			set_pattern("down" if has_pattern("down") else "stand")
		floor_hit()
		return
	if blockstun != 0:
		blockstun = 0
		combo_end()
		guard_count = 0
		if pattern != "guard_air":
			set_pattern("stand")
			return
	if cur().has("land_pat") and hitstun == 0 and has_pattern(String(cur()["land_pat"])):
		land_pending = pattern
		return
	var lf := int(cur().get("land", p.get("land_frame", -1)))
	if lf >= 0 and landed_in_pattern and lf == landed_lf and frame_idx >= lf and hitstun == 0:
		return
	if lf >= 0:
		landed_in_pattern = true
		landed_lf = lf
		var to: Dictionary = p["frames"][lf]
		if to.get("stance", "") == "air" and not to.has("vec"):
			vel_y = fall_v[0]; acc_y = fall_v[1]
	land_pending = pattern

func apply_landing() -> void:
	var p: Dictionary = data["patterns"][pattern]
	if cur().has("land_pat") and has_pattern(String(cur()["land_pat"])):
		set_pattern(String(cur()["land_pat"]))
		if stance == "air":
			stance = "stand"
		return
	var lf := int(cur().get("land", p.get("land_frame", -1)))
	if lf >= 0:
		enter_frame(lf)
		if stance == "air" and vel_y <= 0 and acc_y <= 0:
			stance = "stand"
	else:
		var land: String = p.get("land", "jump_land")
		set_pattern(land if data["patterns"].has(land) else "stand")
