class_name NetHud
extends CanvasLayer

const W := 640.0
const H := 480.0
const LILAC := Color(0.85, 0.80, 1.0)
const VIOLET := Color(0.50, 0.38, 0.92)
const VOTES := {"again": "rematch", "select": "character select"}
const FrameScript := preload("res://scripts/menu/frame.gd")

var view: Control
var nav := MenuNav.new()
var font_reg: Font
var font_num: Font
var paused := false
var bot_t := 0.0
var gone := false
var t := 0.0
var shown_roll := 0
var roll_t := 0.0
var dead_t := 0.0

func _ready() -> void:
	layer = 6
	view = Control.new()
	view.size = Vector2(W, H)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	view.draw.connect(_draw_view)
	add_child(view)
	font_reg = OptionsMenu._font(["Segoe UI", "Arial"], 600)
	font_num = OptionsMenu._font(["Bahnschrift", "Segoe UI"], 500)
	var menu: SettingsMenu = (get_parent() as Main).menu
	menu.shut.connect(func(): if Net.cur != null: Net.cur.set_ready(true))
	menu.leave.connect(_leave)

func _pause_step(net: Net, m: Main, dt: float) -> void:
	if not paused:
		paused = true
		bot_t = 1.0
		if m.menu.options == null and not net.pause_ready[net.me()]:
			m.menu.open(0.15 if net.pause_by == net.me() else 0.8)
	bot_t -= dt
	if Net.bot_plays and bot_t < 0.0:
		m.menu.close()
	if not m.menu.is_open():
		nav.poll(dt)
		if not m.menu.just_closed() and _pressed(net) and net.resume_left() < 0.0:
			net.set_ready(false)
			m.menu.open()

func _pressed(net: Net) -> bool:
	return _focused(net) and (Input.is_action_just_pressed("pause") or Input.is_action_just_pressed("menu"))

func _process(dt: float) -> void:
	var net := Net.cur
	if net == null or gone:
		return
	t += dt
	roll_t -= dt
	if net.rolled >= shown_roll or roll_t <= 0.0:
		shown_roll = net.rolled
		roll_t = 0.5
	var m: Main = get_parent()
	var p := net.take_scene()
	if p != "":
		gone = true
		m.keep_picks()
		FrameScript.change_scene(m, p)
		return
	if paused and (not net.paused() or not net.alive()):
		paused = false
		if m.menu.is_open():
			m.menu.close()
	if not net.alive():
		dead_t += dt
		for c in nav.poll(dt):
			if dead_t > 0.6 and (c == "accept" or c == "cancel"):
				_leave(false)
				return
	elif net.to_select:
		gone = true
		net.to_select = false
		m.to_char_select()
		return
	elif net.paused():
		_pause_step(net, m, dt)
	elif net.running and m.versus.state == Versus.RESULT and net.rotating():
		nav.poll(dt)
	elif net.running and m.versus.state == Versus.RESULT and m.versus.t > 20:
		if Net.bot_plays:
			if net.votes[net.me()] == "" and net.votes[1 - net.me()] != "":
				net.vote(net.votes[1 - net.me()])
		elif net.votes[net.me()] == "" and _focused(net) and m.versus.result_nav():
			match m.versus.result_sel:
				0: net.vote("again")
				1: net.vote("select")
				2:
					_leave(false)
					return
	elif _pressed(net):
		nav.poll(dt)
		net.pause()
	view.queue_redraw()

func _focused(net: Net) -> bool:
	return net.read_unfocused or DisplayServer.window_is_focused()

func _leave(quit: bool) -> void:
	if gone:
		return
	gone = true
	var m: Main = get_parent()
	var net := Net.cur
	if net.room() and net.state != Net.CLOSED and not quit:
		if net.lost == "":
			net.quit_match()
		m.keep_picks()
		FrameScript.change_scene(m, "res://scenes/lobby.tscn")
		return
	Net.back_online = true
	net.drop()
	m.to_main_menu()

