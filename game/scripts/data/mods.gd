class_name Mods
extends RefCounted
##

const FOLDERS := ["chars", "sprites", "movelist", "stages", "music", "ui_music", "lang"]
const CFG := "user://mods.cfg"
const CATS := {
	"fighters": ["Characters", ["fighter", "characters", "character", "chars"]],
	"stages": ["Stages|mods", ["stage", "maps", "map"]],
	"music": ["Music and sound", ["sound", "sounds", "audio"]],
	"other": ["Other", []],
}
const SORTS := ["cat", "name", "on"]

class Mod extends RefCounted:
	var id := ""
	var name := ""
	var version := "1.0"
	var author := ""
	var desc := ""
	var texts := {}
	var dir := ""
	var priority := 0
	var needs: Array = []
	var script_file := ""
	var rules := true
	var on := false
	var category := "other"
	var error := ""
	var files := {}
	var stages: Array = []
	var fighters: Array = []
	var runner: RefCounted

	func title() -> String: return Loc.of(texts, "name")
	func about() -> String: return Loc.of(texts, "desc")

static var list: Array[Mod] = []
static var root := ""
static var _cfg_path := CFG
static var view_cat := ""
static var view_sort := "cat"
static var _files := {}
static var _owner := {}
static var _patches := {}
static var stamp := 0
static var _dirs := {}

const LINKS := "res://links.json"
static var _links := {}
static var _at: Array = []

static func _static_init() -> void:
	if FileAccess.file_exists(LINKS):
		var d = _parse(LINKS)
		if d is Dictionary:
			_links = d["files"]
			_at = d["at"]
		var at := ProjectSettings.globalize_path("res://packs/")
		for f in DirAccess.get_files_at(at):
			if f.get_extension() == "pck" and not ProjectSettings.load_resource_pack(at + f, false):
				push_error("cannot open packs/" + f)
	root = _find_root()
	scan()

static func _find_root() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mods="):
			_cfg_path = ""
			return _slash(a.substr(7))
	for a in OS.get_cmdline_args():
		if a.contains("tests/"):
			return ""
	return _slash(ProjectSettings.globalize_path("res://").path_join("../mods").simplify_path())

static func _slash(p: String) -> String:
	return p if p == "" or p.ends_with("/") else p + "/"


static func _key(p: String) -> String:
	return p.trim_prefix("res://").to_lower()

static func file(p: String) -> String:
	if not _files.is_empty():
		var f = _files.get(_key(p))
		if f != null:
			return f
	return own(p)

static func exists(p: String) -> bool:
	return _files.has(_key(p)) or own_exists(p)

static func own(p: String) -> String:
	var l = _link(p)
	if l == null:
		return ProjectSettings.globalize_path(p)
	return "res://" + (l if l is String else String(_at[int(l)]).replace("*", p.get_file().get_basename().to_lower()))

static func own_exists(p: String) -> bool:
	return _link(p) != null or FileAccess.file_exists(p)

static func _link(p: String) -> Variant:
	if _links.is_empty():
		return null
	var k := _key(p)
	var d = _links.get(k.get_base_dir())
	return d.get(k.get_file()) if d != null else null

static func replaced(p: String) -> bool:
	return _files.has(_key(p)) and own_exists(p)

static func json(p: String) -> Variant:
	var d = _parse(file(p)) if exists(p) else null
	for f: String in _patches.get(_key(p), []):
		var x = _parse(f)
		if x != null and d != null:
			d = patch(d, x)
	return d

static func _parse(abs: String) -> Variant:
	var js := JSON.new()
	if js.parse(FileAccess.get_file_as_string(abs)) != OK:
		push_error("%s: line %d: %s" % [abs, js.get_error_line() + 1, js.get_error_message()])
		return null
	return js.data

static func patch(base: Variant, p: Variant) -> Variant:
	if not p is Dictionary:
		return p
	if base is Array:
		for k: String in p:
			if k == "+":
				base.append_array(p[k] if p[k] is Array else [p[k]])
			elif k.is_valid_int() and int(k) >= 0 and int(k) < base.size():
				base[int(k)] = patch(base[int(k)], p[k])
		return base
	var out: Dictionary = base if base is Dictionary else {}
	for k: String in p:
		if p[k] == null:
			out.erase(k)
		else:
			out[k] = patch(out.get(k), p[k])
	return out

