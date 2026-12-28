extends RefCounted

const Night := preload("res://scripts/menu/vs_sky.gd")
const W := 640.0
const H := 480.0
const BEAT := 0.6                # 100 BPM
const WIPE: Array[float] = [0.05, 1.00]
const LAST := 3.3
const VS_C := Vector2(320, 240)
const VS_R := 190.0

const FIGURE := """
shader_type canvas_item;
""" + Night.NOISE + """
uniform vec2 dir = vec2(1.0, -0.4);
uniform vec3 rim : source_color = vec3(1.0);
uniform float pulse = 0.0;
varying float fade;
varying vec2 px;
void vertex() { px = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy; fade = COLOR.a; }
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float lum = dot(c.rgb, vec3(0.3, 0.6, 0.1));
	vec3 dark = mix(vec3(0.035, 0.022, 0.085), vec3(0.30, 0.22, 0.50), lum * lum * 0.8);
	float e = 0.0;
	for (int i = 1; i <= 5; i++) { e += 1.0 - smoothstep(0.1, 0.6, texture(TEXTURE, UV + dir * TEXTURE_PIXEL_SIZE * float(i) * 1.5).a); }
	e *= smoothstep(0.75, 1.0, c.a * fade) / 5.0;
	float fr = edge(px);
	vec3 lit = dark + mix(rim, vec3(1.0), 0.45) * e * e * (0.95 + 0.55 * pulse);
	COLOR = vec4(mix(c.rgb, lit, smoothstep(0.0, 150.0, fr)), c.a * fade * smoothstep(-5.0, 5.0, fr));
}
"""

var s                            # char_select.gd
var g := 0.0
var end_t := -1.0
var sky: Night
var front: Control
var figs: Array = []
var from_c := Vector2.ZERO
var end_c := Vector2.ZERO
var end_r := 0.0
var sparks: Array = []

func _init(sel) -> void:
	s = sel
	from_c = s.MOON_C
	sky = Night.new()
	sky.show_behind_parent = false
	sky.put("p1", s.P_COL[0]); sky.put("p2", s.P_COL[1])
	sky.put("wipe", 0.0)
	s.add_child(sky)
	front = Control.new()
	front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	front.draw.connect(_draw_front)
	s.add_child(front)
	for i in [1, 0]:
		var f := Control.new()
		f.size = Vector2(W, H)
		f.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m := ShaderMaterial.new()
		m.shader = Shader.new()
		m.shader.code = FIGURE
		m.set_shader_parameter("rim", s.P_COL[i])
		f.material = m
		f.draw.connect(_draw_fig.bind(f, i))
		s.add_child(f)
		figs.append([f, i])
	s.lost_view.move_to_front()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 46:
		sparks.append([Vector2(rng.randf() * W, rng.randf() * H), rng.randf() * TAU, rng.randf_range(0.6, 1.8)])
	place()

static func k(x: float, a: float, b: float) -> float:
	return clampf((x - a) / (b - a), 0.0, 1.0)

func step(dt: float, music_end: float) -> void:
	if end_t < 0.0 and music_end >= 0.0:
		end_c = moon_c(); end_r = moon_r()
	g += dt
	end_t = music_end if end_t < 0.0 else end_t + dt
	place()

func covered() -> bool:
	return g >= WIPE[1]

func beat() -> float:
	return 0.0 if g < WIPE[1] else pow(1.0 - fposmod(g - WIPE[1], BEAT) / BEAT, 3.0)

func last() -> float:
	return 0.0 if end_t < 0.0 else smoothstep(0.0, 1.0, k(end_t, 0.0, LAST))

func moon_c() -> Vector2:
	if end_t >= 0.0:
		return end_c.lerp(VS_C, last())
	return from_c.lerp(VS_C, 0.55 * (1.0 - exp(-maxf(g - 0.3, 0.0) * 0.55)))

func moon_r() -> float:
	if end_t >= 0.0:
		return lerpf(end_r, VS_R, last())
	return s.MOON_R + 26.0 * (1.0 - exp(-maxf(g - 0.3, 0.0) * 0.6))

func place() -> void:
	var c := moon_c()
	var hit := beat() * (1.0 - k(end_t, LAST - 0.8, LAST - 0.2))
	sky.put("mc", c)
	sky.put("rad", moon_r())
	sky.put("t", g + 3.0)
	sky.put("hit", 0.45 * hit)
	var wipe := 780.0 * pow(k(g, WIPE[0], WIPE[1]), 1.7) if not covered() else 5000.0
	sky.put("wipe", wipe)
	Night.carry_t = g + 3.0
	for x in figs:
		var m: ShaderMaterial = x[0].material
		var from := Vector2(110.0 if x[1] == 0 else W - 110.0, 210.0)
		var d := (c - from).normalized()
		var mir: Transform2D = s.figure_mirror(x[1])
		m.set_shader_parameter("dir", Vector2(d.x * signf(mir.x.x), d.y))
		m.set_shader_parameter("mc", c)
		m.set_shader_parameter("wipe", wipe)
		m.set_shader_parameter("pulse", hit)
		x[0].queue_redraw()
	front.queue_redraw()

func fig_off(i: int) -> Vector2:
	var side := -1.0 if i == 0 else 1.0
	return Vector2(side * (6.0 * maxf(g - 0.8, 0.0) + 430.0 * pow(k(end_t, 1.5, LAST - 0.15), 3.0)), 0)

func _draw_fig(ci: Control, i: int) -> void:
	s.figure_on(ci, i, fig_off(i))

func _draw_front() -> void:
	var c := moon_c(); var r := moon_r()
	var a := k(g, 0.35, 0.9) * (1.0 - k(end_t, LAST - 1.0, LAST - 0.2))
	if a > 0.0:
		var ticks := PackedVector2Array()
		for i in 72:
			var d := Vector2.from_angle(TAU * i / 72.0 + s.t * 0.03 + g * 0.10)
			ticks.append(c + d * (r + 12.0))
			ticks.append(c + d * (r + (18.0 if i % 6 == 0 else 14.5)))
		front.draw_multiline(ticks, Color(s.LILAC, 0.55 * a), 1.0, true)
		for i in 2:
			var a0: float = -s.t * 0.08 + PI * i - g * 0.5
			front.draw_arc(c, r + 24.0, a0, a0 + PI * 0.62, 64, Color(s.P_COL[i].lerp(Color.WHITE, 0.3), 0.85 * a), 1.6, true)
	if covered() and end_t < LAST - 0.6:
		var x := fposmod(g - WIPE[1], BEAT * 2.0) / (BEAT * 2.0)
		front.draw_arc(c, r + 24.0 + 260.0 * (1.0 - pow(1.0 - x, 2.0)), 0, TAU, 128, Color(s.LILAC, 0.38 * pow(1.0 - x, 2.0)), 1.0 + 1.5 * (1.0 - x), true)
	for p in sparks:
		var q: Vector2 = p[0] - Vector2(0, g * 26.0 * float(p[2]))
		q.y = fposmod(q.y, H)
		var sr := 1.1 * float(p[2])
		var tw := 0.5 + 0.5 * sin(g * 4.0 + float(p[1]))
		var sa := 0.55 * tw * a
		if sa > 0.01:
			front.draw_colored_polygon(PackedVector2Array([q + Vector2(0, -sr * 2.0), q + Vector2(sr, 0), q + Vector2(0, sr * 2.0), q + Vector2(-sr, 0)]), Color(s.LILAC, sa))
