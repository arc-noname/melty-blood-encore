class_name Versus
extends CanvasLayer
##
##
const VOICE := {"round": 75, "num_base": 76, "final": 86, "fight": 89,
	"ko": 90, "double_ko": 91, "time_over": 95, "ad": 98, "la": 99, "perfect": 92, "draw": 94}

const FINISH := {
	0: [[151, 154, 155, 145, 147, 148], [131]],
	1: [[500, 506, 507, 514, 512, 516, 517], [115, 117]],
	2: [[200, 230, 231], [241, 111]],
	3: [[227, 228, 216, 239, 238, 224, 225], [240, 241, 242, 243, 244, 245, 246]],
	5: [[212, 215, 218, 172], [150]],
	6: [[83, 201, 217, 223], [168]],
	7: [[200, 202, 203, 204, 205], [210]],
	11: [[205, 207], [500, 501, 509, 190]],
	17: [[150, 151, 154, 160, 163], [131]],
	15: [[202, 199, 203, 208], [210, 214]],
	18: [[152, 157, 162, 161], [183, 190]],
	22: [[120, 125, 124], [158, 167]],
	23: [[162, 164, 160, 151], [205, 206]],
	29: [[135, 371, 373, 375, 377], [534, 536]],
	51: [[315], [331]],
	13: [[543, 544], [534]],
	8: [[201, 205], [198]],
	10: [[175, 182], [202]],
	14: [[201, 226, 225, 504], [179]],
	19: [[207, 215, 216], [231, 232]],
	25: [[231, 236, 232], [163]],
	30: [[400, 402], [499, 498]],
	9: [[152, 153, 159, 227, 228, 229, 231, 162], [81, 84]],
	28: [[161, 164, 150, 152, 155, 157, 156, 151], [171, 172, 177]],
	20: [[221, 222, 223, 224, 204, 200, 201], [163]],
	12: [[229, 228, 239, 240], [216, 219, 222]],
	31: [[154, 153, 187, 186], [190, 191]],
	33: [[654, 655, 657], [605]],
}
const EXTRA_SHOW := 108
const EXTRA_VOICE := 120
const EXTRA_END := 210

const W := 640.0
const H := 480.0
const VIOLET := Color(0.50, 0.38, 0.92)
const INK := Color(0.30, 0.28, 0.46)

enum {INTRO, FIGHT, KO, TIME_OVER, ROUND_END, MATCH_END, RESULT, OPENING}
const OPENING_MAX := 900
const INTRO_CALL := 24
const INTRO_NUM := 84
const INTRO_FIGHT := 213     # «Fight!»
const INTRO_GO := 246
const KO_SLOW := 60
const KO_LOCK := 24
const FADE := 18
const POSE_GAP := 30
const POSE_MAX := 900
const POSE_SKIP := 24
var skip_held := [0, 0]
var hush := false
var poses: Array = []
var posing: Array = []
var pose_wait := 0
var pose_t := 0

var main: Node
var need := 2
var time_s := 99
var wins := [0, 0]
var round_no := 1
var final := false
var state := INTRO
var t := 0
var slow := 0
var slow_phase := 0
var winner := -1
var state_was_time := false
var match_winner := -1
var banner := ""
var banner_sub := ""
var banner_t := 0
var banner_col := Color.WHITE
var extra := ""
var extra_t := -1
var fx_extra: Control
var fade := 1.0
var music_idx := -1
const RESULT_MUSIC := "res://ui_music/result.ogg"
const RESULT_SPARE := "res://music/bgmme98.ogg"
const RESULT_SPARE_LOOP := 1.776
const RESULT_LOOP := 1.967
var result_music: AudioStreamPlayer
var view: Control
var fx_old: Control
var fx: Control
var top: Control
var banner_kind := ""
var old := {}
var old_t := 0
var win_tex: Texture2D
var win_tex2: Texture2D
var font_tall: Font
var font_win: Font
var font_jp: Font
var nav := MenuNav.new()
var result_sel := 0
const RESULT_ROWS := ["Rematch", "Character select", "Main menu"]
var font_big: Font
var font_serif: Font
var font_reg: Font

func _ready() -> void:
	layer = 5
	view = Control.new()
	view.size = Vector2(W, H)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	view.draw.connect(_draw_view)
	add_child(view)
	fx_old = _layer(_draw_old, true)
	fx = _layer(_draw_fx, true)
	fx_extra = _layer(_draw_extra, true)
	top = _layer(_draw_top, false)
	font_big = OptionsMenu._font(["Bahnschrift", "Segoe UI"], 700)
	font_serif = OptionsMenu._font(["Georgia", "Times New Roman"], 400)
	font_reg = OptionsMenu._font(["Segoe UI", "Arial"], 400)
	var fv := FontVariation.new()
	fv.base_font = OptionsMenu._font(["Bahnschrift", "Segoe UI"], 300)
	fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wdth"): 75, TextServerManager.get_primary_interface().name_to_tag("wght"): 300}
	font_tall = fv
	var wf := SystemFont.new()
	wf.font_names = PackedStringArray(["Georgia", "Times New Roman"])
	wf.font_weight = 700
	wf.font_italic = true
	wf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	font_win = wf
	font_jp = OptionsMenu._font(["Yu Mincho", "MS Mincho", "Yu Gothic"], 600)

func _layer(cb: Callable, shimmer: bool) -> Control:
	var c := Control.new()
	c.size = Vector2(W, H)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if shimmer:
		var m := ShaderMaterial.new()
		m.shader = _shimmer_shader()
		c.material = m
	c.draw.connect(cb)
	add_child(c)
	return c

