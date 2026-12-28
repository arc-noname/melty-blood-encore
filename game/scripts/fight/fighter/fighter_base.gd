@abstract
class_name FighterBase
extends Node2D

@abstract func cur() -> Dictionary
@abstract func frames() -> Array
@abstract func set_pattern(name: String, frame := 0) -> void
@abstract func enter_frame(i: int) -> void
@abstract func combo_end() -> void
@abstract func cond_met(c: Dictionary) -> bool
@abstract func try_attack(normal_ok := true, special_ok := true, throw_ok := true, filter := Callable()) -> bool
@abstract func try_special(in_block := false) -> bool

const UNITS := 128
const GROUND_Y := 0
const AIRDASH_MIN_HEIGHT := 0x2000

var data: Dictionary
var buffer: InputBuffer
var opponent: Fighter
var controlled := true

var mate: Fighter = null
var hide_mate := false
var out_of_play := 0
var puppet := false
var pup := 0                  # Pair.MAIN / IDLE / BUSY (+0x174)
var tag_state := 0
var in_pair := false
var forms: Array = []
var form := 0

var pos_x := 0
var sep_prev_x := 0
var pos_y := 0
var vel_x := 0
var vel_y := 0
var acc_x := 0
var acc_y := 0
var facing := 1
var stance := "stand"
var pattern := "stand"
var frame_idx := 0
var frame_time := 0
var pattern_time := 0
var jumps_left := 1
var air_count := 0
var tick_count := 0
var pat_serial := 0
var input_lock := false
var move_only := false
var bot: Object = null
var ko := false
var loop_counter := 0
var net_input := -1
var scripted_raw: Array = []
var scripted: Array = []

var max_hp := 11400
var hp := 11400
var hitstun := 0
var blockstun := 0
var hitstop := 0
var jitter := 0
var lethal := false
var lethal_char := -1
var lethal_seq := -1
var intro_done := false
var pose_done := false
var match_point := false
var pose_want := ""
var sound_left := 0
const JITTER_MAX := 60
var freeze := 0
var bound_flags := 0
var bounce_vec: Array = []
var bounce_seq := -1
var bound_dir := 1
var bound_id := -1
var vec_el := 0
var vec_time := 0
var slow_left := 0
var slow_phase := 0
const SLOW_RATE := 3

static var hitstop_mode := 2
static var screen_origin := Vector2i.ZERO
static var view_zoom := 1.0
static var edge_zoom := 1.0
static var view_pos := Vector2.ZERO

static var shake_t := 0
static var shake_mode := 0
const SHAKE_X := [0, 5, 0, -5]
const SHAKE_Y := [0, 4, 8, 4]

static func start_shake(t: int, mode: int) -> void:
	if t > 0:
		shake_t = t
		shake_mode = mode

static func shake_offset() -> Vector2i:
	if shake_t <= 0:
		return Vector2i.ZERO
	if shake_mode == 1:
		return Vector2i(clampi(shake_t * 16, 128, 512) * SHAKE_X[shake_t & 3], 0)
	return Vector2i(0, clampi(shake_t * 16, 128, 256) * SHAKE_Y[shake_t & 3])

static func shake_tick() -> void:
	if shake_t > 0:
		shake_t -= 1

const STUN_ADJUST := 2
const AIR_DAMAGE_RATE := 0.88
const CROUCH_DAMAGE_RATE := 1.08
const AIR_HIT_HITSTOP := 2
const OTG_DAMAGE_RATE := 0.42
const ATF1_NO_COMBO_COUNT := 32
const ATF1_NO_PRORATE := 4
const ATF1_DOWN_VEC := 0x20000
const OTG_BOUND := 98
const KNOCK_PATS := ["down", "hit_air", "sweep_down", "air_down", "s351", "s354"]

static func scaled_hitstop(raw: int) -> int:
	match hitstop_mode:
		0: return 0
		1: return (raw + 2) / 4
	return raw

const METER_MAX := 30000
static var meter_infinite := true
var meter := METER_MAX

