class_name BotController
extends RefCounted
##
##

const LEVELS := [
	{"react": 24, "think": 18, "block": 0.35, "stance": 0.55, "shield": 0.02, "exguard": 0.0, "evade": 0.02, "antiair": 0.12,
		"aggro": 0.45, "confirm": 0.30, "chain": 2, "air_combo": 0.10, "special": 0.12, "ex": 0.08, "super": 0.15,
		"circuit": 0.25, "spark": 0.10, "tech": 0.35, "gtech": 0.10, "throw_tech": 0.08, "bunker": 0.03, "throw": 0.08, "mix": 0.10},
	{"react": 15, "think": 10, "block": 0.68, "stance": 0.78, "shield": 0.05, "exguard": 0.15, "evade": 0.05, "antiair": 0.40,
		"aggro": 0.60, "confirm": 0.70, "chain": 3, "air_combo": 0.55, "special": 0.20, "ex": 0.35, "super": 0.55,
		"circuit": 0.60, "spark": 0.45, "tech": 0.75, "gtech": 0.40, "throw_tech": 0.30, "bunker": 0.12, "throw": 0.14, "mix": 0.22},
	{"react": 9, "think": 5, "block": 0.92, "stance": 0.93, "shield": 0.10, "exguard": 0.45, "evade": 0.06, "antiair": 0.72,
		"aggro": 0.72, "confirm": 0.95, "chain": 4, "air_combo": 0.90, "special": 0.24, "ex": 0.65, "super": 0.85,
		"circuit": 0.90, "spark": 0.80, "tech": 0.95, "gtech": 0.65, "throw_tech": 0.60, "bunker": 0.25, "throw": 0.18, "mix": 0.30},
]
const BTN := {"A": 1, "B": 2, "C": 4, "D": 8}
const U := Fighter.UNITS
const SEE_AHEAD := 30
const SHIELD_REST := 240
const SHIELD_LEAD := 3
const LV_STAND := 1
const LV_CROUCH := 4

var p: Dictionary
var rng := RandomNumberGenerator.new()
var queue: Array = []
var hold := 5
var wait := 0
var used := {}

var _who := ""
var moves: Array = []
var normals := {}
var _dice := {}
var _seen_serial := -1
var _seen_t := 0
var _shield_rest := 0
var _cycle := 0
var _was := 0
var _route := 0

func _init(level := 1) -> void:
	p = LEVELS[clampi(level, 0, LEVELS.size() - 1)]
	rng.randomize()

func _use(what: String) -> void:
	used[what] = int(used.get(what, 0)) + 1

func _once(name: String, tag, chance: float) -> bool:
	var d: Array = _dice.get(name, [])
	var key := str(tag)
	if d.is_empty() or d[0] != key:
		d = [key, rng.randf() < chance]
		_dice[name] = d
	return d[1]

func _done(name: String) -> void:
	if _dice.has(name): _dice[name][1] = false


static func scan(data: Dictionary, pat: String, depth := 0) -> Dictionary:
	var r := {"start": -1, "reach": 0, "top": 0, "low": 0, "guard": 0, "dmg": 0, "proj": false, "throw": false, "inv": 0, "len": 0, "launch": false}
	if not data["patterns"].has(pat):
		return r
	var t := 0
	var x := 0.0; var vx := 0.0; var ax := 0.0
	for f: Dictionary in data["patterns"][pat]["frames"]:
		if f.has("vec"):
			vx = float(f["vec"].get("x", 0)); ax = float(f["vec"].get("ax", 0))
		if f.get("invuln", false) and int(r["inv"]) == t:
			r["inv"] = t + int(f["dur"])
		if f.has("hit") and f.has("atk") and int(r["start"]) < 0:
			r["start"] = t
			r["guard"] = int(f["atk"].get("guard", 5))
			for b in f["hit"]:
				r["reach"] = maxi(int(r["reach"]), int(b[2]) + int(x / U))
				r["top"] = mini(int(r["top"]), int(b[1]))
				r["low"] = maxi(int(r["low"]), int(b[3]))
		if f.has("atk"):
			r["dmg"] = int(r["dmg"]) + int(f["atk"].get("dmg", 0))
		for c in f.get("cond", []):
			if c["t"] == "throw" or c["t"] == "near" and int(r["start"]) < 0:
				r["throw"] = true
		if depth == 0:
			for s in f.get("spawn", []):
				var q := scan(data, String(s["pat"]), 1)
				if int(q["start"]) >= 0 and int(r["start"]) < 0:
					r["start"] = t + int(q["start"])
					r["proj"] = true
					r["guard"] = q["guard"]
					r["reach"] = maxi(int(s["x"]) + int(q["reach"]), 0) + (400 if _flies(data, String(s["pat"])) or s.get("opp", false) else 0)
					r["dmg"] = int(r["dmg"]) + int(q["dmg"])
		var dur := int(f["dur"])
		for i in mini(dur, 40):
			vx += ax; x += vx
		t += dur
		if t > 90 or f.get("next", null) != null and (f["next"].has("end") or f["next"].has("pattern")):
			break
	r["len"] = t
	return r

