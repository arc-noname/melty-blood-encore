class_name ModCode
extends RefCounted

static var _all: Array = []
static var _stamp := -1

static func sync() -> void:
	if _stamp == Mods.stamp:
		return
	for m in Mods.list:
		_run(m)
	_stamp = Mods.stamp
	_all = Mods.list.filter(func(m): return m.runner != null).map(func(m): return m.runner)

static func _run(m: Mods.Mod) -> void:
	if not m.on or m.script_file == "":
		if m.runner != null:
			m.runner.stop()
			m.runner = null
		return
	if m.runner != null:
		m.runner.mod = m
		return
	var gd := GDScript.new()
	gd.source_code = FileAccess.get_file_as_string(m.dir + m.script_file)
	var o = gd.new() if gd.reload() == OK and gd.can_instantiate() else null
	if not o is ModScript:
		m.on = false
		m.error = Loc.t("%s failed to start: a script error or a missing \"extends ModScript\".") % m.script_file
		push_error("%s: %s" % [m.dir, m.error])
		return
	m.runner = o
	o.mod = m
	o.start()

static func refresh() -> void:
	Roster.reload()
	Pair.reload()
	SpriteSkin.forget()
	SfxPlayer.forget()
	SideBanner._moves_cache.clear()
	CutinView.forget()
	Profile._tex.clear()
	Fighter._spark_pat = {}
	sync()

static func fight(main: Main) -> void:
	sync()
	for r: ModScript in _all:
		r.fight(main)

static func before_tick(main: Main) -> void:
	for r: ModScript in _all:
		r.before_tick(main)

static func tick(main: Main) -> void:
	for r: ModScript in _all:
		r.tick(main)

static func frame(main: Main) -> void:
	for r: ModScript in _all:
		r.frame(main)

static func save_state() -> Array:
	return _all.map(func(r): return r.save_state())

static func load_state(s: Array) -> void:
	for i in mini(s.size(), _all.size()):
		_all[i].load_state(s[i])

static func rules_only(s: Array) -> Array:
	var out := []
	for i in mini(s.size(), _all.size()):
		if _all[i].mod.rules:
			out.append(s[i])
	return out
