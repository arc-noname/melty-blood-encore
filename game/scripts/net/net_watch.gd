class_name NetWatch
extends CanvasLayer

const W := 640.0
const LILAC := Color(0.85, 0.80, 1.0)
const FrameScript := preload("res://scripts/menu/frame.gd")

var view: Control
var nav := MenuNav.new()
var font_reg: Font
var gone := false
var t := 0.0
var idle := 0.0

func _ready() -> void:
	layer = 6
	view = Control.new()
	view.size = Vector2(W, 480)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.draw.connect(_draw_view)
	add_child(view)
	font_reg = OptionsMenu._font(["Segoe UI", "Arial"], 600)
	(get_parent() as Main).menu.leave.connect(_leave)

func _process(dt: float) -> void:
	var net := Net.cur
	if net == null or gone:
		return
	t += dt
	var m: Main = get_parent()
	var p := net.take_scene()
	if p != "":
		gone = true
		FrameScript.change_scene(m, p)
		return
	var cmds := nav.poll(dt)
	if net.state == Net.CLOSED or net.watch_bad:
		idle += dt
		if idle > 0.6 and (cmds.has("accept") or cmds.has("cancel")):
			_leave(false)
			return
	elif not m.menu.is_open() and not m.menu.just_closed() and (net.read_unfocused or DisplayServer.window_is_focused()) \
			and (Input.is_action_just_pressed("pause") or Input.is_action_just_pressed("menu")):
		m.menu.open()
	view.queue_redraw()

func _leave(quit: bool) -> void:
	if gone:
		return
	gone = true
	var m: Main = get_parent()
	if quit or Net.cur.state == Net.CLOSED:
		Net.back_online = true
		Net.cur.drop()
		m.to_main_menu()
	else:
		FrameScript.change_scene(m, "res://scenes/lobby.tscn")

func _text(p: Vector2, s: String, fs: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	view.draw_string_outline(font_reg, p, s, align, w, fs, 3, Color(0.06, 0.05, 0.16, 0.8 * col.a))
	view.draw_string(font_reg, p, s, align, w, fs, col)

func _plate(title: String, body: String) -> void:
	var r := Rect2(140, 196, 360, 84)
	view.draw_rect(Rect2(0, 0, W, 480), Color(0.03, 0.02, 0.08, 0.45))
	view.draw_rect(r, Color(0.05, 0.04, 0.14, 0.94))
	view.draw_rect(r, Color(LILAC, 0.5), false, 1.0)
	_text(r.position + Vector2(18, 26), title, 15, Color.WHITE)
	view.draw_multiline_string(font_reg, r.position + Vector2(18, 45), body, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 36, 10, 2, LILAC)

func _draw_view() -> void:
	var net := Net.cur
	if net == null or gone:
		return
	var m: Main = get_parent()
	if net.state == Net.CLOSED:
		_plate(Loc.t("CONNECTION LOST"), net.error)
		return
	if net.watch_bad:
		_plate(Loc.t("STREAM STOPPED"), Loc.t("Playback no longer matches the fight: data or mods differ. Enter: back to the room."))
		return
	if m.versus.state < Versus.MATCH_END or m.versus.state == Versus.OPENING:
		_text(Vector2(5, 88), net.nick_of(0), 10, Color.WHITE)
		_text(Vector2(W - 205, 88), net.nick_of(1), 10, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 200)
	_text(Vector2(0, 473.5), Loc.t("Spectating   Esc: menu"), 9, Color(1, 1, 1, 0.75), HORIZONTAL_ALIGNMENT_CENTER, W)
	var s := ""
	if net.watch_fast:
		s = Loc.t("Catching up: %d s") % ceili(net.watch_left() / 60.0)
	elif not net.running or net.stalled > 0:
		s = Loc.t("The players paused") if net.watch_pause else (Loc.t("Waiting for players") if net.stalled > 20 or not net.running else "")
	if s != "":
		var w := font_reg.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		view.draw_rect(Rect2((W - w) / 2 - 18, 226, w + 36, 28), Color(0.05, 0.04, 0.14, 0.8))
		view.draw_rect(Rect2((W - w) / 2 - 18, 226, w + 36, 1), Color(LILAC, 0.6))
		_text(Vector2(0, 245), s, 13, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, W)
