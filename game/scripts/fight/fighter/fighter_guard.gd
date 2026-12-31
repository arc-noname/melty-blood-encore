@abstract
class_name FighterGuard
extends FighterCircuit

func stun_tick() -> void:
	stun_el += 1
	if auto_spark:
		auto_spark = false
		if circuit == CIRCUIT_HEAT and hitstun != 0 and not counter_hit and (opponent == null or opponent.hitstun == 0) \
				and can_spark() and start_spark():
			return
	if try_circuit_spark():
		return
	if blockstun > 0:
		if try_special(true):
			return
	if ukemi > 0:
		ukemi -= 1
	var dummy_tech := gtech_mode > 0 and not controlled and bot == null
	if hitstun == -1 and stance == "air" and ukemi == 0 and air_tech_ok and not ko and has_pattern("tech") \
			and (dummy_tech or buffer.pressed_button(3) != 0):
		var lever: int = [5, 5, 6, 4][gtech_mode] if dummy_tech else buffer.dir(facing)
		if not dummy_tech:
			buffer.consume_buttons(press_window() + 1)
		hitstun = 0
		combo_end()
		set_pattern("tech")
		var n := 93 if InputBuffer.is_fwd(lever) else (95 if InputBuffer.is_back(lever) else 94)
		var tv: Array = data.get("bounds", {}).get(str(n), {}).get("vec", [TECH_VX, TECH_VY, 0, TECH_AY])
		vel_x = int(tv[0]); acc_x = int(tv[2])
		vel_y = int(tv[1]); acc_y = int(tv[3])
		spawn_sys_effect(172, pos_x, pos_y - 60 * UNITS)   # 受け身発生
		return
	if hitstun > 0:
		hitstun -= 1
		if hitstun == 0:
			throw_inv_t = THROW_INV_AFTER_HIT
			recover()
	if blockstun > 0:
		blockstun -= 1
		if blockstun == 0:
			guard_recover()

func gtech_tick() -> void:
	gtech_t -= 1
	if not is_lying() or ko:
		gtech_t = 0
		return
	var opt := -1
	if gtech_mode > 0 and not controlled and bot == null:
		opt = [-1, 0, 2, 1][gtech_mode]
	else:
		for c in GTECH_CMDS:
			if gtech_input(int(c[0])):
				opt = int(c[1])
				break
	if opt < 0:
		return
	gtech_t = 0
	gtech_pending = opt
	strike_inv_t = maxi(strike_inv_t, 1)
	throw_inv_t = maxi(throw_inv_t, 2)

func gtech_input(d: int) -> bool:
	for ago in 3:
		if buffer.dir(facing, ago) == d and buffer.dir(facing, ago + 1) == 5:
			return true
	return false

func start_ground_tech() -> void:
	var n := gtech_pending
	gtech_pending = -1
	var b: Dictionary = data.get("bounds", {}).get(str(90 + n), {})
	var v: Array = b.get("vec", [[-100, -1500, 0, 150], [-1800, -1800, 70, 150], [2200, -1900, -70, 150]][n])
	combo_end()
	hitstun = 0
	bound_id = 90 + n
	set_pattern(pat_for_seq(GTECH_PAT_SEQ))
	stance = "air"
	vel_x = int(v[0]); acc_x = int(v[2])
	vel_y = int(v[1]); acc_y = int(v[3])
	spawn_sys_effect(GTECH_FX, pos_x, pos_y)

func guard_hold_frame(pat: String) -> int:
	var fs: Array = data["patterns"][pat]["frames"]
	for i in fs.size():
		if fs[i].get("control", false) or fs[i].get("air_control", false):
			return maxi(i - 1, 0)
	return 0

func guard_recover() -> void:
	var fs := frames()
	var to := guard_hold_frame(pattern) + 1 if pattern in ["guard_stand", "guard_crouch", "guard_air"] else fs.size()
	if to >= fs.size() or (stance == "air") != (pattern == "guard_air"):
		recover()
		return
	combo_end()
	guard_count = 0
	if stance != "air":
		vel_x = 0; acc_x = 0
		air_count = 0
	_advancing = false
	enter_frame(to)

func recover() -> void:
	combo_end()
	if stance == "air":
		var fall: Array = data.get("fall", ["jump_up", 4])
		set_pattern(fall[0], int(fall[1]))
	elif pattern == "hit_crouch" or pattern == "guard_crouch":
		set_pattern("crouch")
		auto_face()
	else:
		set_pattern("stand")
		auto_face()

