class_name Loc
extends RefCounted

const OWN: Array[String] = ["en", "ru", "es", "pt_br", "ja"]
const OWN_NAMES := {"en": "English", "ru": "Русский", "es": "Español", "pt_br": "Português (BR)", "ja": "日本語"}

static var langs: Array[String] = OWN.duplicate()
static var names := OWN_NAMES.duplicate()
static var fixed := ""
static var lang := _start()
static var want := ""
static var _mods := {}
static var _own := {}
static var _all := {}
static var _for := "?"

static func _start() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lang=") and is_code(a.substr(7)):
			fixed = a.substr(7)
	return fixed if fixed != "" else "en"

static func is_code(s: String) -> bool:
	return s.length() in [2, 3, 5, 6] and s.is_valid_ascii_identifier() and s == s.to_lower()

static func choose(l: String) -> void:
	want = l
	lang = l if l in langs else "en"

static func title(l: String) -> String:
	return names.get(l, l.to_upper())

static func set_mods(files: Dictionary) -> void:
	_mods = files
	_for = "?"
	langs = OWN.duplicate()
	names = OWN_NAMES.duplicate()
	var more := files.keys().filter(func(c): return not c in langs)
	more.sort()
	for c: String in more:
		langs.append(c)
		for f: String in files[c]:
			var n = _json(f).get("_name")
			if n is String and n.strip_edges() != "":
				names[c] = n.strip_edges().left(20)
	if fixed == "" and want != "":
		choose(want)
	elif not lang in langs and fixed == "":
		lang = "en"

static func _json(path: String) -> Dictionary:
	var js := JSON.new()
	if js.parse(FileAccess.get_file_as_string(path)) != OK:
		push_warning("%s: line %d: %s" % [path, js.get_error_line() + 1, js.get_error_message()])
		return {}
	return js.data if js.data is Dictionary else {}

static func _load() -> void:
	var own := {}
	var en := _json("res://lang/en.json")
	_add(en, "en")
	if lang == "en":
		own = en
	else:
		if lang in OWN:
			own = _json("res://lang/%s.json" % lang)
		_add(own, lang)
	var all := en.duplicate()
	all.merge(own, true)
	_own = own
	_all = all
	_for = lang

static func _add(to: Dictionary, code: String) -> void:
	for f: String in _mods.get(code, []):
		var d := _json(f)
		for k: String in d:
			if d[k] is String and not k.begins_with("_") and _marks(k) == _marks(d[k]):
				to[k] = d[k]

static func _marks(s: String) -> Array:
	if not s.contains("%"):
		return []
	if _re == null:
		_re = RegEx.create_from_string("%[-+0-9.*]*[a-zA-Z%]")
	return _re.search_all(s).map(func(m): return m.get_string())

static var _re: RegEx

static func t(s: String) -> String:
	if _for != lang:
		_load()
	return _all.get(s, s)

static func of(d: Dictionary, key: String) -> String:
	var s := str(d.get(key, ""))
	if d.has(key + "_" + lang):
		return str(d[key + "_" + lang])
	if _for != lang:
		_load()
	if _own.has(s):
		return _own[s]
	return s if lang == "ru" else str(d.get(key + "_en", _all.get(s, s)))

static func lines(s: String, f: Font, fs: int, width: float) -> Array[String]:
	var out: Array[String] = []
	var line := ""
	var word := ""
	for i in s.length() + 1:
		var c := s[i] if i < s.length() else ""
		if c != "" and c != " ":
			word += c
			var nx := s[i + 1] if i + 1 < s.length() else ""
			if nx == "" or nx == " " or not (_cjk(c) or _cjk(nx)) or nx in "。、．，！？）」』ーっゃゅょッャュョァィゥェォ" or c in "（「『":
				continue
		if line != "" and f.get_string_size(line + word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
			out.append(line.strip_edges())
			line = ""
		line += word + (" " if c == " " else "")
		word = ""
	if line.strip_edges() != "":
		out.append(line.strip_edges())
	return out

static func _cjk(c: String) -> bool:
	return c.unicode_at(0) >= 0x3000 and c.unicode_at(0) < 0xFFF0

## «NECO-ARC & MECH» → «Neco-Arc & Mech»
static func title_case(s: String) -> String:
	var out := ""
	var up := true
	for c in s:
		out += c.to_upper() if up else c.to_lower()
		up = c in " -(&"
	return out
