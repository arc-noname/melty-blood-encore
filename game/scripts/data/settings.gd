class_name Settings
extends RefCounted

static var path := "user://settings.cfg"
const MUSIC_BASE_DB := -12.0
const SFX_BASE_DB := -4.0
const VOL_STEPS := 10
const FrameScript := preload("res://scripts/menu/frame.gd")
const WIN_MODES := ["windowed", "borderless fullscreen", "exclusive fullscreen"]
const WIN_HEIGHTS := [480, 600, 720, 900, 960, 1080, 1200, 1440, 1800, 1920]
const VSYNC := ["off", "on", "adaptive"]
const FPS_LIMITS := [0, 60, 75, 100, 120, 144, 165, 240, 360]
const SCREEN_DEF := {"win_mode": 0, "win_h": 960, "monitor": -1, "pixel": true, "panels": true, "vsync": 1,
	"max_fps": 0, "show_fps": false, "smooth": true, "net_nicks": true, "meter_split": false, "hi_art": true}

const ACTIONS := [["left", "Left"], ["right", "Right"], ["up", "Up"], ["down", "Down"],
	["a", "A: light"], ["b", "B: medium"], ["c", "C: heavy"], ["d", "D: shield"], ["e", "A+D"]]

const DEFAULT_KB := {
	"p1": {"left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT], "up": [KEY_W, KEY_UP], "down": [KEY_S, KEY_DOWN],
		"a": [KEY_J], "b": [KEY_K], "c": [KEY_L], "d": [KEY_I], "e": [KEY_U]},
	"p2": {"left": [KEY_KP_4], "right": [KEY_KP_6], "up": [KEY_KP_8], "down": [KEY_KP_5],
		"a": [KEY_KP_1], "b": [KEY_KP_2], "c": [KEY_KP_3], "d": [KEY_KP_0], "e": [KEY_KP_PERIOD]},
}
const DEFAULT_PAD := {"left": [JOY_BUTTON_DPAD_LEFT], "right": [JOY_BUTTON_DPAD_RIGHT], "up": [JOY_BUTTON_DPAD_UP],
	"down": [JOY_BUTTON_DPAD_DOWN], "a": [JOY_BUTTON_X], "b": [JOY_BUTTON_A], "c": [JOY_BUTTON_B],
	"d": [JOY_BUTTON_LEFT_SHOULDER], "e": [JOY_BUTTON_RIGHT_SHOULDER]}
const STICK_DEADZONE := 0.5
const PAD_NAMES := {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "Back", JOY_BUTTON_GUIDE: "Guide", JOY_BUTTON_START: "Start",
	JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3", JOY_BUTTON_LEFT_SHOULDER: "LB",
	JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_DPAD_UP: "D-pad ↑", JOY_BUTTON_DPAD_DOWN: "D-pad ↓",
	JOY_BUTTON_DPAD_LEFT: "D-pad ←", JOY_BUTTON_DPAD_RIGHT: "D-pad →", JOY_BUTTON_MISC1: "Share"}

static var master := 10
static var music := 8
static var sfx := 10
static var vib := 7
static var vib_haptic := true
static var kb := {}
static var pad := {}
static var _loaded := false
const VS_TIMES := [30, 45, 60, 99, 0]
static var vs_cpu := true
static var vs_level := 1
static var vs_rounds := 2
static var vs_time := 99
static var smooth := true
static var net_nicks := true
static var hi_art := true
static var meter_split := false
static var win_mode := 0
static var win_h := 960
static var monitor := -1
static var pixel := true
static var panels := true
static var vsync := 1
static var max_fps := 0
static var show_fps := false
static var bg_sound := true
static var focused := true
static var force_mute := false # --net-mute
static var read_only := false
static var _full := 1