const THROW_REACH := 96
const THROW_REACH_BONUS := 16
const AIR_THROW_REACH := 120
const AIR_THROW_UP := 120
const AIR_THROW_DOWN := 60
const EFFECT_MAX_LIFE := 900
const EFFECT_LOOP_LIFE := 3600
const EFFECT_MAX_X := 2400
const EFFECT_LOOP_X := 12000
const NEAR_RANGE := 70
var holding: Fighter = null
var held_by: Fighter = null
const LINK_MAX := 300
var link_victim: Fighter = null
var linked_by: Fighter = null
var link_obj: Dictionary = {}
var link_t := 0
var grab: Dictionary = {}
var grab_obj: Dictionary = {}
var grab_rot := 0.0
var grab_pivot := Vector2.ZERO
var hold_rel := Vector2i.ZERO
var hold_off := Vector2i.ZERO
var released_in_pattern := false
var landed_in_pattern := false
var landed_lf := -1
const TECH_WINDOW := 7
const TECH_BOUND := 1
const TECH_PAT_TIME := 12
const TECH_STRIKE_INV := 23      # +0x181 = 0x17
const TECH_OWN_THROW := 6
const TECH_VX := -300
const TECH_VY := -1400
const TECH_AY := 150
var tech_by: Fighter = null
var tech_t := 0
var tech_ok := false
var tech_face := 1
var own_throw_t := 0
var air_from_vec := false
var auto_tech := false
const GTECH_WINDOW := 5
const GTECH_PAT_SEQ := 31
const GTECH_FX := 172
const GTECH_CMDS := [[8, 0], [6, 2], [4, 1]]
const ATF1_NO_TECH := 0x80
const ATF1_UNTECH_PEN := 0x400000
const ATF1_NO_GTECH := 0x100
var chain_used := {}
var air_tech_ok := true
var untech_pen := 0
var can_gtech := false
var gtech_t := 0
var gtech_pending := -1
var gtech_mode := 0
var shield_next := -1
var shield_ex := false
var shield_cancel := false
const SHIELD_TYPE := {
	0: {"stand": 4, "crouch": 4, "air": 6, "keep": 60, "cost": 20},
	1: {"stand": 4, "crouch": 4, "air": 6, "keep": 25, "cost": 100},
	2: {"stand": 6, "crouch": 6, "air": 8, "keep": 0, "cost": 0}}
const SHIELD_DRAIN := 20
const SHIELD_FREE := 4
const SHIELD_HOLD_MAX := 65
const SHIELD_DRAIN_FULL := 100
const SHIELD_HOLD_MAX_FULL := SHIELD_FREE + 26
const CHARGE_START := 50
const SHIELD_FLASH_T := 12
var flash_t := 0
const GLOW_WHITE := 4
var glow_len := 20
const GLOW_COLOR := Color(0.87, 0.98, 1.0)
const GLOW_START := 0.92
const COPY_COLORS := [Color(0, 0, 1), Color(1, 0, 0), Color(0, 1, 0), Color(1, 1, 0), Color(1, 1, 1), Color(0, 0, 0)]
const GHOST_ALPHA := 150
const PRINT_PERIOD := 7
const PRINT_LIFE := 48

enum {CIRCUIT_NORMAL, CIRCUIT_HEAT, CIRCUIT_MAX, CIRCUIT_BLOOD_HEAT}
const HEAT_MIN_METER := 10000
const MAX_METER := 20000
const MAX_TIME := 600
const MAX_PAUSE := 10
const HEAT_TIME_FULL := 550
const HEAT_PAUSE := 10
const BLOOD_HEAT_FULL := 500
const BLOOD_HEAT_PAUSE := 60
const METER_PENALTY_TIME := 420
const METER_PENALTY_MULT := 110
const F_BLOOD_HEAT_FULL := 750
const AFTER_AD_MAX := 10000
const EX_TIME_COST := 40
const EX_TIME_COST_BH := 19
const PAY_CIRCUIT := -1
const HIT_HOLD := 10
const HITGRAB_PAUSE := 60
const SPARK_AIR_TIME := 9
const ATF1_NO_SPARK := 0x1000
const OTG_METER := 45
var strike_inv_t := 0
var throw_inv_t := 0
const ARMOR_FOREVER := 10001
const ARMOR_FLASH := 16
var armor_t := 0
var armor_flash := 0
var waking := false
const THROW_INV_AFTER_HIT := 8
const SHIELD_STRIKE_INV := 4
var la_pending := false
var sc_pending := false
var auto_spark := false
var counter_state := 0
var counter_hit := false
const HUD_SHIELD := 1
const HUD_EX_SHIELD := 2
const HUD_HEAT := 5
const HUD_BLOOD_HEAT := 6
const HUD_SPARK := 7
const HUD_REV_BEAT := 10
const HUD_MAX := 16
const HUD_INITIATIVE := 17
const HUD_COUNTER := -1
var hud_msgs: Array = []
var combo_invalid := false
var hud_hits := 0
var hud_damage := 0
var combo_serial := 0
const HUD_EX_GUARD := 0
const HUD_CRITICAL := 4
const HUD_CIRCUIT_BREAK := 9
const HUD_GUARD_BREAK := 12
var reduce_t := 0
var reduce_lock_t := 0
var reduced := false
var reverse_pen := 0
var reverse_pen_t := 0
var reverse_la := false
var max_vx := 0
var has_max_vx := false
var circuit := CIRCUIT_NORMAL
var heat_left := 0
var heat_total := 0
var circuit_hold := 0
var pay_cost := 0
var pay_mode := 0
var combo_meter := 100
var spark_lock := false
var stun_el := 0
var circuit_pause := 0
var meter_penalty_t := 0
var circuit_pending := false
var stop_carry := 0
var added_fx := 0
var added_t := 0
var glow_t := 999
var ghost: Array = []
var print_mode := -1
var prints: Array = []
var pt_moved := false
var trail: Array = []
const EX_FLASH_Y := 190
const EX_FLASH_FX := 90
const SUPERFLASH_SE := 24
const SHIELD_SE := 34
const SHIELD_HIT_FX := [110, 111, 112]
const SHIELD_EX_FX := [115, 116, 117]
const EX_SHIELD_TIME := {0: {"stand": 4, "crouch": 4, "air": 6}, 1: {"stand": 4, "crouch": 4, "air": 6}}
var shield_hold_t := 0
var charge_t := 0
var shield_palm := Vector2i(0, -128)
var shield_count := 0