func start_match() -> void:
	var fc := Main.fixed_cfg()
	need = fc.get("rounds", Settings.vs_rounds)
	time_s = fc.get("time", Settings.vs_time)
	wins = [0, 0]
	round_no = 1
	for f in [main.p1, main.p2]:
		f.meter = Main.START_METER
	if main.music.index >= 0:
		music_idx = main.music.index
	music_now = "?"
	_music("")
	_start_round()

func _start_round() -> void:
	for f in [main.p1, main.p2]:
		f.ko = false
	main._reset()
	main.round_left = time_s * 60
	for f in [main.p1, main.p2]:
		f.input_lock = true
		f.move_only = false
		f.refill_health()
	final = need > 1 and wins[0] == need - 1 and wins[1] == need - 1
	main.p1.match_point = wins[0] + 1 >= need
	main.p2.match_point = wins[1] + 1 >= need
	poses = []; posing = []; pose_wait = 0
	hush = false
	state_was_time = false
	winner = -1
	state = INTRO
	if round_no == 1:
		state = OPENING
		for f in Pair.all(main.p1, main.p2):
			if f.puppet and not Pair.tags(f):
				pass
			elif f.data.get("patterns", {}).has("intro"):
				f.set_pattern("intro")
			else:
				f.intro_done = true
	t = 0
	slow = 0
	banner = ""
	extra = ""
	fade = 1.0

func _voice(id: int) -> void:
	main.sfx.play_event({"kind": "se", "bank": 0, "id": id, "n": 1, "prob": 0})

func _show(text: String, col := Color.WHITE, sub := "", kind := "") -> void:
	if banner != "":
		old = {"kind": banner_kind, "text": banner, "sub": banner_sub, "t": banner_t}
		old_t = 0
	banner_kind = kind
	banner = text
	banner_sub = sub
	banner_col = col
	banner_t = 0

func _name(i: int) -> String:
	if i == 1 and Settings.vs_cpu and Main.fixed_cfg().is_empty():
		return "CPU"
	return "P%d" % (i + 1)

func skip_frame() -> bool:
	if slow <= 0:
		return false
	slow -= 1
	slow_phase = 1 - slow_phase
	return slow_phase == 1

func time_infinite() -> bool:
	return time_s <= 0

func tick() -> void:
	t += 1
	banner_t += 1
	var p1: Fighter = main.p1
	var p2: Fighter = main.p2
	match state:
		OPENING:
			fade = maxf(0.0, 1.0 - float(t) / FADE)
			if (p1.intro_done and p2.intro_done and t >= FADE) or t >= OPENING_MAX:
				_music("stage")
				state = INTRO
				t = FADE
		INTRO:
			fade = maxf(0.0, 1.0 - float(t) / FADE)
			if t >= FADE and p1.input_lock:
				for f in [p1, p2]:
					f.input_lock = false
					f.move_only = true
			if t == INTRO_CALL:
				if final:
					_show("FINAL ROUND", Color(1.0, 0.85, 0.9), _match_sub(), "round")
					_voice(VOICE["final"])
				else:
					_show("ROUND", Color.WHITE, _match_sub(), "round")
					_voice(VOICE["round"])
			if t == INTRO_NUM and not final and round_no <= 9:
				_voice(VOICE["num_base"] + round_no)
			if t == INTRO_FIGHT:
				_show("FIGHT", Color(1.0, 0.8, 0.95), "", "fight")
				_voice(VOICE["fight"])
			if t == INTRO_GO:
				for f in [p1, p2]: f.move_only = false
				state = FIGHT
				t = 0
		FIGHT:
			if banner_kind == "fight" and banner_t > FIGHT_OUT + 14:
				banner = ""
			var dead := [p1.lethal, p2.lethal]
			if dead[0] or dead[1]:
				_ko(dead)
				return
			if not time_infinite() and main.cutin.black() <= 0 and not main.timer_stopped():
				main.round_left = maxi(main.round_left - 1, 0)
				if main.round_left == 0:
					_time_over()
		KO:
			if t == KO_LOCK:
				for f in [p1, p2]: f.input_lock = true
			var lying := true
			for f in [p1, p2]:
				if f.ko and (f.stance == "air" or not Fighter.KNOCK_PATS.has(f.pattern)):
					lying = false
			_extra_tick()
			if (lying and t > 90 and (extra == "" or extra_t >= EXTRA_END)) or t > 320:
				state = ROUND_END
				t = 0
		TIME_OVER:
			_extra_tick()
			if t > 110 and (extra == "" or extra_t >= EXTRA_END):
				state = ROUND_END
				t = 0
		ROUND_END:
			if t == 1:
				_queue_poses()
			_pose_tick()
			if _skip_pressed() and t >= POSE_SKIP and not _poses_done():
				_skip_poses()
			if t == 1:
				if winner == 0 or winner == 2: wins[0] += 1
				if winner == 1 or winner == 2: wins[1] += 1
				_show("DRAW" if winner == 2 else "%s WIN" % _name(winner), Color.WHITE, "", "rwin")
			if t == 40 and not _poses_done():
				t = 39
			if t == 40:
				if wins[0] >= need or wins[1] >= need:
					_match_end()
					return
			if t > 40:
				fade = minf(1.0, float(t - 40) / FADE)
				if fade >= 1.0:
					round_no += 1
					_start_round()
		MATCH_END:
			if t > 170:
				state = RESULT
				banner = ""
				old = {}
				result_sel = 0
				t = 0
		RESULT:
			if Main.fixed_cfg().is_empty() and result_nav():
				return
	if old_t < OLD_OUT:
		old_t += 1
	view.queue_redraw()
	fx_old.queue_redraw()
	fx.queue_redraw()
	fx_extra.queue_redraw()
	top.queue_redraw()

