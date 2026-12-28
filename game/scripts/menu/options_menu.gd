class_name OptionsMenu
extends Control

signal closed

const W := 640.0
const H := 480.0
const INK := Color(0.30, 0.28, 0.46)
const VIOLET := Color(0.50, 0.38, 0.92)
const LILAC := Color(0.80, 0.72, 1.0)
const CAPTURE_TIMEOUT := 6.0

enum {CAT_GAME, CAT_SCREEN, CAT_SOUND, CAT_INPUT, CAT_VIB, CAT_BACK}
const CATS := [["GAME", "Language, magic gauge style and nicknames in online fights."],
	["DISPLAY", "Window, monitor, scaling and frame rate. Alt+Enter or F11 toggles fullscreen."],
	["SOUND", "Volume: master, music, fight sounds."],
	["CONTROLS", "Keyboard and gamepad buttons for players 1 and 2."],
	["VIBRATION", "Gamepad vibration and DualSense haptics."],
	["BACK", "Go back."]]
const FrameScript := preload("res://scripts/menu/frame.gd")

var nav := MenuNav.new()
var cat := 0
var row := 0
var in_rows := false
var player := "p1"
var on_pad := false
var capturing := false
var capture_t := 0.0
var cooldown := 0.0
var t := 0.0
var appear := 0.0
var bar_y := 0.0
var font_light: Font
var font_reg: Font
var font_num: Font

func _ready() -> void:
	Settings.ensure()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	font_light = _font(["Segoe UI Light", "Segoe UI", "Arial"], 300)
	font_reg = _font(["Segoe UI", "Arial"], 400)
	font_num = _font(["Bahnschrift", "Segoe UI"], 600)
	cooldown = 0.15
	bar_y = _cat_y(cat)

static func _font(names: Array, weight: int) -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(names)
	f.font_weight = weight
	f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	return f


func _rows() -> Array:
	match cat:
		CAT_GAME:
			return _game_rows()
		CAT_SCREEN:
			return _screen_rows()
		CAT_SOUND:
			return [{"name": Loc.t("Master volume"), "vol": "master"}, {"name": Loc.t("Music"), "vol": "music"},
				{"name": Loc.t("Fight sounds"), "vol": "sfx"},
				{"name": Loc.t("Sound in background"), "val": _yes(Settings.bg_sound), "step": func(_d):
					Settings.bg_sound = not Settings.bg_sound
					Settings.apply_audio(),
					"help": Loc.t("Keep playing sound when the game window is not active.")}]
		CAT_INPUT:
			return _input_rows()
		CAT_VIB:
			return _vib_rows()
	return []

static func _yes(on: bool) -> String:
	return Loc.t("on") if on else Loc.t("off")

func _game_rows() -> Array:
	return [
		{"name": Loc.t("Language"), "val": Loc.title(Loc.lang), "step": func(d):
			Settings.set_lang(Loc.langs[posmod(Loc.langs.find(Loc.lang) + d, Loc.langs.size())]),
			"help": Loc.t("Language of menus and hints. Changes right away.")},
		{"name": Loc.t("Magic gauge"), "gap": true, "val": Loc.t("split") if Settings.meter_split else Loc.t("solid"), "step": func(_d): Settings.meter_split = not Settings.meter_split,
			"help": Loc.t("Magic Circuit: stepped sections of 100%, as in the original.") if Settings.meter_split else Loc.t("Magic Circuit: one bar with a mark at every 100%.")},
		{"name": Loc.t("Nicknames in online fights"), "val": _yes(Settings.net_nicks), "step": func(_d): Settings.net_nicks = not Settings.net_nicks,
			"help": Loc.t("Player nicknames under the portraits.")}]

