@abstract
class_name FighterAttacks
extends FighterFrames

const DUMMY_ATTACKS := ["", "5A", "5B", "5C", "2A", "2B", "2C", "jA", "jB", "jC", "throw", "236B", "214B", "623B", "random"]
const DUMMY_RANDOM := ["5A", "5B", "5C", "2A", "2B", "2C", "jB", "jC", "throw"]
var auto_attack := ""
var auto_every := 60
var auto_t := 0
var auto_seq: Array = []

func dummy_input() -> int:
	if auto_attack == "":
		auto_seq = []; auto_t = 0
		return dummy_dir
	if not auto_seq.is_empty():
		return InputBuffer.rel(auto_seq.pop_front(), facing)
	if hitstun != 0 or blockstun != 0 or held_by != null or dummy_dir != 8 and (stance == "air" or not cur().get("control", false)):
		return dummy_dir
	auto_t += 1
	if auto_t >= auto_every:
		auto_t = 0
		auto_seq = dummy_seq(DUMMY_RANDOM[rng.randi() % DUMMY_RANDOM.size()] if auto_attack == "random" else auto_attack)
	return dummy_dir

static func dummy_seq(a: String) -> Array:
	var b := func(s: String) -> int: return [InputBuffer.A, InputBuffer.B, InputBuffer.C]["ABC".find(s)] << InputBuffer.BTN_SHIFT
	if a == "throw":
		return rep_in(6 | (InputBuffer.A | InputBuffer.D) << InputBuffer.BTN_SHIFT, 2)
	if a[0] == "j":
		return rep_in(8, 4) + rep_in(5, 16) + rep_in(5 | int(b.call(a[1])), 2)
	var out := []
	for i in a.length() - 1:
		out += rep_in(int(a[i]), 2)
	return out + rep_in(int(a[-2]) | int(b.call(a[-1])), 2)

static func rep_in(v: int, n: int) -> Array:
	var o := []
	o.resize(n); o.fill(v)
	return o

func cmd_normal_for(btn: int, ago := 0) -> String:
	var letter: String = {InputBuffer.A: "A", InputBuffer.B: "B", InputBuffer.C: "C"}.get(btn, "")
	var d := str(buffer.dir(facing, ago))
	for c in cmd_normals().values():
		var st_ok: bool = c["air"] if stance == "air" else (c["crouch"] if stance == "crouch" else c["stand"])
		if c.get("cont", false) or c.has("from") and c["from"] != pattern:
			continue
		var m_ok: bool = c["motion"] == d or (c["motion"] == "V" and InputBuffer.is_down(int(d)))
		if c["btn"] == letter and m_ok and st_ok and has_pattern(c["pattern"]) and c["pattern"] != pattern:
			return c["pattern"]
	return ""

func try_continuation(fr: Dictionary, specials: bool, levers_only := false) -> bool:
	var win := press_window()
	var btn := buffer.pressed_button(win)
	var allowed := {}
	for e in fr["cmd_ok"]:
		var m := int(e["mode"])
		if m == 0 or (m == 1 and connected) or (m == 2 and connected_hit):
			for id in e["ids"]:
				allowed[int(id)] = true
	if allowed.is_empty():
		return false
	var cmds: Array = data.get("commands", []).filter(func(c): return c.get("cont", false) and allowed.has(int(c["id"])))
	cmds.sort_custom(func(a, b): return int(a["id"]) < int(b["id"]))
	if specials:
		for c in cmds:
			var lm: String = c["motion"]
			if c.get("kind", "") != "lever" or not can_pay(int(c["meter"])) or not has_pattern(c["pattern"]) or not tobi_ok(c):
				continue
			var ld := buffer.dir(facing)
			if lm.begins_with("0V"):
				if str(ld) != lm[2] or not buffer.high_jump(facing):
					continue
				set_pattern(c["pattern"])
				return true
			if lm.length() == 4:
				if not buffer.motion_only(lm, facing):
					continue
				set_pattern(c["pattern"])
				return true
			if ld == 5 if lm == "0" else (InputBuffer.is_down(ld) if lm == "V" else lm == str(ld)):
				if c["pattern"] == pattern:
					return false
				reserve_meter(int(c["meter"]))
				set_pattern(c["pattern"])
				return true
	if levers_only or btn == 0:
		return false
	var letter: String = {InputBuffer.A: "A", InputBuffer.B: "B", InputBuffer.C: "C", InputBuffer.D: "D"}.get(btn, "")
	for c in cmds:
		if (c.get("kind", "") != "normal") != specials:
			continue
		if c["btn"] != letter or not can_pay(int(c.get("meter", 0))) or not has_pattern(c["pattern"]) or not tobi_ok(c):
			continue
		var st_ok: bool = c["air"] if stance == "air" else (c["crouch"] if stance == "crouch" else c["stand"])
		if not st_ok and c.get("kind", "") != "normal":
			continue
		var mo: String = c["motion"]
		var ok := false
		if c.get("kind", "") == "normal":
			var d := buffer.dir(facing)
			ok = mo == "" or (mo == "V" and InputBuffer.is_down(d)) or mo == str(d)
		else:
			ok = motion_in(c, btn, stop_ticks())
		if not ok:
			continue
		buffer.consume_buttons(win + 1)
		if c.get("clear", false):
			buffer.clear()
		reserve_meter(int(c.get("meter", 0)))
		set_pattern(c["pattern"])
		return true
	return false

