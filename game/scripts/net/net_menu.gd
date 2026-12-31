class_name NetMenu
extends Control

signal closed

enum {HOST, CODE, ADDR}
const W := 640.0
const H := 480.0
const INK := Color(0.82, 0.80, 0.97)
const VIOLET := Color(0.62, 0.50, 1.0)
const LILAC := Color(0.80, 0.72, 1.0)
const CFG := "user://net.cfg"
const FrameScript := preload("res://scripts/menu/frame.gd")

var mode := HOST
var nav := MenuNav.new()
var sel := 0
var edit := ""
var note := ""
var bad := false
var seats := -1
var addrs: Array = []
var addr_i := 0
var auto := ""
var retry_t := 0.0
var cooldown := 0.15
var t := 0.0
var appear := 0.0
var copied_t := 0.0
var leaving := false
var font_light: Font
var font_reg: Font
var font_num: Font

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	set_deferred("size", Vector2(W, H))
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	font_light = OptionsMenu._font(["Segoe UI Light", "Segoe UI", "Arial"], 300)
	font_reg = OptionsMenu._font(["Segoe UI", "Arial"], 400)
	font_num = OptionsMenu._font(["Bahnschrift", "Segoe UI"], 600)
	if mode == HOST:
		addrs = Net.addresses()
		var net := Net.create(get_tree())
		if seats < 0:
			var cs := ConfigFile.new()
			cs.load(CFG)
			seats = Net._int({"v": cs.get_value("room", "seats", Net.SEATS_MAX)}, "v", Net.SEATS_MAX)
		seats = clampi(seats, 2, Net.SEATS_MAX)
		net.seats = seats
		if not net.host():
			_say(net.error, true)
		elif addrs.is_empty():
			_say(Loc.t("No network found: connect to the internet or turn on your VPN."), true)
	else:
		var cf := ConfigFile.new()
		if mode == ADDR and cf.load(CFG) == OK:
			edit = str(cf.get_value("last", "addr", "")).left(24)
		if auto != "":
			edit = auto
			_enter()

func _say(s: String, is_bad := false) -> void:
	note = s
	bad = is_bad

func code() -> String:
	if Net.cur == null or Net.cur.state != Net.HOSTING or addrs.is_empty():
		return ""
	return Net.make_code(addrs[addr_i]["ip"], Net.cur.port, Net.cur.room_no)

func _rows() -> Array:
	var d := Loc.t("auto (by ping)") if Net.delay_set < 0 else "%d" % Net.delay_set
	var delay := {"name": Loc.t("Input delay"), "val": d, "key": "delay",
		"help": Loc.t("Auto: 1 tick up to ~70 ms. Higher means fewer rollbacks but heavier input. Each player sets their own.")}
	if mode != HOST:
		return [{"name": Loc.t("Join"), "act": "enter", "help": Loc.t("Connect to the room.")}, delay, {"name": Loc.t("Back"), "act": "back", "help": Loc.t("To the online menu.")}]
	var out := [{"name": Loc.t("Copy code"), "act": "copy", "help": Loc.t("Copies the code to the clipboard. It holds the address from the line below.")}]
	if not addrs.is_empty():
		out.append({"name": Loc.t("Address"), "val": "%s · %s" % [addrs[addr_i]["name"], addrs[addr_i]["ip"]], "key": "addr",
			"help": Loc.t("The address guests connect to: Tailscale or VPN, or the local network. The internet needs an open port.")})
	out.append({"name": Loc.t("Room size"), "val": Loc.t("2 (duel)") if seats == 2 else str(seats), "key": "seats",
		"help": Loc.t("More than two: the others watch and wait for their turn to play.") if seats > 2 else Loc.t("The fight starts as soon as an opponent joins.")})
	out.append({"name": Loc.t("Rounds to win"), "val": str(Settings.vs_rounds), "key": "rounds", "help": Loc.t("The room host sets the match rules.")})
	out.append({"name": Loc.t("Round time"), "val": "∞" if Settings.vs_time == 0 else Loc.t("%d s") % Settings.vs_time, "key": "time", "help": Loc.t("The room host sets the match rules.")})
	out.append(delay)
	out.append({"name": Loc.t("Open a router port"), "act": "router", "val": Loc.t(Net.cur.router) if Net.cur != null else "",
		"help": Loc.t("Via UPnP: guests can join from the internet. The port closes when you leave the room.")})
	out.append({"name": Loc.t("Close the room"), "act": "back", "help": Loc.t("To the online menu.")})
	return out

