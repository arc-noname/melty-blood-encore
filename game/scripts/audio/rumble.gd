class_name Rumble
extends Node

const EXE := "res://bin/haptics.exe"
const SONY := "1356"                      # 0x054C
const DUALSENSE := ["3302", "3570"]       # 0x0CE6, DualSense Edge 0x0DF2
const OWN_SE := 0.35
const FOE_SE := 0.15

static var cur: Rumble = null
var in_use := {}
var log_on := false
var sent: Array = []
var _env := {}
var _now := {}
var _hum := {}
var _seen := 0.0
var _io: FileAccess = null
var _pid := -1
var _ready_n := 0
var _tail := ""
var _was: Array = [{}, {}]
var _shake := 0
var _retry := 0.0

static func ensure() -> void:
	if cur != null and is_instance_valid(cur):
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	cur = Rumble.new()
	cur.name = "Rumble"
	cur.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.root.add_child.call_deferred(cur)

func _exit_tree() -> void:
	hush()
	_close()
	if cur == self:
		cur = null

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		hush()

func _input(e: InputEvent) -> void:
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.5):
		in_use[e.device] = true
	elif e is InputEventKey and e.pressed:
		for p in 2:
			for a in Settings.ACTIONS:
				var act := "p%d_%s" % [p + 1, a[0]]
				if InputMap.has_action(act) and e.is_action(act):
					in_use[p] = false


static func haptic_k() -> float:
	return pow(Settings.vib / float(Settings.VOL_STEPS), 1.5)

static func is_dualsense(dev: int) -> bool:
	var i := Input.get_joy_info(dev)
	return str(i.get("vendor_id", "")) == SONY and str(i.get("product_id", "")) in DUALSENSE

func haptic_index(dev: int) -> int:
	if not Settings.vib_haptic or _io == null or not is_dualsense(dev):
		return -1
	var n := 0
	for d in Input.get_connected_joypads():
		if d == dev:
			return n if n < _ready_n else -1
		if is_dualsense(d): n += 1
	return -1

func status(dev: int) -> String:
	if not dev in Input.get_connected_joypads():
		return Loc.t("not connected")
	var n := Input.get_joy_name(dev)
	if is_dualsense(dev): n = "DualSense"
	if n.length() > 22: n = n.left(21) + "…"
	return n + (Loc.t(" · haptic") if haptic_index(dev) >= 0 else Loc.t(" · standard"))

func _open() -> void:
	if _io != null or DisplayServer.get_name() == "headless" or not FileAccess.file_exists(EXE):
		return
	var r := OS.execute_with_pipe(ProjectSettings.globalize_path(EXE), [], false)
	if r.is_empty():
		return
	_io = r["stdio"]
	_pid = int(r["pid"])
	_ready_n = 0

func _close() -> void:
	if _io != null:
		_io.close()
	_io = null
	_ready_n = 0

func _tell(s: String) -> void:
	if _io != null:
		_io.store_buffer((s + "\n").to_utf8_buffer())

func _listen() -> void:
	_tail += _io.get_buffer(64).get_string_from_ascii()
	while "\n" in _tail:
		var line := _tail.get_slice("\n", 0)
		_tail = _tail.substr(line.length() + 1)
		if line.begins_with("n "):
			_ready_n = int(line.substr(2))


func push(dev: int, what: String, weak: float, strong: float, dur: float, f0 := 70.0, f1 := 50.0, noise := 0.15, pan := 0.0, rise := false) -> void:
	if log_on:
		sent.append([dev, what])
		return
	var k := Settings.vib / float(Settings.VOL_STEPS)
	if k <= 0.0 or dev < 0:
		return
	var h := haptic_index(dev)
	if h >= 0:
		var amp := maxf(strong, weak * 0.7) * haptic_k()
		_tell("p %d %.3f %.3f %.0f %.0f %.3f %.3f %.2f" % [h, amp * (1.0 - maxf(pan, 0.0) * 0.6), amp * (1.0 + minf(pan, 0.0) * 0.6),
			f0, f1, dur, dur * 0.85 if rise else 0.002, noise])
		return
	if not _env.has(dev): _env[dev] = []
	_env[dev].append([weak * k, strong * k, 0.0, dur, rise])