static func _flies(data: Dictionary, pat: String) -> bool:
	for f: Dictionary in data["patterns"][pat]["frames"]:
		if f.has("vec") and absi(int(f["vec"].get("x", 0))) > 300 or f.has("homing"):
			return true
	return false

func _learn(f: Fighter) -> void:
	_who = f.char_dir if f.char_dir != "" else String(f.data.get("name", "?"))
	moves = []; normals = {}
	for n in ["5A", "5B", "5C", "2A", "2B", "2C", "jA", "jB", "jC"]:
		if f.data["patterns"].has(n): normals[n] = scan(f.data, n)
	for c: Dictionary in f.data.get("commands", []):
		var kind := String(c.get("kind", ""))
		if not kind in ["special", "ex", "normal"] or c.get("cont", false) or not String(c.get("btn", "")) in BTN:
			continue
		if String(c["motion"]) == "" or not f.data["patterns"].has(String(c["pattern"])) or c.has("from"):
			continue
		var s := scan(f.data, String(c["pattern"]))
		s["c"] = c
		s["kind"] = "super" if c.get("circuit", false) else kind
		s["d"] = String(c["btn"]) == "D"
		moves.append(s)

func _can(f: Fighter, m: Dictionary) -> bool:
	var c: Dictionary = m["c"]
	if not (c["air"] if f.stance == "air" else (c["stand"] or c["crouch"])):
		return false
	return not c.get("guard_cancel", false) and f.can_pay(Fighter.PAY_CIRCUIT if c.get("circuit", false) else int(c["meter"])) \
			and f.tobi_ok(c) and f.pick_ok(c)

func _saving(f: Fighter) -> bool:
	return not f.is_half() and f.circuit == Fighter.CIRCUIT_NORMAL \
			and _once("save", _cycle, float(p["circuit"]) * (0.75 if f.is_full() else 0.55))

func _pick(f: Fighter, kinds: Array, ok: Callable) -> Dictionary:
	var list := []
	var save := _saving(f)
	for m: Dictionary in moves:
		if save and m["kind"] == "ex" and int(m["c"]["meter"]) > 0:
			continue
		if m["kind"] in kinds and not m["d"] and _can(f, m) and ok.call(m):
			list.append(m)
	return list[rng.randi() % list.size()] if not list.is_empty() else {}


func _press(dir: int, btn: String, frames := 2) -> void:
	var b := 0
	for ch in btn: b |= int(BTN.get(ch, 0))
	for i in frames: queue.append(dir | (b << InputBuffer.BTN_SHIFT))
	queue.append(dir)

func _idle(dir: int, frames: int) -> void:
	for i in frames: queue.append(dir)

func _command(f: Fighter, m: Dictionary) -> void:
	var c: Dictionary = m["c"]
	var mo := String(c["motion"])
	var btn := String(c["btn"])
	if mo.length() == 1:
		var d := 2 if mo == "V" else int(mo)
		_idle(d, 1); _press(d, btn)
		return
	if c.get("lead0", false) or mo[0] == mo[1]:
		_idle(5, 1)
	var bad := {"236": 6, "214": 4}.get(mo, 0) as int
	for ago in 8:
		if bad != 0 and f.buffer.dir(f.facing, ago) == bad:
			_idle(2, 8 - ago)
			break
	var last := ""
	for ch in mo:
		if ch == last: queue.append(5)
		var d := 5 if ch == "0" else int(ch)
		_idle(d, 2)
		last = ch
	var held := 2 if rng.randf() < 0.75 else rng.randi_range(10, 45)
	_press(int(mo[mo.length() - 1]), btn, held)
	_use({"ex": "ex", "super": "super", "special": "special"}.get(m["kind"], "normal"))
	if m["kind"] == "special" and f.circuit != Fighter.CIRCUIT_NORMAL and btn == "C":
		_use("ex")

