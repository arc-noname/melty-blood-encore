class_name Pair
extends RefCounted

static var PAIRS: Dictionary = Roster.pairs()
static var WHO: Array = Roster.swap_parts()
static var PARTS_ONLY: Array = Roster.parts_only()
const TAG_PAT := "s53"          # 「タッチ（ヒスコハ専用）」
const RUN_PAT := "s245"
const FAR := 0x9600
const NEAR := 0x4B00
const START_BACK := 0x3200
enum { MAIN, IDLE, BUSY }

const SHARED: Array[StringName] = [&"hp", &"red_hp", &"meter", &"circuit", &"heat_left", &"heat_total", &"guard_gauge", &"guard_state", &"vars"]
const KEEP: Array[StringName] = [&"controlled", &"input_lock", &"move_only", &"net_input", &"player", &"puppet", &"pup", &"tag_state",
	&"guard_mode", &"guard_window", &"dummy_dir", &"auto_tech", &"gtech_mode", &"auto_attack", &"auto_every", &"auto_t", &"auto_seq",
	&"match_point", &"ko", &"pose_want", &"intro_done", &"pose_done", &"hud_msgs", &"hud_hits", &"hud_damage", &"combo_serial",
	&"lethal", &"lethal_seq", &"lethal_char", &"sys_events", &"tick_count"]

static func reload() -> void:
	PAIRS = Roster.pairs()
	WHO = Roster.swap_parts()
	PARTS_ONLY = Roster.parts_only()

static func moon_suffix(who: String) -> String:
	return who.substr(who.length() - 2) if who.ends_with("_f") or who.ends_with("_h") else ""

static func base(who: String) -> String:
	return who.trim_suffix("_f").trim_suffix("_h")

static func is_pair(who: String) -> bool:
	return PAIRS.has(base(who))

static func tags(f: Fighter) -> bool:
	return f.mate != null and String(f.data.get("name", "")) in WHO

static func part(who: String, i := 0) -> String:
	return PAIRS[base(who)][i] + moon_suffix(who) if is_pair(who) else who

static func all(p1: Fighter, p2: Fighter) -> Array:
	var out := [p1, p2]
	for f: Fighter in [p1, p2]:
		if f != null and f.mate != null:
			out.append(f.mate)
	return out

static func link(a: Fighter, b: Fighter) -> void:
	a.mate = b; b.mate = a
	a.forms = [_form(a), _form(b)]
	b.forms = a.forms
	a.form = 0; b.form = 1
	b.puppet = true; b.pup = IDLE
	b.player = a.player
	b.fx_no = 1 << 24
	b.controlled = false
	b.vars = a.vars

static func _form(f: Fighter) -> Dictionary:
	return {"data": f.data, "char_dir": f.char_dir, "skin": f.view.skin, "poses": f.view.poses}

static func sync_form(f: Fighter) -> void:
	if f.mate == null:
		return
	var m: Dictionary = f.forms[f.form]
	if not is_same(f.data, m["data"]):
		f.data = m["data"]
		f.char_dir = m["char_dir"]
		f.view.skin = m["skin"]
		f.view.poses = m["poses"]
		f._cmd_normals = null
		f._cmds_by_id = null
		f._spec_cmds = null
	if f.puppet:
		f.vars = f.mate.vars

static func copy_shared(from: Fighter, to: Fighter) -> void:
	for n in SHARED:
		to.set(n, from.get(n))

static func swap(h: Fighter) -> void:
	var m := h.mate
	copy_shared(h, m)
	for n: StringName in NetState.names_of(h):
		if not n in KEEP:
			var x = h.get(n)
			h.set(n, m.get(n))
			m.set(n, x)
	sync_form(h)
	sync_form(m)
	h.pos_y = 0; h.vel_y = 0; h.acc_y = 0
	h.jumps_left = 1; h.air_count = 0
	h.tag_state = 0
	m.pup = IDLE
	for f: Fighter in [h, m]:
		f.sep_prev_x = f.pos_x
		f.teleported = true

static func tag_step(h: Fighter) -> void:
	if h.mate == null or h.tag_state != 4:
		return
	if h.hitstun != 0 or h.held_by != null or h.linked_by != null:
		h.tag_state = 3
	else:
		swap(h)