const REDUCE_TIME := 5
const REDUCE_LOCK := 6
const REDUCE_RATE := 0.7

func reduce_tick() -> void:
	var press := buffer.buttons(0) & ~buffer.buttons(1) & 15
	if reduce_t > 0:
		reduce_t -= 1
		if reduce_t == 0:
			reduce_lock_t = REDUCE_LOCK
	elif reduce_lock_t > 0:
		reduce_lock_t -= 1
		if press != 0:
			reduce_lock_t = REDUCE_LOCK
	elif press != 0:
		reduce_t = REDUCE_TIME

func guard_reset() -> void:
	var m := guard_moon()
	guard_gauge = float(m["max"]); guard_heal = float(m["heal"]); guard_state = GUARD_STATE_OK
	guard_stop = 0; guard_count = 0; gq = 0.0; gq_stop = 0
	exg_state = 0; exg_t = 0; exg_meter_t = 0; crush_t = 0; break_t = 0; break_total = 0

func guard_tick() -> void:
	var m := guard_moon()
	var mx: float = m["max"]
	if guard_state == GUARD_STATE_OK:
		if guard_gauge != mx and guard_stop == 0:
			guard_gauge = minf(guard_gauge + int(guard_heal), mx)
			guard_heal += float(m["plus"])
	else:
		guard_gauge += int(maxf(mx / float(m["recover"]), 1.0))
		if guard_gauge >= mx:
			guard_gauge = mx
			guard_state = GUARD_STATE_OK
		guard_stop = 0
	if guard_stop > 0:
		guard_stop -= 1
	if gq_stop > 0:
		gq_stop -= 1
	elif gq > 0.0:
		gq = maxf(gq - float(m["gq_rec"]), 0.0)
	elif gq < 0.0:
		gq = minf(gq + float(m["gq_rec"]), 0.0)
	if exg_meter_t > 0:
		exg_meter_t -= 1
	if break_t > 0:
		break_t -= 1

func guard_damage(p: int, ex: bool, si: int) -> bool:
	if guard_state != GUARD_STATE_OK:
		return false
	var m := guard_moon()
	if ex:
		p = -int(float(m["max"]) / EXG_HEAL)
	if p == 0:
		return false
	var d := p
	if p < 0:
		d = int(p * (gq / float(m["gq_max"]) + 1.0))
	else:
		d = int(p * (gq + 1.0))
		if guard_count > 0 and float(m["correct"]) != 1.0:
			d = int(d * float(m["correct"]))
		d = int(d * GUARD_VAL[si])
	guard_gauge -= d
	guard_stop = int(m["stop"])
	guard_heal = float(m["heal"])
	if guard_gauge < 0.0:
		guard_gauge = 0.0
		guard_state = GUARD_STATE_BROKEN
		return true
	guard_gauge = minf(guard_gauge, float(m["max"]))
	return false

func guard_low() -> bool:
	return guard_state == GUARD_STATE_OK and guard_gauge / float(guard_moon()["max"]) < GUARD_LOW

func ex_guard_tick() -> void:
	exg_t += 1
	var back := InputBuffer.is_back(buffer.dir(facing))
	match exg_state:
		0:
			if not back:
				exg_state = 1; exg_t = 0
		1:
			if back:
				exg_state = 10; exg_t = 0
		10:
			if not back or exg_t >= (EXG_WINDOW_BLOCKING if blockstun != 0 else EXG_WINDOW):
				exg_state = 0xFF; exg_t = 0
		0xFF:
			if exg_t >= EXG_LOCK and not back:
				exg_state = 0; exg_t = 0

func is_ex_guard() -> bool:
	return bool(guard_moon()["ex"]) and exg_state == 10