func _dash(back := false) -> void:
	var d := 4 if back else 6
	_idle(5, 1); _idle(d, 2); _idle(5, 1); _idle(d, 2)
	hold = 4 if back else 6
	_use("backdash" if back else "dash")


func _threat(f: Fighter) -> Array:
	var o := f.opponent
	var dist := absi(o.pos_x - f.pos_x) / U
	var best := []
	if o.hitstun == 0 and o.blockstun == 0 and o.held_by == null and (o.is_attack(o.pattern) or o.is_attack_like()):
		var frames: Array = o.frames()
		var t := -o.frame_time
		var x := 0.0
		for i in range(o.frame_idx, mini(o.frame_idx + 14, frames.size())):
			var fr: Dictionary = frames[i]
			if fr.has("hit") and fr.has("atk") and not o.hit_ids.has(int(fr["atk"].get("id", 0))):
				var reach := 0
				for b in fr["hit"]: reach = maxi(reach, int(b[2]))
				if reach + absf(x) / U + 45 >= dist:
					best = [maxi(t, 0), int(fr["atk"].get("guard", 5))]
					break
			t += int(fr["dur"])
			x += float(o.vel_x) * int(fr["dur"])
			if t > SEE_AHEAD: break
	for e: Dictionary in o.effects:
		var pf: Array = o.data["patterns"][e["pat"]]["frames"] if o.data["patterns"].has(e["pat"]) else []
		if pf.is_empty() or int(e["fi"]) >= pf.size(): continue
		var fr2: Dictionary = pf[int(e["fi"])]
		if not (fr2.has("hit") and fr2.has("atk")): continue
		var dx := absi(int(e["x"]) - f.pos_x) / U
		var v := maxi(absi(int(e.get("vx", 0))) / U, 1)
		var half := 0
		for b in fr2["hit"]: half = maxi(half, maxi(absi(int(b[0])), absi(int(b[2]))))
		var te := maxi(dx - half - 20, 0) / v
		if te < SEE_AHEAD and (best.is_empty() or te < int(best[0])):
			best = [te, int(fr2["atk"].get("guard", 5))]
	return best

func _guard_dir(guard: int, tag) -> int:
	var right := 1
	if guard & LV_STAND and not guard & LV_CROUCH: right = 4
	if not _once("stance", tag, float(p["stance"])):
		return 4 if right == 1 else 1
	return right


func next_input(f: Fighter) -> int:
	if f.data.is_empty() or f.opponent == null:
		return 5
	if _who == "" or _who != (f.char_dir if f.char_dir != "" else String(f.data.get("name", "?"))):
		_learn(f)
	_shield_rest -= 1
	var v := _reflex(f)
	if v < 0:
		if not queue.is_empty():
			v = queue.pop_front()
		else:
			v = hold
			wait -= 1
			if wait <= 0:
				_decide(f)
				wait = int(p["think"]) + rng.randi_range(0, 3)
				v = queue.pop_front() if not queue.is_empty() else hold
	return InputBuffer.rel(v, f.facing)

func _b(dir: int, btn: String) -> int:
	var b := 0
	for ch in btn: b |= int(BTN.get(ch, 0))
	return dir | (b << InputBuffer.BTN_SHIFT)

func _reflex(f: Fighter) -> int:
	var o := f.opponent
	if f.ko or o.ko:
		queue.clear(); hold = 5
		return 5
	if f.circuit != _was:
		if f.circuit == Fighter.CIRCUIT_NORMAL: _cycle += 1
		_was = f.circuit
	if o.pat_serial != _seen_serial:
		_seen_serial = o.pat_serial; _seen_t = 0
	else:
		_seen_t += 1
	if f.tech_by != null:
		queue.clear()
		if _once("ttech", f.tech_by.pat_serial, float(p["throw_tech"])) and f.tech_t >= 2:
			_done("ttech"); _use("throw_tech")
			return _b(5, "AD")
		return 5
	if f.held_by != null or f.crush_t > 0:
		queue.clear()
		return 5
	if f.hitstun != 0:
		return _in_hit(f)
	if f.gtech_t > 0:
		if _once("gtech", f.pat_serial, float(p["gtech"])):
			queue.clear()
			if f.gtech_t <= Fighter.GTECH_WINDOW - 1:
				_done("gtech"); _use("ground_tech")
				return [8, 6, 4][rng.randi() % 3]
			return 5
	if f.blockstun > 0:
		return _in_block(f)
	if f.shield_cancel and f.hitstop <= 0:
		return _after_shield(f)
	if f.is_attack_like() and (f.connected or f.connected_hit) and _route != f.pat_serial:
		_follow(f)
	if queue.is_empty() and not f.cur().get("control", false) and not f.cur().get("air_control", false):
		return -1
	return _defend(f)