func hum(dev: int, power: float) -> void:
	_hum[dev] = power

func hush() -> void:
	_env.clear()
	_hum.clear()
	_tell("s")
	for d in _now:
		Input.stop_joy_vibration(d)
	_now.clear()
	_hum_sent.clear()

var _hum_sent := {}
func _process(dt: float) -> void:
	if _io != null:
		if not OS.is_process_running(_pid): _close()
		else: _listen()
	_retry -= dt
	if _retry <= 0.0:
		_retry = 2.0
		if Settings.vib > 0 and Settings.vib_haptic and _io == null and Input.get_connected_joypads().any(is_dualsense):
			_open()
	_seen += dt
	if _seen > 0.12: _hum.clear()
	var k := Settings.vib / float(Settings.VOL_STEPS)
	for d in Input.get_connected_joypads():
		var hm: float = float(_hum.get(d, 0.0)) * k
		var h := haptic_index(d)
		if h >= 0:
			hm = float(_hum.get(d, 0.0)) * haptic_k()
			if absf(hm - float(_hum_sent.get(d, 0.0))) > 0.004 or (hm == 0.0 and float(_hum_sent.get(d, 0.0)) > 0.0):
				_hum_sent[d] = hm
				_tell("h %d %.3f 58" % [h, hm])
			if _now.has(d):
				Input.stop_joy_vibration(d)
				_now.erase(d)
			_env.erase(d)
			continue
		_mix(d, hm, dt)

func _mix(d: int, hm: float, dt: float) -> void:
	var w := hm * 0.5; var s := hm
	var keep := []
	for e in _env.get(d, []):
		var u: float = e[2] / e[3]
		var a := u if e[4] else 1.0 - u * u
		w = maxf(w, e[0] * a); s = maxf(s, e[1] * a)
		e[2] += dt
		if e[2] < e[3]: keep.append(e)
	_env[d] = keep
	var was: Array = _now.get(d, [0.0, 0.0, 0])
	var t := Time.get_ticks_msec()
	if w < 0.02 and s < 0.02:
		if _now.has(d):
			Input.stop_joy_vibration(d)
			_now.erase(d)
	elif absf(w - was[0]) > 0.05 or absf(s - was[1]) > 0.05 or t - int(was[2]) > 150:
		Input.start_joy_vibration(d, clampf(w, 0, 1), clampf(s, 0, 1), 0.3)
		_now[d] = [w, s, t]


func pad_of(m: Main, i: int) -> int:
	if Replay.cur != null:
		return -1
	if Net.cur != null:
		return 0 if i == Net.cur.me() and in_use.get(0, false) else -1
	var f: Fighter = m.p1 if i == 0 else m.p2
	return i if f.controlled and in_use.get(i, false) else -1

func sound(m: Main, who: int, path: String) -> void:
	if Settings.vib <= 0:
		return
	for i in 2:
		var d := pad_of(m, i)
		var h := haptic_index(d) if d >= 0 else -1
		if h >= 0:
			var g := (OWN_SE if i == who else FOE_SE) * haptic_k()
			_tell("w %d %.3f %.3f %s" % [h, g, g, ProjectSettings.globalize_path(path)])

static func _state(f: Fighter) -> Dictionary:
	return {"hp": f.hp, "stop": f.hitstop, "block": f.blockstun, "shield": f.shield_count, "held": f.held_by != null and f.held_by != f,
		"circuit": f.circuit, "guard": f.guard_state, "brk": f.break_t, "freeze": f.freeze, "air": f.stance == "air", "id": f.get_instance_id()}

