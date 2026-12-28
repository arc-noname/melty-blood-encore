class_name NetLobby
extends Control

const W := 640.0
const H := 480.0
const INK := Color(0.82, 0.80, 0.97)
const VIOLET := Color(0.62, 0.50, 1.0)
const LILAC := Color(0.80, 0.72, 1.0)
const P_COL := [Color(1.0, 0.50, 0.78), Color(0.45, 0.62, 1.0)]
const FrameScript := preload("res://scripts/menu/frame.gd")
const MainMenu := preload("res://scripts/menu/main_menu.gd")
const Night := preload("res://scripts/menu/vs_sky.gd")
const ROW_H := 31.0

static var invite := ""

var net: Net
var nav := MenuNav.new()
var sel := 0
var t := 0.0
var cooldown := 0.3
var copied_t := 0.0
var leaving := false
var note := ""
var options: OptionsMenu
var sky: Night
var player: AudioStreamPlayer
var font_light: Font
var font_reg: Font
var font_num: Font

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	font_light = OptionsMenu._font(["Segoe UI Light", "Segoe UI", "Arial"], 300)
	font_reg = OptionsMenu._font(["Segoe UI", "Arial"], 400)
	font_num = OptionsMenu._font(["Bahnschrift", "Segoe UI"], 600)
	sky = Night.new()
	sky.put("p1", P_COL[0]); sky.put("p2", P_COL[1])
	sky.put("mc", Vector2(560, 92)); sky.put("rad", 54.0); sky.put("dim", 0.25)
	add_child(sky)
	if FrameScript.active():
		FrameScript.current.show_banners()
	net = Net.cur
	if net != null:
		net.enter_lobby()
	var o := UiTrack.open(MainMenu.MUSIC_ONLINE, MainMenu.MUSIC_ONLINE_LOOP)
	if o != null:
		player = AudioStreamPlayer.new()
		player.stream = o
		player.bus = &"Music"
		player.volume_db = -8.0
		add_child(player)
		player.play()

func _nick(id: int) -> String:
	return str(net.member(id).get("nick", "—"))

func _rows() -> Array:
	var out := []
	var playing: bool = net.order.has(net.my_id)
	if net.is_host:
		if net.phase == Net.PH_LOBBY:
			if net.auto and net.order.size() > 1:
				out.append({"name": Loc.t("Hold on"), "act": "hold", "help": Loc.t("Stop the countdown to the next fight.")})
			else:
				out.append({"name": Loc.t("Start the fight"), "act": "start", "off": net.order.size() < 2,
					"help": Loc.t("The first two in the queue play. After that fights start by themselves.") if net.order.size() > 1 else Loc.t("At least two players are needed.")})
	if net.can_watch():
		out.append({"name": Loc.t("Watch the fight"), "act": "watch", "help": Loc.t("The fight plays from the start and quickly catches up with the players.")})
	out.append({"name": Loc.t("Role"), "val": Loc.t("playing") if playing else Loc.t("only watching"), "key": "play",
		"help": Loc.t("Playing: a place in the queue. Only watching: no fights.")})
	if net.is_host:
		out.append({"name": Loc.t("Queue"), "val": Loc.t(NetLink.RULES[net.rule]), "key": "rule",
			"help": [Loc.t("The loser goes to the end of the queue."), Loc.t("Both players go to the end of the queue after a match."), Loc.t("The same two keep playing, the others watch.")][net.rule]})
		out.append({"name": Loc.t("Rounds to win"), "val": str(Settings.vs_rounds), "key": "rounds", "help": Loc.t("The room host sets the match rules.")})
		out.append({"name": Loc.t("Round time"), "val": "∞" if Settings.vs_time == 0 else Loc.t("%d s") % Settings.vs_time, "key": "time", "help": Loc.t("The room host sets the match rules.")})
		if invite != "":
			out.append({"name": Loc.t("Copy code"), "act": "copy", "val": invite, "help": Loc.t("The code for new members. People can join even during a fight.")})
	out.append({"name": Loc.t("Input delay"), "val": Loc.t("auto (by ping)") if Net.delay_set < 0 else str(Net.delay_set), "key": "delay",
		"help": Loc.t("Auto: 1 tick up to ~70 ms. Higher means fewer rollbacks but heavier input. Each player sets their own.")})
	out.append({"name": Loc.t("Settings…"), "act": "options", "help": Loc.t("Language, display, sound, controls and vibration.")})
	out.append({"name": Loc.t("Close the room") if net.is_host else Loc.t("Leave the room"), "act": "back", "help": Loc.t("To the online menu.")})
	return out