func _in_hit(f: Fighter) -> int:
	if not queue.is_empty(): queue.clear()
	if f.combo_hits >= 2 and f.can_spark():
		var chance := float(p["spark"]) * (1.0 if f.hp < f.max_hp * 0.55 else 0.6)
		if _once("spark", f.combo_serial, chance) and f.combo_hits >= 3 and f.hitstop <= 0:
			_done("spark"); _use("spark")
			return _b(5, "ABC")
	if f.stance == "air" and f.hitstun == -1 and f.ukemi <= 0 and f.air_tech_ok:
		if _once("tech", f.combo_serial, float(p["tech"])):
			if rng.randf() < 0.35:
				_done("tech"); _use("air_tech")
				return _b([5, 6, 4][rng.randi() % 3], "A")
	return 5

func _in_block(f: Fighter) -> int:
	var o := f.opponent
	if not queue.is_empty() and queue.size() > 1 and queue[0] is int and _dice.get("bunker", ["", false])[1]:
		return queue.pop_front()
	queue.clear()
	var dist := absi(o.pos_x - f.pos_x) / U
	if dist < 130 and f.stance != "air" and o.stance != "air" and _once("bunker_roll", o.combo_serial * 1000 + o.pat_serial, float(p["bunker"])):
		_done("bunker_roll")
		for m: Dictionary in moves:
			var c: Dictionary = m["c"]
			if m["d"] and (c.get("guard_cancel", false) or c.get("guard_ok", false)) and f.can_pay(int(c["meter"])) and String(c["motion"]) == "214":
				_idle(2, 2); _idle(1, 1); _idle(4, 1); _press(4, "D")
				_dice["bunker"] = ["", true]
				_use("bunker")
				return queue.pop_front()
	_dice["bunker"] = ["", false]
	var th := _threat(f)
	var g := int(th[1]) if not th.is_empty() else 5
	var d := _guard_dir(g, o.pat_serial)
	if not th.is_empty() and int(th[0]) in [4, 5] and f.blockstun > 4 and _once("exg", [o.pat_serial, o.frame_idx], float(p["exguard"])):
		_done("exg"); _use("ex_guard")
		return 2 if d == 1 else 5
	return d

func _after_shield(f: Fighter) -> int:
	if not queue.is_empty():
		return queue.pop_front()
	if not _once("aftershield", f.pat_serial, 0.95):
		return 5
	_done("aftershield"); _use("shield_punish")
	if f.is_full():
		if f.circuit == Fighter.CIRCUIT_MAX and rng.randf() < 0.4 * float(p["circuit"]):
			_press(5, "ABC"); _use("initiative")
		else:
			_idle(2, 1); _idle(3, 1); _idle(6, 1); _press(6, "D")
	elif f.is_half():
		_idle(2, 1); _idle(3, 1); _idle(6, 1); _press(6, "D")
	elif not f.shield_ex:
		var m := _pick(f, ["ex"] if rng.randf() < float(p["ex"]) else ["special"], func(x): return int(x["start"]) >= 0 and int(x["start"]) < 16 and int(x["reach"]) >= 90)
		if not m.is_empty():
			_command(f, m)
	elif f.stance == "air":
		_press(5, "B" if rng.randf() < 0.5 else "C")
	else:
		var ex := _pick(f, ["ex"], func(m): return int(m["start"]) >= 0 and int(m["start"]) < 16 and int(m["reach"]) >= 90)
		if not ex.is_empty() and rng.randf() < float(p["ex"]):
			_command(f, ex)
		else:
			_press(5 if f.stance == "stand" else 2, "B")
	return queue.pop_front() if not queue.is_empty() else 5