static func files(dir: String) -> PackedStringArray:
	var at := dir if _links.is_empty() else ProjectSettings.globalize_path(dir)
	var out := DirAccess.get_files_at(at) if DirAccess.dir_exists_absolute(at) else PackedStringArray()
	var l: Dictionary = _links.get(_key(dir).trim_suffix("/"), {})
	for n: String in l:
		out.append(l[n].get_file() if l[n] is String and l[n].get_file().to_lower() == n else n)
	return _names(dir, false, out)

static func dirs(dir: String) -> PackedStringArray:
	return _names(dir, true, DirAccess.get_directories_at(dir) if DirAccess.dir_exists_absolute(dir) else PackedStringArray())

static func _names(dir: String, want_dir: bool, out: PackedStringArray) -> PackedStringArray:
	var more: Dictionary = _dirs.get(_key(dir).trim_suffix("/"), {})
	if more.is_empty():
		return out
	var low := {}
	for n in out:
		low[n.to_lower()] = true
	for n: String in more:
		if more[n] == want_dir and not low.has(n.to_lower()):
			out.append(n)
	return out

static func md5(p: String, vanilla := false) -> String:
	if vanilla:
		return FileAccess.get_md5(p) if FileAccess.file_exists(p) else ""
	var h := FileAccess.get_md5(file(p)) if exists(p) else ""
	for f: String in _patches.get(_key(p), []):
		h += FileAccess.get_md5(f)
	return h


static func scan() -> void:
	var old := list
	list = []
	if root == "" or not DirAccess.dir_exists_absolute(root):
		_index()
		return
	var seen := {}
	for n in DirAccess.get_directories_at(root):
		if n.begins_with(".") or n.begins_with("_"):
			continue
		var m := _read(root + n + "/", n)
		if m.error == "" and seen.has(m.id):
			m.error = Loc.t("A mod with the id \"%s\" already exists: folder %s.") % [m.id, seen[m.id]]
		seen[m.id] = n
		for o in old:
			if o.dir == m.dir:
				m.runner = o.runner
		list.append(m)
	list.sort_custom(func(a, b): return a.priority < b.priority if a.priority != b.priority else a.id < b.id)
	var cf := ConfigFile.new()
	if _cfg_path != "":
		cf.load(_cfg_path)
	var off = cf.get_value("mods", "off", [])
	var on = cf.get_value("mods", "on", [])
	if cf.has_section("view"):
		view_cat = str(cf.get_value("view", "cat", ""))
		view_sort = str(cf.get_value("view", "sort", "cat"))
	if not CATS.has(view_cat):
		view_cat = ""
	if not view_sort in SORTS:
		view_sort = "cat"
	for m in list:
		m.on = m.error == "" and (_cfg_path == "" or (m.id in on if m.script_file != "" else not m.id in off))
	_index()