func _screen_rows() -> Array:
	var full := Settings.win_mode > 0
	var here := get_window().current_screen
	var ws := get_window().size
	var size_now := "%d × %d" % [ws.x, ws.y]
	if not full and FrameScript.win_size(Settings.win_h) == ws and Settings.win_h % 480 == 0:
		size_now += "  (×%d)" % (Settings.win_h / 480)
	var out := [
		{"name": Loc.t("Mode"), "val": Loc.t(Settings.WIN_MODES[Settings.win_mode]), "step": func(d): Settings.set_win_mode(Settings.win_mode + d),
			"help": [Loc.t("A regular window."), Loc.t("A borderless window over the whole screen: Alt+Tab is instant."),
				Loc.t("Exclusive fullscreen: lower latency, Alt+Tab may flicker.")][Settings.win_mode]},
		{"name": Loc.t("Window size"), "val": size_now, "step": _step_size, "off": full,
			"help": Loc.t("In fullscreen the size matches the monitor.") if full else Loc.t("960 is ×2, pixel perfect. Only the sizes that fit your monitor are listed.")},
		{"name": Loc.t("Monitor"), "val": _screen_name(here), "step": _step_monitor, "off": DisplayServer.get_screen_count() < 2,
			"help": Loc.t("Which monitor the game opens on.")},
		{"name": Loc.t("Image scaling"), "val": Loc.t("pixel perfect") if Settings.pixel else Loc.t("fill height"), "step": func(_d):
			Settings.pixel = not Settings.pixel
			Settings.apply_window(),
			"help": Loc.t("Integer scaling: even pixels, but there may be borders.") if Settings.pixel else Loc.t("No borders at the top and bottom, but sprite pixels are slightly uneven.")},
		{"name": Loc.t("Side panels"), "val": _yes(Settings.panels), "step": func(_d):
			Settings.panels = not Settings.panels
			Settings.apply_window(),
			"help": Loc.t("Panels with fighters and moves on both sides. Without them the window is 4:3.")},
		{"name": Loc.t("Sharp portraits"), "val": _yes(Settings.hi_art), "step": func(_d):
			Settings.hi_art = not Settings.hi_art
			if not Settings.hi_art: HiArt.drop(),
			"help": Loc.t("High-resolution portraits in menus, on the VS screen and after a win. Uses more video memory.")},
		{"name": Loc.t("Vertical sync"), "gap": true, "val": Loc.t(Settings.VSYNC[Settings.vsync]), "step": func(d):
			Settings.vsync = posmod(Settings.vsync + d, Settings.VSYNC.size())
			Settings.apply_frames(),
			"help": [Loc.t("Lower latency, but the image may tear."), Loc.t("No tearing, slightly higher latency."),
				Loc.t("No tearing while the frame rate holds; if it drops, it doesn't wait for the monitor.")][Settings.vsync]},
		{"name": Loc.t("Frame rate limit"), "val": Loc.t("none") if Settings.max_fps == 0 else "%d FPS" % Settings.max_fps, "step": func(d):
			Settings.max_fps = Settings.FPS_LIMITS[posmod(Settings.FPS_LIMITS.find(Settings.max_fps) + d, Settings.FPS_LIMITS.size())]
			Settings.apply_frames(),
			"help": Loc.t("Fights always run at 60 ticks per second; this only limits the image.")},
		{"name": Loc.t("Smooth motion"), "val": _yes(Settings.smooth), "step": func(_d): Settings.set_smooth(not Settings.smooth),
			"help": Loc.t("Interpolate motion between fight ticks, for monitors of 75 Hz and above.")},
		{"name": Loc.t("FPS counter"), "val": _yes(Settings.show_fps), "step": func(_d): Settings.show_fps = not Settings.show_fps,
			"help": Loc.t("FPS in the top left corner of the window.")},
		{"name": Loc.t("Reset to defaults"), "gap": true, "reset": func(): Settings.reset_screen(), "help": Loc.t("Restore the settings of this tab.")}]
	return out

static func _screen_name(i: int) -> String:
	var s := DisplayServer.screen_get_size(i)
	return "%d%s · %d × %d" % [i + 1, Loc.t(" (primary)") if i == DisplayServer.get_primary_screen() else "", s.x, s.y]

