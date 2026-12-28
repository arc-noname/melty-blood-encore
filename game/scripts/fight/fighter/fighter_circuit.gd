@abstract
class_name FighterCircuit
extends FighterContact

func abc_held() -> bool:
	var ABC := InputBuffer.A | InputBuffer.B | InputBuffer.C
	var AD := InputBuffer.A | InputBuffer.D
	var b := buffer.buttons(0)
	return b & ABC == ABC or b & AD == AD

func charge_tick() -> void:
	if not is_full() or pattern != data.get("circuit", {}).get("charge", "-") or circuit != CIRCUIT_NORMAL:
		return
	if not cur().get("cond", []).any(func(c): return c["t"] == "abc_release"):
		return
	if charge_t > 0:
		add_meter(penalized(CHARGE_START + charge_t))
	charge_t += 1

func try_initiative_heat() -> bool:
	if not is_full() or circuit != CIRCUIT_MAX:
		return false
	var ABC := InputBuffer.A | InputBuffer.B | InputBuffer.C
	var AD := InputBuffer.A | InputBuffer.D
	var fresh := buffer.fresh_buttons(press_window())
	var b := buffer.buttons(0)
	if not ((fresh & ABC and b & ABC == ABC) or (fresh & AD and b & AD == AD and buffer.dir(facing) == 5)):
		return false
	buffer.consume_buttons(press_window() + 1)
	hud_msgs.append(HUD_INITIATIVE)   # 0x464A10
	if stance != "air":
		spawn_sys_effect(IH_FX[0], pos_x, pos_y)
	spawn_sys_effect(IH_FX[1], pos_x, pos_y)
	auto_heat()
	if stance == "air":
		var pat: String = data.get("circuit", {}).get("ih_air", "")
		if pat != "" and has_pattern(pat):
			set_pattern(pat)
			return true
		var fall: Array = data.get("fall", ["jump_up", 4])
		set_pattern(fall[0], int(fall[1]))
	else:
		set_pattern("stand")
	return true

func half_auto_heat() -> void:
	if not is_half() or circuit != CIRCUIT_NORMAL or meter < meter_cap() or held_by != null \
			or circuit_broken() or round_over():
		return
	auto_heat()

const IH_FX := [140, 141]

func auto_heat() -> void:
	start_circuit(CIRCUIT_HEAT, mode_time(HEAT_TIME_FULL), HEAT_PAUSE)
	meter = 0
	activation_fx(HALF_ACT_FX)
	mode_fx()
	hud_msgs.append(HUD_HEAT)
	add_gq(GQ_AUTO_HEAT)

func try_shield_counter() -> bool:
	if buffer.pressed_button(press_window()) != InputBuffer.D or not buffer.command("236", InputBuffer.D, facing, stop_ticks()):
		return false
	var sc: Dictionary = data.get("shield_counter", {})
	var pat: String = sc.get("air" if stance == "air" else ("crouch" if stance == "crouch" else "stand"), "")
	if pat == "" or not has_pattern(pat):
		return false
	buffer.consume_buttons(press_window() + 1)
	shield_cancel = false
	set_pattern(pat)
	return true

func try_initiative_heat_any() -> bool:
	return try_initiative_heat()

func start_shield_counter() -> void:
	sc_pending = false
	var sc: Dictionary = data.get("shield_counter", {})
	var pat: String = sc.get("air" if stance == "air" else ("crouch" if stance == "crouch" else "stand"), "")
	if pat != "" and has_pattern(pat):
		shield_cancel = false
		set_pattern(pat)

func add_meter(x: int, moon := true, hold := 0) -> void:
	if puppet:
		mate.add_meter(x, moon, hold)
		return
	if round_over():
		return
	if hold > 0:
		circuit_hold = hold
	if circuit != CIRCUIT_NORMAL or circuit_broken():
		return
	if x > 0:
		x = x * (MOON_METER[clampi(int(data.get("moon", 0)), 0, 2)] if moon else 10) / (100 if exg_meter_t > 0 else 10)
	meter = maxi(meter + x, 0)
	if meter >= METER_MAX and not is_half():
		start_circuit(CIRCUIT_MAX, MAX_TIME, MAX_PAUSE if charge_t > 0 else MAX_PAUSE - 1)
		mode_fx()
		if not meter_infinite:
			hud_msgs.append(HUD_MAX)
		meter = max_meter()
	meter = mini(meter, meter_cap())

func penalized(x: int) -> int:
	return x * METER_PENALTY_MULT / 256 if meter_penalty_t > 0 else x

func held_by_body() -> bool:
	return held_by != null and held_by.grab_obj.is_empty()