static func ensure() -> void:
	if _loaded:
		return
	_loaded = true
	kb = DEFAULT_KB.duplicate(true)
	pad = {"p1": DEFAULT_PAD.duplicate(true), "p2": DEFAULT_PAD.duplicate(true)}
	var cf := ConfigFile.new()
	if cf.load(path) == OK:
		var l := str(cf.get_value("game", "lang", Loc.lang))
		if Loc.fixed == "" and Loc.is_code(l) and Mods.stamp >= 0: Loc.choose(l)
		master = clampi(int(cf.get_value("audio", "master", master)), 0, VOL_STEPS)
		music = clampi(int(cf.get_value("audio", "music", music)), 0, VOL_STEPS)
		sfx = clampi(int(cf.get_value("audio", "sfx", sfx)), 0, VOL_STEPS)
		vs_cpu = bool(cf.get_value("versus", "cpu", vs_cpu))
		vs_level = clampi(int(cf.get_value("versus", "level", vs_level)), 0, 2)
		vs_rounds = clampi(int(cf.get_value("versus", "rounds", vs_rounds)), 1, 5)
		vs_time = int(cf.get_value("versus", "time", vs_time))
		if not vs_time in VS_TIMES: vs_time = 99
		vib = clampi(int(cf.get_value("vibration", "level", vib)), 0, VOL_STEPS)
		vib_haptic = bool(cf.get_value("vibration", "haptic", vib_haptic))
		bg_sound = bool(cf.get_value("audio", "background", bg_sound))
		var d := SCREEN_DEF.duplicate()
		for k in d:
			var v = cf.get_value("screen", k, d[k])
			d[k] = bool(v) if d[k] is bool else int(v)
		_screen_from(d)
		for p in ["p1", "p2"]:
			for a in ACTIONS:
				var k: String = a[0]
				var v = cf.get_value("kb_" + p, k, null)
				if v is Array: kb[p][k] = v
				v = cf.get_value("pad_" + p, k, null)
				if v is Array: pad[p][k] = v
	apply_audio()
	apply_input()
	apply_smooth()
	Rumble.ensure()

static func apply_smooth() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		tree.physics_interpolation = smooth

static func set_smooth(on: bool) -> void:
	smooth = on
	apply_smooth()
	save()

static func _screen_from(d: Dictionary) -> void:
	win_mode = clampi(d["win_mode"], 0, WIN_MODES.size() - 1)
	win_h = d["win_h"] if d["win_h"] in WIN_HEIGHTS else 960
	monitor = d["monitor"]
	pixel = d["pixel"]; panels = d["panels"]
	vsync = clampi(d["vsync"], 0, VSYNC.size() - 1)
	max_fps = d["max_fps"] if d["max_fps"] in FPS_LIMITS else 0
	show_fps = d["show_fps"]; smooth = d["smooth"]; net_nicks = d["net_nicks"]; meter_split = d["meter_split"]; hi_art = d["hi_art"]
	if win_mode > 0: _full = win_mode

static func reset_screen() -> void:
	_screen_from(SCREEN_DEF.merged({"net_nicks": net_nicks, "meter_split": meter_split}, true))
	apply_smooth()
	apply_frames()
	apply_window(_primary())
	save()

static func _primary() -> int:
	return DisplayServer.get_primary_screen()

static func screen_index() -> int:
	return monitor if monitor >= 0 and monitor < DisplayServer.get_screen_count() else _primary()

static func set_lang(l: String) -> void:
	Loc.choose(l)
	Profile.relang()
	save()

static func apply_window(scr := -1) -> void:
	if FrameScript.active():
		FrameScript.current.apply_window(scr)

static func apply_frames() -> void:
	Engine.max_fps = max_fps
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(vsync as DisplayServer.VSyncMode)

static func set_win_mode(m: int) -> void:
	win_mode = posmod(m, WIN_MODES.size())
	if win_mode > 0: _full = win_mode
	apply_window()
	save()

static func toggle_fullscreen() -> void:
	set_win_mode(_full if win_mode == 0 else 0)