func _defend(f: Fighter) -> int:
	var o := f.opponent
	var th := _threat(f)
	if th.is_empty() or _seen_t < int(p["react"]) and int(th[0]) > 2 and _seen_t < 6 + rng.randi() % 3:
		return -1
	var eta := int(th[0])
	var g := int(th[1])
	var tag = [o.pat_serial, o.combo_serial]
	if eta > SEE_AHEAD / 2 and not queue.is_empty():
		return -1
	if not _once("notice", tag, clampf(1.0 - (float(p["react"]) - float(_seen_t + eta)) / 24.0, 0.15, 1.0)):
		return -1
	if f.stance == "air":
		if g & 2 and _shield_rest <= 0 and _once("shield", tag, float(p["shield"]) * 0.8):
			if eta <= SHIELD_LEAD:
				queue.clear(); _use("air_shield")
				_shield_rest = SHIELD_REST
				_done("shield")
				_press(5, "D", 6)
				return queue.pop_front()
			return -1
		if _once("block", tag, float(p["block"])):
			return 4
		return -1
	var shield_k := 1.6 if f.circuit == Fighter.CIRCUIT_BLOOD_HEAT else 1.0
	if g & (LV_STAND | LV_CROUCH) and _shield_rest <= 0 and _once("shield", tag, float(p["shield"]) * shield_k):
		if eta <= SHIELD_LEAD:
			queue.clear()
			_done("shield"); _use("shield")
			_shield_rest = SHIELD_REST
			var low: bool = g & LV_STAND == 0 or (g & LV_CROUCH != 0 and rng.randf() < 0.35)
			_press(2 if low else 5, "D", 7)
			return queue.pop_front()
		return 5 if queue.is_empty() else -1
	if eta <= 8 and _once("evade", tag, float(p["evade"])):
		_done("evade"); queue.clear()
		var inv := _pick(f, ["ex", "special"], func(m): return int(m["inv"]) >= 4 and int(m["start"]) >= 0 and int(m["start"]) < 14)
		if not inv.is_empty() and rng.randf() < 0.5:
			_command(f, inv)
		else:
			_press(2, "AB"); _use("evade")
		return queue.pop_front()
	if _once("block", tag, float(p["block"])):
		queue.clear()
		var d := _guard_dir(g, tag)
		if not f.cur().get("control", false):
			return d
		if _once("exg0", tag, float(p["exguard"])):
			if eta > 4:
				return 2 if d == 1 else 5
			if eta == 4: _use("ex_guard")
		hold = d
		return d
	return -1


func _chain_next(f: Fighter) -> String:
	var order := ["2A", "5A", "2B", "5B", "5C", "2C"]
	var lv := f.pattern_level(f.pattern)
	var opts := []
	for n: String in order:
		if normals.has(n) and n != f.pattern and f.pattern_level(n) > lv and f.chain_ok(n):
			opts.append(n)
	if opts.is_empty() and not f.is_full() and lv >= 20:
		for n: String in ["2C", "5C"]:
			if n != f.pattern and normals.has(n) and f.chain_ok(n): opts.append(n)
	if opts.is_empty():
		return ""
	var low := f.pattern_level(opts[0])
	opts = opts.filter(func(n): return f.pattern_level(n) == low)
	return opts[rng.randi() % opts.size()]

func _follow(f: Fighter) -> void:
	var fr := f.cur()
	var n_ok := f.cancel_n_ok(fr)
	var cs := int(fr.get("cs", 0))
	var s_ok := cs == 2 or cs == 1 and f.connected or cs == 3 and f.connected_hit
	if not n_ok and not s_ok and not fr.has("cmd_ok"):
		return
	_route = f.pat_serial
	var o := f.opponent
	var dist := absi(o.pos_x - f.pos_x) / U
	queue.clear()
	if not _once("confirm", [f.pat_serial, 0], float(p["confirm"])):
		return
	if fr.has("cmd_ok") and rng.randf() < 0.6 and _continue(f, fr):
		return
	if f.stance == "air":
		_follow_air(f, n_ok, s_ok, dist)
		return
	var hit := f.connected_hit
	var up := o.stance == "air" and hit
	if f.is_full() and f.circuit == Fighter.CIRCUIT_MAX and (f.pattern_level(f.pattern) >= 10 or o.combo_hits >= 2) \
			and rng.randf() < (0.35 if hit else 0.15) * float(p["circuit"]):
		_press(5, "ABC"); _use("initiative")
		return
	if s_ok and hit:
		if _finish(f, dist): return
	if up and n_ok and _once("aircombo", o.combo_serial, float(p["air_combo"])):
		_idle(5, 1); _idle(9, 3)
		_use("jump_cancel")
		return
	if n_ok:
		var steps := int(p["chain"])
		var nx := _chain_next(f) if o.combo_hits < steps * 2 + 2 else ""
		if nx != "" and (hit or rng.randf() < 0.75):
			_press(2 if nx[0] == "2" else 5, nx[1])
			_use("chain")
			return
	if s_ok and (hit or rng.randf() < float(p["special"])):
		var sp := _pick(f, ["special", "normal"], func(m): return int(m["start"]) >= 0 and int(m["start"]) < 26 and int(m["reach"]) >= dist - 40 and not m["throw"] \
				and int(m["guard"]) & 0x500 != 0x500 or up and int(m["guard"]) & 0x100 != 0)
		if not sp.is_empty():
			_command(f, sp); _use("cancel")