func _text(p: Vector2, s: String, fs: int, col: Color, f: Font = null, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	f = f if f != null else font_reg
	view.draw_string_outline(f, p, s, align, w, fs, 3, Color(0.06, 0.05, 0.16, 0.8 * col.a))
	view.draw_string(f, p, s, align, w, fs, col)

func _draw_view() -> void:
	var net := Net.cur
	if net == null or gone:
		return
	var m: Main = get_parent()
	if m.versus.state < Versus.MATCH_END or m.versus.state == Versus.OPENING:
		if Settings.net_nicks:
			_text(Vector2(5, 88), net.nick_of(0), 10, Color.WHITE)
			_text(Vector2(W - 205, 88), net.nick_of(1), 10, Color.WHITE, null, HORIZONTAL_ALIGNMENT_RIGHT, 200)
		if net.running:
			_draw_ping(net)
	if not net.alive():
		_panel(Loc.t("CONNECTION LOST") if net.state == Net.CLOSED else Loc.t("MATCH ENDED"), net.why() if net.why() != "" else Loc.t("Match stopped."),
			[Loc.t("Menu") if net.state == Net.CLOSED or not net.room() else Loc.t("To the room")], 0)
	elif not net.running:
		_wait(Loc.t("Loading, waiting for your opponent") if net.peer_loaded.is_empty() else Loc.t("Starting"))
	elif net.paused():
		_draw_pause(net, m)
	elif net.stalled > 15:
		_wait(Loc.t("Waiting for your opponent"))
	if net.alive() and m.versus.state == Versus.RESULT and net.rotating():
		var q := NetLink.next_order(net.order, net.pair, m.versus.match_winner, net.rule)
		_text(Vector2(392, 452), Loc.t("Next: %s vs %s") % [str(net.member(q[0]).get("nick", "")), str(net.member(q[1]).get("nick", ""))], 11, LILAC, null, HORIZONTAL_ALIGNMENT_CENTER, 236)
	elif net.alive() and m.versus.state == Versus.RESULT:
		var a: String = net.votes[net.me()]
		var b: String = net.votes[1 - net.me()]
		var s := ""
		if b != "": s = "%s: %s" % [net.nick_of(1 - net.me()), Loc.t(VOTES.get(b, b))]
		elif a != "": s = Loc.t("Waiting for your opponent's answer") + ".".repeat(1 + int(t * 3.0) % 3)
		if s != "":
			_text(Vector2(392, 360), s, 11, LILAC, null, HORIZONTAL_ALIGNMENT_CENTER, 226)

func _draw_pause(net: Net, m: Main) -> void:
	var left := net.resume_left()
	if left >= 0.0:
		var k := fmod(left, 0.6) / 0.6
		view.draw_string_outline(font_num, Vector2(0, 268), str(mini(ceili(left / 0.6), 3)), HORIZONTAL_ALIGNMENT_CENTER, W, 72, 8, Color(0.10, 0.06, 0.26, 0.8 * k))
		view.draw_string(font_num, Vector2(0, 268), str(mini(ceili(left / 0.6), 3)), HORIZONTAL_ALIGNMENT_CENTER, W, 72, Color(1, 1, 1, 0.35 + 0.65 * k))
		return
	var his_ready: bool = net.pause_ready[1 - net.me()]
	var his := net.nick_of(1 - net.me())
	if m.menu.is_open():
		var s := Loc.t("Paused by %s") % net.nick_of(net.pause_by)
		if his_ready:
			s = Loc.t("%s is ready to continue") % his
		_text(Vector2(372, 122), s, 12, LILAC, null, HORIZONTAL_ALIGNMENT_RIGHT, 254)
	else:
		_wait(Loc.t("Paused. Waiting for %s") % his)

func _draw_ping(net: Net) -> void:
	var ms := net.rtt
	var col := Color(0.55, 0.95, 0.75) if ms <= 65.0 else (Color(1.0, 0.86, 0.45) if ms <= 120.0 else Color(1.0, 0.5, 0.5))
	var s := Loc.t("%d ms   input %d   rollback %d") % [roundi(ms), net.delay(), shown_roll]
	var w := font_num.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
	var x := (W - w) / 2.0 + 5.0
	view.draw_circle(Vector2(x - 8, 470), 2.6, Color(0.06, 0.05, 0.16, 0.8), true, -1.0, true)
	view.draw_circle(Vector2(x - 8, 470), 1.8, col, true, -1.0, true)
	_text(Vector2(x, 473.5), s, 9, Color(1, 1, 1, 0.85), font_num)

func _wait(s: String) -> void:
	var full := s + ".".repeat(1 + int(t * 3.0) % 3)
	var w := font_reg.get_string_size(s + "...", HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	view.draw_rect(Rect2((W - w) / 2 - 18, 226, w + 36, 28), Color(0.05, 0.04, 0.14, 0.8))
	view.draw_rect(Rect2((W - w) / 2 - 18, 226, w + 36, 1), Color(LILAC, 0.6))
	_text(Vector2((W - w) / 2, 245), full, 13, Color.WHITE)

func _panel(title: String, body: String, rows: Array, sel: int) -> void:
	var r := Rect2(150, 170, 340, 78 + rows.size() * 22)
	view.draw_rect(Rect2(0, 0, W, H), Color(0.03, 0.02, 0.08, 0.45))
	view.draw_rect(r, Color(0.05, 0.04, 0.14, 0.94))
	view.draw_rect(r, Color(LILAC, 0.5), false, 1.0)
	_text(r.position + Vector2(18, 26), title, 15, Color.WHITE)
	view.draw_multiline_string(font_reg, r.position + Vector2(18, 45), body, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 36, 10, 2, LILAC)
	for i in rows.size():
		var y := r.position.y + 82 + i * 22
		if i == sel:
			view.draw_polygon(PackedVector2Array([Vector2(r.position.x + 12, y - 14), Vector2(r.end.x - 12, y - 14), Vector2(r.end.x - 12, y + 6), Vector2(r.position.x + 12, y + 6)]),
				PackedColorArray([Color(VIOLET, 0.8), Color(VIOLET, 0.0), Color(VIOLET, 0.0), Color(VIOLET, 0.8)]))
		_text(Vector2(r.position.x + 22, y), rows[i], 13, Color.WHITE if i == sel else Color(0.65, 0.62, 0.80))