var effects: Array = []
var vars: Dictionary = {}
var vars_seen: Dictionary = {}
var _var_late := false
var fx_views: Array[EffectView] = []
const DRAW_LAYER := 0x78
var draw_layer := DRAW_LAYER

var view: FighterView

var player := 0

func has_pattern(name: String) -> bool:
	return data["patterns"].has(name)

func pat_for_seq(n: int) -> String:
	var m: Dictionary = data.get("seq_map", {})
	if m.has(str(n)):
		return m[str(n)]
	return {24: "hit_body", 23: "hit_head", 26: "down", 30: "down", 350: "hit_body", 354: "down"}.get(n, "hit_body")

static func sine_step(s: Array) -> int:
	if s.is_empty():
		return 0
	var per := int(s[1])
	var was := int(float(s[0]) * sin(TAU * int(s[2]) / per))
	s[2] = (int(s[2]) + 1) % per
	return (int(float(s[0]) * sin(TAU * int(s[2]) / per)) - was) * UNITS

static func sine_of(v: Dictionary, ax: String, dir: int, old: Array) -> Array:
	if v.has("sin_" + ax):
		var s: Array = v["sin_" + ax]
		return [int(s[0]) * dir, int(s[1]), int(s[2])]
	return [] if v.get(ax + "m", "") == "set" else old

func _hit_var(c: Dictionary) -> void:
	var n := int(c["num"])
	vars[n] = (int(vars.get(n, 0)) + int(c["val"])) if c.get("add", false) else int(c["val"])

static func vel_sign_met(c: Dictionary, vx: int, vy: int) -> bool:
	var x := int(c["x"]); var y := int(c["y"])
	return (x == 0 or x == 1 and vx < 0 or x == 2 and vx > 0) and (y == 0 or y == 1 and vy > 0 or y == 2 and vy < 0)

func _dist_cond(c: Dictionary, x: int, y: int) -> bool:
	var d := int(c["d"]) * UNITS
	if c.get("height", false):
		return -y < d
	if opponent == null:
		return false
	if absi(opponent.logical_x() + int(c.get("off", 0)) * UNITS * opponent.facing - x) >= d:
		return false
	return not (c.get("wall", false) and absi(x) >= wall_half)

func has_gtech() -> bool:
	return data.get("seq_map", {}).has(str(GTECH_PAT_SEQ))

func _frame_tp(fr: Dictionary, e: Dictionary) -> void:
	var tp = fr.get("tp")
	if tp is Dictionary:
		apply_tp(tp, e)
	elif tp is Array:
		for one: Dictionary in tp:
			apply_tp(one, e)

static var camera_cmds: Array = []

func _camera_cmds(fr: Dictionary) -> void:
	for c: Array in fr.get("camera", []):
		camera_cmds.append([player] + c)
	if fr.has("mate_show"):
		var o: Fighter = self if int(fr["mate_show"][0]) == 0 else opponent
		if o != null and o.mate != null:
			var m := int(fr["mate_show"][1])
			o.hide_mate = not o.hide_mate if m == 2 else m == 0
			o.mate.hide_mate = o.hide_mate