func _finish(f: Fighter, dist: int) -> bool:
	var o := f.opponent
	if f.pattern_level(f.pattern) < 10 and o.combo_hits < 2:
		return false
	if _once("super", [o.combo_serial, 1], float(p["super"]) * (1.0 if o.hp < o.max_hp * 0.5 or f.circuit != Fighter.CIRCUIT_NORMAL and f.meter < 6000 else 0.45)):
		var ad := _pick(f, ["super"], func(m): return int(m["reach"]) >= dist - 60 or m["proj"] or int(m["start"]) < 0)
		if not ad.is_empty():
			_done("super")
			_command(f, ad)
			return true
	if _once("exfin", [o.combo_serial, 1], float(p["ex"])):
		var ex := _pick(f, ["ex"], func(m): return int(m["start"]) >= 0 and int(m["start"]) < 24 and int(m["reach"]) >= dist - 40 \
				and (int(m["guard"]) & 0x500 != 0x500 or o.stance == "air"))
		if not ex.is_empty():
			_done("exfin")
			_command(f, ex)
			_use("cancel")
			return true
	return false

func _follow_air(f: Fighter, n_ok: bool, s_ok: bool, _dist: int) -> void:
	var o := f.opponent
	var up := o.stance == "air" and f.connected_hit
	if n_ok:
		var want := {"jA": "jB", "jB": "jC"}.get(f.pattern, "") as String
		if want != "" and f.chain_ok(want):
			_press(5, want[1]); _use("chain")
			return
		if up and f.jumps_left > 0 and rng.randf() < 0.7 * float(p["air_combo"]):
			_idle(5, 1); _idle(9, 2); _use("double_jump")
			return
		if up:
			_press(6, "AD"); _use("air_throw")
			return
	if s_ok:
		var sp := _pick(f, ["ex", "special"] if rng.randf() < float(p["ex"]) else ["special"], func(m): return int(m["start"]) >= 0 and int(m["start"]) < 20)
		if not sp.is_empty():
			_command(f, sp); _use("cancel")

func _continue(f: Fighter, fr: Dictionary) -> bool:
	var ids := {}
	for e in fr["cmd_ok"]:
		var m := int(e["mode"])
		if m == 0 or m == 1 and f.connected or m == 2 and f.connected_hit:
			for id in e["ids"]: ids[int(id)] = true
	var list := []
	for c: Dictionary in f.data.get("commands", []):
		if c.get("cont", false) and ids.has(int(c["id"])) and String(c.get("btn", "")) in BTN and f.can_pay(int(c.get("meter", 0))) and f.tobi_ok(c):
			list.append(c)
	if list.is_empty(): return false
	var c: Dictionary = list[rng.randi() % list.size()]
	if String(c["motion"]) == "": _press(5, String(c["btn"]))
	else: _command(f, {"c": c, "kind": String(c["kind"])})
	_use("continue")
	return true


func _decide(f: Fighter) -> void:
	var o := f.opponent
	var dist := absi(o.pos_x - f.pos_x) / U
	hold = 5
	if not f.cur().get("control", false) and not f.cur().get("air_control", false):
		hold = 4 if rng.randf() < float(p["block"]) else 5
		return
	if f.stance == "air":
		_decide_air(f, dist)
		return
	var lying := Fighter.KNOCK_PATS.has(o.pattern) and o.stance != "air" and o.hitstun == 0 or o.pattern == "wakeup"
	var busy := lying or o.hitstun != 0 or dist > 240
	if busy and dist > 90 and _circuit(f, dist, lying):
		return
	if lying:
		_oki(f, dist)
		return
	if o.stance == "air" and o.hitstun == 0 and o.pos_y < -40 * U and dist < 150:
		if _once("aa", o.pat_serial, float(p["antiair"])):
			_anti_air(f, dist)
		else:
			hold = 4
		return
	if o.stance == "air" and o.hitstun != 0:
		if dist < 110 and rng.randf() < float(p["confirm"]):
			_anti_air(f, dist)
		else:
			hold = 6 if dist > 90 else 5
		return
	var r := rng.randf()
	var aggro: float = p["aggro"]
	if dist > 230: _far(f, dist, r, aggro)
	elif dist > 105: _mid(f, dist, r, aggro)
	else: _near(f, dist, r, aggro)

