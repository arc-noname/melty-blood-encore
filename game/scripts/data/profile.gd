class_name Profile
extends RefCounted

const PATH := "user://profile.cfg"
const DIR := "res://sprites/avatars/"
const NICK_MAX := 14
const DEFAULT_NICK := "Player"
const DEFAULT_AVATAR := "07_0"
const KINDS := {"online": "Online", "cpu": "Vs CPU", "local": "Local 2P"}
const FIELDS := ["matches", "wins", "rounds", "rounds_won"]

static var nick := DEFAULT_NICK
static var avatar := DEFAULT_AVATAR
static var stats := {}
static var test_path := ""
static var _loaded := false
static var _tex := {}

static func ensure() -> void:
	if not _loaded:
		load_file()

static func load_file() -> void:
	_loaded = true
	nick = Loc.t(DEFAULT_NICK)
	avatar = DEFAULT_AVATAR
	stats = {}
	var cf := ConfigFile.new()
	var ok := cf.load(_path()) == OK
	if ok:
		nick = clean_nick(str(cf.get_value("profile", "nick", nick)))
		avatar = str(cf.get_value("profile", "avatar", avatar))
	relang()
	for k in KINDS:
		stats[k] = {}
		for f in FIELDS:
			stats[k][f] = maxi(int(cf.get_value("stats_" + k, f, 0)), 0) if ok else 0

static func relang() -> void:
	if nick in [DEFAULT_NICK, "Player"]:
		nick = Loc.t(DEFAULT_NICK)

static func _path() -> String:
	return test_path if test_path != "" else PATH

static func save() -> void:
	var loop := Engine.get_main_loop()
	if test_path == "" and loop != null and loop.get_script() != null:
		return
	var cf := ConfigFile.new()
	cf.set_value("profile", "nick", nick)
	cf.set_value("profile", "avatar", avatar)
	for k in KINDS:
		for f in FIELDS:
			cf.set_value("stats_" + k, f, stats[k][f])
	var e := cf.save(_path())
	if e != OK:
		push_warning("profile not saved: %s" % error_string(e))

static func clean_nick(s: String) -> String:
	var out := ""
	for c in s:
		if c.unicode_at(0) >= 32 and c.unicode_at(0) != 127:
			out += c
	out = out.strip_edges().left(NICK_MAX).strip_edges()
	return out if out != "" else Loc.t(DEFAULT_NICK)

static func set_nick(s: String) -> void:
	ensure()
	nick = clean_nick(s)
	save()

static func set_avatar(id: String) -> void:
	ensure()
	avatar = id
	save()

static func add_match(kind: String, won: bool, rounds_won: int, rounds: int) -> void:
	ensure()
	var s: Dictionary = stats[kind]
	s["matches"] += 1
	s["wins"] += 1 if won else 0
	s["rounds"] += rounds
	s["rounds_won"] += rounds_won
	save()

static func total() -> Dictionary:
	ensure()
	var out := {}
	for f in FIELDS:
		out[f] = 0
		for k in KINDS:
			if k != "cpu":
				out[f] += stats[k][f]
	return out

static func percent(part: int, whole: int) -> String:
	return "%d%%" % roundi(100.0 * part / whole) if whole > 0 else "—"


static func avatars() -> Array:
	var p := DIR + "avatars.json"
	if not Mods.exists(p):
		return []
	var v = Mods.json(p)
	if not v is Array:
		return []
	v.sort_custom(func(a, b): return a["id"] < b["id"])
	return v

static func forget_icons() -> void:
	_tex.clear()

static func texture(id: String) -> Texture2D:
	if not _tex.has(id):
		var p := DIR + id + ".png"
		var img: Image = Image.load_from_file(Mods.file(p)) if id.is_valid_filename() and Mods.exists(p) else null
		_tex[id] = ImageTexture.create_from_image(img) if img != null else null
	return _tex[id]

static func draw_avatar(ci: CanvasItem, r: Rect2, id: String, font: Font, a := 1.0, edge := Color(0.80, 0.72, 1.0), who := nick) -> void:
	ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([Color(0.46, 0.36, 0.80, a), Color(0.34, 0.26, 0.66, a), Color(0.13, 0.10, 0.30, a), Color(0.17, 0.13, 0.38, a)]))
	var tex := texture(id)
	if tex != null:
		ci.draw_texture_rect(tex, r, false, Color(1, 1, 1, a))
	else:
		var fs := int(r.size.y * 0.5)
		ci.draw_string(font, Vector2(r.position.x, r.position.y + r.size.y * 0.68), who.left(1).to_upper(), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, Color(1, 1, 1, a))
	ci.draw_rect(r, Color(edge, edge.a * a), false, 1.0)
