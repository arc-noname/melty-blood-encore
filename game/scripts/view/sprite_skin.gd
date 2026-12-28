class_name SpriteSkin
extends RefCounted

var char_name := ""
var scale := 2.0
var textures := {}   # spr -> Texture2D
var offsets := {}
var anims := {}
var indexed := {}    # spr -> true
var pal_tex: Texture2D
var pal_count := 0
var groups := {}
var part_tex := {}

static var _cache := {}

static func dir_for(who: String) -> String:
	return "res://sprites/%s/" % Pair.part(who)

static func exists(who: String) -> bool:
	return Mods.exists(dir_for(who) + "skin.json")

static func char_json(who: String) -> String:
	return dir_for(who) + "char.json"

class Job extends RefCounted:
	var who := ""
	var skin: SpriteSkin
	var d: Dictionary
	var chr = null
	var keys: Array = []
	var imgs: Array = []
	var pal: Image
	var parts := {}
	var phase := 0
	var task := -1
	var next := 0

	func read_json() -> void:
		if SpriteSkin.quitting:
			return
		var dir := SpriteSkin.dir_for(who)
		if chr == null and Mods.exists(dir + "char.json"):
			chr = Mods.json(dir + "char.json")
		if skin == null:
			return
		d = Mods.json(dir + "skin.json")
		keys = d["sprites"].keys()
		imgs.resize(keys.size())
		if int(d.get("palettes", 0)) > 0:
			pal = Image.load_from_file(Mods.file(dir + "palettes.png"))
		for t in d.get("part_tex", []):
			var pi := Image.load_from_file(Mods.file(dir + "pat_%d.png" % int(t)))
			if pi != null:
				pi.convert(Image.FORMAT_RGBA8)
				parts[int(t)] = pi

	func read_png(i: int) -> void:
		if SpriteSkin.quitting:
			return
		var img := Image.load_from_file(Mods.file(SpriteSkin.dir_for(who) + "%04d.png" % int(keys[i])))
		if img != null and img.get_format() != Image.FORMAT_RGBA8:
			img.convert(Image.FORMAT_RGBA8)
		imgs[i] = img

	func step(wait: bool, budget: int) -> bool:
		if phase == 0:
			if not wait and not WorkerThreadPool.is_task_completed(task):
				return false
			WorkerThreadPool.wait_for_task_completion(task)
			if chr is Dictionary:
				SpriteSkin._chars[who] = chr
			if skin == null:
				return true
			phase = 1
			task = WorkerThreadPool.add_group_task(read_png, keys.size(), -1, wait)
		if phase == 1:
			if not wait and not WorkerThreadPool.is_group_task_completed(task):
				return false
			WorkerThreadPool.wait_for_group_task_completion(task)
			phase = 2
		var t0 := Time.get_ticks_usec()
		while next < keys.size():
			if imgs[next] != null:
				var o: Array = d["sprites"][keys[next]]
				var k := int(keys[next])
				skin.textures[k] = ImageTexture.create_from_image(imgs[next])
				skin.offsets[k] = Vector2(o[0], o[1])
				imgs[next] = null
			next += 1
			if budget > 0 and Time.get_ticks_usec() - t0 > budget:
				return false
		skin.char_name = who
		skin.scale = float(d.get("scale", 2))
		skin.anims = d["anims"]
		for k in d.get("indexed", []):
			skin.indexed[int(k)] = true
		if pal != null:
			skin.pal_count = int(d["palettes"])
			skin.pal_tex = ImageTexture.create_from_image(pal)
		for k in d.get("groups", {}):
			skin.groups[int(k)] = d["groups"][k]
		for k in parts:
			skin.part_tex[k] = ImageTexture.create_from_image(parts[k])
		SpriteSkin._cache[who] = skin
		return true

const TEX_BUDGET := 3000
static var _jobs := {}    # who → Job
static var _chars := {}
static var _pal_counts := {}
static var _hooked := false
static var quitting := false

static func hook() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null or quitting:
		return false
	if not _hooked:
		_hooked = true
		tree.process_frame.connect(_pump)
		tree.root.tree_exiting.connect(_stop)
	return true

static func _stop() -> void:
	quitting = true
	SfxPlayer.stop_preload()
	for j: Job in _jobs.values():
		if j.phase == 0:
			WorkerThreadPool.wait_for_task_completion(j.task)
		elif j.phase == 1:
			WorkerThreadPool.wait_for_group_task_completion(j.task)
	_jobs.clear()

static func _start(who: String, now: bool) -> void:
	var j := Job.new()
	j.who = who
	if not _cache.has(who):
		j.skin = SpriteSkin.new()
	j.chr = _chars.get(who)
	j.task = WorkerThreadPool.add_task(j.read_json, now)
	_jobs[who] = j

static func request(who: String) -> void:
	if Pair.is_pair(who):
		request(Pair.part(who, 1))
		who = Pair.part(who)
	if _jobs.has(who) or (_cache.has(who) and _chars.has(who)) or not exists(who) or not hook():
		return
	_start(who, false)