func _change(key: String, d: int) -> void:
	match key:
		"play": net.set_play(net.my_id, not net.order.has(net.my_id))
		"rule": net.set_rule(net.rule + d)
		"rounds": Settings.vs_rounds = posmod(Settings.vs_rounds - 1 + d, 5) + 1
		"time": Settings.vs_time = Settings.VS_TIMES[posmod(Settings.VS_TIMES.find(Settings.vs_time) + d, Settings.VS_TIMES.size())]
		"delay": Net.delay_set = posmod(Net.delay_set + 1 + d, 7) - 1
	if key in ["rounds", "time"]:
		Settings.save()

func _act(a: String) -> void:
	match a:
		"start": net.start_queue()
		"hold": net.start_queue(false)
		"copy":
			DisplayServer.clipboard_set(invite)
			copied_t = 2.0
		"watch":
			var p := net.watch()
			if p == "":
				note = net.watch_why()
			else:
				_go(p)
		"options":
			options = OptionsMenu.new()
			options.closed.connect(func(): options = null; cooldown = 0.15)
			add_child(options)
		"back":
			Net.back_online = true
			net.drop()
			_go("res://scenes/menu.tscn")

func _go(p: String) -> void:
	leaving = true
	FrameScript.change_scene(self, p)

func command(c: String) -> void:
	if net.state == Net.CLOSED:
		if c == "accept" or c == "cancel":
			_act("back")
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
			if r.has("act") and not r.get("off", false): _act(r["act"])
			elif r.has("key"): _change(r["key"], 1)
		"cancel": sel = rows.size() - 1

func _process(dt: float) -> void:
	if net == null or leaving:
		return
	t += dt
	copied_t = maxf(copied_t - dt, 0.0)
	sky.put("t", 3.0 + t)
	queue_redraw()
	net.to_lobby = false
	var p := net.take_scene()
	if p != "":
		_go(p)
		return
	var cmds := nav.poll(dt)
	if options != null:
		return
	if cooldown > 0.0:
		cooldown -= dt
		return
	for c in cmds:
		command(c)
		if leaving:
			return
	sel = clampi(sel, 0, _rows().size() - 1)