static func _read(dir: String, folder: String) -> Mod:
	var m := Mod.new()
	m.dir = dir
	m.id = folder.to_lower()
	m.name = folder
	m.texts = {"name": folder}
	if not FileAccess.file_exists(dir + "mod.json"):
		m.error = Loc.t("mod.json is missing.")
		return m
	var js := JSON.new()
	if js.parse(FileAccess.get_file_as_string(dir + "mod.json")) != OK or not js.data is Dictionary:
		m.error = Loc.t("mod.json, line %d: %s") % [js.get_error_line() + 1, js.get_error_message()]
		return m
	var d: Dictionary = js.data
	m.id = str(d.get("id", m.id)).to_lower()
	m.name = clean(d.get("name", folder), 40)
	m.version = clean(d.get("version", "1.0"), 12)
	m.author = clean(d.get("author", ""), 40)
	m.desc = clean(d.get("desc", ""), 300)
	m.texts = {"name": m.name, "desc": m.desc}
	for k: String in d:
		if (k.begins_with("name_") or k.begins_with("desc_")) and str(d[k]) != "":
			m.texts[k] = clean(d[k], 40 if k.begins_with("name_") else 300)
	m.priority = int(d.get("priority", 0)) if d.get("priority", 0) is float else 0
	if d.get("needs") is Array:
		m.needs = d["needs"].map(func(x): return str(x).to_lower())
	m.rules = bool(d.get("rules", true))
	if m.id.length() > 40 or not RegEx.create_from_string("^[a-z0-9_-]+$").search(m.id):
		m.error = Loc.t("id \"%s\": Latin letters, digits, \"_\" and \"-\" only, up to 40 characters.") % m.id.left(40)
		return m
	if str(d.get("script", "")) != "":
		m.script_file = str(d["script"])
		if not m.script_file.is_valid_filename() or not FileAccess.file_exists(dir + m.script_file):
			m.error = Loc.t("The file \"%s\" from the script field is missing.") % m.script_file.left(40)
			return m
	for f: String in FOLDERS:
		_walk(m, f)
	var who := {}
	for k: String in m.files:
		var a := k.split("/")
		if a[0] == "stages" and a.size() == 3 and a[2] == "stage.json":
			m.stages.append(String(m.files[k]).get_base_dir().get_file())
		elif a[0] == "chars" and a.size() == 2:
			who[a[1].get_slice(".", 0)] = true
		elif a[0] == "sprites" and a.size() > 2 and not a[1] in ["common", "effect", "select", "side", "avatars", "tracefx", "hires"]:
			who[a[1].trim_suffix("_h").trim_suffix("_f")] = true
	m.fighters = who.keys()
	m.category = _category(m, str(d.get("category", "")))
	return m

static func _category(m: Mod, s: String) -> String:
	s = s.strip_edges().to_lower()
	for k: String in CATS:
		if s == k or s in CATS[k][1]:
			return k
	if not m.fighters.is_empty():
		return "fighters"
	if not m.stages.is_empty():
		return "stages"
	for k: String in m.files:
		if not k.get_extension() in ["ogg", "wav", "mp3"] and not k.begins_with("lang/"):
			return "other"
	for k: String in m.files:
		if not k.begins_with("lang/"):
			return "music"
	return "other"

static func view(cat: String, sort: String) -> Array[Mod]:
	var out: Array[Mod] = list.filter(func(m): return cat == "" or m.category == cat)
	var rank := CATS.keys()
	out.sort_custom(func(a: Mod, b: Mod):
		if sort == "cat" and a.category != b.category:
			return rank.find(a.category) < rank.find(b.category)
		if sort == "on" and a.on != b.on:
			return a.on
		var c := a.title().naturalnocasecmp_to(b.title())
		return c < 0 if c != 0 else a.id < b.id)
	return out

static func _walk(m: Mod, rel: String) -> void:
	var at := m.dir + rel
	if not DirAccess.dir_exists_absolute(at):
		return
	for f in DirAccess.get_files_at(at):
		m.files[(rel + "/" + f).to_lower()] = at + "/" + f
	for d in DirAccess.get_directories_at(at):
		if not d.begins_with("."):
			_walk(m, rel + "/" + d)

static func find(id: String) -> Mod:
	for m in list:
		if m.id == id:
			return m
	return null

static func enabled() -> Array[Mod]:
	return list.filter(func(m): return m.on)

static func _index() -> void:
	_files = {}
	_owner = {}
	_patches = {}
	_dirs = {}
	var langs := {}
	stamp += 1
	var again := true
	while again:
		again = false
		for m in list:
			if m.on:
				for n: String in m.needs:
					var x := find(n)
					if x == null or not x.on:
						m.on = false
						m.error = Loc.t("Needs the mod \"%s\": it is not installed or is turned off.") % (x.name if x != null else n)
						again = true
						break
	for m in list:
		if not m.on:
			continue
		for k: String in m.files:
			if k.begins_with("lang/"):
				var code := k.get_file().get_basename()
				if k.count("/") == 1 and k.ends_with(".json") and Loc.is_code(code):
					if not langs.has(code):
						langs[code] = []
					langs[code].append(m.files[k])
				continue
			if k.ends_with(".patch.json"):
				var to := k.trim_suffix(".patch.json") + ".json"
				if not _patches.has(to):
					_patches[to] = []
				_patches[to].append(m.files[k])
			else:
				_files[k] = m.files[k]
			_owner[k] = m
			var parts := String(m.files[k]).trim_prefix(m.dir).split("/")
			for i in parts.size():
				if i == parts.size() - 1 and k.ends_with(".patch.json"):
					break
				var up := "/".join(parts.slice(0, i)).to_lower()
				if not _dirs.has(up):
					_dirs[up] = {}
				_dirs[up][parts[i]] = i < parts.size() - 1
	Loc.set_mods(langs)