var tp_below := false
var _near_entered := false
var teleported := false

func apply_tp(tp: Dictionary, e: Dictionary) -> void:
	var obj: bool = not e.is_empty() and tp.get("self", false)
	var f := int(e["facing"]) if obj else facing
	var x := int(e["x"]) if obj else pos_x
	var y := int(e["y"]) if obj else pos_y
	var dx := int(tp["x"]) * f * UNITS
	var dy := int(tp["y"]) * UNITS
	if tp.has("abs"):
		x = int(tp["x"]) * UNITS * (f if int(tp["abs"]) == 2 else 1); y = dy
		camera_cmds.append([player, 12, 0, 0, 0, 0, 1])
		screen_origin = Vector2i.ZERO
	elif String(tp.get("to", "")) == "parent":
		var up := e.has("parent") and has_ref(effects, e["parent"])
		x = (int(e["parent"]["x"]) if up else pos_x) + int(tp["x"]) * (int(e["parent"]["facing"]) if up else facing) * UNITS
		y = (int(e["parent"]["y"]) if up else pos_y) + dy
	elif String(tp.get("to", "")) == "edge":
		x = clampi(x, -512 * UNITS, 512 * UNITS)
	elif tp.get("here", false) and not e.is_empty():
		x = int(e["x"]); y = int(e["y"])
	elif tp.get("opp", false) and opponent != null:
		x = opponent.logical_x() + dx; y = dy
	elif tp.get("cam", false):
		x = screen_origin.x + (-320 * UNITS + dx if f > 0 else 320 * UNITS + dx); y = dy
	else:
		x += dx; y += dy
	if obj:
		e["x"] = x; e["y"] = y
		e["dx"] = x - pos_x; e["dy"] = y - pos_y
		if e.has("parent"):
			e["pdx"] = x - int(e["parent"]["x"]); e["pdy"] = y - int(e["parent"]["y"])
		for o in effects:
			if o.get("pfollow", false) and is_same(o.get("parent"), e):
				o["pdx"] = int(o["x"]) - x; o["pdy"] = int(o["y"]) - y
	else:
		tp_below = y > GROUND_Y
		y = mini(y, GROUND_Y)
		teleported = teleported or x != pos_x or y != pos_y
		_tp_followers(x - pos_x, y - pos_y)
		pos_x = x; pos_y = y

func _tp_followers(dx: int, dy: int) -> void:
	for o in effects:
		if o.get("follow", false):
			o["dx"] = int(o["dx"]) - dx; o["dy"] = int(o["dy"]) - dy

func _frame_sounds(sounds: Array) -> void:
	var blocked := false
	for s in sounds:
		if blocked:
			return
		var mode := int(s.get("mode", 0))
		var opp := int(s.get("opp", 255))
		if mode != 0 and opp != 255:
			if opponent == null or int(opponent.data.get("char_id", -1)) != opp:
				continue
			if mode == 2:
				blocked = true
		var prob := int(s["prob"])
		if prob != 0 and rng.randi() % 512 > prob:
			continue
		if mode == 2:
			blocked = true
		sys_events.append({"kind": "se", "bank": int(s["bank"]), "id": int(s["id"]), "n": int(s["n"]),
			"prob": 0, "dir": char_dir, "se": data.get("se", {}), "stop": s.get("stop", false), "db": float(s.get("db", 0.0))})

static func mirror_dir(d: int) -> int:
	return d + 2 if d in [1, 4, 7] else (d - 2 if d in [3, 6, 9] else d)

func is_attack(name: String) -> bool:
	return name.length() == 2 and name[1] in ["A", "B", "C"] or cmd_normals().has(name)

var _cmd_normals = null

func cmd_normals() -> Dictionary:
	if _cmd_normals == null:
		_cmd_normals = {}
		for c in data.get("commands", []):
			if c.get("kind", "") == "normal":
				_cmd_normals[c["pattern"]] = c
	return _cmd_normals

func stop_ticks() -> int:
	return clampi(stop_carry - 1, 0, 40)

func press_window() -> int:
	return mini(3 + maxi(stop_carry - 2, 0), InputBuffer.SIZE - 2)

func seq_of(pat: String) -> int:
	if pat.begins_with("s") and pat.substr(1).is_valid_int():
		return int(pat.substr(1))
	var m: Dictionary = data.get("seq_map", {})
	for k in m:
		if String(m[k]) == pat:
			return int(k)
	return -1