const HEARTS := 5
const FAINT := ["s568", "s569", "s583", "s584"]
static func hearts(f: Fighter) -> int:
	return clampi(HEARTS - int(f.vars.get(int(f.data.get("tag_heart", 0)), 0)), 0, HEARTS)

static func fainted(f: Fighter) -> bool:
	return f.mate != null and f.mate.pattern in FAINT

static func cancellable(f: Fighter) -> bool:
	var fr := f.cur()
	return (fr.get("control", false) or fr.get("air_control", false)) and f.hitstun == 0 and f.blockstun == 0 and f.held_by == null

static func try_tag(h: Fighter) -> bool:
	var m := h.mate
	if not tags(h) or h.puppet or h.pattern == TAG_PAT or h.round_over() or not h.cur().get("control", false) \
			or h.stance == "air" or m.stance == "air" or m.pattern in FAINT or not h.has_pattern(TAG_PAT):
		return false
	if h.buffer.pressed_button(h.press_window()) != InputBuffer.D or not h.buffer.command("0202", InputBuffer.D, h.facing, h.stop_ticks()):
		return false
	h.buffer.consume_buttons(h.press_window() + 1)
	h.set_pattern(TAG_PAT)
	h.tag_state = 1
	return true

static func order(f: Fighter, o: Array) -> void:
	var m := f.mate
	if m == null or m.pattern == String(o[0]) or not m.has_pattern(o[0]) or not cancellable(m):
		return
	var ok := true
	match int(o[1]):
		1: ok = m.stance != "air"
		2: ok = m.stance == "air"
		3: ok = m.stance == "stand"
		4: ok = m.stance == "crouch"
	if ok:
		m.set_pattern(o[0])

static func _toward(f: Fighter, x: int) -> void:
	if x != f.pos_x:
		f.facing = 1 if x > f.pos_x else -1

static func puppet_step(m: Fighter) -> void:
	var h := m.mate
	copy_shared(h, m)
	if m.freeze > 0:
		return
	if not cancellable(m) and m.pattern != TAG_PAT:
		m.pup = BUSY
		return
	m.pup = IDLE
	if tags(h) and h.ko and h.frame_time < -900000 and m.stance != "air" and m.has_pattern("s224"):
		m.set_pattern("s224")
		return
	var tgt := clampi(h.pos_x + NEAR * h.facing, -Main.WALL_HALF, Main.WALL_HALF)
	match h.tag_state:
		0:
			if m.pattern == "stand":
				m.set_draw_prio(2)
				if absi(m.pos_x - h.pos_x) <= FAR:
					m.facing = m.side_facing()
				else:
					_toward(m, h.pos_x)
					m.set_pattern("walk_fwd")
			elif m.pattern == "walk_fwd":
				_toward(m, tgt)
				if absi(m.pos_x - h.pos_x) <= NEAR:
					m.facing = m.side_facing()
					m.set_pattern("stand")
		1:
			_toward(m, tgt)
			h.tag_state = 2
		2:
			if h.pattern != TAG_PAT:
				_drop_tag(m)
			elif (tgt - m.pos_x) * m.facing <= 0:
				m.pos_x = tgt
				_toward(m, h.pos_x)
				m.set_pattern(TAG_PAT)
				h.tag_state = 3
			elif m.pattern != RUN_PAT:
				m.set_pattern(RUN_PAT)
		3:
			if h.pattern != TAG_PAT:
				_drop_tag(m)

static func _drop_tag(m: Fighter) -> void:
	m.mate.tag_state = 0
	if m.pattern != "stand":
		m.set_pattern("stand")

static func tag_touch(f: Fighter) -> bool:
	if f.puppet or f.mate == null:
		return false
	f.frame_time = 0
	var m := f.mate
	if m.pattern != TAG_PAT:
		return false
	var hit := absi(m.pos_x - f.pos_x) < NEAR and m.cur().has("det")
	for a in f.world_boxes("det"):
		for b in m.world_boxes("det"):
			hit = hit or Fighter._overlap(a, b)
	if hit:
		m.enter_frame(5)
		f.tag_state = 4
	return hit

static func resolve(m: Fighter, o: Fighter, pre: Dictionary) -> Array:
	var out := []
	for x in Fighter.resolve_hits(m, o, false):
		out.append(x.mate if x.puppet else x)
	if not pre.is_empty() and m.hitstun == 0 and m.blockstun == 0 and not m.is_invuln():
		m.take_hit(pre, o)
	return out
