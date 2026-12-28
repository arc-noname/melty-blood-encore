@abstract
class_name FighterCancels
extends FighterReaction

func is_attack_like() -> bool:
	return is_attack(pattern) or pattern.begins_with("s")

func cancel_n_ok(fr: Dictionary) -> bool:
	var cn := int(fr.get("cn", 0))
	return cn == 2 or (cn == 1 and connected) or (cn == 3 and connected_hit)

func cancel_jump_ok(fr: Dictionary) -> bool:
	if not InputBuffer.is_up(buffer.dir(facing)) or not cancel_n_ok(fr):
		return false
	return jumps_left > 0 and air_neutral if stance == "air" else connected_hit or connected and fr.get("jonly", false)

func dash_cancel_input() -> String:
	var dc: Array = data.get("dash_cancel", [])
	var air := stance == "air"
	if dc.is_empty() or air and not airdash_ok():
		return ""
	if is_full() and pattern_level(pattern) > 0:
		return ""
	var AB := InputBuffer.A | InputBuffer.B
	var ab: bool = buffer.fresh_buttons(press_window()) & AB != 0 and buffer.buttons(0) & AB == AB
	for d: int in [6, 4]:
		var k := ("a" if air else "") + ("AB" if ab else "") + str(d)
		if dc.has(k) and (buffer.dir(facing) == d if ab else buffer.dash_input(d, facing)):
			var pat: String = {"6": "dash", "4": "backdash", "a6": "airdash_fwd", "a4": "airdash_back"}[("a" if air else "") + str(d)]
			if has_pattern(pat):
				return pat
	return ""

func next_offer(prio: int, kind: String, v: Variant) -> bool:
	if not nx.is_empty() and int(nx["prio"]) >= prio:
		return false
	nx = {"prio": prio, "kind": kind, "v": v}
	return true

func next_scan(fr: Dictionary) -> void:
	_next_scan(fr)
	_next_cont(fr)

func _next_scan(fr: Dictionary) -> void:
	var cs := int(fr.get("cs", 0))
	var n_ok := cancel_n_ok(fr)
	var s_ok: bool = cs == 2 or (cs == 1 and connected) or (cs == 3 and connected_hit)
	if hitstop > 0 and stop_carry == 1:
		n_ok = int(fr.get("cn", 0)) == 2
		s_ok = cs == 2
	var jonly: bool = fr.get("jonly", false)
	if (n_ok or s_ok or fr.get("exc", false)) and next_command(n_ok and not jonly, s_ok, fr.get("exc", false)):
		return
	if cs == 2 and (buffer.lever_button("", InputBuffer.D, facing) or buffer.lever_button("V", InputBuffer.D, facing)):
		next_offer(NX_CMD - 175, "shield", 0)
		return
	if n_ok and not jonly and dash_cancel_input() != "":
		next_offer(NX_DASH, "dash", dash_cancel_input())
		return
	if n_ok and cancel_jump_ok(fr):
		next_offer(NX_AIR_JUMP if stance == "air" else NX_JUMP, "jump", buffer.dir(facing))
		return
	if not n_ok or jonly:
		return
	var fresh := buffer.buttons(0) & ~buffer.buttons(1)
	for i in 3:
		var b: int = [InputBuffer.C, InputBuffer.B, InputBuffer.A][i]
		if fresh & b:
			var name := attack_for(b)
			if has_pattern(name) and chain_ok(name):
				if next_offer([10, 6, 2][i] + (2 if name[0] == "2" else 0), "normal", name):
					cancel_turn(name, true)
			return

func next_command(n_ok: bool, s_ok: bool, ex_ok := false) -> bool:
	var held := buffer.held_mask(3)
	for c in cmds_by_id():
		var b: int = NX_BTN[c["btn"]]
		if held & b != b:
			continue
		var normal: bool = c["kind"] == "normal" or c.get("as_normal", false)
		if c.get("cont", false) or not (n_ok if normal else s_ok or ex_ok and c["kind"] == "ex") or c.get("guard_cancel", false) \
				or c.has("from") and c["from"] != pattern or c["pattern"] == pattern and not c.get("self_ok", false):
			continue
		if not (c["air"] if stance == "air" else (c["crouch"] if stance == "crouch" else c["stand"])):
			continue
		if normal and not chain_ok(c["pattern"]):
			continue
		if _cmd_entered(c) and next_offer(NX_CMD - int(c["id"]), "cmd", c):
			return true
	return false