func result_nav() -> bool:
	for c in nav.poll(1.0 / 60.0):
		match c:
			"up": result_sel = posmod(result_sel - 1, RESULT_ROWS.size())
			"down": result_sel = posmod(result_sel + 1, RESULT_ROWS.size())
			"accept":
				if Net.in_match():
					return true
				match result_sel:
					0: start_match()
					1:
						_result_music(false)
						main.to_char_select()
					2:
						_result_music(false)
						main.to_main_menu()
				return true
	return false

var music_want := ""
var music_now := "?"
func _music(want: String) -> void:
	music_want = want
	if not main.resim:
		sync_music()

func sync_music() -> void:
	if music_now == music_want:
		return
	music_now = music_want
	if music_want != "stage":
		main.music.player.stop()
	elif music_idx >= 0:
		main.music.play_index(music_idx)
	_result_music(music_want == "result")

static func result_stream() -> AudioStream:
	var st := UiTrack.open(RESULT_MUSIC, RESULT_LOOP)
	return st if st != null else UiTrack.open(RESULT_SPARE, RESULT_SPARE_LOOP)

func _result_music(on: bool) -> void:
	if not on:
		if result_music != null:
			result_music.stop()
		return
	if result_music == null:
		var st := result_stream()
		if st == null:
			return
		result_music = AudioStreamPlayer.new()
		result_music.stream = st
		result_music.volume_db = Settings.MUSIC_BASE_DB
		result_music.bus = &"Music"
		add_child(result_music)
	result_music.play()

func _exit_tree() -> void:
	_result_music(false)

func _ko(dead: Array) -> void:
	var p := [main.p1, main.p2]
	for i in 2:
		if dead[i]:
			var f: Fighter = p[i]
			var away := signi(f.pos_x - f.opponent.pos_x)
			f.start_ko(away if away != 0 else -f.facing)
	if dead[0] and dead[1]:
		winner = 2
		_show("DOUBLE K.O.", Color(1.0, 0.75, 0.6), "", "ko")
		_voice(VOICE["double_ko"])
	else:
		winner = 1 if dead[0] else 0
		match finish_kind(p[1 - winner], p[winner]):
			"ad":
				_show("ARC DRIVE FINISH", Color(1.0, 0.9, 0.6), "", "ad")
				_voice(VOICE["ad"])
			"la":
				_show("LAST ARC FINISH", Color(1.0, 0.9, 0.6), "", "la")
				_voice(VOICE["la"])
			_:
				_show("K.O.", Color(1.0, 0.55, 0.6), "", "ko")
				_voice(VOICE["ko"])
		if p[winner].hp >= p[winner].max_hp:
			_extra("PERFECT")
	slow = KO_SLOW
	state = KO
	t = 0

static func finish_kind(loser: Fighter, w: Fighter) -> String:
	var id := loser.lethal_char if loser.lethal_char >= 0 else int(w.data.get("char_id", -1))
	var lst: Array = FINISH.get(id, [[], []])
	if loser.lethal_seq in lst[0]: return "ad"
	if loser.lethal_seq in lst[1]: return "la"
	return ""

func _extra(text: String) -> void:
	extra = text
	extra_t = 0

func _extra_tick() -> void:
	if extra == "":
		return
	extra_t += 1
	if extra_t == EXTRA_VOICE:
		_voice(VOICE["perfect" if extra == "PERFECT" else "draw"])

func _time_over() -> void:
	for f in [main.p1, main.p2]: f.input_lock = true
	var a := float(main.p1.hp) / maxi(main.p1.max_hp, 1)
	var b := float(main.p2.hp) / maxi(main.p2.max_hp, 1)
	if absf(a - b) < 0.005:
		winner = 2
		_show("TIME OVER", Color(0.85, 0.9, 1.0), "", "time")
		_extra("DRAW")
	else:
		winner = 0 if a > b else 1
		_show("TIME OVER", Color(0.85, 0.9, 1.0), _name(winner) + " WIN", "time")
	_voice(VOICE["time_over"])
	state_was_time = true
	state = TIME_OVER
	t = 0

func _queue_poses() -> void:
	var p := [main.p1, main.p2]
	poses = []
	if state_was_time:
		if winner == 2:
			poses.append([p, "timeup_lose"])
		else:
			poses.append([[p[winner]], "win"])
			poses.append(POSE_GAP)
			poses.append([[p[1 - winner]], "timeup_lose"])
	elif winner == 0 or winner == 1:
		poses.append([[p[winner]], "win"])
	posing = []
	pose_wait = 0

func _pose_free(f: Fighter) -> bool:
	return not f.ko and f.hitstun == 0 and f.blockstun == 0 and f.hitstop == 0 and f.stance != "air" \
		and f.held_by == null and f.holding == null and f.pattern in Fighter.GROUND_NEUTRAL

