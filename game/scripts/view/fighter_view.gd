class_name FighterView
extends Node2D

var poses: Dictionary = {}
var pose_name := "idle0"
var invuln := false
var palette := {
	"body": Color("2b6f77"), "trim": Color("f2a541"), "skin": Color("e8d5c0"),
	"dark": Color("1d2a35"), "visor": Color("8ef0ff"),
}

const LEG := 62.0
const TORSO := 52.0
const HEAD_R := 13.0

var skin: SpriteSkin
var use_sprites := true
var spr_ref = null
var tween_e := {}
var tween_pf: Array = []
var rot_deg := 0.0
var pivot := Vector2.ZERO
var flash := false
var ground_dy := 0.0
const SHADOW_SQUASH := 0.3
const SHADOW_SHEAR := 0.45
const SHADOW_COLOR := Color(0, 0, 0, 0.42)
const FLASH_COLOR := Color(1.9, 2.1, 2.6)
var glow := Color(0, 0, 0, 0)
var add_white := 0.0
var add_red := 0.0
var pal_row := 0
var flash_mul := 1.0
var tint := Color.WHITE
var ghosts: Array = []
const GLOW_SHADER := """
shader_type canvas_item;
uniform vec4 glow = vec4(1.0, 1.0, 1.0, 0.0);
uniform float add_white = 0.0;
uniform float add_red = 0.0;
varying vec4 mod_col;
void vertex() {
	mod_col = COLOR;
}
void fragment() {
	//PAL_FETCH
	float k = mod_col.a > 0.99 ? glow.a : 0.0;
	float w = mod_col.a > 0.99 ? add_white : 0.0;
	float r = mod_col.a > 0.99 ? add_red : 0.0;
	COLOR = vec4(mix(t.rgb, glow.rgb, k) * mod_col.rgb + vec3(w + r, w, w), t.a * mod_col.a);
}
"""
static var _shader: Shader
const AURA_BLUE := Color(0.2, 0.2, 1.0)
const AURA_YELLOW := Color(1.0, 1.0, 0.2)
const OUTLINE_SHADER := """
shader_type canvas_item;
render_mode blend_add;
uniform float step_k = 0.5;
varying vec4 mod_col;
void vertex() {
	mod_col = COLOR;
}
void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE * step_k;
	int n = int(texture(TEXTURE, UV - vec2(px.x, 0.0)).a > 0.0) + int(texture(TEXTURE, UV + vec2(px.x, 0.0)).a > 0.0)
		+ int(texture(TEXTURE, UV + vec2(0.0, px.y)).a > 0.0) + int(texture(TEXTURE, UV - vec2(0.0, px.y)).a > 0.0);
	bool edge = texture(TEXTURE, UV).a == 0.0 && n == 1;
	COLOR = edge ? mod_col : vec4(0.0);
}
"""
static var _outline_shader: Shader
var auras: Array = []
var aura_layer: Node2D

func _ready() -> void:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = GLOW_SHADER.replace("varying vec4 mod_col;", SpriteSkin.PAL_UNIFORMS + "varying vec4 mod_col;") \
			.replace("\t//PAL_FETCH", SpriteSkin.PAL_FETCH)
	var m := ShaderMaterial.new()
	m.shader = _shader
	material = m
	if _outline_shader == null:
		_outline_shader = Shader.new()
		_outline_shader.code = OUTLINE_SHADER
	aura_layer = Node2D.new()
	aura_layer.show_behind_parent = true
	aura_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var om := ShaderMaterial.new()
	om.shader = _outline_shader
	aura_layer.material = om
	aura_layer.draw.connect(_draw_auras)
	add_child(aura_layer)

func _draw_auras() -> void:
	if skin == null or not use_sprites:
		return
	(aura_layer.material as ShaderMaterial).set_shader_parameter("step_k", 1.0 / skin.scale)
	for g in auras:
		var b := _frame(g[1])
		if b.size() == 5 and b[0] != null:
			aura_layer.draw_set_transform_matrix(Transform2D(0.0, Vector2(g[3] * g[5], g[4]), 0.0, g[0]) * b[2])
			aura_layer.draw_texture_rect(b[0], Rect2(b[1], b[0].get_size() * skin.scale), false, Color(g[2], g[2].a * b[4].a))
	aura_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _frame(ref, now := false) -> Array:
	if ref == null:
		return []
	var fr := skin.frames(int(ref[0]))
	var i := int(ref[1])
	if i < 0 or i >= fr.size():
		return []
	var f: Dictionary = fr[i]
	if now and f.get("interp", false) and tween_e.get("fi", -1) < tween_pf.size():
		f = SysFx.tween(tween_pf, tween_e, f, fr)
	var spr := int(f["spr"])
	var lx := SpriteSkin.layer_xform(Vector2.ZERO, 1.0, f) if f.has("rot") or f.has("scale") else Transform2D.IDENTITY
	if not skin.textures.has(spr) or float(f.get("alpha", 1.0)) <= 0.0:
		return [null, Vector2.ZERO, lx, -1, Color.WHITE]
	return [skin.textures[spr], (skin.offsets[spr] + Vector2(int(f["ox"]), int(f["oy"]))) * skin.scale, lx, spr, SpriteSkin.layer_color(f)]

