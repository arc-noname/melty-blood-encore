@abstract
class_name FighterDamage
extends FighterAttacks

const NO_REACT_BOUND := 17   # vector.txt «17 のけぞらない»: HitAni 0

const GUARD_SE := 20

const GUARD_FX_SCALE := 1.6
const GUARD_FX := 93
const GUARD_FX_LOW := 92

const HEAT_DMG := {1: [1.07, 0.9], 3: [1.13, 0.85]}
const QUARTER_HP := 2850

func scaled_damage(v: int, attacker: Fighter, dn: int, corr: int, victim_air: bool, victim_stance: String, reduce: bool) -> int:
	if v <= 0 or puppet:
		return 0
	var q := clampi((max_hp - hp - 1) / QUARTER_HP, 0, 3)
	var dmg := v
	if attacker != null and int(attacker.data.get("moon", 0)) == 0 and HEAT_DMG.has(attacker.circuit):
		dmg = int(dmg * HEAT_DMG[attacker.circuit][0])
	var dm: float = float(data.get("defense", [1.0, 1.0, 1.0, 1.0])[q])
	if int(data.get("moon", 0)) == 0 and HEAT_DMG.has(circuit):
		dm *= HEAT_DMG[circuit][1]
	dmg = int(_f32(float(dmg) * _f32(dm)))
	dmg = dmg * maxi(32 - maxi(dn - 1, 0) - q, 1) / 32
	dmg = dmg * corr / 100
	if victim_stance == "otg":
		dmg = int(dmg * OTG_DAMAGE_RATE)
	elif victim_air:
		dmg = int(dmg * AIR_DAMAGE_RATE)
	elif victim_stance == "crouch":
		dmg = int(dmg * CROUCH_DAMAGE_RATE)
	if reduce:
		dmg = int(dmg * REDUCE_RATE)
	return maxi(dmg, 1)

func apply_hit_damage(atk: Dictionary, victim_air: bool, attacker: Fighter = null, victim_stance := "stand") -> void:
	var base := int(atk["dmg"])
	var n := combo_hits + 1
	var dn := dmg_hits + 1 if base > 0 else dmg_hits
	var dmg := base
	critical = attacker != null and Fighter.crit_roll(atk)
	if critical:
		dmg = int(dmg * CRIT_RATE)
	var corr := combo_prorate
	if attacker != null:
		corr = mini(corr, attacker.reverse_cap())
	reduced = reduce_t > 0
	var red := int(atk.get("red", 0))
	red = int(red * (attacker.vs_damage() if attacker != null else 1.0)) if red >= 10 else 0
	red = scaled_damage(red, attacker, dn, corr, victim_air, victim_stance, reduced)
	dmg = scaled_damage(dmg, attacker, dn, corr, victim_air, victim_stance, reduced)
	if reduced:
		reduce_t = 0; reduce_lock_t = 0
	if hp - dmg < 0:
		lethal = true
	hp = maxi(hp - dmg, 0)
	lose_red(red)
	last_damage = dmg
	hud_damage += dmg
	if not int(atk.get("flags", 0)) & ATF1_NO_COMBO_COUNT and armor_t == 0:
		hud_hits += 1
	if int(atk.get("flags", 0)) & ATF1_NO_COMBO_COUNT:
		combo_damage += dmg
		_add_prorate(atk, corr)
		return
	launch_grav = grav
	add_grav(atk)
	combo_hits = n
	dmg_hits = dn
	combo_damage = dmg if n == 1 else combo_damage + dmg
	_add_prorate(atk, corr)

func _add_prorate(atk: Dictionary, corr: int) -> void:
	var pr := int(atk.get("prorate", 100))
	if pr <= 0 or int(atk.get("flags", 0)) & ATF1_NO_PRORATE:
		pr = 100
	var pt := int(atk.get("prorate_type", 0))
	if pr == 100 and pt != 2:
		combo_prorate = corr
	elif pt == 1:
		combo_prorate = corr * pr / 100
	elif pt == 2:
		combo_prorate = maxi(corr - pr, 0)
	else:
		combo_prorate = mini(pr, corr)

static func meter_contact(atk: Dictionary, attacker: Fighter, victim: Fighter, blocked: bool, proj: bool) -> void:
	var base := int(atk.get("meter", 0))
	var pen := attacker.meter_penalty_t > 0 and not proj
	var a := attacker.penalized(base) if pen else base
	if blocked:
		a = a * (90 if pen else 85) / 100
	attacker.add_meter(a * victim.combo_meter / 100)
	var vpen := victim.meter_penalty_t > 0 or victim.circuit_broken()
	var v := 0
	if blocked:
		if victim.ex_guarded:
			v = (100 if base == 0 else base * 35 / 100) if vpen else (150 if base == 0 else base / 2)
		elif not vpen:
			v = 89 if base == 0 else base * 15 / 100
	elif not vpen:
		v = 111 if base == 0 else base * 3 / 10
		var g := victim.combo_gravity()
		if g >= 0.16:
			v = int((1.0 + 40.0 * (g - 0.16) / 0.84) * v)
	victim.add_meter(v, true, HIT_HOLD)

const GRAV_STEP := 0.008
var grav := 0.0
var launch_grav := 0.0

func combo_gravity() -> float:
	return grav

func add_grav(atk: Dictionary) -> void:
	if int(atk.get("flags", 0)) & ATF1_DOWN_VEC:
		return
	var k := float(atk.get("grav", 0.0))
	grav = _f32(grav + (_f32(GRAV_STEP * k) if k != 0.0 else GRAV_STEP))

func decayed_untech(base: int) -> int:
	var g := combo_gravity()
	if base <= 3:
		return base
	if g > 0.072:
		base = int(floor(base - (g - 0.072) / 0.928 * 19.0))
	return maxi(base - untech_pen, 3)

const GUARD_MISS_BLOCKING := 1 << 12

const KO_VEL := [900, -1900, 0, 140]

func start_ko(from_dir: int) -> void:
	ko = true
	ukemi = 9999
	if holding != null:
		drop_held()
	if held_by != null:
		return
	if stance != "air":
		if has_pattern("hit_air"):
			set_pattern("hit_air")
		stance = "air"
		pos_y = -1
		vel_x = KO_VEL[0] * from_dir * facing
		vel_y = KO_VEL[1]
		acc_x = KO_VEL[2] * from_dir * facing
		acc_y = KO_VEL[3]
		bound_flags = 0
		bounce_vec = []
	blockstun = 0
	hitstun = -1