func _step_size(d: int) -> void:
	if Settings.win_mode > 0 or not FrameScript.active():
		return
	var hs: Array = FrameScript.current.win_heights()
	if hs.is_empty():
		return
	var i := hs.find(Settings.win_h)
	Settings.win_h = hs[-1] if i < 0 else hs[posmod(i + d, hs.size())]
	Settings.apply_window()

func _step_monitor(d: int) -> void:
	var n := DisplayServer.get_screen_count()
	if n < 2:
		return
	Settings.monitor = posmod(get_window().current_screen + d, n)
	Settings.apply_window(Settings.monitor)

func _input_rows() -> Array:
	var out := [
		{"name": Loc.t("Player"), "val": "1" if player == "p1" else "2", "step": func(_d): player = "p2" if player == "p1" else "p1",
			"help": Loc.t("Player 2 is the second player on this computer, or the dummy when controlled by hand.")},
		{"name": Loc.t("Device"), "val": Loc.t("gamepad") if on_pad else Loc.t("keyboard"), "step": func(_d): on_pad = not on_pad,
			"help": Loc.t("The first gamepad belongs to player 1, the second to player 2. The stick is always directions.")}]
	for a in Settings.ACTIONS:
		out.append({"name": Loc.t(a[1]), "bind": a[0], "gap": a[0] == "left",
			"help": Loc.t("OK to assign, then press ") + (Loc.t("a gamepad button") if on_pad else Loc.t("a key")) + Loc.t(". Esc: cancel.")})
	out.append({"name": Loc.t("Reset to defaults"), "gap": true, "reset": func(): Settings.reset_device(player, on_pad),
		"help": Loc.t("Restore player %s's buttons on this device.") % player.right(1)})
	return out

func _vib_rows() -> Array:
	var r := Rumble.cur
	return [
		{"name": Loc.t("Vibration strength"), "vol": "vib", "help": Loc.t("For any gamepad. 0 is off. Only the gamepad in use vibrates.")},
		{"name": Loc.t("DualSense feedback"), "val": Loc.t("haptic") if Settings.vib_haptic else Loc.t("standard"), "step": func(_d):
			Settings.vib_haptic = not Settings.vib_haptic,
			"help": Loc.t("Haptic feedback differs by hit type. Works over USB; Bluetooth uses standard vibration.")},
		{"name": Loc.t("Gamepad 1"), "gap": true, "info": r.status(0) if r != null else "—", "help": Loc.t("What is connected and which vibration is active now.")},
		{"name": Loc.t("Gamepad 2"), "info": r.status(1) if r != null else "—", "help": Loc.t("What is connected and which vibration is active now.")},
		{"name": Loc.t("Test"), "gap": true, "reset": func(): if r != null: r.demo(), "help": Loc.t("Light hit, heavy hit, shield, super flash and Heat.")}]

func _vol(which: String) -> int:
	return {"master": Settings.master, "music": Settings.music, "sfx": Settings.sfx, "vib": Settings.vib}[which]


func _input(e: InputEvent) -> void:
	if not capturing:
		return
	var val = null
	if e is InputEventKey and e.pressed and not e.echo:
		if e.physical_keycode == KEY_ESCAPE:
			_end_capture()
			get_viewport().set_input_as_handled()
			return
		if not on_pad:
			val = int(e.physical_keycode)
	elif on_pad and e is InputEventJoypadButton and e.pressed:
		val = int(e.button_index)
	elif on_pad and e is InputEventJoypadMotion and e.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT] and e.axis_value > 0.6:
		val = "axis:%d" % e.axis
	if val != null:
		Settings.rebind(player, on_pad, _rows()[row]["bind"], val)
		_end_capture()
		get_viewport().set_input_as_handled()

func _end_capture() -> void:
	capturing = false
	cooldown = 0.25