func special_input_pending() -> bool:
	var btn := buffer.pressed_button(press_window())
	var letter: String = {InputBuffer.A: "A", InputBuffer.B: "B", InputBuffer.C: "C", InputBuffer.D: "D"}.get(btn, "")
	if letter == "":
		return false
	for c in data.get("commands", []):
		if c["btn"] == letter and c.get("kind", "") in ["special", "ex"] and not c.get("cont", false) \
				and String(c["motion"]).length() >= 2 and buffer.command(cmd_text(c), btn, facing, stop_ticks()):
			return true
	return false

func attack_for(btn: int, ago := 0) -> String:
	var letter: String = {InputBuffer.A: "A", InputBuffer.B: "B", InputBuffer.C: "C"}.get(btn, "")
	if letter == "":
		return ""
	if stance == "air":
		return "j" + letter
	return ("2" if InputBuffer.is_down(buffer.dir(facing, ago)) else "5") + letter

func pick_normal(filter: Callable) -> String:
	var nw := normal_window()
	for ago in range(maxi(nw - 1, 2), -1, -1):
		var fresh := buffer.buttons(ago) & ~buffer.buttons(ago + 1)
		for b in [InputBuffer.C, InputBuffer.B, InputBuffer.A]:
			if not fresh & b:
				continue
			for name: String in [cmd_normal_for(b, ago), attack_for(b, ago) if ago < nw else ""]:
				if name != "" and has_pattern(name) and (not filter.is_valid() or filter.call(name)):
					return name
	return ""

func normal_window() -> int:
	return mini(maxi(stop_carry, 1), InputBuffer.SIZE - 2)

func try_macros(normal_ok: bool, special_ok: bool, throw_ok: bool) -> bool:
	var fresh := buffer.fresh_buttons(press_window())
	if fresh == 0:
		return false
	var AD := InputBuffer.A | InputBuffer.D
	if throw_ok and fresh & AD and buffer.buttons(0) & AD == AD and try_throw():
		return true
	if normal_ok and fresh & AD and buffer.buttons(0) & AD == AD and buffer.dir(facing) == 5 and stance != "air" \
			and try_circuit():
		return true
	var ABC := InputBuffer.A | InputBuffer.B | InputBuffer.C
	if normal_ok and fresh & ABC and buffer.buttons(0) & ABC == ABC and try_circuit():
		return true
	var AB := InputBuffer.A | InputBuffer.B
	if fresh & AB and buffer.buttons(0) & AB == AB and (try_evade(special_ok) or try_dash_macro()):
		return true
	return false

func try_attack(normal_ok := true, special_ok := true, throw_ok := true, filter := Callable()) -> bool:
	var fresh := buffer.fresh_buttons(press_window()) != 0
	if fresh and try_macros(normal_ok, special_ok, throw_ok):
		return true
	if special_ok and try_special():
		return true
	if not fresh:
		return false
	if normal_ok and buffer.fresh_buttons(normal_window()) & InputBuffer.D and try_shield():
		return true
	if not normal_ok:
		return false
	var name := pick_normal(filter)
	if name == "":
		return false
	buffer.consume_buttons(press_window() + 1)
	set_pattern(name)
	return true

