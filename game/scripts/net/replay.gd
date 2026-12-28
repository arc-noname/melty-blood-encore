class_name Replay
extends RefCounted

const EXT := "encore"
const VERSION := 1
const TICKS_MAX := 60 * 60 * 60
const FILE_MAX := 4 << 20
const HEAD_MAX := 32768
const SUM_EVERY := 60

static var cur: Replay = null
static var back := false
static var last_path := ""
static var test_dir := ""
static var why := ""

var cfg := {}
var nick := ["P1", "P2"]
var avatar := ["", ""]
var me := -1
var date := 0                        # unix
var build := ""
var chars := ["", ""]
var rules := {}
var winner := -1
var wins := [0, 0]
var marks: Array = []
var a := PackedByteArray()
var b := PackedByteArray()
var sums := PackedInt64Array()
var path := ""

func ticks() -> int:
	return mini(a.size(), b.size())

func seconds() -> int:
	return ticks() / 60


func to_bytes() -> PackedByteArray:
	var n := ticks()
	var head := JSON.stringify({"p1": cfg["p1"], "p2": cfg["p2"], "pal": cfg["pal"], "stage": cfg["stage"], "seed": cfg["seed"], "seed0": cfg["seed0"],
		"rounds": cfg["rounds"], "time": cfg["time"], "nick": nick, "avatar": avatar, "me": me, "date": date, "build": build, "chars": chars,
		"rules": rules, "winner": winner, "wins": wins, "marks": marks, "ticks": n}).to_utf8_buffer()
	var raw := a.slice(0, n)
	raw.append_array(b.slice(0, n))
	var z := raw.compress(FileAccess.COMPRESSION_DEFLATE)
	var o := StreamPeerBuffer.new()
	o.put_data("MBER".to_ascii_buffer())
	o.put_u8(VERSION)
	o.put_u32(head.size()); o.put_data(head)
	o.put_u32(n); o.put_u32(z.size()); o.put_data(z)
	o.put_u32(sums.size())
	for s in sums:
		o.put_64(s)
	var out := o.data_array
	out.append_array(_md5(out))
	return out

static func _md5(d: PackedByteArray) -> PackedByteArray:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_MD5)
	h.update(d)
	return h.finish()

static func parse(d: PackedByteArray, head_only := false) -> Replay:
	why = Loc.t("This is not a replay of this game.")
	if d.size() < 40 or d.size() > FILE_MAX or d.slice(0, 4) != "MBER".to_ascii_buffer():
		return null
	if d[4] != VERSION:
		why = Loc.t("This replay is from another version of the game and can't be opened.")
		return null
	why = Loc.t("The replay file is damaged.")
	if _md5(d.slice(0, d.size() - 16)) != d.slice(d.size() - 16):
		return null
	var end := d.size() - 16
	var hn := d.decode_u32(5)
	if hn > HEAD_MAX or 9 + hn + 12 > end:
		return null
	var js := JSON.new()
	if js.parse(d.slice(9, 9 + hn).get_string_from_utf8()) != OK or not js.data is Dictionary:
		return null
	var r := Replay.new()
	if not r._head(js.data):
		return null
	var at := 9 + hn
	var n := d.decode_u32(at)
	var zn := d.decode_u32(at + 4)
	at += 8
	if n < 1 or n > TICKS_MAX or at + zn + 4 > end:
		return null
	r.marks = r.marks.filter(func(m): return m >= 0 and m < n)
	if head_only:
		r.a.resize(n); r.b.resize(n)
		return r
	var raw := d.slice(at, at + zn).decompress(n * 2, FileAccess.COMPRESSION_DEFLATE)
	if raw.size() != n * 2:
		return null
	r.a = raw.slice(0, n)
	r.b = raw.slice(n)
	for side: PackedByteArray in [r.a, r.b]:
		for k in n:
			if side[k] & 15 < 1 or side[k] & 15 > 9:
				return null
	at += zn
	var sn := d.decode_u32(at)
	at += 4
	if sn > n / SUM_EVERY + 1 or at + sn * 8 != end:
		return null
	r.sums = d.slice(at, end).to_int64_array()
	return r

static func _i(d: Dictionary, k: String, lo: int, hi: int, def := 0) -> int:
	var v = d.get(k, def)
	return clampi(int(v), lo, hi) if v is int or v is float and is_finite(v) else def

static func _pair(d: Dictionary, k: String, def: Variant) -> Array:
	var v = d.get(k)
	return v if v is Array and v.size() == 2 else [def, def]