func _process(dt: float) -> void:
	t += dt
	appear = minf(appear + dt * 6.0, 1.0)
	bar_y = lerpf(bar_y, _cat_y(cat), 1.0 - exp(-dt * 18.0))
	queue_redraw()
	if capturing:
		capture_t -= dt
		if capture_t <= 0.0:
			_end_capture()
		return
	if cooldown > 0.0:
		cooldown -= dt
		nav.poll(dt)
		return
	for c in nav.poll(dt):
		_command(c)

func _command(c: String) -> void:
	var rows := _rows()
	if c == "prev" or c == "next":
		cat = posmod(cat + (-1 if c == "prev" else 1), CAT_BACK)
		row = 0
		in_rows = in_rows and not _rows().is_empty()
		return
	if not in_rows:
		match c:
			"up": cat = posmod(cat - 1, CATS.size())
			"down": cat = posmod(cat + 1, CATS.size())
			"right", "accept":
				if cat == CAT_BACK:
					if c == "accept": _close()
				elif not rows.is_empty():
					in_rows = true
					row = 0
			"cancel": _close()
		return
	var r: Dictionary = rows[row]
	match c:
		"up": row = posmod(row - 1, rows.size())
		"down": row = posmod(row + 1, rows.size())
		"cancel": in_rows = false
		"left", "right":
			var d := -1 if c == "left" else 1
			if r.has("vol"):
				Settings.set_volume(r["vol"], _vol(r["vol"]) + d)
				if r["vol"] == "vib" and Rumble.cur != null: Rumble.cur.demo(true)
			elif r.has("step"):
				_step(r, d)
			elif c == "left":
				in_rows = false
		"accept":
			if r.has("bind"):
				capturing = true
				capture_t = CAPTURE_TIMEOUT
			elif r.has("reset"):
				(r["reset"] as Callable).call()
			elif r.has("step"):
				_step(r, 1)

func _step(r: Dictionary, d: int) -> void:
	(r["step"] as Callable).call(d)
	Settings.save()

func _close() -> void:
	closed.emit()
	queue_free()


func _cat_y(i: int) -> float:
	return 112.0 + i * 30.0 + (14.0 if i == CAT_BACK else 0.0)

func _draw() -> void:
	var a := ease(appear, 0.5)
	draw_rect(Rect2(0, 0, W, H), Color(0.93, 0.91, 1.0, 0.86 * a))
	_quad(Vector2(470, 0), Vector2(560, 0), Vector2(420, H), Vector2(330, H), Color(0.62, 0.48, 0.98, 0.10))
	_quad(Vector2(0, 0), Vector2(214, 0), Vector2(160, H), Vector2(0, H), Color(1, 1, 1, 0.7))
	_quad(Vector2(214, 0), Vector2(224, 0), Vector2(170, H), Vector2(160, H), Color(0.72, 0.6, 1.0, 0.5))
	draw_colored_polygon(PackedVector2Array([Vector2(26, 50), Vector2(31, 54), Vector2(26, 58)]), INK)
	draw_string(font_light, Vector2(38, 62), Loc.t("SETTINGS"), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, INK)
	draw_line(Vector2(26, 72), Vector2(190, 72), Color(INK, 0.35), 1.0)
	var y := bar_y
	var ca := VIOLET if not in_rows else Color(VIOLET, 0.3)
	draw_polygon(PackedVector2Array([Vector2(0, y - 13), Vector2(150, y - 13), Vector2(196, y + 11), Vector2(0, y + 11)]),
		PackedColorArray([Color(ca, 0.95), Color(ca, 0.7), Color(ca, 0.0), Color(ca, 0.95)]))
	draw_rect(Rect2(0, y - 13, 4, 24), Color(1, 1, 1, 0.9))
	for i in CATS.size():
		var on := i == cat
		var cc := INK
		if on:
			cc = Color(0.22, 0.14, 0.5) if in_rows else Color.WHITE
		draw_string(font_reg if on else font_light, Vector2(30.0 + (5.0 if on else 0.0), _cat_y(i) + 5), Loc.t(CATS[i][0]),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 14, cc)
	_draw_rows()
	_draw_help()