static func set_on(id: String, on: bool) -> void:
	var m := find(id)
	if m == null:
		return
	m.on = on
	m.error = ""
	save()
	_index()

static func save() -> void:
	if _cfg_path == "":
		return
	var cf := ConfigFile.new()
	cf.set_value("mods", "off", list.filter(func(m): return not m.on and m.script_file == "" and m.error == "").map(func(m): return m.id))
	cf.set_value("mods", "on", list.filter(func(m): return m.on and m.script_file != "").map(func(m): return m.id))
	cf.set_value("view", "cat", view_cat)
	cf.set_value("view", "sort", view_sort)
	cf.save(_cfg_path)


static func install(path: String) -> String:
	if root == "":
		return Loc.t("Mods are disabled.")
	path = path.replace("\\", "/").trim_suffix("/")
	var nm := path.get_file().get_basename() if path.get_extension().to_lower() == "zip" else path.get_file()
	var files := {}
	if DirAccess.dir_exists_absolute(path):
		if (path + "/").begins_with(root):
			return ""
		_collect(path, "", files)
	elif path.get_extension().to_lower() == "zip":
		var z := ZIPReader.new()
		if z.open(path) != OK:
			return Loc.t("Couldn't open the archive: %s") % path.get_file()
		for f in z.get_files():
			if not f.ends_with("/"):
				files[f.replace("\\", "/")] = z
	else:
		return Loc.t("Expected a mod folder or a .zip: %s") % path.get_file()
	var top := ""
	if not files.has("mod.json"):
		for f: String in files:
			if f.get_file() == "mod.json" and f.count("/") == 1:
				top = f.get_base_dir() + "/"
				nm = f.get_base_dir()
	if not files.has(top + "mod.json"):
		return Loc.t("There is no mod.json inside \"%s\": this is not a mod.") % path.get_file()
	if not nm.is_valid_filename() or nm.begins_with(".") or nm.begins_with("_"):
		return Loc.t("Invalid mod folder name: %s") % nm
	if DirAccess.dir_exists_absolute(root + nm):
		return Loc.t("The mod folder \"%s\" already exists. To update it, remove the old folder first.") % nm
	for f: String in files:
		if not f.begins_with(top):
			continue
		var rel := f.trim_prefix(top)
		for part in rel.split("/"):
			if not part.is_valid_filename() or part == "..":
				return Loc.t("Suspicious path in the archive: %s") % rel.left(60)
	for f: String in files:
		if not f.begins_with(top):
			continue
		var to := root + nm + "/" + f.trim_prefix(top)
		DirAccess.make_dir_recursive_absolute(to.get_base_dir())
		var data: PackedByteArray = files[f].read_file(f) if files[f] is ZIPReader else FileAccess.get_file_as_bytes(files[f])
		var w := FileAccess.open(to, FileAccess.WRITE)
		if w == null:
			return Loc.t("Couldn't write %s") % to
		w.store_buffer(data)
		w.close()
	return ""

static func _collect(dir: String, rel: String, out: Dictionary) -> void:
	for f in DirAccess.get_files_at(dir + "/" + rel):
		out[rel + f] = dir + "/" + rel + f
	for d in DirAccess.get_directories_at(dir + "/" + rel):
		_collect(dir, rel + d + "/", out)

static func clean(s: Variant, n: int) -> String:
	var out := ""
	for c in str(s).left(n * 2):
		if c.unicode_at(0) >= 32 and c.unicode_at(0) != 127:
			out += c
	return out.strip_edges().left(n)