func try_special(in_block := false) -> bool:
	var held := buffer.held_mask(stop_ticks() + 3)
	for c in spec_cmds(in_block):
		var b: int = NX_BTN[c["btn"]]
		if held & b != b:
			continue
		var st_ok: bool = c["air"] if stance == "air" else (c["crouch"] if stance == "crouch" else c["stand"])
		if not st_ok or not can_pay(PAY_CIRCUIT if c.get("circuit", false) else int(c["meter"])) \
				or not has_pattern(c["pattern"]) or not tobi_ok(c) or not pick_ok(c):
			continue
		if c["pattern"] == pattern and not c.get("self_ok", false):
			continue
		if not motion_in(c, NX_BTN[c["btn"]], stop_ticks()):
			continue
		buffer.consume_buttons(press_window() + 1)
		reserve_meter(PAY_CIRCUIT if c.get("circuit", false) else int(c["meter"]))
		if in_block:
			blockstun = 0
			combo_end()
		set_pattern(c["pattern"])
		return true
	return false

func try_throw() -> bool:
	var air := stance == "air"
	var d := buffer.dir(facing)
	if air and d in [7, 9, 1, 3]:
		d = 6 if InputBuffer.is_fwd(d) else 4
	if d != 4 and d != 6:
		return false
	var t: Dictionary = data.get("throws", {})
	var pat: String = t.get("air" if air else "ground", "")
	if pat == "" or not has_pattern(pat):
		return false
	buffer.consume_buttons(press_window() + 1)
	set_pattern(pat)
	if not air:
		own_throw_t = TECH_OWN_THROW
	return true

func try_late_throw() -> bool:
	var AB := InputBuffer.A | InputBuffer.B
	if pattern in ["2A", "2B", "jA", "jB"] and buffer.fresh_buttons(2) & AB != 0 \
			and buffer.buttons(0) & AB == AB and try_evade(false, true):
		return true
	var first: bool = pattern in ["5A", "jA"] or data.get("shield", {}).values().has(pattern)
	if not first:
		return false
	var AD := InputBuffer.A | InputBuffer.D
	return buffer.fresh_buttons(2) & AD != 0 and buffer.buttons(0) & AD == AD and try_throw()

func open_tech(by: Fighter) -> void:
	tech_by = by
	tech_t = -1 if player >= by.player else 0
	tech_face = by.facing
	tech_ok = cur().get("control", false) or pattern in ["guard_stand", "guard_crouch"] and blockstun == 0

func throw_tech_tick() -> void:
	tech_t += 1
	if tech_t < 1:
		return
	if tech_t > TECH_WINDOW or tech_by.holding != self and tech_t > 1 or ko:
		tech_by = null
		return
	var AD := InputBuffer.A | InputBuffer.D
	var pressed: bool = buffer.fresh_buttons(3) & AD != 0 and buffer.buttons(0) & AD == AD
	if own_throw_t > 0 or tech_ok and (pressed or auto_tech):
		do_throw_tech()

func do_throw_tech() -> void:
	var t := tech_by
	tech_by = null
	buffer.consume_buttons(press_window() + 1)
	t.holding = null
	t.grab = {}
	t.grab_obj = {}
	held_by = null
	grab_rot = 0.0
	hold_rel = Vector2i.ZERO
	hold_off = Vector2i.ZERO
	t.facing = tech_face
	facing = -tech_face
	pos_x = t.pos_x + tech_face
	combo_end()
	var acted: bool = t.player <= player
	for f in [self, t]:
		f.tech_recoil()
	if acted:
		t.crush_t -= 1
		t.vel_x += t.acc_x
		t.pos_x += t.vel_x * t.facing
	spawn_sys_effect(137, pos_x, pos_y)   # なげぬけ (0x89)

func tech_recoil() -> void:
	own_throw_t = 0
	pos_y = 0
	stance = "stand"
	hitstun = 0
	blockstun = 0
	set_pattern("guard_crush")
	crush_t = TECH_PAT_TIME
	var v: Array = bound_for(TECH_BOUND).get("vec", [1200, 0, -75, 0])
	vel_x = -int(v[0]); acc_x = -int(v[2])
	vel_y = 0; acc_y = 0
	strike_inv_t = TECH_STRIKE_INV
	throw_inv_t = TECH_PAT_TIME