func _next_cont(fr: Dictionary) -> void:
	for e in fr.get("cmd_ok", []):
		var m := int(e["mode"])
		if not (m == 0 or m == 1 and connected or m == 2 and connected_hit):
			continue
		for id in e["ids"]:
			var hit := cmds_by_id().filter(func(c): return int(c["id"]) == int(id))
			if hit.is_empty():
				var mv := move_command(int(id))
				if mv != "" and mv != pattern:
					next_offer(int(e.get("prio", NX_CMD)), "jump" if mv == "high" else "dash", 0 if mv == "high" else mv)
					break
				continue
			if hit[0]["pattern"] == pattern:
				continue
			var c: Dictionary = hit[0]
			var st_ok: bool = c["air"] if stance == "air" else (c["crouch"] if stance == "crouch" else c["stand"])
			if (st_ok or c["kind"] == "normal") and _cmd_entered(c):
				next_offer(int(e.get("prio", NX_CMD)), "cmd", c)
				break

func move_command(id: int) -> String:
	var d := buffer.dir(facing)
	var air := stance == "air"
	var AB := InputBuffer.A | InputBuffer.B
	var ab: bool = buffer.fresh_buttons(press_window()) & AB != 0 and buffer.buttons(0) & AB == AB
	var pat := ""
	match id:
		190: pat = "dash" if not air and buffer.dash_input(6, facing) else ""
		191: pat = "backdash" if not air and buffer.dash_input(4, facing) else ""
		10: pat = "dash" if not air and ab and d == 6 else ""
		11: pat = "backdash" if not air and ab and d == 4 else ""
		92: pat = "airdash_fwd" if air and airdash_ok() and buffer.dash_input(6, facing) else ""
		93: pat = "airdash_back" if air and airdash_ok() and buffer.dash_input(4, facing) else ""
		130: return "high" if not air and d == 9 and buffer.high_jump(facing) else ""
		131: return "high" if not air and d == 8 and buffer.high_jump(facing) else ""
	return pat if pat != "" and has_pattern(pat) else ""

func _cmd_entered(c: Dictionary) -> bool:
	if not has_pattern(c["pattern"]):
		return false
	var btn: int = NX_BTN[c["btn"]]
	return (buffer.lever_button(c["motion"], btn, facing) if c["kind"] == "normal" else motion_in(c, btn)) \
			and can_pay(PAY_CIRCUIT if c.get("circuit", false) else int(c.get("meter", 0))) and tobi_ok(c) and pick_ok(c)

func chain_ok(n: String) -> bool:
	var lf := pattern_level(pattern)
	var lt := pattern_level(n)
	if lf == 0 and lt == 0:
		return true
	return lt > lf if is_full() else not chain_used.has(n)

func next_start() -> void:
	var n := nx
	nx = {}
	match String(n["kind"]):
		"jump":
			var d: int = n["v"]
			if stance == "air":
				air_jump(d)
			else:
				start_jump(mirror_dir(d) if cancel_turn("", d in [7, 9]) else d)
		"shield":
			_macro_cancel = true
			try_shield()
			_macro_cancel = false
		"cmd":
			var c: Dictionary = n["v"]
			buffer.consume_buttons(4)
			if c.get("clear", false):
				buffer.clear()
			reserve_meter(PAY_CIRCUIT if c.get("circuit", false) else int(c.get("meter", 0)))
			cancel_turn(c["pattern"])
			set_pattern(c["pattern"])
		_:
			buffer.consume_buttons(4)
			cancel_turn(n["v"])
			set_pattern(n["v"])

func try_cancel(fr: Dictionary) -> bool:
	var cs := int(fr.get("cs", 0))
	var n_ok := cancel_n_ok(fr)
	var s_ok: bool = cs == 2 or (cs == 1 and connected) or (cs == 3 and connected_hit)
	if n_ok or s_ok:
		if try_initiative_heat():
			return true
		_macro_cancel = true
		var done := try_macros(n_ok, s_ok, n_ok and stance == "air" and is_attack(pattern))
		_macro_cancel = false
		if done:
			return true
	next_scan(fr)
	if nx.is_empty():
		return false
	next_start()
	return true
