extends Control
##

const W := 640.0
const H := 480.0
const CS := preload("res://scripts/menu/char_select.gd")
const FrameScript := preload("res://scripts/menu/frame.gd")
const SOUND := "res://ui_music/found.ogg"
const T_HIT := 0.71
const T_OUT := 4.9
const T_END := 5.6
const ECHO := 0.115
const MOON := Vector2(320, 178)
const MOON_R := 50.0
const WAVE := 430.0
const P_COL := [Color(1.0, 0.50, 0.78), Color(0.45, 0.62, 1.0)]
const LILAC := Color(0.80, 0.72, 1.0)
const ENV := "a3d6ccb9d0d0c5c1bab4aeaaaca9adacafaaa4ada7a6abaaada4a5a6a1aaafa8ae98abb1a3b1b4b1a8b89dccc099c2c695bec6a5c6d392c6da88d0e5c9deebedfffedfebfefadcffffd4e2eccbade5c5aadcc2b3dbc4a5dac3a1dac497e4cfb9e7c6c5dbcb9edfc49eeac38ccfbe89cbbb95d9be96cbbf92d7bfa4cac0b2dab3a6d1b791c5b193d8bc8dd2b88dc6bf8bc0ad85cea783cbb580c9b28ac3c48dc3af80bca470d9ac77e2aa70e3ba6ed9a374cdba6cd7b869d7a470c4a76fbca96db1a966b79d64c7a260b19d62c0a75fbb9d5bca9b57bd9a61b9a85cb39655b8a44bc79d47b78f42c1973cb8983dbb953bb7a533be9f32a39e34a59b359f9626a391269f9622a78f1da28815ba901cbe9916b78b19ad9518aa9816a59916ad8c09a08f08a089009c8800a37100a97900a67c00a26e00a16d00b76e00be6f00c07300be6c00b96900b65e00b56000af5a00aa59009f54009d4c00a05800a25c00a76b00a27200957c00988600999f008f8a008cad0090c70086d0007ed3007fd5008cd90085d6007bce007ac60081b80083ac007fa4008195006da50070a50085a30083a1008294007e77007a90007a8d007f8100737000685400624e00594b005659005c57006448004451005c42004c34004445004c2b00472900332e002638001e1b00141e001624002f2b00203b00212e00152500131500140800000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000"

const SHADER := """
shader_type canvas_item;
uniform sampler2D env : filter_linear, repeat_disable;
uniform float t = 0.0;
uniform float len = 6.0;
uniform float fade = 1.0;
const vec2 ROOM = vec2(640.0, 480.0);
const vec2 SRC = vec2(320.0, 178.0);
const float C = 430.0;
float line(float d, float lambda, float sharp) {
	return pow(0.5 + 0.5 * cos(6.2832 * (d / lambda - t * C / lambda)), sharp);
}
void fragment() {
	vec2 p = UV * ROOM;
	vec3 col = mix(vec3(0.035, 0.022, 0.085), vec3(0.075, 0.045, 0.16), UV.y);
	for (int i = -2; i <= 2; i++) {
		for (int j = -2; j <= 2; j++) {
			vec2 s = vec2(float(i) * ROOM.x + (abs(i) % 2 == 0 ? SRC.x : ROOM.x - SRC.x),
				float(j) * ROOM.y + (abs(j) % 2 == 0 ? SRC.y : ROOM.y - SRC.y));
			float d = distance(p, s);
			float ago = t - d / C;
			if (ago < 0.0 || ago > len) { continue; }
			vec3 e = texture(env, vec2(ago / len, 0.5)).rgb;
			float hops = float(abs(i) + abs(j));
			vec3 g = pow(vec3(0.66, 0.56, 0.36), vec3(hops)) / (1.0 + d / 520.0);
			float front = exp(-ago * 7.0);
			e = e * e * g;
			col += vec3(0.42, 0.26, 0.95) * e.r * line(d, 150.0, 3.0) * 0.50;
			col += vec3(0.80, 0.55, 1.00) * e.g * line(d, 50.0, 7.0) * 0.34;
			col += vec3(1.00, 0.95, 1.00) * e.b * line(d, 25.0, 22.0) * 0.55;
			col += vec3(0.75, 0.65, 1.00) * front * g.g * (hops < 0.5 ? 0.25 : 0.05);
		}
	}
	COLOR = vec4(col * fade, 1.0);
}
"""

