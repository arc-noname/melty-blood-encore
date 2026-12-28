class_name ComboHud
extends Node2D
##    P1 x 0, P2 x 384, y 172.

const MSG := [
	Rect2(208, 160, 88, 24),    # 0 EX-Guard
	Rect2(88, 112, 64, 24),     # 1 Shield
	Rect2(152, 112, 88, 24),    # 2 EX-Shield
	Rect2(272, 96, 96, 24),
	Rect2(240, 112, 80, 24),    # 4 Critical
	Rect2(320, 112, 64, 24),    # 5 HEAT!
	Rect2(384, 112, 128, 24),   # 6 BLOOD HEAT!
	Rect2(56, 136, 120, 24),    # 7 Circuit Spark!!
	Rect2(208, 160, 176, 24),
	Rect2(280, 136, 120, 24),   # 9 Circuit Break!
	Rect2(296, 160, 104, 24),   # 10 Rev. Beat!
	Rect2(104, 160, 104, 24),   # 11 EX-Reduce!
	Rect2(176, 136, 104, 24),   # 12 Guard Break
	Rect2(400, 136, 104, 24),   # 13 Fatal Break!
	Rect2(0, 160, 104, 24),     # 14 Avoid-Edge!
	Rect2(0, 112, 88, 24),      # 15 Low-Alt!
	Rect2(0, 136, 56, 24),      # 16 MAX!
	Rect2(352, 184, 128, 24),   # 17 Initiative HEAT
]
const TEXT := ["EX-Guard", "Shield", "EX-Shield", "", "Critical", "HEAT!", "BLOOD HEAT!", "Circuit Spark!!",
	"", "Circuit Break!", "Rev. Beat!", "EX-Reduce!", "Guard Break", "Fatal Break!", "Avoid-Edge!", "Low-Alt!",
	"MAX!", "Initiative HEAT"]
const TINT := {5: Color(0.33, 0.55, 1.0), 17: Color(0.33, 0.55, 1.0), 6: Color(0.93, 0.12, 0.28),
	13: Color(0.82, 0.22, 0.95)}
const INK := Color(0.06, 0.07, 0.14)
const LINE_W := 276.0
const PANEL_W := 276
const PANEL_Y := 108
const MSG_SLOTS := 6

var main: Main
var font_serif: Font
var font_sans: Font
var font_counter: Font
var combos := [[], []]
var recording := [null, null]
var msgs := [[], []]
var counter_t := [0, 0]

func _init() -> void:
	clear()

func _ready() -> void:
	font_serif = Hud._font(["Garamond", "Times New Roman"], 400, false)
	font_sans = Hud._font(["Bahnschrift", "Arial"], 700, false)
	font_counter = Hud._font(["Bahnschrift", "Segoe UI"], 400, false)

func clear() -> void:
	combos = [[], []]
	recording = [null, null]
	counter_t = [0, 0]
	msgs = [[], []]
	for s in 2:
		for k in MSG_SLOTS:
			msgs[s].append({"id": 0, "state": 0, "t": 0, "x": 0, "cnt": 0, "a": 0})

func push(side: int, id: int) -> void:
	var q: Array = msgs[side]
	var top: Dictionary = q[0]
	for k in range(MSG_SLOTS - 1, 0, -1):
		q[k] = q[k - 1].duplicate()
		q[k]["cnt"] = 8
	q[0] = {"id": id, "state": 1, "t": top["t"], "x": top["x"], "cnt": top["cnt"], "a": top["a"]}

func tick(fighters: Array) -> void:
	for s in 2:
		var f: Fighter = fighters[s]
		for id in f.hud_msgs:
			if int(id) == Fighter.HUD_COUNTER:
				counter_t[s] = 60
			else:
				push(s, int(id))
		f.hud_msgs.clear()
		_record(s, f.opponent)
		_tick_combos(s)
		_tick_msgs(s)
		if counter_t[s] > 0:
			counter_t[s] -= 1
	queue_redraw()