func _circuit(f: Fighter, dist: int, lying: bool) -> bool:
	if f.is_half() or f.circuit_broken():
		return false
	if f.circuit == Fighter.CIRCUIT_MAX:
		if _once("bh", int(f.meter / 1000), float(p["circuit"]) * 0.5):
			_done("bh"); _press(5, "ABC"); _use("blood_heat")
			return true
		return false
	if f.circuit != Fighter.CIRCUIT_NORMAL:
		return false
	if f.is_full():
		if (dist > 260 or lying and dist > 160) and rng.randf() < float(p["circuit"]) * 0.5:
			_press(5, "ABC", rng.randi_range(20, 60)); _use("charge")
			return true
		return false
	var red := f.red_hp - f.hp
	if _saving(f) and red < 3000:
		return false
	if f.meter >= Fighter.HEAT_MIN_METER and (red > 1500 or f.meter < 14000 and red > 600) and rng.randf() < float(p["circuit"]) * 0.6:
		_press(5, "ABC"); _use("heat")
		return true
	return false

func _far(f: Fighter, dist: int, r: float, aggro: float) -> void:
	if r < float(p["special"]) + 0.12:
		var shot := _pick(f, ["special"] if rng.randf() > float(p["ex"]) * 0.3 else ["special", "ex"], func(m): return m["proj"] and int(m["reach"]) >= dist - 60)
		if not shot.is_empty():
			_command(f, shot); _use("projectile")
			return
	if r < 0.55 * aggro + 0.2:
		_dash()
	elif r < 0.75 * aggro + 0.25:
		hold = 6
	elif r < 0.9:
		_idle(9, 3); _use("jump")
		hold = 5
	else:
		hold = 4 if rng.randf() < 0.5 else 5

func _poke(f: Fighter, dist: int) -> bool:
	var opts := []
	for n: String in ["5B", "2B", "5C", "2C"]:
		if normals.has(n) and int(normals[n]["start"]) >= 0 and int(normals[n]["reach"]) + 20 >= dist:
			opts.append(n)
	var cmd := _pick(f, ["normal"], func(m): return int(m["start"]) >= 0 and int(m["start"]) < 18 and int(m["reach"]) + 20 >= dist)
	if not cmd.is_empty() and rng.randf() < 0.35:
		_command(f, cmd)
		return true
	if opts.is_empty():
		return false
	var n: String = opts[rng.randi() % opts.size()]
	_press(2 if n[0] == "2" else 5, n[1]); _use("poke")
	return true

func _mid(f: Fighter, dist: int, r: float, aggro: float) -> void:
	if r < float(p["special"]):
		var kinds := ["special", "ex"] if rng.randf() < float(p["ex"]) * 0.35 else ["special"]
		var sp := _pick(f, kinds, func(m): return int(m["start"]) >= 0 and int(m["start"]) < 32 and int(m["reach"]) >= dist - 30 and int(m["guard"]) & 0x500 != 0x500)
		if not sp.is_empty():
			_command(f, sp)
			return
	if r < 0.45 and _poke(f, dist):
		return
	if r < 0.45 + 0.35 * aggro:
		if rng.randf() < 0.5: _dash()
		else: hold = 6
	elif r < 0.9:
		_idle(9, 3); _use("jump")
		hold = 5
	elif rng.randf() < 0.4:
		_dash(true)
	else:
		hold = 1 if rng.randf() < 0.6 else 5