func _change(key: String, d: int) -> void:
	match key:
		"addr": addr_i = posmod(addr_i + d, addrs.size())
		"seats":
			seats = posmod(seats - 2 + d, Net.SEATS_MAX - 1) + 2
			if Net.cur != null and Net.cur.links.is_empty():
				Net.cur.seats = seats
			var cf := ConfigFile.new()
			cf.load(CFG)
			cf.set_value("room", "seats", seats)
			cf.save(CFG)
		"rounds": Settings.vs_rounds = posmod(Settings.vs_rounds - 1 + d, 5) + 1
		"time": Settings.vs_time = Settings.VS_TIMES[posmod(Settings.VS_TIMES.find(Settings.vs_time) + d, Settings.VS_TIMES.size())]
		"delay": Net.delay_set = posmod(Net.delay_set + 1 + d, 7) - 1
	if key in ["rounds", "time"]:
		Settings.save()

func _act(a: String) -> void:
	match a:
		"back": _close()
		"copy":
			if code() != "":
				DisplayServer.clipboard_set(code())
				copied_t = 2.0
		"enter": _enter()
		"router":
			if Net.cur != null:
				Net.cur.open_router()

func joining() -> bool:
	return mode != HOST and Net.cur != null and Net.cur.state == Net.JOINING

func _enter() -> void:
	var a := Net.parse_code(edit) if mode == CODE else Net.parse_addr(edit)
	if a.is_empty():
		a = Net.parse_addr(edit) if mode == CODE else Net.parse_code(edit)
	if a.is_empty():
		_say(Loc.t("The code has a typo: check all 10 characters.") if mode == CODE else Loc.t("That is not an address. Use the form 100.64.0.5 or 100.64.0.5:17420."), true)
		return
	if auto == "" and mode == ADDR:
		var cf := ConfigFile.new()
		cf.load(CFG)
		cf.set_value("last", "addr", edit)
		cf.save(CFG)
	var net := Net.create(get_tree())
	if net.join(a[0], a[1], a[2] if a.size() > 2 else -1):
		_say(Loc.t("Connecting to %s…") % a[0])
	else:
		_say(net.error, true)


func _input(e: InputEvent) -> void:
	if mode == HOST or cooldown > 0.0 or joining() or leaving:
		return
	if e is InputEventKey and e.pressed:
		var used := true
		if e.keycode == KEY_BACKSPACE:
			edit = "" if e.ctrl_pressed else edit.left(-1)
		elif e.ctrl_pressed and e.physical_keycode == KEY_V:
			_paste(DisplayServer.clipboard_get())
		elif e.ctrl_pressed:
			used = false
		elif mode == CODE and e.physical_keycode >= KEY_A and e.physical_keycode <= KEY_Z:
			_type(char(e.physical_keycode))
		elif e.unicode >= 32:
			_type(char(e.unicode))
		else:
			used = false
		if used:
			get_viewport().set_input_as_handled()
	elif e is InputEventJoypadButton and e.pressed and sel == 0:
		match e.button_index:
			JOY_BUTTON_DPAD_LEFT: edit = edit.left(-1)
			JOY_BUTTON_DPAD_RIGHT: _type(_letters()[0])
			JOY_BUTTON_LEFT_SHOULDER: _spin(-1)
			JOY_BUTTON_RIGHT_SHOULDER: _spin(1)

func _letters() -> String:
	return Net.ALPHABET if mode == CODE else "0123456789.:"

func _paste(s: String) -> void:
	s = s.strip_edges().left(64)
	if mode == CODE and not Net.parse_code(s).is_empty() or mode == ADDR and not Net.parse_addr(s).is_empty():
		edit = ""
	for c in s:
		_type(c)