var t := 0.0
var done := false
var player: AudioStreamPlayer
var font_title: Font
var font_reg: Font
var font_light: Font
var font_num: Font
var back: ColorRect
var glow: GradientTexture2D
var prof: Array = [{}, {}]
var nav := MenuNav.new()

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if FrameScript.active():
		FrameScript.current.show_banners()
	var wf := SystemFont.new()
	wf.font_names = PackedStringArray(["Georgia", "Times New Roman"])
	wf.font_weight = 700
	wf.font_italic = true
	wf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	font_title = wf
	font_reg = CS._font(["Segoe UI", "Arial"], 600)
	font_light = CS._font(["Segoe UI Light", "Segoe UI", "Arial"], 300)
	font_num = CS._font(["Bahnschrift", "Segoe UI"], 600)
	glow = CS._radial([0.0, 0.35, 0.7, 1.0], [Color.WHITE, Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.14), Color(1, 1, 1, 0)], 128)
	back = ColorRect.new()
	back.size = Vector2(W, H)
	back.show_behind_parent = true
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = SHADER
	var n := ENV.length() / 6
	var img := Image.create_from_data(n, 1, false, Image.FORMAT_RGB8, ENV.hex_decode())
	m.set_shader_parameter("env", ImageTexture.create_from_image(img))
	m.set_shader_parameter("len", n / 30.0)
	back.material = m
	add_child(back)
	var net := Net.cur
	if net != null:
		var mine := {"nick": Profile.nick, "avatar": Profile.avatar, "matches": Profile.stats["online"]["matches"], "wins": Profile.stats["online"]["wins"]}
		prof[net.me()] = mine
		prof[1 - net.me()] = net.peer
	var snd := UiTrack.open(SOUND)
	if snd != null:
		player = AudioStreamPlayer.new()
		player.stream = snd
		player.volume_db = -5.0
		player.bus = &"Music"
		add_child(player)
		player.play()

func _env(s: float, band := 1) -> float:
	var i := int(s * 30.0)
	if s < 0.0 or i * 6 >= ENV.length():
		return 0.0
	return ENV.substr(i * 6 + band * 2, 2).hex_to_int() / 255.0

func _process(dt: float) -> void:
	if done:
		return
	t += dt
	if player != null and player.playing:
		var at := player.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
		if absf(at - t) > 0.05:
			t = lerpf(t, at, 0.3)
	for c in nav.poll(dt):
		if c == "accept" and t > T_HIT + 0.8:
			t = maxf(t, T_OUT)
			if player != null:
				create_tween().tween_property(player, "volume_db", -50.0, 0.6)
				player = null
	if t >= T_END:
		done = true
		FrameScript.change_scene(self, "res://scenes/select.tscn")
	var m: ShaderMaterial = back.material
	m.set_shader_parameter("t", t)
	m.set_shader_parameter("fade", _out())
	queue_redraw()

func _out() -> float:
	return 1.0 - clampf((t - T_OUT) / (T_END - T_OUT), 0.0, 1.0)

static func _eo(x: float) -> float:
	return 1.0 - pow(1.0 - clampf(x, 0.0, 1.0), 3.0)

func _light(c: Vector2, half: Vector2, col: Color) -> void:
	draw_texture_rect(glow, Rect2(c - half, half * 2.0), false, col)

func _draw() -> void:
	var o := _out()
	_draw_moon(o)
	for i in 2:
		_draw_card(i, o)
	_draw_title(o)
	var fl := clampf(1.0 - (t - T_HIT) / 0.35, 0.0, 1.0) if t >= T_HIT else 0.0
	if fl > 0.0:
		draw_rect(Rect2(0, 0, W, H), Color(0.93, 0.88, 1.0, 0.75 * fl * fl))

func _draw_moon(o: float) -> void:
	var low := _env(t, 0)
	var k := _eo(t / T_HIT)
	_light(MOON, Vector2.ONE * (90.0 + 70.0 * low), Color(0.62, 0.48, 1.0, (0.35 + 0.4 * low) * k * o))
	for n in range(5, 0, -1):
		var e := _env(t - n * ECHO, 1)
		draw_arc(MOON, MOON_R + n * 9.0 * (0.6 + 0.4 * e), 0, TAU, 96, Color(0.86, 0.78, 1.0, 0.34 * pow(0.72, n) * e * o), 1.6, true)
	draw_circle(MOON, MOON_R, Color(0.10, 0.07, 0.22, 0.9 * o), true, -1.0, true)
	draw_circle(MOON, MOON_R, Color(0.96, 0.93, 1.0, k * (0.35 + 0.6 * low) * o), true, -1.0, true)
	draw_arc(MOON, MOON_R, 0, TAU, 96, Color(1, 1, 1, 0.9 * k * o), 1.4, true)
	var a := _eo((t - T_HIT) / 0.25)
	if a > 0.0:
		var s := "VS"
		var w := font_title.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
		draw_string_outline(font_title, MOON + Vector2(-w / 2 - 2, 14), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, 8, Color(0.30, 0.18, 0.66, 0.9 * a * o))
		draw_string(font_title, MOON + Vector2(-w / 2 - 2, 14), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color(1, 1, 1, a * o))