func _pose_tick() -> void:
	if pose_wait > 0:
		pose_wait -= 1
		return
	if not posing.is_empty():
		pose_t += 1
		for f in posing:
			var fr: Fighter = f
			if fr.pose_want != "" and _pose_free(fr):
				fr.set_pattern(fr.pose_want)
				fr.pose_want = ""
		var done := pose_t > POSE_MAX
		if not done:
			done = true
			for f in posing:
				var fr: Fighter = f
				if not fr.pose_done and not fr.ko:
					done = false
		if not done:
			return
		posing = []
	if poses.is_empty():
		return
	var nx = poses.pop_front()
	if nx is int:
		pose_wait = int(nx)
		return
	posing = nx[0]
	pose_t = 0
	for f in posing:
		var fr: Fighter = f
		fr.pose_done = not fr.has_pattern(String(nx[1]))
		fr.pose_want = "" if fr.pose_done else String(nx[1])

func _skip_pressed() -> bool:
	var hit := false
	for i in 2:
		var f: Fighter = [main.p1, main.p2][i]
		var now := 0
		if f.net_input >= 0:
			now = f.net_input >> 4
		elif f.bot == null and f.controlled:
			now = f.buffer.read_raw() >> 4
		if now & ~int(skip_held[i]):
			hit = true
		skip_held[i] = now
	return hit

func _skip_poses() -> void:
	poses = []; posing = []; pose_wait = 0
	hush = true
	for f: Fighter in Pair.all(main.p1, main.p2):
		f.pose_want = ""
		main.sfx.play_event({"bank": 4, "id": 0, "dir": f.char_dir})

func _poses_done() -> bool:
	return poses.is_empty() and posing.is_empty() and pose_wait == 0

func _match_end() -> void:
	var both: bool = wins[0] >= need and wins[1] >= need
	match_winner = 2 if both else (0 if wins[0] >= need else 1)
	if Main.fixed_cfg().is_empty():
		Profile.add_match("cpu" if Settings.vs_cpu else "local", match_winner == 0, wins[0], round_no)
	win_tex = _win_pose(0 if both else match_winner)
	win_tex2 = _win_pose(1) if both else null
	if both:
		_show("DRAW GAME", Color(0.85, 0.9, 1.0), "", "match")
		if not state_was_time:
			_voice(VOICE["draw"])
	else:
		_show("%s WIN" % _name(match_winner), Color(1.0, 0.9, 0.6), _char_name(match_winner), "match")
	_music("result")
	fade = 0.0
	state = MATCH_END
	t = 0

func _char_name(i: int) -> String:
	return Roster.title(main.p1_who if i == 0 else main.p2_who)


const FIGHT_OUT := 46
const OLD_OUT := 10
const FILL := Color(1, 0, 1)
const PAL := {
	"night": [Color(0.97, 0.97, 1.0), Color(0.60, 0.50, 1.0), Color(0.14, 0.22, 0.95)],
	"rose": [Color(1.0, 0.95, 0.97), Color(1.0, 0.52, 0.72), Color(0.80, 0.08, 0.30)],
	"gold": [Color(1.0, 0.99, 0.94), Color(1.0, 0.80, 0.38), Color(0.88, 0.32, 0.30)],
	"ice": [Color(0.97, 0.99, 1.0), Color(0.58, 0.84, 1.0), Color(0.18, 0.42, 0.95)],
}
const INK_DARK := Color(0.03, 0.02, 0.10)

static var _shader: Shader
static func _shimmer_shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """
shader_type canvas_item;
uniform float time = 0.0;
uniform vec3 c_hi : source_color = vec3(0.97, 0.97, 1.0);
uniform vec3 c_mid : source_color = vec3(0.60, 0.50, 1.0);
uniform vec3 c_lo : source_color = vec3(0.14, 0.22, 0.95);
uniform float y0 = 180.0;
uniform float y1 = 250.0;
uniform float slices = 0.0;
uniform float drift_k = 0.30;
varying vec4 vcol;
varying vec2 lpos;
void vertex() {
	vcol = COLOR;
	lpos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}
void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	if (slices > 0.0) {
		float band = floor(lpos.y / 3.0);
		if (fract(sin(band * 91.7 + 3.1) * 43758.5) < slices) discard;
	}
	if (vcol.r > 0.99 && vcol.g < 0.01 && vcol.b > 0.99) {
		float v = clamp((lpos.y - y0) / max(y1 - y0, 1.0), 0.0, 1.0);
		vec3 g = mix(c_hi, c_mid, smoothstep(0.08, 0.55, v));
		g = mix(g, c_lo, smoothstep(0.55, 1.0, v));
		float drift = 0.5 + 0.5 * sin(time * 1.4 + lpos.x * 0.017 - lpos.y * 0.011);
		g = mix(g, vec3(g.b * 0.45 + 0.1, g.g * 0.7 + g.b * 0.3, g.b), drift_k * drift);
		float s = lpos.x * 0.55 + lpos.y - time * 320.0;
		float sheen = pow(0.5 + 0.5 * sin(s * 0.021), 16.0);
		g = mix(g, vec3(1.0), sheen * 0.8);
		COLOR = vec4(g, tex.a * vcol.a * (0.74 + 0.26 * max(sheen, 1.0 - v)));
	} else {
		COLOR = tex * vcol;
	}
}
"""
	return _shader

func _match_sub() -> String:
	return "FIRST TO %d" % need if need > 1 else "ONE ROUND MATCH"