func guard_crush(attacker: Fighter, proj: Dictionary) -> void:
	gq = 0.0; gq_stop = 0
	var hp_pt := hit_point(attacker, proj)
	sys_events.append({"kind": "burst", "x": hp_pt.x, "y": hp_pt.y})
	spawn_sys_effect(CRUSH_FX, hp_pt.x, hp_pt.y)
	sys_events.append({"kind": "se", "bank": 0, "id": CRUSH_SE, "n": 1, "prob": 0})
	Fighter.start_shake(CRUSH_SHAKE, 1)
	for f in [self] + others():
		f.slow_left = CRUSH_SLOW; f.slow_phase = 0
	hud_msgs.append(HUD_GUARD_BREAK)
	blockstun = 0
	if stance == "air":
		var b := bound_for(CRUSH_AIR_BOUND)
		var v: Array = b.get("vec", [500, -1500, 0, 150])
		var dir := (attacker.facing if proj.is_empty() else int(proj["facing"])) * facing
		set_pattern("hit_air" if has_pattern("hit_air") else "stand")
		stance = "air"
		if pos_y == 0:
			pos_y = -1
		vel_x = int(v[0]) * dir; acc_x = int(v[2]) * dir
		vel_y = int(v[1]); acc_y = int(v[3])
		bound_flags = int(b.get("flags", 0)); bounce_vec = b.get("bounce", []); bounce_seq = int(b.get("bounce_seq", -1)); bound_dir = dir
		bound_id = CRUSH_AIR_BOUND
		vec_el = 1
		vec_time = int(b.get("gtime", 0))
		hitstun = -1
		ukemi = 9999
		ukemi_all = 9999
		return
	var crouch := stance == "crouch"
	var pat := "guard_crush_crouch" if crouch else "guard_crush"
	hitstun = 0
	vel_x = 0; acc_x = 0; vel_y = 0; acc_y = 0
	if has_pattern(pat):
		set_pattern(pat)
		crush_t = CRUSH_TIME
	else:
		set_pattern("crouch" if crouch else "stand")

func crush_tick() -> void:
	if crush_t <= 0:
		return
	if pattern != "guard_crush" and pattern != "guard_crush_crouch":
		crush_t = 0
		return
	crush_t -= 1
	if crush_t == 0:
		var nxt := pattern + "_end"
		set_pattern(nxt if has_pattern(nxt) else "stand")

func circuit_break(t: int, flags: int, at := Vector2i.MAX, bare := false) -> void:
	var broken := break_t > 0
	if not broken:
		if at == Vector2i.MAX:
			at = Vector2i(pos_x, pos_y - BREAK_FX_CY * UNITS)
		if not bare:
			spawn_sys_effect(BREAK_FX, at.x, at.y + BREAK_FX_CY * UNITS)
		hud_msgs.append(HUD_CIRCUIT_BREAK)
	if not flags & ATF1_NO_BREAK_DRAIN:
		if circuit == CIRCUIT_NORMAL:
			meter = maxi(meter - 10000, 0)
		else:
			start_circuit(CIRCUIT_NORMAL, 0, 0)
			meter = 0
	if broken:
		t >>= 1
		if t <= break_t:
			break_total = break_t
			return
	break_t = t
	break_total = t
	meter_penalty_t = 0

const REVERSE_BEAT := 4100
const REVERSE_BEAT_TIME := 60
const REVERSE_AA := 150
const REVERSE_AA_TIME := 8
const REVERSE_MAX := 10000

func reverse_beat(from: String, to: String) -> void:
	if not (is_attack(from) and is_attack(to)) or reverse_la:
		return
	var lf := pattern_level(from)
	var lt := pattern_level(to)
	if lt == 0 and lf == 0:
		if int(data.get("moon", 0)) == 1:
			return
		reverse_pen = mini(reverse_pen + REVERSE_AA, REVERSE_MAX)
		reverse_pen_t = maxi(reverse_pen_t, REVERSE_AA_TIME)
	elif lt < lf:
		reverse_pen = mini(reverse_pen + REVERSE_BEAT, REVERSE_MAX)
		reverse_pen_t = maxi(reverse_pen_t, REVERSE_BEAT_TIME)
		hud_msgs.append(HUD_REV_BEAT)

func pattern_level(name: String) -> int:
	return int(data["patterns"][name].get("level", 0)) if has_pattern(name) else 0

const REVERSE_DECAY := [[9000, 25], [8000, 32], [7000, 35], [6000, 38], [5000, 40],
	[4000, 42], [3000, 45], [2000, 55], [1000, 60], [0, 70]]

func reverse_tick() -> void:
	if reverse_la:
		if cur().get("control", false) or cur().get("air_control", false):
			reverse_la = false
			reverse_pen = 0
		return
	if reverse_pen_t > 0:
		reverse_pen_t -= 1
		return
	for d in REVERSE_DECAY:
		if reverse_pen > int(d[0]):
			reverse_pen = maxi(reverse_pen - int(d[1]), 0)
			return

func set_last_arc_penalty() -> void:
	reverse_la = true
	reverse_pen = int(floor(5000.0 * (1.0 - float(heat_left) / BLOOD_HEAT_FULL)))
	reverse_pen_t = 0