func _draw() -> void:
	if net == null:
		return
	draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(306, 0), Vector2(252, H), Vector2(0, H)]), Color(0.12, 0.09, 0.27, 0.72))
	draw_colored_polygon(PackedVector2Array([Vector2(306, 0), Vector2(312, 0), Vector2(258, H), Vector2(252, H)]), Color(0.72, 0.6, 1.0, 0.5))
	draw_colored_polygon(PackedVector2Array([Vector2(26, 38), Vector2(31, 42), Vector2(26, 46)]), INK)
	draw_string(font_light, Vector2(38, 50), Loc.t("ROOM"), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, INK)
	draw_line(Vector2(26, 60), Vector2(270, 60), Color(INK, 0.35), 1.0)
	if net.state == Net.CLOSED:
		draw_string(font_reg, Vector2(328, 210), Loc.t("CONNECTION LOST"), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
		draw_multiline_string(font_reg, Vector2(328, 234), net.error, HORIZONTAL_ALIGNMENT_LEFT, 280, 12, 4, LILAC)
		draw_string(font_light, Vector2(328, 310), Loc.t("Enter: online menu"), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, INK)
		return
	_draw_rows()
	_draw_members()
	_draw_help()

func _draw_rows() -> void:
	var rows := _rows()
	for i in rows.size():
		var r: Dictionary = rows[i]
		var y := 90.0 + i * ROW_H
		var on := i == sel
		var a := 0.4 if r.get("off", false) else 1.0
		if on:
			draw_polygon(PackedVector2Array([Vector2(0, y - 15), Vector2(236, y - 15), Vector2(274, y + 13), Vector2(0, y + 13)]),
				PackedColorArray([Color(VIOLET, 0.8), Color(VIOLET, 0.5), Color(VIOLET, 0.0), Color(VIOLET, 0.8)]))
			draw_rect(Rect2(0, y - 15, 4, 28), Color(1, 1, 1, 0.9))
		var v := str(r.get("val", ""))
		draw_string(font_reg if on else font_light, Vector2(30, y - (1.0 if v != "" else -4.0)), r["name"], HORIZONTAL_ALIGNMENT_LEFT, 230, 13, Color(Color.WHITE if on else INK, a))
		if v != "":
			draw_string(font_num, Vector2(30, y + 10), "‹ %s ›" % v if r.has("key") and on else v, HORIZONTAL_ALIGNMENT_LEFT, 230, 9, Color(1, 1, 1, 0.95) if on else Color(LILAC, 0.8))

func _draw_members() -> void:
	var x := 326.0
	draw_string(font_light, Vector2(x, 50), Loc.t("%d of %d") % [net.roster.size(), net.seats], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, LILAC)
	var ids: Array = net.order.duplicate()
	for m: Dictionary in net.roster:
		if not ids.has(m["id"]):
			ids.append(m["id"])
	var y := 72.0
	for id: int in ids:
		var m: Dictionary = net.member(id)
		if m.is_empty():
			continue
		var place: int = net.order.find(id)
		var two := net.pair.find(id) if net.phase != Net.PH_LOBBY else (place if place < 2 else -1)
		var r := Rect2(x, y, 290, 34)
		draw_rect(r, Color(0.08, 0.06, 0.20, 0.86 if place >= 0 else 0.55))
		draw_rect(Rect2(x, y, 3, 34), P_COL[two] if two >= 0 else Color(LILAC, 0.5 if place >= 0 else 0.2))
		if id == net.my_id:
			draw_rect(r, Color(LILAC, 0.55), false, 1.0)
		Profile.draw_avatar(self, Rect2(x + 9, y + 4, 21, 27), str(m["avatar"]), font_reg, 1.0, LILAC, str(m["nick"]))
		draw_string(font_reg, Vector2(x + 40, y + 16), str(m["nick"]), HORIZONTAL_ALIGNMENT_LEFT, 150, 13, Color.WHITE)
		var s := Loc.t("spectator")
		if two >= 0:
			s = Loc.t("playing|other") + " · P%d" % (two + 1) if net.phase != Net.PH_LOBBY else Loc.t("next fight")
		elif place >= 0:
			s = Loc.t("in queue: %d") % (place + 1 - (2 if net.phase == Net.PH_LOBBY else 0) if net.phase == Net.PH_LOBBY else _wait_no(id))
		draw_string(font_light, Vector2(x + 40, y + 28), s, HORIZONTAL_ALIGNMENT_LEFT, 150, 10, P_COL[two] if two >= 0 else INK)
		var ms := Loc.t("host") if id == 1 else Loc.t("%d ms") % roundi(float(m["rtt"]))
		draw_string(font_num, Vector2(x + 190, y + 16), ms, HORIZONTAL_ALIGNMENT_RIGHT, 92, 10, Color(LILAC, 0.9))
		draw_string(font_num, Vector2(x + 190, y + 28), Loc.t("%d wins of %d") % [m["wins"], m["matches"]], HORIZONTAL_ALIGNMENT_RIGHT, 92, 9, Color(INK, 0.6))
		y += 40.0
	var now := ""
	match net.phase:
		Net.PH_SELECT: now = Loc.t("Choosing fighters: %s vs %s") % [_nick(net.pair[0]), _nick(net.pair[1])]
		Net.PH_FIGHT: now = Loc.t("Now fighting: %s vs %s") % [_nick(net.pair[0]), _nick(net.pair[1])]
		_:
			if net.order.size() < 2:
				now = Loc.t("Waiting for players") + ".".repeat(1 + int(t * 2.5) % 3)
			elif net.count_left >= 0:
				now = Loc.t("Next fight in %d s") % net.count_left
			else:
				now = Loc.t("Everyone is ready to start") if net.is_host else Loc.t("The room host starts the fight")
	if copied_t > 0.0:
		now = Loc.t("Copied")
	if note != "":
		now = note
	draw_multiline_string(font_reg, Vector2(x, 414), now, HORIZONTAL_ALIGNMENT_LEFT, 290, 12, 2, Color.WHITE)

func _wait_no(id: int) -> int:
	return net.order.filter(func(i): return not i in net.pair).find(id) + 1

func _draw_help() -> void:
	draw_rect(Rect2(0, H - 34, W, 34), Color(0.03, 0.025, 0.08, 0.85))
	draw_rect(Rect2(0, H - 34, W, 1), Color(0.72, 0.6, 1.0, 0.7))
	var rows := _rows()
	draw_string(font_light, Vector2(14, H - 19), rows[clampi(sel, 0, rows.size() - 1)]["help"], HORIZONTAL_ALIGNMENT_LEFT, W - 28, 11, INK)
	draw_string(font_light, Vector2(14, H - 6), Settings.keys_hint(Loc.t("←→ value   ")), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(INK, 0.75))