func _record(s: int, v: Fighter) -> void:
	if v == null:
		return
	var h := v.hud_hits
	var c = recording[s]
	if c != null and int(c["serial"]) != v.combo_serial:
		c["ended"] = true
		if int(c["state"]) == 0:
			combos[s].erase(c)
		recording[s] = null
		c = null
	if h <= 0 and v.hud_damage <= 0:
		return
	if c == null:
		c = {"_u": v.combo_serial * 4 + 2 + s, "serial": v.combo_serial, "hits": 0, "dmg": 0, "hit_hl": 0, "dmg_hl": 0, "invalid": false, "ended": false,
			"state": 0, "t": 0, "x": 0, "y": PANEL_Y, "a": 0}
		combos[s].append(c)
		recording[s] = c
	if h != int(c["hits"]):
		c["hits"] = h
		c["hit_hl"] = 0
	if v.hud_damage != int(c["dmg"]):
		c["dmg"] = v.hud_damage
		c["dmg_hl"] = 0
	c["invalid"] = c["invalid"] or v.combo_invalid

func _tick_combos(s: int) -> void:
	var start := -PANEL_W if s == 0 else 640
	var dir := 1 if s == 0 else -1
	var shown := false
	for c in combos[s].duplicate():
		c["hit_hl"] += 1
		c["dmg_hl"] += 1
		c["t"] += 1
		var t: int = c["t"]
		match int(c["state"]):
			0:
				if not shown and int(c["hits"]) > 1:
					c["x"] = start; c["y"] = PANEL_Y; c["a"] = 255
					c["state"] = 10; c["t"] = 0
			10:
				c["x"] = start + dir * PANEL_W * t / 12
				if t >= 12:
					c["x"] = start + dir * PANEL_W
					c["state"] = 100; c["t"] = 0
			100:
				if c["ended"]:
					c["state"] = 0x6e; c["t"] = 0
			0x6e:
				if t > 30:
					c["state"] = 0xff; c["t"] = 0
			0xff:
				c["a"] -= 16
				c["y"] += t / 4
				if int(c["a"]) < 1:
					combos[s].erase(c)
					continue
		if int(c["state"]) != 0xff:
			shown = true

func _tick_msgs(s: int) -> void:
	var base := -160 if s == 0 else 640
	var dir := 1 if s == 0 else -1
	for m in msgs[s]:
		m["t"] += 1
		if m["cnt"] > 0:
			m["cnt"] -= 1
		match int(m["state"]):
			0:
				m["cnt"] = 0
			1:
				m["x"] = base; m["a"] = 255
				m["state"] = 2; m["t"] = 0
			2:
				m["x"] = base + dir * (int(m["t"]) * 160 / 8)
				if m["t"] > 7:
					m["state"] = 10; m["t"] = 0
			10:
				if m["t"] > 59:
					m["state"] = 0x32; m["t"] = 0
			0x32:
				m["a"] -= 16
				if m["a"] < 1:
					m["a"] = 0
					m["state"] = 0

func _text(font: Font, pos: Vector2, s: String, size: int, fill: Color, outline: Color, ow: int, a: float,
		right := false) -> void:
	var k := clampf(a / 255.0, 0.0, 1.0)
	if k <= 0.0:
		return
	if right:
		pos.x -= font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if ow > 0:
		draw_string_outline(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, ow, Color(outline, outline.a * k))
	draw_string(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(fill, fill.a * k))

func _line(x: float, y: float, a: float) -> void:
	var k := clampf(a / 255.0, 0.0, 1.0)
	var c0 := Color(1, 1, 1, 0.85 * k)
	var c1 := Color(1, 1, 1, 0.0)
	draw_polygon(PackedVector2Array([Vector2(x, y + 3), Vector2(x + LINE_W, y + 3), Vector2(x + LINE_W, y + 4.5), Vector2(x, y + 4.5)]),
		PackedColorArray([c0, c1, c1, c0]))
	var s0 := Color(INK, 0.5 * k)
	var s1 := Color(INK, 0.0)
	draw_polygon(PackedVector2Array([Vector2(x, y + 4.5), Vector2(x + LINE_W, y + 4.5), Vector2(x + LINE_W, y + 5.5), Vector2(x, y + 5.5)]),
		PackedColorArray([s0, s1, s1, s0]))