static func _pump() -> void:
	SfxPlayer.collect()
	for who in _jobs.keys():
		if _jobs[who].step(false, TEX_BUDGET):
			_jobs.erase(who)
		return

static func _finish(who: String) -> void:
	if _jobs.has(who):
		_jobs[who].step(true, 0)
		_jobs.erase(who)

static func forget() -> void:
	for who in _jobs.keys():
		_finish(who)
	_cache.clear()
	_chars.clear()
	_pal_counts.clear()

static func loading(who: String) -> bool:
	return _jobs.has(Pair.part(who)) or _jobs.has(Pair.part(who, 1))

static func peek(who: String) -> SpriteSkin:
	return _cache.get(Pair.part(who))

static func load_skin(who: String) -> SpriteSkin:
	who = Pair.part(who)
	if _cache.has(who):
		return _cache[who]
	if not exists(who):
		return null
	if not _jobs.has(who):
		_start(who, true)
	_finish(who)
	return _cache.get(who)

static func char_data(who: String) -> Dictionary:
	who = Pair.part(who)
	if not _chars.has(who):
		if _jobs.has(who):
			_finish(who)
		if not _chars.has(who):
			var p := char_json(who)
			var d = Mods.json(p) if Mods.exists(p) else null
			if not d is Dictionary:
				return {}
			_chars[who] = d
	return _chars[who]

static func take_char(who: String) -> Dictionary:
	var d := char_data(who)
	_chars.erase(who)
	return d

static func palettes(who: String) -> int:
	if not _pal_counts.has(who):
		var p := dir_for(who) + "palettes.png"
		var img := Image.load_from_file(Mods.file(p)) if Mods.exists(p) else null
		_pal_counts[who] = img.get_height() if img != null else 0
	return _pal_counts[who]

static func fx_shader(sub := false) -> Shader:
	var key := "fx_sub" if sub else "fx"
	if not _pal_shaders.has(key):
		var sh := Shader.new()
		sh.code = "shader_type canvas_item;\nrender_mode %s;\n" % ("blend_sub" if sub else "blend_premul_alpha") + PAL_UNIFORMS + """
varying vec4 mod_col;
void vertex() {
	mod_col = COLOR;
}
void fragment() {
	bool add = UV.y > 1.5;
	vec2 uv = add ? UV - vec2(0.0, 2.0) : UV;
	vec4 t;
	if (uv.x > 3.5) {
		vec2 sz = vec2(textureSize(TEXTURE, 0));
		vec2 p = (uv - vec2(4.0, 0.0)) * sz - 0.5;
		ivec2 i = ivec2(floor(p));
		vec2 w = p - floor(p);
		ivec2 m = ivec2(sz) - 1;
		t = mix(mix(texelFetch(TEXTURE, clamp(i, ivec2(0), m), 0), texelFetch(TEXTURE, clamp(i + ivec2(1, 0), ivec2(0), m), 0), w.x),
			mix(texelFetch(TEXTURE, clamp(i + ivec2(0, 1), ivec2(0), m), 0), texelFetch(TEXTURE, clamp(i + ivec2(1, 1), ivec2(0), m), 0), w.x), w.y);
	} else if (uv.x > 1.5) {
		t = texture(TEXTURE, uv - vec2(2.0, 0.0));
		if (use_pal) {
			t = vec4(texelFetch(palette_tex, ivec2(int(t.r * 255.0 + 0.5), pal_row), 0).rgb, t.a);
		}
	} else {
		t = texture(TEXTURE, uv);
	}
	t *= mod_col;
	COLOR = %s;
}
""" % ("t" if sub else "vec4(t.rgb * t.a, add ? 0.0 : t.a)")
		_pal_shaders[key] = sh
	return _pal_shaders[key]

func has_spr(spr: int) -> bool:
	return textures.has(spr) or groups.has(spr)

func draw_fx(ci: CanvasItem, xf: Transform2D, f: Dictionary) -> void:
	var spr := int(f["spr"])
	var col := layer_color(f)
	var ofs := Vector2(int(f["ox"]), int(f["oy"]))
	if groups.has(spr):
		draw_group(ci, xf.translated_local(ofs), groups[spr], groups.get(int(f.get("next_spr", -1)), []), float(f.get("w", 1.0)), col)
		return
	ci.draw_set_transform_matrix(xf)
	var tex: Texture2D = textures[spr]
	var sz := tex.get_size()
	var src := Vector2(sz.x * 2.0 if indexed.has(spr) else 0.0, sz.y * 2.0 if f.get("add", false) else 0.0)
	ci.draw_texture_rect_region(tex, Rect2((offsets[spr] + ofs) * scale, sz * scale), Rect2(src, sz), col)