## max GG_MaxVal, heal GG_HealVal, plus GG_HealPlusVal, stop GG_StopVal, recover GG_RecoverVal,
## correct GG_CorrectVal, gq_max GQ_MaxVal, gq_rec GQ_RecoverVal, gq_stop GQ_StopVal, ex IsExGuard
const GUARD_MOON := [
	{"max": 8000.0, "heal": 2.5, "plus": 0.02, "stop": 420, "recover": 180, "correct": 1.0,
		"gq_max": 2.0, "gq_rec": 0.001, "gq_stop": 30, "ex": true},
	{"max": 7000.0, "heal": 3.5, "plus": 0.03, "stop": 420, "recover": 180, "correct": 0.8,
		"gq_max": 1.7, "gq_rec": 0.001, "gq_stop": 30, "ex": true},
	{"max": 10500.0, "heal": 5.0, "plus": 0.03, "stop": 360, "recover": 180, "correct": 0.8,
		"gq_max": 3.0, "gq_rec": 0.001, "gq_stop": 300, "ex": false}]
const GUARD_VAL := [1.0, 2.0, 1.5]
const GQ_VALUE := {0: -50000, 1: 0, 5: 10000, 6: 10000, 7: 10000, 10: 4000, 11: 7500, 15: 0,
	20: -50000, 21: -500, 22: -50000, 23: -50000, 25: -5000, 30: -15000, 31: -15000, 32: -5000,
	35: -50000, 42: -500, 43: -333, 44: -250}
const GQ_AUTO_HEAT := -100.0
const GUARD_LOW := 0.3
const GUARD_STATE_OK := 1
const GUARD_STATE_BROKEN := 2
var guard_gauge := 8000.0
var guard_heal := 2.5
var guard_state := GUARD_STATE_OK
var guard_stop := 0
var guard_count := 0
var gq := 0.0
var gq_stop := 0
var exg_state := 0
var exg_t := 0
var ex_guarded := false
var exg_meter_t := 0
const EXG_WINDOW := 8
const EXG_WINDOW_BLOCKING := 6
const EXG_LOCK := 8
const EXG_HEAL := 20.0
const EXG_METER_TIME := 120
const EXG_FX := 135
var crush_t := 0
const CRUSH_TIME := 60
const CRUSH_AIR_BOUND := 32
const CRUSH_FX := 94
const CRUSH_SE := 36
const CRUSH_SHAKE := 24
const CRUSH_SLOW := 30
var break_t := 0
var break_total := 0
const BREAK_FX := 53
const BREAK_FX_CY := 56
static var crit_mode := 1
static var crit_rng := RandomNumberGenerator.new()
static var rng := RandomNumberGenerator.new()
var critical := false
const CRIT_RATE := 1.15
const CRIT_FX := 170
const ATF1_GUARD_CHIP := 1
const ATF1_NO_CRIT := 0x4000
const ATF1_NO_BREAK_DRAIN := 0x100000

func guard_moon() -> Dictionary:
	return GUARD_MOON[clampi(int(data.get("moon", 0)), 0, 2)]

func add_gq(d: float) -> void:
	if guard_state != GUARD_STATE_OK and d > 0.0:
		return
	var m := guard_moon()
	gq = clampf(gq + d, 0.0, float(m["gq_max"]))
	gq_stop = int(m["gq_stop"])

func circuit_broken() -> bool:
	return break_t > 0

static func crit_roll(atk: Dictionary) -> bool:
	if int(atk.get("dmg", 0)) == 0 or int(atk.get("flags", 0)) & ATF1_NO_CRIT:
		return false
	if crit_mode == 1:
		return false
	if crit_mode == 2:
		return true
	return crit_rng.randi() % 32 == 0

func reverse_cap() -> int:
	if reverse_pen <= 0:
		return 100
	var pct := ceili(reverse_pen / 100.0) if reverse_la else ceili(reverse_pen * 55 / 10000.0)
	return 100 - pct

func meter_cap() -> int:
	return 20000 if is_half() else METER_MAX   # Half Moon — 200% (Mizuumi)

func is_half() -> bool:
	return int(data.get("moon", 0)) == 2

func is_crescent() -> bool:
	return int(data.get("moon", 0)) == 0

func is_full() -> bool:
	return int(data.get("moon", 0)) == 1

func max_meter() -> int:
	return 10000 if is_full() else MAX_METER

func round_over() -> bool:
	return ko or puppet and mate.ko or (opponent != null and opponent.ko)