func _win_pose(side: int) -> Texture2D:
	var who: String = main.p1_who if side == 0 else main.p2_who
	var poses := []
	for d in [who, who.trim_suffix("_h").trim_suffix("_f")]:
		for k in 8:
			var path := "res://sprites/%s/cutin/win_%d.png" % [d, k]
			if ResourceLoader.exists(path) or Mods.exists(path):
				poses.append(path)
		if not poses.is_empty():
			break
	if poses.is_empty():
		return null
	var path: String = poses[Fighter.rng.randi() % poses.size()]
	return HiArt.texture(path) if Mods.exists(path) else load(path)

func _pal(m: ShaderMaterial, kind: String, y0: float, y1: float, slices: float) -> void:
	var p: Array = PAL["rose" if kind in ["ko", "rwin"] else ("ice" if kind == "time" else ("gold" if kind in ["ad", "la", "perfect"] else "night"))]
	m.set_shader_parameter("c_hi", p[0])
	m.set_shader_parameter("c_mid", p[1])
	m.set_shader_parameter("c_lo", p[2])
	m.set_shader_parameter("drift_k", 0.0 if kind in ["ad", "la", "perfect"] else 0.30)
	m.set_shader_parameter("y0", y0)
	m.set_shader_parameter("y1", y1)
	m.set_shader_parameter("slices", slices)
	m.set_shader_parameter("time", Time.get_ticks_msec() / 1000.0)

