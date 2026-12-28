class_name VersusSetup
extends Control

signal closed
signal start

const W := 640.0
const H := 480.0
const INK := Color(0.30, 0.28, 0.46)
const VIOLET := Color(0.50, 0.38, 0.92)
const LEVEL_NAMES := ["easy", "medium", "hard"]

var nav := MenuNav.new()
var sel := 0
var t := 0.0
var cooldown := 0.15
var font_light: Font
var font_reg: Font

func _ready() -> void:
	Settings.ensure()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size = Vector2(W, H)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	font_light = OptionsMenu._font(["Segoe UI Light", "Segoe UI", "Arial"], 300)
	font_reg = OptionsMenu._font(["Segoe UI", "Arial"], 400)

func _rows() -> Array:
	var out := [
		{"name": Loc.t("Opponent"), "help": Loc.t("A second player (P2 keyboard / second gamepad) or the CPU."),
			"val": Loc.t("CPU|name") if Settings.vs_cpu else Loc.t("player 2"), "key": "cpu"},
	]
	if Settings.vs_cpu:
		out.append({"name": Loc.t("Difficulty"), "help": Loc.t("How quickly the CPU reacts, blocks and attacks."),
			"val": Loc.t(LEVEL_NAMES[Settings.vs_level]), "key": "level"})
	out.append({"name": Loc.t("Rounds to win"), "help": Loc.t("How many rounds win the match."),
		"val": str(Settings.vs_rounds), "key": "rounds"})
	out.append({"name": Loc.t("Round time"), "help": Loc.t("Seconds per round; when time runs out, whoever has more health wins."),
		"val": "∞" if Settings.vs_time == 0 else Loc.t("%d s") % Settings.vs_time, "key": "time"})
	out.append({"name": Loc.t("To character select"), "help": Loc.t("Pick the fighters and the stage."), "act": "start"})
	out.append({"name": Loc.t("Back"), "help": Loc.t("To the main menu."), "act": "back"})
	return out

func _change(key: String, d: int) -> void:
	match key:
		"cpu": Settings.vs_cpu = not Settings.vs_cpu
		"level": Settings.vs_level = posmod(Settings.vs_level + d, 3)
		"rounds": Settings.vs_rounds = posmod(Settings.vs_rounds - 1 + d, 5) + 1
		"time":
			var i := Settings.VS_TIMES.find(Settings.vs_time)
			Settings.vs_time = Settings.VS_TIMES[posmod(i + d, Settings.VS_TIMES.size())]
	Settings.save()

func _process(dt: float) -> void:
	t += dt
	queue_redraw()
	var cmds := nav.poll(dt)
	if cooldown > 0.0:
		cooldown -= dt
		return
	var rows := _rows()
	sel = clampi(sel, 0, rows.size() - 1)
	for c in cmds:
		var r: Dictionary = rows[sel]
		match c:
			"up": sel = posmod(sel - 1, rows.size())
			"down": sel = posmod(sel + 1, rows.size())
			"cancel": _close(); return
			"left", "right", "accept":
				if r.has("key"):
					_change(r["key"], -1 if c == "left" else 1)
				elif c == "accept":
					if r["act"] == "start":
						start.emit()
					else:
						_close()
					return

func _close() -> void:
	closed.emit()
	queue_free()

func _draw() -> void:
	draw_rect(Rect2(0, 0, W, H), Color(0.93, 0.91, 1.0, 0.86))
	_quad(Vector2(0, 0), Vector2(330, 0), Vector2(276, H), Vector2(0, H), Color(1, 1, 1, 0.72))
	_quad(Vector2(330, 0), Vector2(340, 0), Vector2(286, H), Vector2(276, H), Color(0.72, 0.6, 1.0, 0.5))
	draw_colored_polygon(PackedVector2Array([Vector2(26, 50), Vector2(31, 54), Vector2(26, 58)]), INK)
	draw_string(font_light, Vector2(38, 62), "VERSUS", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, INK)
	draw_string(font_light, Vector2(132, 62), Loc.t("· match setup"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(INK, 0.7))
	draw_line(Vector2(26, 72), Vector2(300, 72), Color(INK, 0.35), 1.0)
	var rows := _rows()
	var y := 120.0
	for i in rows.size():
		var r: Dictionary = rows[i]
		if r.has("act") and (i == 0 or not rows[i - 1].has("act")):
			y += 14.0
		var on := i == sel
		if on:
			_quad(Vector2(0, y - 16), Vector2(300, y - 16), Vector2(316, y + 7), Vector2(0, y + 7), Color(VIOLET, 0.92))
			draw_rect(Rect2(0, y - 16, 4, 23), Color(1, 1, 1, 0.9))
		draw_string(font_reg if on else font_light, Vector2(34 + (4 if on else 0), y), r["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
			Color.WHITE if on else INK)
		if r.has("val"):
			var v := "‹ %s ›" % r["val"]
			var vw := font_reg.get_string_size(v, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
			draw_string(font_reg, Vector2(290 - vw, y), v, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE if on else Color(0.36, 0.26, 0.62))
		y += 28.0
	draw_rect(Rect2(0, H - 34, W, 34), Color(1, 1, 1, 0.8))
	draw_rect(Rect2(0, H - 34, W, 1), Color(0.72, 0.6, 1.0, 0.7))
	draw_string(font_light, Vector2(14, H - 19), rows[clampi(sel, 0, rows.size() - 1)]["help"], HORIZONTAL_ALIGNMENT_LEFT, W - 28, 11, INK)
	draw_string(font_light, Vector2(14, H - 6), Settings.keys_hint(Loc.t("←→ value   ")), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(INK, 0.75))

func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([a, b, c, d]), col)