func can_pay(x: int) -> bool:
	if x == 0:
		return true
	if circuit_broken():
		return false
	if circuit == CIRCUIT_NORMAL:
		return x != PAY_CIRCUIT and x <= meter
	return true

func reserve_meter(x: int) -> void:
	if x == 0:
		return
	pay_mode = circuit
	if x == PAY_CIRCUIT or circuit == CIRCUIT_NORMAL:
		pay_cost = x
	else:
		pay_cost = heat_total * (EX_TIME_COST_BH if circuit == CIRCUIT_BLOOD_HEAT else EX_TIME_COST) / 100

func pay_meter() -> void:
	if puppet:
		mate.pay_meter()
		return
	if pay_cost == 0 or round_over():
		return
	var x := pay_cost
	pay_cost = 0
	if x == PAY_CIRCUIT:
		if pay_mode != CIRCUIT_NORMAL:
			start_circuit(CIRCUIT_NORMAL, 0, 0)
			meter = AFTER_AD_MAX if pay_mode == CIRCUIT_MAX and not is_full() else 0
	elif circuit == pay_mode:
		if circuit == CIRCUIT_NORMAL:
			meter = maxi(meter - x, 0)
		else:
			heat_left = maxi(heat_left - x, 0)
	if not circuit_broken():
		meter_penalty_t = METER_PENALTY_TIME

func circuit_part() -> Array:
	if circuit == CIRCUIT_NORMAL:
		return [meter, meter_cap()]
	return [heat_left, maxi(heat_total, 1)]

func mode_time(full: int) -> int:
	var p := circuit_part()
	return full * int(p[0]) / int(p[1])

func start_circuit(mode: int, time: int, pause: int) -> void:
	if is_full() and (mode == CIRCUIT_HEAT or mode == CIRCUIT_BLOOD_HEAT) and circuit != mode:
		hp = red_hp
	var p := circuit_part()
	if mode != CIRCUIT_NORMAL:
		heat_total = mini(time * int(p[1]) / int(p[0]), 30000) if int(p[0]) > 0 else time
		heat_left = time
	circuit = mode
	circuit_pause = maxi(circuit_pause, pause)

static func set_meter_infinite(on: bool, fighters: Array) -> void:
	meter_infinite = on
	for f in fighters:
		f.restart_circuit()

func restart_circuit() -> void:
	start_circuit(CIRCUIT_NORMAL, 0, 0)
	circuit_pause = 0
	circuit_hold = 0
	pay_cost = 0
	meter_penalty_t = 0
	meter = meter_cap() - 1 if meter_infinite else 0

func circuit_tick() -> void:
	if meter_penalty_t > 0:
		meter_penalty_t -= 1
	if circuit == CIRCUIT_NORMAL:
		return
	if circuit_pause > 0:
		circuit_pause -= 1
		return
	if heat_left > 0:
		heat_left -= 1
	if circuit_hold > 0:
		circuit_hold -= 1
		return
	red_tick()
	if heat_left <= 0 and not int(data["patterns"].get(pattern, {}).get("seq", -1)) in [260, 261, 262, 263]:
		if circuit == CIRCUIT_BLOOD_HEAT:
			meter = 0
		circuit = CIRCUIT_NORMAL

func try_circuit() -> bool:
	var cd: Dictionary = data.get("circuit", {})
	var fr := cur()
	if not (fr.get("control", false) or fr.get("air_control", false)
			or is_crescent() and (shield_ex or int(fr.get("cn", 0)) == 2)):
		return false
	if is_half() or circuit_broken() or round_over():
		return false
	if is_full() and circuit == CIRCUIT_NORMAL:
		var ch: String = cd.get("charge", "")
		if stance == "air" or ch == "" or not has_pattern(ch):
			return false
		buffer.consume_buttons(press_window() + 1)
		set_pattern(ch)
		return true
	var ok: bool = circuit == CIRCUIT_MAX or (circuit == CIRCUIT_NORMAL and meter >= HEAT_MIN_METER)
	if stance == "air":
		return false
	var pat: String = cd.get("ground", "")
	if not ok or pat == "" or not has_pattern(pat):
		return false
	buffer.consume_buttons(press_window() + 1)
	set_pattern(pat)
	circuit_pending = true
	return true