func _draw_card(i: int, o: float) -> void:
	var side := -1.0 if i == 0 else 1.0
	var k := _eo((t - 0.25) / (T_HIT - 0.25))
	var a := clampf((t - 0.25) / 0.3, 0.0, 1.0) * o
	if a <= 0.0:
		return
	var c := Vector2(320.0 + side * (186.0 + 260.0 * (1.0 - k)), 178.0)
	var hit := clampf(1.0 - (t - T_HIT) / 0.5, 0.0, 1.0) if t > T_HIT else 0.0
	c.x += sin(t * 70.0) * 3.0 * hit * hit
	var half := Vector2(98, 52)
	var sk := 14.0 * -side
	for n in range(5, 0, -1):
		if t < T_HIT:
			break
		var e := _env(t - n * ECHO, 1)
		var q := _slant(c + Vector2(side * n * 9.0, 0), half + Vector2(n * 2.0, n * 4.0), sk)
		q.append(q[0])
		draw_polyline(q, Color(P_COL[i], 0.42 * pow(0.70, n) * e * o), 1.4, true)
	var q := _slant(c, half, sk)
	draw_colored_polygon(q, Color(0.07, 0.05, 0.17, 0.88 * a))
	draw_polygon(_slant(c + Vector2(-sk, half.y - 2.0), Vector2(half.x, 2.0), sk * 0.04), PackedColorArray([Color(P_COL[i], a), Color(P_COL[i], a), Color(P_COL[i], a), Color(P_COL[i], a)]))
	q.append(q[0])
	draw_polyline(q, Color(1, 1, 1, (0.55 + 0.45 * hit) * a), 1.2, true)
	var p: Dictionary = prof[i]
	var ar := Rect2(c + Vector2(-82 if i == 0 else 18, -41), Vector2(64, 82))
	Profile.draw_avatar(self, ar, str(p.get("avatar", "")), font_reg, a, P_COL[i], str(p.get("nick", "")))
	var tx := ar.end.x + 9.0 if i == 0 else c.x - 88.0
	var tw := 96.0
	var al := HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
	draw_string(font_num, Vector2(tx, c.y - 26), "PLAYER %d" % (i + 1), al, tw, 9, Color(P_COL[i], a))
	var nm := str(p.get("nick", Loc.t("Opponent")))
	var fs := 17
	while fs > 9 and font_reg.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > tw:
		fs -= 1
	draw_string(font_reg, Vector2(tx, c.y - 5), nm, al, tw, fs, Color(1, 1, 1, a))
	draw_string(font_light, Vector2(tx, c.y + 18), Loc.t("matches %d") % int(p.get("matches", 0)), al, tw, 10, Color(LILAC, a))
	draw_string(font_light, Vector2(tx, c.y + 32), Loc.t("wins %s") % Profile.percent(int(p.get("wins", 0)), int(p.get("matches", 0))), al, tw, 10, Color(LILAC, a))

func _slant(c: Vector2, h: Vector2, sk: float) -> PackedVector2Array:
	return PackedVector2Array([c + Vector2(-h.x + sk, -h.y), c + Vector2(h.x + sk, -h.y), c + Vector2(h.x - sk, h.y), c + Vector2(-h.x - sk, h.y)])

func _draw_title(o: float) -> void:
	if t < T_HIT:
		return
	var s := "MATCH FOUND"
	var fs := 46
	var w := font_title.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var at := Vector2(320, 342)
	for n in range(7, 0, -1):
		var ago := t - n * ECHO
		if ago < T_HIT:
			continue
		var e := _env(ago, 0) * 0.5 + _env(ago, 1) * 0.5
		var sc := 1.0 + n * 0.055 + 0.02 * (t - T_HIT)
		draw_set_transform(at + Vector2(0, n * 5.0), 0.0, Vector2(sc, sc))
		draw_string(font_title, Vector2(-w / 2, 14), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.74, 0.62, 1.0, 0.55 * pow(0.76, n) * e * o))
	var pop := 1.0 + 0.35 * (1.0 - _eo((t - T_HIT) / 0.22))
	draw_set_transform(at, 0.0, Vector2(pop, pop))
	var dry := 1.0 - 0.65 * clampf((t - 3.9) / 1.2, 0.0, 1.0)
	draw_string_outline(font_title, Vector2(-w / 2, 14), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 7, Color(0.20, 0.11, 0.48, 0.85 * dry * o))
	draw_string(font_title, Vector2(-w / 2, 14), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, dry * o))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var k := _eo((t - T_HIT - 0.25) / 0.5)
	if k > 0.0:
		var x := 150.0 * k
		draw_line(Vector2(320 - x, 372), Vector2(320 + x, 372), Color(LILAC, 0.7 * k * o), 1.0, true)
		var sub := Loc.t("direct connection") if Net.cur == null or Net.cur.direct() else Loc.t("via the room host")
		if Net.cur != null and Net.cur.rtt > 0.0:
			sub += Loc.t("  ·  %d ms") % roundi(Net.cur.rtt)
		draw_string(font_light, Vector2(120, 392), sub, HORIZONTAL_ALIGNMENT_CENTER, 400, 13, Color(LILAC, k * o))