static func _eo(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return 1.0 - pow(1.0 - x, 3.0)

static func _hash(i: int) -> float:
	return fposmod(sin(i * 12.9898 + 4.1) * 43758.5453, 1.0)

func _text_w(font: Font, text: String, fs: float, track: float) -> float:
	var w := 0.0
	for ch in text:
		w += font.get_char_size(ch.unicode_at(0), int(fs)).x + fs * track
	return w - fs * track

func _letters(ci: CanvasItem, font: Font, text: String, x: float, base: float, fs: float, bt: float,
		t0: float, stagger: float, alpha: float, from := 2.6, fly := 8.0, scatter := 0.0, track := 0.05,
		spread := 0.0) -> float:
	var items := []
	var cx := x
	var mid := (text.length() - 1) / 2.0
	for i in text.length():
		var ch := text[i]
		var cw := font.get_char_size(ch.unicode_at(0), int(fs)).x
		var p := clampf((bt - t0 - i * stagger) / fly, 0.0, 1.0)
		if p > 0.0 and ch != " ":
			var e := _eo(p)
			var sc := lerpf(from, 1.0, e)
			var off := Vector2((_hash(i) - 0.5) * 2.0, (_hash(i + 17) - 0.5) * 1.4) * scatter * (1.0 - e)
			off.x += (i - mid) * spread
			var c := Vector2(cx + cw / 2.0, base - fs * 0.36) + off
			items.append([ch, c, cw, sc, alpha * pow(p, 0.6)])
		cx += cw + fs * track
	var size := int(round(fs))
	for pass_i in 3:
		for it in items:
			var pos := Vector2(it[1].x - float(it[2]) * float(it[3]) / 2.0, it[1].y + fs * 0.36 * float(it[3]))
			var a: float = float(it[4]) * _ink
			ci.draw_set_transform(pos, 0.0, Vector2.ONE * float(it[3]))
			match pass_i:
				0: ci.draw_char_outline(font, Vector2.ZERO, it[0], size, maxi(4, int(size * 0.075)), Color(INK_DARK, 0.85 * a))
				1: ci.draw_char_outline(font, Vector2.ZERO, it[0], size, maxi(2, int(size * 0.03)), Color(1, 1, 1, 0.95 * a))
				2: ci.draw_char(font, Vector2.ZERO, it[0], size, Color(FILL, a))
	ci.draw_set_transform(Vector2.ZERO)
	return cx - x - fs * track


var _ink := 1.0
var _warm := false

const WARM := [["round", "ROUND"], ["fight", "FIGHT"], ["ko", "K.O."], ["round", "FINAL ROUND"], ["time", "TIME OVER"],
	["rwin", "P1 CPU 2 DRAW WIN"], ["ad", "ARC DRIVE FINISH"], ["la", "LAST ARC FINISH"]]

func _warm_glyphs() -> void:
	_warm = true
	_ink = 0.0
	for w in WARM:
		_draw_banner(fx, w[0], w[1], _match_sub() if w[0] == "round" else "", 200, false)
	_ink = 1.0

func _draw_fx() -> void:
	if banner == "" and not _warm:
		_warm_glyphs()
	if banner != "":
		_draw_banner(fx, banner_kind, banner, banner_sub, banner_t, false)

func _draw_extra() -> void:
	if extra == "" or extra_t < EXTRA_SHOW:
		return
	var gone := 0.0 if state == KO or state == TIME_OVER else clampf(float(t) / OLD_OUT, 0.0, 1.0)
	if gone >= 1.0:
		return
	var fs := 72.0
	var base := 356.0
	_pal(fx_extra.material as ShaderMaterial, "perfect" if extra == "PERFECT" else "time", base - fs * 0.75, base, gone)
	var w := _text_w(font_tall, extra, fs, 0.12)
	_letters(fx_extra, font_tall, extra, W / 2 - w / 2, base, fs, extra_t - EXTRA_SHOW, 0, 2.0, 1.0 - gone * 0.6, 2.4, 9, 0.0, 0.12)

func _draw_old() -> void:
	if not old.is_empty() and old_t < OLD_OUT:
		_draw_banner(fx_old, old["kind"], old["text"], old["sub"], int(old["t"]) + old_t, true)

func _draw_banner(ci: CanvasItem, kind: String, text: String, sub: String, bt: int, leaving: bool) -> void:
	var m := ci.material as ShaderMaterial
	var sl := float(old_t) / OLD_OUT if leaving else 0.0
	var a := 1.0 - sl * 0.6
	match kind:
		"round":
			var fs := 84.0
			var base := 236.0
			_pal(m, kind, base - fs * 0.75, base, sl)
			var w := _letters(ci, font_tall, text, 34, base, fs, bt, 0, 3, a)
			if text == "ROUND":
				var nt := INTRO_NUM - INTRO_CALL
				_letters(ci, font_tall, str(round_no), 34 + w + fs * 0.22, base, fs, bt, nt, 0, a, 3.2, 9)
			_letters(ci, font_tall, sub, 34 + 330 - _text_w(font_tall, sub, 24, 0.08), base + 34, 24, bt, 12, 1.2, a, 1.8, 6, 0.0, 0.08)
		"fight":
			var fs := 128.0
			var base := 290.0
			var out := clampf((bt - FIGHT_OUT) / 12.0, 0.0, 1.0)
			_pal(m, kind, base - fs * 0.75, base, maxf(sl, out))
			var w := _text_w(font_tall, text, fs, 0.06)
			_letters(ci, font_tall, text, W / 2 - w / 2, base, fs, bt, 2, 0.7, a * (1.0 - out * 0.5), 1.7, 6, 0.0, 0.06, out * out * 26.0)
		"ko", "time":
			var fs := 132.0 if text == "K.O." else 96.0
			var base := 280.0 if text == "K.O." else 262.0
			_pal(m, kind, base - fs * 0.75, base, sl)
			var w := _text_w(font_tall, text, fs, 0.06)
			_letters(ci, font_tall, text, W / 2 - w / 2, base, fs, bt, 0, 1.5, a, 2.2, 7)
			if sub != "":
				var sw := _text_w(font_tall, sub, 30, 0.1)
				_letters(ci, font_tall, sub, W / 2 - sw / 2, base + 42, 30, bt, 14, 1.5, a, 1.6, 6, 0.0, 0.1)
		"ad", "la":
			var fs := 104.0
			var base := 236.0
			var head := text.trim_suffix(" FINISH")
			_pal(m, kind, base - fs * 0.75, base + 50, sl)
			var w := _text_w(font_tall, head, fs, 0.05)
			_letters(ci, font_tall, head, W / 2 - w / 2, base, fs, bt, 0, 1.5, a, 2.4, 8)
			var fw := _text_w(font_tall, "FINISH", 48, 0.55)
			_letters(ci, font_tall, "FINISH", W / 2 - fw / 2, base + 50, 48, bt, 16, 2.0, a, 2.0, 8, 0.0, 0.55)
		"rwin":
			var fs := 80.0
			var base := 236.0
			_pal(m, kind, base - fs * 0.75, base, sl)
			_letters(ci, font_tall, text, 34, base, fs, bt, 4, 2.5, a, 2.2, 8)
		"match":
			var words := ["DRAW", "GAME"] if match_winner == 2 else ["WINNER", _player_word(match_winner)]
			_pal(m, "night", 170, 268, sl)
			_letters(ci, font_win, words[0], 92, 206, 40, bt, 4, 1.6, a, 1.0, 14, 260, 0.08)
			_letters(ci, font_win, words[1], 150, 262, 64, bt, 10, 1.6, a, 1.0, 16, 320, 0.04)

func _player_word(i: int) -> String:
	if i == 1 and Settings.vs_cpu and Main.fixed_cfg().is_empty():
		return "CPU"
	return "PLAYER %d" % (i + 1)

func _draw_view() -> void:
	if banner != "":
		_draw_under(banner_kind, banner_t)
	if state == RESULT:
		_draw_result_bg()

func _draw_under(kind: String, bt: int) -> void:
	match kind:
		"round":
			var k := _eo((bt - 4) / 14.0)
			if k > 0.0:
				var x0 := 26.0
				var x1 := lerpf(x0, 380.0, k)
				var y := 246.0
				view.draw_line(Vector2(x0, y + 1), Vector2(x1, y + 1), Color(INK_DARK, 0.6), 3.0)
				view.draw_line(Vector2(x0, y), Vector2(x1, y), Color(1, 1, 1, 0.95), 1.5, true)
				if k < 1.0:
					_glow(Vector2(x1, y), 14.0, Color(1, 1, 1, 0.8))
		"fight":
			var f := clampf(1.0 - bt / 12.0, 0.0, 1.0)
			var c := Vector2(W / 2, 244)
			if f > 0.0:
				view.draw_rect(Rect2(0, 0, W, H), Color(1, 1, 1, 0.45 * f))
				_glow(c, lerpf(60, 260, 1.0 - f), Color(1, 1, 1, 0.9 * f))
			for r in 2:
				var rk := clampf((bt - 2 - r * 6) / 30.0, 0.0, 1.0)
				if rk > 0.0 and rk < 1.0:
					view.draw_arc(c, lerpf(50, 330, _eo(rk)), 0, TAU, 96, Color(0.85, 0.82, 1.0, 0.7 * (1.0 - rk)), 3.0 - rk * 2.0, true)
		"ko":
			var f := clampf(1.0 - bt / 10.0, 0.0, 1.0)
			if f > 0.0:
				view.draw_rect(Rect2(0, 0, W, H), Color(1, 0.9, 0.95, 0.35 * f))
			var rk := clampf(bt / 28.0, 0.0, 1.0)
			if rk < 1.0:
				view.draw_arc(Vector2(W / 2, 232), lerpf(40, 300, _eo(rk)), 0, TAU, 96, Color(1.0, 0.7, 0.8, 0.7 * (1.0 - rk)), 3.0, true)
		"ad", "la":
			var c := Vector2(W / 2, 214)
			var f := clampf(1.0 - bt / 14.0, 0.0, 1.0)
			if f > 0.0:
				view.draw_rect(Rect2(0, 0, W, H), Color(1, 0.95, 0.8, 0.45 * f))
				_glow(c, lerpf(80, 280, 1.0 - f), Color(1.0, 0.9, 0.65, 0.8 * f))
			for r in (2 if kind == "la" else 1):
				var rk := clampf((bt - r * 7) / 32.0, 0.0, 1.0)
				if rk > 0.0 and rk < 1.0:
					view.draw_arc(c, lerpf(50, 340, _eo(rk)), 0, TAU, 96, Color(1.0, 0.82, 0.5, 0.75 * (1.0 - rk)), 3.0 - rk * 2.0, true)
			var lk := _eo((bt - 10) / 16.0)
			if lk > 0.0:
				view.draw_line(Vector2(W / 2 - 230 * lk, 246), Vector2(W / 2 + 230 * lk, 246), Color(1.0, 0.9, 0.7, 0.85), 1.5, true)
		"rwin":
			var k := _eo(bt / 10.0)
			var x1 := lerpf(0.0, 420.0, k)
			var y0 := 168.0
			var y1 := 256.0
			view.draw_polygon(PackedVector2Array([Vector2(0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(0, y1)]),
				PackedColorArray([Color(INK_DARK, 0.75), Color(INK_DARK, 0.0), Color(INK_DARK, 0.0), Color(INK_DARK, 0.75)]))
			view.draw_line(Vector2(0, y1), Vector2(x1, y1), Color(1.0, 0.6, 0.75, 0.5 * k), 1.0, true)
		"match":
			var k := clampf(bt / 24.0, 0.0, 1.0)
			view.draw_rect(Rect2(0, 0, W, H), Color(0.04, 0.02, 0.10, 0.62 * k))
			var sx := lerpf(560.0, 300.0, _eo(bt / 60.0))
			_glow(Vector2(sx, 236), 120.0, Color(0.85, 0.8, 1.0, 0.22 * k))
			view.draw_arc(Vector2(sx, 236), 104, 0, TAU, 96, Color(1, 1, 1, 0.25 * k), 1.5, true)
			var lk := _eo((bt - 16) / 22.0)
			if lk > 0.0:
				var ly := 241.0
				view.draw_line(Vector2(0, ly), Vector2(W * lk, ly), Color(1, 1, 1, 0.7), 1.5, true)
				view.draw_line(Vector2(0, ly), Vector2(W * lk, ly), Color(0.7, 0.65, 1.0, 0.25), 6.0, true)
				_glow(Vector2(W * lk, ly), 22.0 * (1.0 - lk) + 6.0, Color(1, 1, 1, 0.9))

func _glow(c: Vector2, r: float, col: Color) -> void:
	for i in 6:
		var k := 1.0 - i / 6.0
		view.draw_circle(c, r * k, Color(col, col.a * 0.22), true, -1.0, true)


func _draw_result_bg() -> void:
	var a := clampf(t / 16.0, 0.0, 1.0)
	view.draw_rect(Rect2(0, 0, W, H), Color(0.03, 0.02, 0.08, 0.9 * a))
	var mc := Vector2(250, 210)
	_glow(mc, 210, Color(0.55, 0.45, 1.0, 0.25 * a))
	view.draw_arc(mc, 182, 0, TAU, 128, Color(0.8, 0.75, 1.0, 0.18 * a), 1.0, true)
	view.draw_arc(mc, 196, -PI * 0.9 + t * 0.004, -PI * 0.1 + t * 0.004, 64, Color(0.8, 0.75, 1.0, 0.3 * a), 1.0, true)
	var nm := _short_name(match_winner if match_winner != 2 else 0)
	var nm2 := _short_name(match_winner if match_winner != 2 else 1)
	var fs := 120
	var col := Color(0.42, 0.36, 1.0, 0.42 * a)
	var step := font_win.get_string_size(nm + "  ", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var off := fposmod(t * 0.9, step)
	view.draw_set_transform(Vector2(96, H + off), -PI / 2, Vector2.ONE)
	for i in 4:
		view.draw_string(font_win, Vector2(i * step - step, 0), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	var step2 := font_win.get_string_size(nm2 + "  ", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var off2 := fposmod(t * 0.9, step2)
	view.draw_set_transform(Vector2(W - 96, -off2), PI / 2, Vector2.ONE)
	for i in 4:
		view.draw_string(font_win, Vector2(i * step2 - step2, 0), nm2, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	view.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var k := _eo(t / 22.0)
	if HiArt.pending(win_tex) or HiArt.pending(win_tex2):
		pass
	elif win_tex2 != null:
		_pose(win_tex2, Vector2(lerpf(560, 470, k), 0), 0.82, a * 0.85, true)
		_pose(win_tex, Vector2(lerpf(-60, 30, k), 0), 0.82, a, false)
	elif win_tex != null:
		_pose(win_tex, Vector2(lerpf(-40, 250 - win_tex.get_width() * 0.47, k), 0), 0.94, a, false)
	var y0 := 352.0
	view.draw_polygon(PackedVector2Array([Vector2(0, y0 - 40), Vector2(W, y0 - 40), Vector2(W, H), Vector2(0, H)]),
		PackedColorArray([Color(0.02, 0.01, 0.06, 0), Color(0.02, 0.01, 0.06, 0), Color(0.02, 0.01, 0.06, 0.92 * a), Color(0.02, 0.01, 0.06, 0.92 * a)]))
	view.draw_line(Vector2(24, y0 + 6), Vector2(W - 24, y0 + 6), Color(0.8, 0.75, 1.0, 0.35 * a), 1.0, true)
	var tk := clampf((t - 14) / 14.0, 0.0, 1.0) * a
	if match_winner == 2:
		view.draw_string(font_serif, Vector2(28, y0 + 34), "DRAW GAME", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1, 1, 1, tk))
		view.draw_string(font_reg, Vector2(30, y0 + 56), "%s  —  %s" % [_char_name(0), _char_name(1)], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.8, 0.78, 0.95, tk))
	else:
		view.draw_string(font_serif, Vector2(28, y0 + 34), _char_name(match_winner), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1, 1, 1, tk))
		var jp := _jp_name(match_winner)
		if jp != "":
			view.draw_string(font_jp, Vector2(30, y0 + 56), jp, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.8, 0.75, 1.0, tk * 0.9))
	view.draw_string(font_big, Vector2(30, y0 + 86), "%s  %d — %d  %s" % [_name(0), wins[0], wins[1], _name(1)], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.75, 0.72, 0.9, tk))

func _pose(tex: Texture2D, pos: Vector2, sc: float, a: float, flip: bool) -> void:
	var sz := tex.get_size() * sc
	if flip:
		view.draw_set_transform(pos + Vector2(sz.x, 0), 0.0, Vector2(-1, 1))
		view.draw_texture_rect(tex, Rect2(Vector2.ZERO, sz), false, Color(1, 1, 1, a))
		view.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		view.draw_texture_rect(tex, Rect2(pos, sz), false, Color(1, 1, 1, a))

func _short_name(i: int) -> String:
	return Roster.result_name(main.p1_who if i == 0 else main.p2_who)

func _jp_name(i: int) -> String:
	return Roster.jp(main.p1_who if i == 0 else main.p2_who)

func _draw_top() -> void:
	if state == ROUND_END and t >= POSE_SKIP and not _poses_done() and Replay.cur == null:
		var s := Loc.t("Any attack button: skip")
		var w := font_reg.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		var a := 0.55 + 0.25 * sin(Time.get_ticks_msec() * 0.005)
		top.draw_string_outline(font_reg, Vector2(W - 16 - w, H - 14), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 3, Color(0.05, 0.03, 0.14, 0.8 * a))
		top.draw_string(font_reg, Vector2(W - 16 - w, H - 14), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 1, 1, a))
	if state == RESULT and Replay.cur == null and not (Net.in_match() and (Net.cur.me() < 0 or Net.cur.rotating())):
		_draw_result_menu()
	if fade > 0.0:
		_draw_wipe(fade)