static func save() -> void:
	if read_only:
		return
	var cf := ConfigFile.new()
	cf.set_value("game", "lang", Loc.want if Loc.want != "" and not Loc.want in Loc.langs else Loc.lang)
	cf.set_value("audio", "master", master)
	cf.set_value("audio", "music", music)
	cf.set_value("audio", "sfx", sfx)
	cf.set_value("versus", "cpu", vs_cpu)
	cf.set_value("versus", "level", vs_level)
	cf.set_value("versus", "rounds", vs_rounds)
	cf.set_value("versus", "time", vs_time)
	cf.set_value("audio", "background", bg_sound)
	cf.set_value("vibration", "level", vib)
	cf.set_value("vibration", "haptic", vib_haptic)
	var d := {"win_mode": win_mode, "win_h": win_h, "monitor": monitor, "pixel": pixel, "panels": panels, "vsync": vsync,
		"max_fps": max_fps, "show_fps": show_fps, "smooth": smooth, "net_nicks": net_nicks, "meter_split": meter_split, "hi_art": hi_art}
	for k in d:
		cf.set_value("screen", k, d[k])
	for p in ["p1", "p2"]:
		for a in ACTIONS:
			cf.set_value("kb_" + p, a[0], kb[p][a[0]])
			cf.set_value("pad_" + p, a[0], pad[p][a[0]])
	cf.save(path)


static func _bus(name: String) -> int:
	var i := AudioServer.get_bus_index(name)
	if i < 0:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, name)
		AudioServer.set_bus_send(i, "Master")
	return i

static func _level_db(v: int) -> float:
	return linear_to_db(pow(float(v) / VOL_STEPS, 2.0)) if v > 0 else -80.0

static func apply_audio() -> void:
	var quiet := force_mute or not (bg_sound or focused)
	for spec in [["Master", master], ["Music", music], ["SFX", sfx]]:
		var i := _bus(spec[0])
		AudioServer.set_bus_volume_db(i, _level_db(spec[1]))
		AudioServer.set_bus_mute(i, spec[1] == 0 or (quiet and spec[0] == "Master"))

static func set_volume(which: String, v: int) -> void:
	v = clampi(v, 0, VOL_STEPS)
	match which:
		"master": master = v
		"music": music = v
		"sfx": sfx = v
		"vib": vib = v
	apply_audio()
	save()


static func apply_input() -> void:
	for p in ["p1", "p2"]:
		var dev := 0 if p == "p1" else 1
		for a in ACTIONS:
			var act: String = p + "_" + a[0]
			_reset_action(act)
			for k in kb[p][a[0]]:
				var e := InputEventKey.new()
				e.physical_keycode = int(k)
				InputMap.action_add_event(act, e)
			for b in pad[p][a[0]]:
				InputMap.action_add_event(act, _pad_event(b, dev))
		for spec in [["left", JOY_AXIS_LEFT_X, -1.0], ["right", JOY_AXIS_LEFT_X, 1.0],
				["up", JOY_AXIS_LEFT_Y, -1.0], ["down", JOY_AXIS_LEFT_Y, 1.0]]:
			var m := InputEventJoypadMotion.new()
			m.axis = spec[1]; m.axis_value = spec[2]; m.device = dev
			InputMap.action_add_event(p + "_" + spec[0], m)
			InputMap.action_set_deadzone(p + "_" + spec[0], STICK_DEADZONE)
	for spec in [["ui_left", JOY_AXIS_LEFT_X, -1.0], ["ui_right", JOY_AXIS_LEFT_X, 1.0],
			["ui_up", JOY_AXIS_LEFT_Y, -1.0], ["ui_down", JOY_AXIS_LEFT_Y, 1.0]]:
		var m := InputEventJoypadMotion.new()
		m.axis = spec[1]; m.axis_value = spec[2]; m.device = -1
		if not InputMap.action_has_event(spec[0], m):
			InputMap.action_add_event(spec[0], m)
		InputMap.action_set_deadzone(spec[0], STICK_DEADZONE)
	_add_once("ui_accept", _pad_event(JOY_BUTTON_A, -1))
	_add_once("ui_accept", _pad_event(JOY_BUTTON_START, -1))
	_add_once("ui_cancel", _pad_event(JOY_BUTTON_B, -1))
	_add_once("ui_page_up", _pad_event(JOY_BUTTON_LEFT_SHOULDER, -1))
	_add_once("ui_page_down", _pad_event(JOY_BUTTON_RIGHT_SHOULDER, -1))