func _type(c: String) -> void:
	note = ""
	if mode == CODE:
		var raw := Net.clean_code(edit + c)
		edit = raw.left(5) + ("-" + raw.substr(5) if raw.length() > 5 else "")
	elif "0123456789.:".contains(c) and edit.length() < 21:
		edit += c

func _spin(d: int) -> void:
	var ls := _letters()
	if edit == "":
		_type(ls[0])
		return
	var last := edit.right(1)
	edit = edit.left(-1)
	_type(ls[posmod(ls.find(last) + d, ls.length())])

func command(c: String) -> void:
	if joining():
		if c == "cancel":
			Net.cur.drop()
			_say(Loc.t("Canceled."))
		return
	var rows := _rows()
	sel = clampi(sel, 0, rows.size() - 1)
	var r: Dictionary = rows[sel]
	match c:
		"up": sel = posmod(sel - 1, rows.size())
		"down": sel = posmod(sel + 1, rows.size())
		"left", "right":
			if r.has("key"): _change(r["key"], -1 if c == "left" else 1)
		"accept":
			if r.has("act"): _act(r["act"])
			elif r.has("key"): _change(r["key"], 1)
		"cancel": _close()

func _close() -> void:
	if Net.cur != null:
		Net.cur.drop()
	closed.emit()
	queue_free()

func _process(dt: float) -> void:
	t += dt
	appear = minf(appear + dt * 6.0, 1.0)
	copied_t = maxf(copied_t - dt, 0.0)
	queue_redraw()
	var cmds := nav.poll(dt)
	if leaving:
		return
	var net := Net.cur
	if net != null:
		var p := net.take_scene()
		if p == "" and net.state == Net.LINKED and net.room():
			p = "res://scenes/lobby.tscn"
		if p != "":
			leaving = true
			FrameScript.change_scene(self, p)
			return
		if net.state == Net.CLOSED and net.error != "" and not bad:
			_say(net.error, true)
			retry_t = 1.0
	if mode == HOST and net != null and net.state == Net.HOSTING:
		NetLobby.invite = code()
	if mode == HOST and net != null and net.router_ip != "" and not addrs.any(func(x): return x["ip"] == net.router_ip):
		addrs.append({"ip": net.router_ip, "name": Loc.t("internet"), "rank": 3})
		addr_i = addrs.size() - 1
	if auto != "" and bad:
		retry_t -= dt
		if retry_t <= 0.0:
			_enter()
	if cooldown > 0.0:
		cooldown -= dt
		return
	for c in cmds:
		command(c)


func _draw() -> void:
	var a := ease(appear, 0.5)
	draw_rect(Rect2(0, 0, W, H), Color(0.05, 0.04, 0.13, 0.80 * a))
	_quad(Vector2(0, 0), Vector2(306, 0), Vector2(252, H), Vector2(0, H), Color(0.12, 0.09, 0.27, 0.75 * a))
	_quad(Vector2(306, 0), Vector2(312, 0), Vector2(258, H), Vector2(252, H), Color(0.72, 0.6, 1.0, 0.5 * a))
	draw_colored_polygon(PackedVector2Array([Vector2(26, 38), Vector2(31, 42), Vector2(26, 46)]), INK)
	draw_string(font_light, Vector2(38, 50), [Loc.t("YOUR ROOM"), Loc.t("JOIN BY CODE"), Loc.t("DIRECT CONNECTION")][mode], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, INK)
	draw_line(Vector2(26, 60), Vector2(270, 60), Color(INK, 0.35), 1.0)
	_draw_rows()
	_draw_right()
	_draw_help()

