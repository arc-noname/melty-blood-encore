class_name EffectView
extends Node2D

const LAYER_NONE := 100
const FIGHTER_LAYER_MIN := 0x71
const FIGHTER_LAYER_MAX := 0x80
const PORTRAIT_LAYER := 0x32
enum Tier { BACKDROP, UNDER, BELOW_OWNER, ABOVE_OWNER, OVER, TOP }
const LAYER_TOP := 0x1CC

var fighter: Fighter
var world_space := false
var tier := Tier.OVER
var _sub: Node2D
var _top: Node2D
enum Pass { BASE, SUB, TOP }

static func layer(p: int, owner: int) -> int:
	if p == 1: return 0x8F
	if p == 2: return 0x62
	if p < 13: return 0x90 - p
	if p < 23: return 0x7D - p
	if p == 23: return owner + 1
	if p == 24: return owner - 1
	if p == 25: return 0x0F
	return 0x90

static func tier_of(ly: int, owner: int) -> Tier:
	if ly < PORTRAIT_LAYER: return Tier.BACKDROP
	if ly < FIGHTER_LAYER_MIN: return Tier.UNDER
	if ly >= LAYER_TOP: return Tier.TOP
	if ly > FIGHTER_LAYER_MAX: return Tier.OVER
	return Tier.BELOW_OWNER if ly < owner else Tier.ABOVE_OWNER

func _ready() -> void:
	z_index = -5 if tier == Tier.BACKDROP else -1 if tier == Tier.UNDER else (12 if tier == Tier.TOP else 1 if tier == Tier.OVER else 0)
	material = fx_material(false)
	_sub = Node2D.new()
	_sub.material = fx_material(true)
	_sub.draw.connect(func(): _draw_items(_sub, Pass.SUB))
	add_child(_sub)
	_top = Node2D.new()
	_top.material = fx_material(false)
	_top.draw.connect(func(): _draw_items(_top, Pass.TOP))
	add_child(_top)

const DIGITS := ["カウント番号"]

static func fx_material(sub: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SpriteSkin.fx_shader(sub)
	return m

func queue_redraw_all() -> void:
	queue_redraw()
	if _sub != null:
		_sub.queue_redraw()
		_top.queue_redraw()

func _draw() -> void:
	_draw_items(self, Pass.BASE)

func _draw_shadows(ci: CanvasItem, skin: SpriteSkin) -> void:
	for e in fighter.effects:
		if not e.get("shadow", false) or bool(e["follow"]) == world_space or e.get("screen", false):
			continue
		var lf: Dictionary = fighter.data["patterns"][e["pat"]]["frames"][e["fi"]]
		var ref = lf.get("spr", null)
		if ref == null:
			continue
		var fr := skin.frames(int(ref[0]))
		var i := int(ref[1])
		if i < 0 or i >= fr.size() or not skin.has_spr(int(fr[i]["spr"])):
			continue
		var f: Dictionary = fr[i].duplicate()
		f["rgb"] = [0, 0, 0]; f["add"] = false
		f["alpha"] = float(f.get("alpha", 1.0)) * FighterView.SHADOW_COLOR.a
		var wp := (Vector2(e["x"], e["y"]) / float(Fighter.UNITS)).round()
		var fc := float(e["facing"])
		skin.draw_fx(ci, Transform2D(0.0, wp if world_space else wp - fighter.position) \
			* Transform2D(Vector2(1, 0), Vector2(FighterView.SHADOW_SHEAR, -FighterView.SHADOW_SQUASH), Vector2(0, -wp.y)) \
			* Transform2D(0.0, Vector2(fc, 1.0), 0.0, Vector2.ZERO) \
			* Transform2D(float(e.get("rot", 0.0)) * TAU, Vector2(e.get("sx", 1.0), e.get("sy", 1.0)), 0.0, Vector2.ZERO) \
			* Transform2D(0.0, Vector2(fc, 1.0), 0.0, Vector2.ZERO) * SpriteSkin.layer_xform(Vector2.ZERO, fc, f), f)

func _draw_items(ci: CanvasItem, step: Pass) -> void:
	if fighter == null or fighter.view.skin == null or not fighter.view.use_sprites:
		return
	var skin: SpriteSkin = fighter.view.skin
	skin.apply_palette(ci.material as ShaderMaterial, fighter.view.pal_row)
	var list: Array = []
	for e in fighter.effects:
		if bool(e["follow"]) == world_space or fighter.effect_gone(e):
			continue
		var ly := int(e.get("layer", LAYER_NONE))
		if tier_of(ly, fighter.draw_layer) != tier:
			continue
		list.append([ly, -int(e.get("slot", 0)), e])
	if tier == Tier.UNDER and step == Pass.BASE:
		_draw_shadows(ci, skin)
	list.sort_custom(func(p, q): return p[0] < q[0] or (p[0] == q[0] and p[1] < q[1]))
	var above := false
	for it in list:
		var e: Dictionary = it[2]
		var lf: Dictionary = fighter.data["patterns"][e["pat"]]["frames"][e["fi"]]
		var ref = lf.get("spr", null)
		if ref == null:
			continue
		var fr := skin.frames(int(ref[0]))
		var i := int(ref[1])
		if i < 0 or i >= fr.size():
			continue
		var f: Dictionary = fr[i]
		var sub: bool = f.get("sub", false)
		above = above or sub
		if step != (Pass.SUB if sub else Pass.TOP if above else Pass.BASE):
			continue
		if f.get("interp", false):
			f = SysFx.tween(fighter.data["patterns"][e["pat"]]["frames"], e, f, fr)
		if not skin.has_spr(int(f["spr"])):
			continue
		var wp := Vector2(e["x"], e["y"]) / float(Fighter.UNITS)
		var grow := 1.0
		if e.get("screen", false):
			var at := Vector2(Main.SCREEN_W / 2.0, Main.FLOOR_Y) + Vector2(int(e["dx"]), int(e["dy"])) / float(Fighter.UNITS)
			wp = (at.round() - Fighter.view_pos) / Fighter.view_zoom
			grow = 1.0 / Fighter.view_zoom
		else:
			wp = wp.round()
		var local := wp if world_space else wp - fighter.position
		var fc := 1.0 if DIGITS.has(fighter.data["patterns"][e["pat"]].get("name_jp", "")) else float(e["facing"])
		skin.draw_fx(ci, Transform2D(0.0, Vector2(grow * fc, grow), 0.0, local) \
			* Transform2D(float(e.get("rot", 0.0)) * TAU, Vector2(e.get("sx", 1.0), e.get("sy", 1.0)), 0.0, Vector2.ZERO) \
			* Transform2D(0.0, Vector2(fc, 1.0), 0.0, Vector2.ZERO) * SpriteSkin.layer_xform(Vector2.ZERO, fc, f), f)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