func activate_circuit() -> void:
	circuit_pending = false
	if round_over():
		return
	if pattern in [data.get("circuit", {}).get("spark", ""), data.get("circuit", {}).get("spark_air", "")]:
		start_circuit(CIRCUIT_NORMAL, 0, 0)
		Fighter.start_shake(ACT_SHAKE, 0)
		act_flash = ACT_FLASH
	elif circuit == CIRCUIT_MAX:
		start_circuit(CIRCUIT_BLOOD_HEAT, mode_time(F_BLOOD_HEAT_FULL if is_full() else BLOOD_HEAT_FULL), BLOOD_HEAT_PAUSE)
		activation_fx()
		hud_msgs.append(HUD_BLOOD_HEAT)   # 0x455620
	elif circuit == CIRCUIT_NORMAL and meter >= HEAT_MIN_METER:
		start_circuit(CIRCUIT_HEAT, mode_time(HEAT_TIME_FULL), HEAT_PAUSE)
		activation_fx()
		mode_fx()   # 0x455620 → 0x45FE10
		hud_msgs.append(HUD_HEAT)
	else:
		activation_fx()
		return
	meter = 0

const ACT_FLASH := 30
const HALF_ACT_FX := 196
const MODE_SE := 33

func mode_fx() -> void:
	sys_events.append({"kind": "se", "bank": 0, "id": MODE_SE, "n": 1, "prob": 0})

const ACT_SHAKE := 16
const ACT_FX_Y := 128
var act_flash := 0

func activation_fx(n := 186) -> void:
	if n == 186:
		spawn_sys_effect(187, pos_x, pos_y)
	spawn_sys_effect(n, pos_x, pos_y - ACT_FX_Y * UNITS)
	Fighter.start_shake(ACT_SHAKE, 0)
	act_flash = ACT_FLASH

func try_circuit_spark() -> bool:
	if not can_spark():
		return false
	var ABC := InputBuffer.A | InputBuffer.B | InputBuffer.C
	var AD := InputBuffer.A | InputBuffer.D
	var fresh := buffer.fresh_buttons(press_window())
	var b := buffer.buttons(0)
	if not ((fresh & ABC and b & ABC == ABC) or (fresh & AD and b & AD == AD and buffer.dir(facing) == 5)):
		return false
	if not start_spark():
		return false
	buffer.consume_buttons(press_window() + 1)
	return true

func can_spark() -> bool:
	if puppet or held_by != null or spark_lock or circuit_broken() or round_over() or crush_t > 0:
		return false
	if stance == "air" and stun_el > SPARK_AIR_TIME:
		return false
	if is_half():
		return circuit == CIRCUIT_HEAT or circuit == CIRCUIT_NORMAL and meter >= meter_cap()
	return circuit == CIRCUIT_MAX

const SPARK_FX := 80
const SPARK_HIT := "fx80"
static var _spark_pat := {}

func _add_spark_hit() -> void:
	if _spark_pat.is_empty():
		var path := SpriteSkin.char_json("effect")
		if not Mods.exists(path):
			return
		var src = Mods.json(path)["patterns"].get("s%d" % SPARK_FX)
		if src == null:
			return
		var frs := []
		for f: Dictionary in src["frames"]:
			var n := {}
			for k in ["dur", "stance", "next", "invuln", "hit", "atk", "hits_set", "nocol", "despawn"]:
				if f.has(k): n[k] = f[k]
			frs.append(n)
		_spark_pat = {"frames": frs}
	data["patterns"][SPARK_HIT] = _spark_pat

func start_spark() -> bool:
	var pat: String = data.get("circuit", {}).get("spark_air" if stance == "air" else "spark", "")
	if pat == "" or not has_pattern(pat):
		return false
	hitstun = 0
	blockstun = 0
	combo_end()
	hud_msgs.append(HUD_SPARK)
	circuit_pending = true
	set_pattern(pat)
	return true

func start_last_arc() -> void:
	la_pending = false
	reserve_meter(PAY_CIRCUIT)
	set_pattern(data["last_arc"])

func apply_gauge(g: Array) -> void:
	if puppet:
		mate.apply_gauge(g)
		return
	if held_by == null and not round_over():
		if g.size() > 3 and int(g[3]) != 0:
			red_hp = clampi(red_hp + int(g[3]), 0, max_hp)
		if int(g[0]) != 0:
			hp = clampi(hp + int(g[0]), 0, red_hp) if hp < red_hp else mini(hp, max_hp)
	if int(g[1]) != 0 and circuit == CIRCUIT_NORMAL:
		add_meter(int(g[1]))
	if int(g[2]) != 0 and circuit != CIRCUIT_NORMAL:
		heat_left = maxi(heat_left + int(g[2]), 0)

func glow_color() -> Color:
	if glow_t < 0 or glow_t >= glow_len:
		return Color(0, 0, 0, 0)
	var a := 1.0 if glow_t < GLOW_WHITE else GLOW_START * (1.0 - float(glow_t - GLOW_WHITE) / (glow_len - GLOW_WHITE))
	return Color(GLOW_COLOR, a)

const MOON_METER := [10, 9, 7]  # MC_PlusVal × 10: C / F / H
const SHIELD_METER := 500
const CLASH_METER := 200
const CLASH_HITSTOP_ADD := 2