func draw_group(ci: CanvasItem, xf: Transform2D, parts: Array, next: Array, w: float, col: Color) -> void:
	for p in parts:
		var tex: Texture2D = part_tex.get(int(p["tex"]), null)
		if tex == null:
			continue
		var xy := Vector2(p["xy"][0], p["xy"][1])
		var sc := Vector2(p["sc"][0], p["sc"][1])
		var rot := float(p["rot"])
		var c := Color(p["col"][0] / 255.0, p["col"][1] / 255.0, p["col"][2] / 255.0, p["col"][3] / 255.0)
		if w < 1.0:
			for q in next:
				if int(q["id"]) != int(p["id"]):
					continue
				xy = Vector2(q["xy"][0], q["xy"][1]).lerp(xy, w)
				sc = Vector2(q["sc"][0], q["sc"][1]).lerp(sc, w)
				rot = turn_lerp(rot, float(q["rot"]), 1.0 - w)
				c = Color(q["col"][0] / 255.0, q["col"][1] / 255.0, q["col"][2] / 255.0, q["col"][3] / 255.0).lerp(c, w)
				break
		if c.a <= 0.0 or sc.x == 0.0 or sc.y == 0.0:
			continue
		var ss := Vector2(p["ss"][0], p["ss"][1])
		var mid := Vector2(-p["cc"][0], -p["cc"][1]) + ss / 2.0
		var fl := int(p.get("flip", 0))
		ci.draw_set_transform_matrix(xf * Transform2D(rot * TAU, sc, 0.0, xy) \
				* Transform2D(0.0, Vector2(-1.0 if fl & 1 else 1.0, -1.0 if fl & 2 else 1.0), 0.0, mid))
		var ts := tex.get_size()
		var k := ts / 256.0
		var src := Rect2(Vector2(p["uv"][0], p["uv"][1]) * k, Vector2(p["uv"][2], p["uv"][3]) * k)
		src.position += Vector2(ts.x * 4.0, ts.y * 2.0 if p.get("add", false) else 0.0)
		ci.draw_texture_rect_region(tex, Rect2(-ss / 2.0, ss), src, c * col)

static func turn_lerp(a: float, b: float, t: float) -> float:
	return a + wrapf(b - a, -0.5, 0.5) * t

const PAL_UNIFORMS := """
uniform sampler2D palette_tex : filter_nearest;
uniform int pal_row = 0;
uniform bool use_pal = false;
"""
const PAL_FETCH := """
	bool pal_ix = UV.x > 1.5;
	vec4 t = texture(TEXTURE, pal_ix ? UV - vec2(2.0, 0.0) : UV);
	if (pal_ix && use_pal) {
		t = vec4(texelFetch(palette_tex, ivec2(int(t.r * 255.0 + 0.5), pal_row), 0).rgb, t.a);
	}
"""
static func pal_shader(add: bool) -> Shader:
	var key := "add" if add else "mix"
	if not _pal_shaders.has(key):
		var sh := Shader.new()
		sh.code = "shader_type canvas_item;\n" + ("render_mode blend_add;\n" if add else "") + PAL_UNIFORMS + """
varying vec4 mod_col;
void vertex() {
	mod_col = COLOR;
}
void fragment() {""" + PAL_FETCH + """
	COLOR = t * mod_col;
}
"""
		_pal_shaders[key] = sh
	return _pal_shaders[key]
static var _pal_shaders := {}

func apply_palette(m: ShaderMaterial, row: int) -> void:
	m.set_shader_parameter("use_pal", pal_tex != null)
	if pal_tex != null:
		m.set_shader_parameter("palette_tex", pal_tex)
		m.set_shader_parameter("pal_row", posmod(row, pal_count))

func draw_spr(ci: CanvasItem, spr: int, rect: Rect2, col: Color) -> void:
	var tex: Texture2D = textures[spr]
	if indexed.has(spr):
		var sz := tex.get_size()
		ci.draw_texture_rect_region(tex, rect, Rect2(Vector2(sz.x * 2.0, 0.0), sz), col)
	else:
		ci.draw_texture_rect(tex, rect, false, col)

static func layer_color(f: Dictionary) -> Color:
	var c: Array = f.get("rgb", [255, 255, 255])
	return Color(float(c[0]) / 255.0, float(c[1]) / 255.0, float(c[2]) / 255.0, float(f.get("alpha", 1.0)))

static func layer_xform(at: Vector2, facing: float, f: Dictionary) -> Transform2D:
	var sc: Array = f.get("scale", [1.0, 1.0])
	var x_axis := Vector2(1.0, 0.0)
	var y_axis := Vector2(0.0, 1.0)
	if f.has("rot"):
		var r: Array = f["rot"]
		var a := float(r[0]) * TAU
		var b := float(r[1]) * TAU
		var rz := Transform2D(float(r[2]) * TAU, Vector2.ZERO)
		var tilt := Transform2D(Vector2(cos(b), 0.0), Vector2(sin(a) * sin(b), cos(a)), Vector2.ZERO)
		var m := tilt * rz if f.get("zfirst", false) else rz * tilt
		x_axis = m.x
		y_axis = m.y
	var k := Vector2(float(sc[0]), float(sc[1]))
	x_axis *= k
	y_axis *= k
	return Transform2D(Vector2(x_axis.x * facing, x_axis.y), Vector2(y_axis.x * facing, y_axis.y), at)

func frames(seq: int) -> Array:
	return anims.get(str(seq), {}).get("frames", [])