func is_lying() -> bool:
	return hitstun == 0 and stance != "air" and KNOCK_PATS.has(pattern) and held_by == null

func is_invuln() -> bool:
	return pup == Pair.IDLE or strike_inv_t > 0 or cur().get("invuln", false) or int(cur().get("inv", 0)) == 3

var sys_events: Array = []
var char_dir := ""

func spawn_sys_effect(n: int, x: int, y: int, dir := 0, k := 1.0) -> void:
	var e := {"kind": "fx", "n": n, "x": x, "y": y, "facing": dir if dir != 0 else facing, "owner": self}
	if k != 1.0:
		e["k"] = k
	sys_events.append(e)

func spawn_trace_fx(clip: String, x: int, y: int, dir: int, follow := false, red := false) -> void:
	sys_events.append({"kind": "tfx", "clip": clip, "x": x, "y": y, "facing": dir, "follow": follow, "red": red})

func contact_point(from_x: int) -> Vector2i:
	return Vector2i(pos_x + signi(from_x - pos_x) * 18 * UNITS, pos_y - 70 * UNITS)

static func has_ref(list: Array, e: Dictionary) -> bool:
	for x in list:
		if is_same(x, e):
			return true
	return false

static func rand_span(a: int, b: int) -> int:
	return a if a == b else a + rng.randi() % absi(b - a)

static func atk_class_ok(atk: Dictionary, cls: int) -> bool:
	var g := int(atk.get("guard", 0))
	var ng: bool = atk.get("ng", false)
	match cls:
		1: return not ng and g & 1 != 0
		2: return not ng and g & 4 != 0
		3: return not ng
		4: return ng and g & 1 != 0
		5: return ng and g & 4 != 0
		6: return ng
		7: return g & 1 != 0
		8: return g & 4 != 0
	return true

static var wall_half := 512 * 128

static func _f32(x: float) -> float:
	return PackedFloat32Array([x])[0]

const VS_DAMAGE := [0.98, 1.01, 0.96]
const RED_REGEN := [[12, 20], [0, 0], [20, 20]]
const BLOCK_RED_RATE := 2.5
var red_hp := 11400

func vs_damage() -> float:
	return VS_DAMAGE[clampi(int(data.get("moon", 0)), 0, 2)]

func lose_red(r: int) -> void:
	red_hp = maxi(maxi(red_hp - r, 0), hp)

func red_tick() -> void:
	if circuit != CIRCUIT_HEAT and circuit != CIRCUIT_BLOOD_HEAT or round_over():
		return
	if hitstun != 0 or blockstun != 0 or held_by != null or hp <= 0 or hp >= red_hp:
		return
	var plus: int = RED_REGEN[clampi(int(data.get("moon", 0)), 0, 2)][0 if circuit == CIRCUIT_HEAT else 1]
	hp = mini(hp + plus, red_hp)

func refill_health() -> void:
	lethal = false
	lethal_seq = -1
	lethal_char = -1
	hp = max_hp
	red_hp = max_hp

func in_proxy_guard() -> bool:
	return pattern in ["guard_stand", "guard_crouch"] and blockstun == 0 and hitstun == 0 and not cur().get("control", false)

const GROUND_NEUTRAL := ["stand", "walk_fwd", "walk_back", "crouch", "crouch_start", "stand_up", "turn", "crouch_turn"]

func others() -> Array:
	return [mate, opponent, opponent.mate if opponent != null else null].filter(func(f): return f != null)

func set_palette(i: int) -> void:
	if mate != null and not puppet:
		mate.set_palette(i)
	view.pal_row = posmod(i, maxi(palette_count(), 1))

func palette_count() -> int:
	return view.skin.pal_count if view != null and view.skin != null else 0

func jitter_dx() -> int:
	if jitter & 1 == 0:
		return 0
	return -clampi(jitter >> 1, 3, 10) * facing

func push_half_width() -> int:
	return int(data.get("push_width", 20)) * UNITS

func push_box() -> Array:
	var b = cur().get("push", null)
	if b == null:
		var hw := push_half_width()
		return [pos_x - hw, pos_y - height_units(), pos_x + hw, pos_y]
	var x1 := int(b[0]) * UNITS
	var x2 := int(b[2]) * UNITS
	if facing < 0:
		var t := x1
		x1 = -x2
		x2 = -t
	return [pos_x + x1, pos_y + int(b[1]) * UNITS, pos_x + x2, pos_y + int(b[3]) * UNITS]

func height_units() -> int:
	return int(data.get("height", 140)) * UNITS