func shield_hold_tick() -> void:
	var exit := -1
	for c in cur().get("cond", []):
		if c["t"] == "btn" and c["mode"] == "release":
			exit = int(c["frame"])
			break
	if exit < 0 or land_pending != "":
		return
	var ty: Dictionary = SHIELD_TYPE.get(int(data.get("moon", 0)), SHIELD_TYPE[0])
	var lo := int(ty.get(stance, 4))
	shield_hold_t += 1
	if shield_hold_t <= lo:
		return
	if shield_hold_t <= lo + int(ty["keep"]) and buffer.buttons(0) == InputBuffer.D:
		if circuit != CIRCUIT_NORMAL:
			return
		meter = maxi(meter - int(ty["cost"]), 0)
		if meter > 0:
			return
	if frame_idx != exit:
		enter_frame(exit)

func try_shield() -> bool:
	var sh: Dictionary = data.get("shield", {})
	var key := "air" if stance == "air" else ("crouch" if InputBuffer.is_down(buffer.dir(facing)) else "stand")
	var pat: String = sh.get(key, "")
	if pat == "" or not has_pattern(pat):
		return false
	buffer.consume_buttons(press_window() + 1)
	set_pattern(pat)
	return true

func try_evade(special_ok: bool, late := false) -> bool:
	if not InputBuffer.is_down(buffer.dir(facing)):
		return false
	var ev: Dictionary = data.get("evade", {})
	var fr := cur()
	var neutral: bool = late or fr.get("control", false) or fr.get("air_control", false) or fr.get("jump_ok", false)
	var e: Dictionary = {}
	if stance == "air":
		if neutral:
			e = ev.get("air", {})
		elif special_ok and ev.has("cancel") and can_pay(int(ev["cancel"]["meter"])):
			e = ev["cancel"]
	elif neutral:
		e = ev.get("ground", {})
	if e.is_empty() or not has_pattern(e["pattern"]):
		return false
	buffer.consume_buttons(press_window() + 1)
	reserve_meter(int(e.get("meter", 0)))
	set_pattern(e["pattern"])
	return true

func try_dash_macro_pressed() -> bool:
	var AB := InputBuffer.A | InputBuffer.B
	return buffer.fresh_buttons(press_window()) & AB != 0 and buffer.buttons(0) & AB == AB and try_dash_macro()

func try_dash_macro() -> bool:
	var d := buffer.dir(facing)
	if d != 6 and d != 4:
		return false
	var fr := cur()
	var pat := ""
	if stance == "air":
		if not fr.get("air_control", false) or not airdash_ok():
			return false
		pat = "airdash_fwd" if d == 6 else "airdash_back"
	elif fr.get("control", false):
		pat = "dash" if d == 6 else "backdash"
	if pat == "" or not has_pattern(pat):
		return false
	buffer.consume_buttons(press_window() + 1)
	set_pattern(pat)
	return true

const NX_JUMP := 30000
const NX_AIR_JUMP := 10
const NX_IF7 := 100
const NX_CMD := 5000
const NX_DASH := NX_CMD - 90
const NX_BTN := {"A": InputBuffer.A, "B": InputBuffer.B, "C": InputBuffer.C, "D": InputBuffer.D, "": 0}

var _spec_cmds = null

func spec_cmds(in_block: bool) -> Array:
	if _spec_cmds == null:
		_spec_cmds = [[], []]
		for c in data.get("commands", []):
			if NX_BTN.has(c["btn"]) and c.get("kind", "") in ["special", "ex"] and not c.get("cont", false):
				_spec_cmds[1 if c.get("guard_cancel", false) else 0].append(c)
				if c.get("guard_ok", false):
					_spec_cmds[1].append(c)
	return _spec_cmds[1 if in_block else 0]

var _cmds_by_id = null

func cmds_by_id() -> Array:
	if _cmds_by_id == null:
		_cmds_by_id = data.get("commands", []).filter(func(c): return c.get("kind", "") in ["normal", "special", "ex"])
		_cmds_by_id.sort_custom(func(a, b): return int(a["id"]) < int(b["id"]))
	return _cmds_by_id