func _draw_rows() -> void:
	var rows := _rows()
	var x0 := 250.0
	var x1 := 612.0
	var head: String = Loc.t(CATS[cat][0])
	draw_string(font_light, Vector2(x0, 104), head, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(INK, 0.9))
	draw_line(Vector2(x0, 112), Vector2(x1, 112), Color(INK, 0.3), 1.0)
	var y := 134.0
	var rh := 24.0
	for i in rows.size():
		var r: Dictionary = rows[i]
		var on := in_rows and i == row
		if r.get("gap", false):
			y += 8.0
		if on:
			_quad(Vector2(x0 - 10, y - 15), Vector2(x1 + 4, y - 15), Vector2(x1 - 4, y + 7), Vector2(x0 - 18, y + 7), Color(VIOLET, 0.9))
			var gx := x0 + fmod(t * 180.0, 460.0) - 60.0
			_quad(Vector2(gx, y - 15), Vector2(gx + 16, y - 15), Vector2(gx + 8, y + 7), Vector2(gx - 8, y + 7), Color(1, 1, 1, 0.15))
		else:
			draw_line(Vector2(x0 - 10, y + 7), Vector2(x1, y + 7), Color(INK, 0.12), 1.0)
		var col := Color.WHITE if on else INK
		draw_string(font_reg if on else font_light, Vector2(x0, y), r["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)
		if r.has("vol"):
			_draw_slider(Vector2(x0 + 170, y - 9), _vol(r["vol"]), on)
		elif r.has("info"):
			_value(r["info"], x1 - 6, y, on)
		elif r.has("val"):
			_value("‹ %s ›" % r["val"], x1 - 6, y, on, Color(col, 0.4) if r.get("off", false) else Color(0, 0, 0, 0))
		elif r.has("bind"):
			var v := Settings.label(player, on_pad, r["bind"])
			if on and capturing:
				var blink := 0.55 + 0.45 * sin(t * 8.0)
				v = (Loc.t("press a button…") if on_pad else Loc.t("press a key…")) + Loc.t("  (Esc: cancel)")
				_value(v, x1 - 6, y, true, Color(1, 1, 1, blink))
			else:
				_value(v, x1 - 6, y, on)
		y += rh

func _value(s: String, right: float, y: float, on: bool, col := Color(0, 0, 0, 0)) -> void:
	var c := col if col.a > 0.0 else (Color.WHITE if on else Color(0.36, 0.26, 0.62))
	var w := font_reg.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	draw_string(font_reg, Vector2(right - w, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, c)

func _draw_slider(p: Vector2, v: int, on: bool) -> void:
	var n := Settings.VOL_STEPS
	for i in n:
		var x := p.x + i * 14.0
		var filled := i < v
		var c := (Color.WHITE if on else VIOLET) if filled else (Color(1, 1, 1, 0.35) if on else Color(INK, 0.18))
		_quad(Vector2(x + 4, p.y), Vector2(x + 13, p.y), Vector2(x + 9, p.y + 12), Vector2(x, p.y + 12), c)
	var s := "%d%%" % (v * 100 / n) if v > 0 else Loc.t("off")
	var w := font_num.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	draw_string(font_num, Vector2(606 - w, p.y + 11), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE if on else INK)

func _help_text() -> String:
	var rows := _rows()
	if in_rows and row < rows.size() and rows[row].has("help"):
		return rows[row]["help"]
	return Loc.t(CATS[cat][1])

func _draw_help() -> void:
	draw_rect(Rect2(0, H - 34, W, 34), Color(1, 1, 1, 0.8))
	draw_rect(Rect2(0, H - 34, W, 1), Color(0.72, 0.6, 1.0, 0.7))
	draw_string(font_light, Vector2(14, H - 19), _help_text(), HORIZONTAL_ALIGNMENT_LEFT, W - 28, 11, INK)
	var keys := Settings.keys_hint(Loc.t("←→ value   ")) + "   " + Settings.page_hint()
	draw_string(font_light, Vector2(14, H - 6), keys, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(INK, 0.75))

func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([a, b, c, d]), col)