func _counter(x: float, y: float, fr: int, a: float) -> void:
	var k := clampf(a / 255.0, 0.0, 1.0)
	var x0 := x + 38.0 - fr * 4.0
	var x1 := x + 220.0 + fr * 3.75
	var top := y + 12.0
	var bot := y + 42.0
	var sk := 16.0
	var cl := Color(0.16, 0.16, 0.20, 0.55 * k)
	var cr := Color(0.04, 0.04, 0.06, 0.0)
	draw_polygon(PackedVector2Array([Vector2(x0 + sk, top), Vector2(x1, top), Vector2(x1 - sk, bot), Vector2(x0, bot)]),
		PackedColorArray([cl, cr, cr, cl]))
	_text(font_counter, Vector2(x + 68, y + 34), "✦", 15, Color.WHITE, Color(INK, 0.6), 3, a)
	_text(font_counter, Vector2(x + 86, y + 34), "COUNTER", 19, Color.WHITE, Color(INK, 0.6), 3, a)

func _draw() -> void:
	if font_sans == null:
		return
	for s in 2:
		if counter_t[s] > 0:
			var t: int = counter_t[s]
			var fr := mini((60 - t) / 2, 8)
			_counter(0 if s == 0 else 384, 172, fr, 255 if t >= 16 else t * 255 / 16)
		for c in combos[s]:
			if int(c["state"]) != 0:
				_draw_combo(c)
		for k in MSG_SLOTS:
			var m: Dictionary = msgs[s][k]
			if int(m["state"]) == 0:
				continue
			var id := clampi(int(m["id"]), 0, MSG.size() - 1)
			var r: Rect2 = MSG[id]
			var y := 392 - 24 * k + 3 * int(m["cnt"])
			var a: float = m["a"]
			if k == MSG_SLOTS - 1:
				a = a * int(m["cnt"]) / 8.0
			var x: int = m["x"]
			var fill: Color = TINT.get(id, Color.WHITE)
			var ol: Color = Color.WHITE if TINT.has(id) else INK
			if s == 0:
				_text(font_sans, Vector2(x + 0x90 - 4, y + 18), TEXT[id], 15, fill, ol, 4, a, true)
			else:
				_text(font_sans, Vector2(x + 0x10 + 4, y + 18), TEXT[id], 15, fill, ol, 4, a)
			_line(x, y + 16, a)

func _draw_combo(c: Dictionary) -> void:
	var x: float = c["x"]
	var y: float = c["y"]
	var a: float = c["a"]
	var hl := int(c["hit_hl"]) < 6
	_text(font_serif, Vector2(x + 30 + 75 - 3, y + 49), str(mini(int(c["hits"]), 999)), 58,
		Color(1, 1, 0.92) if hl else Color.WHITE, Color(INK, 0.75), 6, a, true)
	_text(font_serif, Vector2(x + 114, y + 41), "HIT", 25, Color(0.92, 0.92, 0.95), Color(INK, 0.7), 4, a)
	if c["invalid"]:
		_text(font_sans, Vector2(x + 168, y + 33), "Invalid!", 13, Color(0.95, 0.15, 0.3), Color.WHITE, 3, a)
	var dl := int(c["dmg_hl"]) < 6
	_text(font_sans, Vector2(x + 113 + 60 - 1, y + 63), str(mini(int(c["dmg"]), 30000)), 18,
		Color(1, 1, 0.85) if dl else Color.WHITE, INK, 4, a, true)
	_text(font_sans, Vector2(x + 176, y + 62), "DAMAGE", 12, Color.WHITE, INK, 3, a)
	_line(x, y + 40, a)