func _near(f: Fighter, dist: int, r: float, aggro: float) -> void:
	var o := f.opponent
	var can_grab := f.can_grab_target(false) and dist < int(f.data.get("throw_reach", Fighter.THROW_REACH)) - 6
	var grab := float(p["throw"]) * (1.8 if o.pattern in ["guard_stand", "guard_crouch"] else 1.0)
	if can_grab and rng.randf() < grab:
		var cg := _pick(f, ["special", "ex"], func(m): return m["throw"] and int(m["start"]) < 0)
		if not cg.is_empty() and rng.randf() < 0.35: _command(f, cg)
		else:
			_press(6 if rng.randf() < 0.6 else 4, "AD"); _use("throw")
		return
	if r < aggro:
		var mix := rng.randf()
		if mix < float(p["mix"]):
			var over := _pick(f, ["special", "normal"], func(m): return int(m["start"]) >= 0 and int(m["reach"]) + 10 >= dist \
					and int(m["guard"]) & LV_STAND != 0 and int(m["guard"]) & LV_CROUCH == 0)
			if not over.is_empty() and rng.randf() < 0.6:
				_command(f, over); _use("overhead")
				return
			_press(2, "B"); _use("low")
			return
		var n: String = ["2A", "5A", "2B", "5B"][rng.randi() % 4]
		_press(2 if n[0] == "2" else 5, n[1])
	elif r < aggro + 0.10:
		_idle(7 if rng.randf() < 0.3 else 9, 3); _use("jump")
		hold = 5
	elif r < aggro + 0.16:
		_dash(true)
	else:
		hold = 1 if rng.randf() < 0.65 else 4

func _anti_air(f: Fighter, dist: int) -> void:
	var o := f.opponent
	var h := -o.pos_y / U
	var kinds := ["special", "ex"] if rng.randf() < float(p["ex"]) else ["special"]
	var dp := _pick(f, kinds, func(m): return int(m["start"]) >= 0 and int(m["start"]) < 16 and not m["proj"] and -int(m["top"]) >= mini(h, 170) \
			and int(m["reach"]) + 20 >= dist)
	_use("anti_air")
	if not dp.is_empty() and rng.randf() < 0.55:
		_command(f, dp)
		return
	var best := "5B"; var top := 0
	for n: String in ["5A", "5B", "5C", "2C"]:
		if normals.has(n) and int(normals[n]["start"]) >= 0 and int(normals[n]["start"]) < 14 and int(normals[n]["top"]) < top:
			best = n; top = int(normals[n]["top"])
	if _shield_rest <= 0 and rng.randf() < float(p["shield"]):
		_press(5, "D", 8); _use("shield")
		_shield_rest = SHIELD_REST
	else:
		_press(2 if best[0] == "2" else 5, best[1])

func _oki(f: Fighter, dist: int) -> void:
	if dist > 85:
		if dist > 200 and rng.randf() < 0.6: _dash()
		else: hold = 6
		return
	hold = 1 if rng.randf() < 0.5 else 5
	if f.opponent.pattern == "wakeup" and _once("meaty", f.opponent.pat_serial, float(p["aggro"])):
		_done("meaty"); _use("oki")
		_idle(2, rng.randi_range(4, 12))
		_press(2, "A" if rng.randf() < 0.5 else "B")

func _decide_air(f: Fighter, dist: int) -> void:
	var o := f.opponent
	var dy := (o.pos_y - f.pos_y) / U
	var toward := (o.pos_x - f.pos_x) * f.facing > 0
	hold = 5
	if not f.cur().get("air_control", false):
		return
	if o.stance == "air" and f.can_throw(true) and rng.randf() < float(p["throw"]) * (4.0 if o.hitstun != 0 else 2.0):
		_press(6, "AD"); _use("air_throw")
		return
	if o.hitstun != 0 and o.stance == "air" and dist < 120 and absi(dy) < 130:
		_press(5, "A" if dist < 80 and rng.randf() < 0.3 else ("B" if rng.randf() < 0.7 else "C")); _use("air_combo")
		return
	if o.stance == "air" and dist < 130 and absi(dy) < 100:
		_press(5, "A" if rng.randf() < 0.5 else "B"); _use("air_attack")
		return
	if dist > 170 and toward and f.airdash_ok() and rng.randf() < float(p["aggro"]) * 0.45:
		_idle(5, 1); _idle(6, 2); _idle(5, 1); _idle(6, 2); _use("air_dash")
		return
	if f.vel_y > 0 and dist < 130 and dy < 170:
		var sp := _pick(f, ["special"], func(m): return int(m["start"]) >= 0 and int(m["start"]) < 20)
		if not sp.is_empty() and rng.randf() < float(p["special"]):
			_command(f, sp)
		else:
			_press(5, "C" if rng.randf() < 0.55 else "B"); _use("jump_in")
		return
	if f.jumps_left > 0 and f.vel_y > 0 and dist > 200 and rng.randf() < 0.12:
		_idle(5, 1); _idle(9 if rng.randf() < 0.7 else 7, 2); _use("double_jump")