func _draw_rows() -> void:
	var rows := _rows()
	for i in rows.size():
		var y := (104.0 if rows.size() < 8 else 92.0) + i * (42.0 if rows.size() < 8 else 40.0)
		var on := i == sel
		var r: Dictionary = rows[i]
		if on:
			draw_polygon(PackedVector2Array([Vector2(0, y - 18), Vector2(210, y - 18), Vector2(262, y + 19), Vector2(0, y + 19)]),
				PackedColorArray([Color(VIOLET, 0.8), Color(VIOLET, 0.5), Color(VIOLET, 0.0), Color(VIOLET, 0.8)]))
			draw_rect(Rect2(0, y - 18, 4, 37), Color(1, 1, 1, 0.9))
		var v := str(r.get("val", ""))
		draw_string(font_reg if on else font_light, Vector2(30, y + (0.0 if v != "" else 5.0)), r["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE if on else INK)
		if v != "":
			var s := "‹ %s ›" % v if r.has("key") and on else v
			draw_string(font_num, Vector2(30, y + 14), s, HORIZONTAL_ALIGNMENT_LEFT, 232, 10, Color(1, 1, 1, 0.95) if on else Color(LILAC, 0.8))

func _draw_right() -> void:
	var c := Vector2(462, 214)
	var live := joining() or (mode == HOST and code() != "")
	if live:
		for i in 4:
			var k := fmod(t * 0.32 + i * 0.25, 1.0)
			draw_arc(c, 60.0 + 130.0 * k, 0, TAU, 96, Color(LILAC, 0.30 * (1.0 - k) * minf(k * 6.0, 1.0)), 1.4, true)
	draw_string(font_light, Vector2(322, 130), [Loc.t("ROOM CODE"), Loc.t("ROOM CODE"), Loc.t("HOST ADDRESS")][mode], HORIZONTAL_ALIGNMENT_CENTER, 280, 13, Color(LILAC, 0.9))
	var big := code() if mode == HOST else edit
	if mode != HOST and not joining():
		big += "|" if fmod(t, 0.9) < 0.5 else " "
	if big.strip_edges() == "" and mode == HOST:
		big = "—"
	var r := Rect2(322, 184, 280, 60)
	draw_rect(r, Color(0.08, 0.06, 0.20, 0.92))
	draw_rect(r, Color(LILAC, 0.8 if live or mode != HOST else 0.35), false, 1.2)
	var fs := 36
	while fs > 14 and font_num.get_string_size(big, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > r.size.x - 20.0:
		fs -= 1
	draw_string(font_num, Vector2(r.position.x, r.get_center().y + fs * 0.36), big, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, Color.WHITE)
	var s := note
	var col := Color(1.0, 0.62, 0.66) if bad else LILAC
	if mode == HOST and not bad:
		s = Loc.t("Copied") if copied_t > 0.0 else Loc.t("Waiting for players") + ".".repeat(1 + int(t * 2.5) % 3)
	elif s == "":
		s = Loc.t("10 characters, for example %s") % "7K3MA-Q9XPD" if mode == CODE else Loc.t("For example 100.64.0.5, the port is optional")
	draw_multiline_string(font_reg, Vector2(322, 272), s, HORIZONTAL_ALIGNMENT_CENTER, 280, 12, 3, col)
	if mode == HOST and code() != "":
		draw_multiline_string(font_light, Vector2(322, 316), Loc.t("Direct address: %s:%d") % [addrs[addr_i]["ip"], Net.cur.port], HORIZONTAL_ALIGNMENT_CENTER, 280, 11, 2, Color(INK, 0.75))
	draw_multiline_string(font_light, Vector2(322, 372), Loc.t("The connection is direct, with no server. The code contains your address, and people in the room can see each other's."),
		HORIZONTAL_ALIGNMENT_CENTER, 280, 10, 3, Color(INK, 0.6))

func _draw_help() -> void:
	draw_rect(Rect2(0, H - 34, W, 34), Color(0.03, 0.025, 0.08, 0.85))
	draw_rect(Rect2(0, H - 34, W, 1), Color(0.72, 0.6, 1.0, 0.7))
	var rows := _rows()
	var keys := Settings.keys_hint()
	if mode != HOST:
		keys = Loc.t("Ctrl+V: paste   Enter: join   Esc: back      Gamepad: LB / RB character   → add   ← erase")
	draw_string(font_light, Vector2(14, H - 19), rows[clampi(sel, 0, rows.size() - 1)]["help"], HORIZONTAL_ALIGNMENT_LEFT, W - 28, 11, INK)
	draw_string(font_light, Vector2(14, H - 6), keys, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(INK, 0.75))

func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([a, b, c, d]), col)