func observe(m: Main) -> void:
	_seen = 0.0
	var fs := [m.p1, m.p2]
	var st := [_state(m.p1), _state(m.p2)]
	var pads := [pad_of(m, 0), pad_of(m, 1)]
	var shook := Fighter.shake_t > _shake
	_shake = Fighter.shake_t
	for i in 2:
		var a: Dictionary = _was[i]; var b: Dictionary = st[i]
		if a.is_empty() or a["id"] != b["id"]:
			continue
		_events(fs[i], a, b, pads[i], pads[1 - i], fs[1 - i])
	for i in 2:
		if pads[i] < 0: continue
		if shook:
			var p := clampf(_shake / 20.0, 0.35, 1.0)
			push(pads[i], "shake", 0.25 * p, 0.8 * p, clampf(_shake / 60.0, 0.1, 0.6), 52, 38, 0.35)
		var f: Fighter = fs[i]
		if f.charge_t > 0 and f.pattern == f.data.get("circuit", {}).get("charge", "-"):
			hum(pads[i], clampf(0.10 + f.charge_t / 600.0, 0.0, 0.35))
		else:
			hum(pads[i], 0.0)
	_was = st

func _events(f: Fighter, a: Dictionary, b: Dictionary, me: int, foe: int, o: Fighter) -> void:
	var pan := signf(o.pos_x - f.pos_x)
	var lost: int = a["hp"] - b["hp"]
	if lost > 0 and b["stop"] > 0:
		var p := clampf(0.30 + b["stop"] / 26.0 + lost / 4000.0, 0.0, 1.0)
		push(me, "hurt", 0.5 * p, p, 0.07 + 0.16 * p, 90, 45, 0.25, pan)
		push(foe, "hit", 0.5 * p, 0.35 * p, 0.05 + 0.05 * p, 130, 80, 0.1, -pan)
	elif b["block"] > maxi(a["block"], 0) and b["stop"] > 0:
		push(me, "block", 0.35, 0.18, 0.06, 150, 110, 0.4, pan)
		push(foe, "blocked", 0.2, 0.08, 0.04, 150, 120, 0.3, -pan)
	if b["shield"] > a["shield"]:
		push(me, "shield", 0.9, 0.35, 0.09, 165, 115, 0.0, pan)
		push(foe, "shielded", 0.45, 0.25, 0.10, 100, 60, 0.0, -pan)
	if b["held"] and not a["held"]:
		push(me, "grab", 0.3, 0.6, 0.10, 65, 50, 0.1, pan)
		push(foe, "grab", 0.2, 0.4, 0.08, 75, 60, 0.1, -pan)
	if b["circuit"] != a["circuit"] and b["circuit"] != Fighter.CIRCUIT_NORMAL:
		push(me, "circuit", 0.7, 1.0, 0.45, 110, 40, 0.2)
	if b["guard"] == Fighter.GUARD_STATE_BROKEN and a["guard"] != b["guard"]:
		push(me, "broken", 1.0, 1.0, 0.5, 80, 35, 0.6)
	if b["brk"] > a["brk"]:
		push(me, "broken", 0.8, 0.9, 0.4, 120, 45, 0.7)
	if b["freeze"] > a["freeze"] and b["freeze"] > 8 and b["freeze"] >= o.freeze:
		for d in [me, foe]:
			push(d, "flash", 0.45, 0.5, clampf(b["freeze"] / 60.0, 0.15, 0.8), 45, 95, 0.05, 0.0, true)
	if b["hp"] <= 0 and a["hp"] > 0:
		push(me, "knockout", 1.0, 1.0, 0.7, 60, 30, 0.4)
		push(foe, "knockout", 0.6, 0.7, 0.35, 80, 45, 0.2)
	if a["air"] and not b["air"] and me >= 0 and (log_on or haptic_index(me) >= 0):
		push(me, "landed", 0.0, 0.16, 0.05, 60, 45, 0.3)

func demo(short := false) -> void:
	for d in Input.get_connected_joypads():
		push(d, "test", 0.4, 0.35, 0.09, 130, 80, 0.1)
	if short: return
	for step in [[0.5, 0.6, 1.0, 0.22, 90.0, 45.0, 0.25, false], [0.6, 0.9, 0.35, 0.09, 165.0, 115.0, 0.0, false], [0.6, 0.45, 0.6, 0.7, 45.0, 95.0, 0.05, true], [0.7, 0.8, 1.0, 0.45, 110.0, 40.0, 0.2, false]]:
		await get_tree().create_timer(step[0], true, false, true).timeout
		for d in Input.get_connected_joypads():
			push(d, "test", step[1], step[2], step[3], step[4], step[5], step[6], 0.0, step[7])
