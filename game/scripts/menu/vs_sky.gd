extends ColorRect

const NOISE := """
uniform vec2 mc = vec2(320.0, 240.0);
uniform float wipe = 5000.0;
float h2(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float vn(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}
float edge(vec2 px) { return wipe - length(px - mc) + 34.0 * (vn(px / 46.0) - 0.5) + 14.0 * (vn(px / 13.0) - 0.5); }
"""
const SHADER := """
shader_type canvas_item;
uniform float t = 0.0;
uniform float ecl = 0.0;
uniform float rad = 118.0;
uniform float hit = 0.0;
uniform float dim = 0.0;
uniform vec3 p1 : source_color = vec3(1.0, 0.5, 0.78);
uniform vec3 p2 : source_color = vec3(0.45, 0.62, 1.0);
""" + NOISE + """
float fbm(vec2 p) {
	float a = 0.5; float s = 0.0;
	for (int i = 0; i < 5; i++) { s += a * vn(p); p = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 2.03 + 7.1; a *= 0.5; }
	return s;
}
float crater(vec2 q, vec2 c, float r) {
	vec2 v = (q - c) / r;
	float d = length(v) * (0.86 + 0.30 * vn(q * 14.0 + c * 9.0));
	float lit = dot(v / max(length(v), 0.01), vec2(-0.6, -0.8));
	return smoothstep(1.5, 1.0, d) * smoothstep(0.6, 1.0, d) * (0.07 - 0.16 * lit) - smoothstep(1.0, 0.4, d) * 0.10
		+ smoothstep(2.6, 1.0, d) * 0.05;
}
void fragment() {
	vec2 px = UV * vec2(640.0, 480.0);
	vec2 q = (px - mc) / rad;
	float d = length(q);
	float ang = atan(q.y, q.x);
	float side = smoothstep(-1.6, 1.6, q.x);
	vec3 pc = mix(p1, p2, side);
	vec3 col = mix(vec3(0.035, 0.025, 0.10), vec3(0.17, 0.075, 0.27), UV.y);
	vec2 sc = px / 7.0; vec2 si = floor(sc);
	float st = h2(si);
	float star = step(0.975, st) * smoothstep(0.32, 0.0, length(fract(sc) - 0.5 - 0.25 * (vec2(h2(si + 3.0), h2(si + 9.0)) - 0.5)));
	col += star * (0.45 + 0.55 * sin(t * 5.0 + st * 400.0)) * vec3(0.85, 0.82, 1.0) * (0.55 + 0.45 * ecl);
	float lit = 1.0 - ecl;
	col += vec3(0.62, 0.52, 0.95) * exp(-max(d - 1.0, 0.0) * 2.1) * (0.20 + 0.45 * lit) * (1.0 + 0.7 * hit);
	float e = 1.5 / rad;
	float disc = smoothstep(1.0 + e, 1.0 - e, d);
	vec2 mq = q / (0.55 + 0.45 * sqrt(max(1.0 - d * d * 0.92, 0.0)));
	float sea = smoothstep(0.42, 0.62, fbm(mq * 1.7 + 3.4));
	vec3 mo = mix(vec3(0.97, 0.95, 1.0), vec3(0.66, 0.60, 0.86), sea * 0.75);
	mo *= 0.86 + 0.28 * fbm(mq * 7.0);
	mo += (crater(mq, vec2(-0.42, 0.46), 0.17) + crater(mq, vec2(0.38, -0.50), 0.13) + crater(mq, vec2(0.52, 0.30), 0.10)
		+ crater(mq, vec2(-0.12, -0.20), 0.09) + crater(mq, vec2(-0.66, -0.12), 0.11) + crater(mq, vec2(0.10, 0.66), 0.08)
		+ crater(mq, vec2(-0.22, 0.16), 0.05) + crater(mq, vec2(0.20, 0.10), 0.06) + crater(mq, vec2(0.02, -0.62), 0.06));
	mo *= mix(1.0, 0.62, pow(d, 5.0));
	vec2 so = normalize(vec2(1.0, -0.42)) * mix(2.15, 0.0, ecl);
	float sd = length(q - so);
	float sh = smoothstep(1.015, 0.93, sd);
	vec3 dark = vec3(0.022, 0.014, 0.055) + vec3(0.16, 0.05, 0.13) * pow(clamp(sd, 0.0, 1.0), 6.0) * (1.0 - ecl);
	mo = mix(mo, dark, sh);
	mo += vec3(0.8, 0.45, 0.75) * smoothstep(0.10, 0.0, abs(sd - 1.0)) * 0.35 * (1.0 - ecl);
	col = mix(col, mo, disc);
	float k = smoothstep(0.72, 1.0, ecl);
	float ray = fbm(vec2(ang * 3.2 + 9.0, t * 0.5)) * 0.65 + fbm(vec2(ang * 11.0, d * 0.7 - t * 1.3)) * 0.55;
	float out_ = max(d - 1.0, 0.0);
	float cor = exp(-out_ * (4.6 - 2.6 * ray)) * (0.35 + 1.1 * ray) * step(1.0 - e, d);
	col += cor * k * mix(pc, vec3(1.0), 0.35 * exp(-out_ * 6.0)) * (0.95 + 0.9 * hit);
	col += k * exp(-abs(d - 1.0) * 46.0) * vec3(1.0, 0.95, 1.0) * 1.1;
	float dia = smoothstep(0.70, 0.93, ecl) * smoothstep(1.0, 0.95, ecl);
	vec2 dq = q - normalize(vec2(-1.0, 0.42));
	col += dia * (exp(-length(dq) * 9.0) * 2.2 + exp(-abs(dq.y) * 60.0) * exp(-abs(dq.x) * 2.2) * 0.9) * vec3(1.0, 0.96, 1.0);
	float c1 = smoothstep(0.46, 0.86, fbm(vec2(px.x / 170.0 + t * 0.32, px.y / 62.0 - t * 0.05)));
	float c2 = smoothstep(0.50, 0.92, fbm(vec2(px.x / 95.0 - t * 0.55 + 20.0, px.y / 44.0)));
	float band = smoothstep(0.34, 1.0, UV.y) + smoothstep(0.34, 0.0, UV.y) * 0.7;
	vec3 cc = mix(vec3(0.24, 0.15, 0.42), pc, 0.35) * (0.45 + (0.9 * lit + 0.45) * exp(-d * 0.75));
	col = mix(col, cc, c1 * band * 0.78);
	col = mix(col, cc * 1.35, c2 * band * 0.42);
	col *= 1.0 - 0.45 * smoothstep(0.55, 1.05, length(UV - 0.5) * 1.35);
	col += hit * 0.05;
	float fr = edge(px);
	col += vec3(0.80, 0.68, 1.0) * exp(-abs(fr) / 13.0) * step(wipe, 4000.0);
	COLOR = vec4(col * (1.0 - dim), smoothstep(-5.0, 5.0, fr));
}
"""
static var _sh: Shader
static var carry_t := -1.0

func _init() -> void:
	size = Vector2(640, 480)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true
	if _sh == null:
		_sh = Shader.new()
		_sh.code = SHADER
	material = ShaderMaterial.new()
	material.shader = _sh

func put(k: String, v) -> void:
	(material as ShaderMaterial).set_shader_parameter(k, v)