func _draw_result_menu() -> void:
	var a := clampf((t - 20) / 12.0, 0.0, 1.0)
	if a <= 0.0:
		return
	var r := Rect2(392, 368, 226, 92)
	top.draw_rect(r, Color(0.04, 0.03, 0.12, 0.82 * a))
	top.draw_rect(r, Color(0.85, 0.8, 1.0, 0.45 * a), false, 1.0)
	top.draw_line(r.position + Vector2(14, 0), r.position + Vector2(14, r.size.y), Color(0.85, 0.8, 1.0, 0.3 * a), 1.0)
	top.draw_set_transform(r.position + Vector2(10, r.size.y - 8), -PI / 2, Vector2.ONE)
	top.draw_string(font_reg, Vector2.ZERO, "RESULT", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.85, 0.8, 1.0, 0.7 * a))
	top.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for i in RESULT_ROWS.size():
		var y := r.position.y + 26 + i * 24
		var on := i == result_sel
		var x := r.position.x + 28
		if on:
			top.draw_polygon(PackedVector2Array([Vector2(x - 8, y - 15), Vector2(r.end.x - 6, y - 15), Vector2(r.end.x - 6, y + 6), Vector2(x - 8, y + 6)]),
				PackedColorArray([Color(VIOLET, 0.75 * a), Color(VIOLET, 0.0), Color(VIOLET, 0.0), Color(VIOLET, 0.75 * a)]))
			top.draw_colored_polygon(PackedVector2Array([Vector2(x - 6, y - 9), Vector2(x - 2, y - 5), Vector2(x - 6, y - 1)]), Color(1, 1, 1, a))
		top.draw_string(font_reg, Vector2(x + 4, y), Loc.t("To the room" if i == 2 and Net.in_match() and Net.cur.room() else RESULT_ROWS[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
			Color(1, 1, 1, a) if on else Color(0.62, 0.6, 0.78, a))

func _draw_wipe(k: float) -> void:
	if k >= 1.0:
		top.draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0))
		return
	var opening := state == OPENING or state == INTRO
	var band := 0.3
	var cell := 32.0
	for gy in int(H / cell) + 2:
		for gx in int(W / cell) + 2:
			var c := Vector2(gx * cell, gy * cell)
			var d := (c.x + c.y) / (W + H)
			if opening:
				d = 1.0 - d
			var s := clampf((k * (1.0 + band) - d) / band, 0.0, 1.0)
			if s <= 0.0:
				continue
			var r := cell * s
			top.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]), Color(0, 0, 0))