func _head(d: Dictionary) -> bool:
	for k in ["p1", "p2"]:
		var w := str(d.get(k, ""))
		if w.length() > 40 or not w.is_valid_ascii_identifier():
			return false
		cfg[k] = w
	cfg["pal"] = _pair(d, "pal", 0).map(func(x): return clampi(int(x), 0, 255) if x is int or x is float and is_finite(x) else 0)
	cfg["stage"] = Mods.clean(d.get("stage", ""), 40)
	cfg["seed"] = _i(d, "seed", 0, 0xFFFFFFFF)
	cfg["seed0"] = _i(d, "seed0", 0, 0xFFFFFFFF, cfg["seed"])
	cfg["rounds"] = _i(d, "rounds", 1, 5, 2)
	cfg["time"] = _i(d, "time", 0, 99, 99)
	nick = _pair(d, "nick", "?").map(func(x): return Profile.clean_nick(str(x).left(64)))
	avatar = _pair(d, "avatar", "").map(func(x): return str(x).left(16) if str(x).left(16).is_valid_filename() else "")
	chars = _pair(d, "chars", "").map(func(x): return Mods.clean(x, 12))
	me = _i(d, "me", -1, 1, -1)
	date = _i(d, "date", 0, 1 << 40)
	build = Mods.clean(d.get("build", ""), 12)
	winner = _i(d, "winner", -1, 2, -1)
	wins = _pair(d, "wins", 0).map(func(x): return clampi(int(x), 0, 9) if x is int or x is float and is_finite(x) else 0)
	var ms = d.get("marks")
	marks = ms.slice(0, 32).filter(func(x): return x is int or x is float and is_finite(x)).map(func(x): return int(x)) if ms is Array else []
	marks.sort()
	var rl = d.get("rules")
	if rl is Dictionary and rl.size() <= 64:
		for id in rl:
			if rl[id] is Array and rl[id].size() == 3:
				rules[Mods.clean(id, 40)] = [Mods.clean(rl[id][0], 40), Mods.clean(rl[id][1], 12), Mods.clean(rl[id][2], 12)]
	return true

static func open(p: String, head_only := false) -> Replay:
	var f := FileAccess.open(p, FileAccess.READ)
	why = Loc.t("Couldn't open the file.")
	if f == null:
		return null
	if f.get_length() > FILE_MAX:
		why = Loc.t("This is not a replay of this game.")
		return null
	var r := parse(f.get_buffer(f.get_length()), head_only)
	if r != null:
		r.path = p
	return r


static func dir() -> String:
	return test_dir if test_dir != "" else ProjectSettings.globalize_path("user://replays")

static func _may_write() -> bool:
	var loop := Engine.get_main_loop()
	return test_dir != "" or not Settings.read_only and (loop == null or loop.get_script() == null)

func save() -> String:
	if ticks() < 1 or not _may_write():
		return ""
	DirAccess.make_dir_recursive_absolute(dir())
	var d := Time.get_datetime_dict_from_unix_time(date + _zone())
	var nm := "%04d-%02d-%02d_%02d-%02d-%02d_%s_%s" % [d["year"], d["month"], d["day"], d["hour"], d["minute"], d["second"], cfg["p1"], cfg["p2"]]
	path = _free(nm)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("replay not saved: %s" % error_string(FileAccess.get_open_error()))
		return ""
	f.store_buffer(to_bytes())
	return path

static func _zone() -> int:
	return int(Time.get_time_zone_from_system()["bias"]) * 60

static func _free(nm: String) -> String:
	var p := dir().path_join(nm + "." + EXT)
	var k := 2
	while FileAccess.file_exists(p):
		p = dir().path_join("%s_%d.%s" % [nm, k, EXT])
		k += 1
	return p

static func install(src: String) -> String:
	var r := open(src)
	if r == null:
		return why
	var nm := src.get_file().get_basename().validate_filename().left(80)
	if nm == "":
		nm = "replay"
	var h := FileAccess.get_md5(src)
	for p in files():
		if FileAccess.get_md5(p) == h:
			last_path = p
			return Loc.t("This replay is already in the list.")
	if not _may_write():
		return Loc.t("Couldn't open the file.")
	DirAccess.make_dir_recursive_absolute(dir())
	var to := _free(nm)
	if DirAccess.copy_absolute(src, to) != OK:
		return Loc.t("Couldn't copy the file.")
	last_path = to
	return ""

static func files() -> Array:
	return Array(DirAccess.get_files_at(dir())).filter(func(f: String): return f.get_extension().to_lower() == EXT).map(func(f): return dir().path_join(f))

static func list() -> Array:
	var out := files().map(func(p): return open(p, true)).filter(func(r): return r != null)
	out.sort_custom(func(x, y): return x.date > y.date)
	return out

func when() -> String:
	var d := Time.get_datetime_dict_from_unix_time(date + _zone())
	return "%02d.%02d.%04d  %02d:%02d" % [d["day"], d["month"], d["year"], d["hour"], d["minute"]]


func blocked() -> String:
	for w: String in [cfg["p1"], cfg["p2"]]:
		if not Net.who_ok(w):
			return Loc.t("Your game doesn't have the fighter \"%s\": you need the mod with them.") % w
	var mine: Dictionary = ModNet.info()["rules"]
	for id in rules:
		if not mine.has(id):
			return Loc.t("This match was played with the mod \"%s\" (%s): turn it on.") % [rules[id][0], rules[id][1]]
	for id in mine:
		if not rules.has(id):
			return Loc.t("This match was played without the mod \"%s\": turn it off.") % mine[id][0]
	return ""

func doubtful() -> bool:
	var mine: Dictionary = ModNet.info()["rules"]
	return build != Net.build_id() or chars[0] != Net.char_id(cfg["p1"]) or chars[1] != Net.char_id(cfg["p2"]) \
		or rules.keys().any(func(id): return mine.has(id) and mine[id][2] != rules[id][2])

func start() -> void:
	cur = self
	last_path = path
	Main.mode = "versus"
	Main.menu_p1 = cfg["p1"]
	Main.menu_p2 = cfg["p2"]
	Main.menu_pal = cfg["pal"].duplicate()
	Main.menu_stage = cfg["stage"]