func _draw_sprite() -> bool:
	var a := _frame(spr_ref, true)
	if a.is_empty():
		return false
	(material as ShaderMaterial).set_shader_parameter("glow", glow)
	(material as ShaderMaterial).set_shader_parameter("add_white", add_white)
	(material as ShaderMaterial).set_shader_parameter("add_red", add_red)
	skin.apply_palette(material as ShaderMaterial, pal_row)
	for j in range(ghosts.size() - 1, -1, -1):
		var g: Array = ghosts[j]
		var b := _frame(g[1])
		if b.size() == 5 and b[0] != null:
			draw_set_transform_matrix(Transform2D(0.0, Vector2(g[3], 1.0), 0.0, g[0]) * b[2])
			skin.draw_spr(self, b[3], Rect2(b[1], b[0].get_size() * skin.scale), Color(g[2], g[2].a * b[4].a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if a[0] == null:
		return true
	var tex: Texture2D = a[0]
	var pos: Vector2 = a[1]
	var lx: Transform2D = a[2]
	var sh := Transform2D(Vector2(1, 0), Vector2(SHADOW_SHEAR * scale.x, -SHADOW_SQUASH), Vector2(0, ground_dy))
	draw_set_transform_matrix(sh * lx)
	var lc: Color = a[4]
	draw_texture_rect(tex, Rect2(pos, tex.get_size() * skin.scale), false, Color(SHADOW_COLOR, SHADOW_COLOR.a * lc.a))
	var base := Transform2D.IDENTITY
	if rot_deg != 0.0:
		base = Transform2D(deg_to_rad(rot_deg), pivot) * Transform2D(0.0, -pivot)
	draw_set_transform_matrix(base * lx)
	skin.draw_spr(self, a[3], Rect2(pos, tex.get_size() * skin.scale), Color(flash_mul * lc.r * tint.r, flash_mul * lc.g * tint.g, flash_mul * lc.b * tint.b, lc.a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	return true

func _draw() -> void:
	if skin != null and use_sprites and _draw_sprite():
		return
	var p: Dictionary = poses.get(pose_name, {})
	var squat: float = p.get("squat", 0.0)
	var lean: float = deg_to_rad(p.get("lean", 0.0))
	var step: float = p.get("step", 0.0)
	var arm: float = p.get("arm", 0.0)
	var tuck: float = p.get("tuck", 0.0)
	var flat: bool = p.get("flat", 0) == 1
	var w_mul := 0.55 if flat else 1.0

	var hip := Vector2(0, -LEG * (1.0 - squat * 0.6) - tuck * 10.0)
	var stride := 14.0 * w_mul
	var feet := [Vector2(step * stride, 0), Vector2(-step * stride, 0)]
	if tuck > 0:
		feet = [Vector2(10 * w_mul, hip.y + LEG * (1.0 - tuck * 0.6)),
				Vector2(-6 * w_mul, hip.y + LEG * (1.0 - tuck * 0.45))]
	for i in 2:
		var foot: Vector2 = feet[i]
		var knee := _knee(hip, foot, LEG * 0.5, 1.0)
		var col: Color = palette["dark"] if i == 1 else palette["body"].darkened(0.15)
		draw_line(hip, knee, col, 9.0)
		draw_line(knee, foot, col, 8.0)
		draw_rect(Rect2(foot + Vector2(-5, -4), Vector2(14, 5)), palette["trim"])
	var neck := hip + Vector2(sin(lean), -cos(lean)) * TORSO
	var n := Vector2(cos(lean), sin(lean)) * 12.0 * w_mul
	var torso := PackedVector2Array([hip - n * 0.9, hip + n * 0.9, neck + n, neck - n])
	draw_colored_polygon(torso, palette["body"])
	draw_line(hip - n * 0.9, hip + n * 0.9, palette["trim"], 4.0)
	draw_line(neck - n, neck + n * 1.2, palette["trim"], 5.0)
	draw_line(neck - n, neck - n + Vector2(-14, 6 + arm * 6), palette["trim"], 4.0)
	var sh := neck + Vector2(0, 6)
	var a_ang := lerpf(0.35, -1.9, arm)
	var hand_f := sh + Vector2(cos(a_ang + lean), -sin(-a_ang - lean) * -1).normalized() * 40.0
	hand_f = sh + Vector2(cos(-a_ang * 0.5 + 0.9 + lean), sin(-a_ang * 0.5 + 0.9 + lean)) * 40.0
	var hand_b := sh + Vector2(cos(1.9 + a_ang * 0.4 + lean), sin(1.9 + a_ang * 0.4 + lean)) * 38.0
	draw_line(sh, hand_b, palette["dark"], 7.0)
	draw_line(sh, hand_f, palette["body"].lightened(0.1), 7.0)
	draw_circle(hand_f, 4.5, palette["skin"])
	var head := neck + Vector2(sin(lean), -cos(lean)) * (HEAD_R + 3)
	draw_circle(head, HEAD_R, palette["skin"])
	draw_arc(head, HEAD_R, PI * 1.05, PI * 1.95, 12, palette["dark"], 7.0)
	draw_rect(Rect2(head + Vector2(2, -4), Vector2(11 * w_mul, 5)), palette["visor"])
	if invuln:
		draw_arc(hip + Vector2(0, -20), 48, 0, TAU, 32, Color(1, 1, 1, 0.35), 2.0)

func _knee(a: Vector2, b: Vector2, seg: float, bend: float) -> Vector2:
	var mid := (a + b) * 0.5
	var d := a.distance_to(b)
	var h := sqrt(maxf(seg * seg - d * d * 0.25, 0.0))
	var perp := (b - a).orthogonal().normalized() * bend
	return mid - perp * h