static func _reset_action(act: String) -> void:
	if InputMap.has_action(act):
		InputMap.action_erase_events(act)
	else:
		InputMap.add_action(act)

static func _add_once(act: String, e: InputEvent) -> void:
	if not InputMap.has_action(act):
		InputMap.add_action(act)
	if not InputMap.action_has_event(act, e):
		InputMap.action_add_event(act, e)

static func _pad_event(b, dev: int) -> InputEvent:
	if b is String and String(b).begins_with("axis:"):
		var m := InputEventJoypadMotion.new()
		m.axis = int(String(b).substr(5)); m.axis_value = 1.0; m.device = dev
		return m
	var j := InputEventJoypadButton.new()
	j.button_index = int(b)
	j.device = dev
	return j

static func rebind(player: String, is_pad: bool, action: String, value) -> void:
	var set_: Dictionary = (pad if is_pad else kb)[player]
	for k in set_:
		if k != action:
			set_[k] = (set_[k] as Array).filter(func(x): return str(x) != str(value))
	set_[action] = [value]
	apply_input()
	save()

static func reset_device(player: String, is_pad: bool) -> void:
	if is_pad:
		pad[player] = DEFAULT_PAD.duplicate(true)
	else:
		kb[player] = DEFAULT_KB[player].duplicate(true)
	apply_input()
	save()

static func label(player: String, is_pad: bool, action: String) -> String:
	var out := []
	for v in (pad if is_pad else kb)[player][action]:
		out.append(pad_name(v) if is_pad else OS.get_keycode_string(int(v)))
	return " / ".join(out) if not out.is_empty() else "—"

const PS_NAMES := {JOY_BUTTON_A: "Cross ✕", JOY_BUTTON_B: "Circle ○", JOY_BUTTON_X: "Square □",
	JOY_BUTTON_Y: "Triangle △", JOY_BUTTON_BACK: "Create", JOY_BUTTON_GUIDE: "PS", JOY_BUTTON_START: "Options",
	JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3", JOY_BUTTON_LEFT_SHOULDER: "L1",
	JOY_BUTTON_RIGHT_SHOULDER: "R1", JOY_BUTTON_MISC1: "Mute", JOY_BUTTON_TOUCHPAD: "Touchpad"}

static func keys_hint(extra := "") -> String:
	var ps := is_playstation()
	var s := Loc.t("↑↓ select   ") + extra + ("✕" if ps else "A") + Loc.t(" / Enter: OK   ") + ("○" if ps else "B") + Loc.t(" / Esc: back")
	return s

static func page_hint() -> String:
	return ("L1 / R1" if is_playstation() else "LB / RB") + Loc.t(": section")

static func is_playstation() -> bool:
	for d in Input.get_connected_joypads():
		var n := Input.get_joy_name(d).to_lower()
		if "dualsense" in n or "dualshock" in n or "ps5" in n or "ps4" in n or "playstation" in n:
			return true
	return false

static func pad_name(v) -> String:
	var ps := is_playstation()
	if v is String and String(v).begins_with("axis:"):
		var ax := int(String(v).substr(5))
		if ax == JOY_AXIS_TRIGGER_LEFT: return "L2" if ps else "LT"
		if ax == JOY_AXIS_TRIGGER_RIGHT: return "R2" if ps else "RT"
		return Loc.t("axis %d") % ax
	if ps and PS_NAMES.has(int(v)):
		return PS_NAMES[int(v)]
	return PAD_NAMES.get(int(v), Loc.t("button %d") % int(v))
