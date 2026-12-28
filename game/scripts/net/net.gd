class_name Net
extends NetLink
##
##

const TICK_US := 1000000.0 / 60.0
const MAX_AHEAD := 9
const RING := 32
const SUM_EVERY := 60

static var cur: Net = null
static var args_done := false
static var bot_plays := false
static var back_online := false
static var delay_set := -1

var mods_ready := false
var locked_who := {}
var shared_stages := {}
var hidden_stages := 0
var _his_mods := {}

var peer_sel := {}             # {who, moon, pal, pick, ready, stage}
var cfg := {}
var go := false
var to_select := false

var my_pick := []

static func on() -> bool:
	return cur != null and cur.state == LINKED

static func in_match() -> bool:
	return cur != null and not cur.cfg.is_empty()

static func create(tree: SceneTree) -> Net:
	if cur != null:
		cur.close()
	cur = Net.new()
	cur.name = "Net"
	tree.root.add_child(cur)
	return cur

func me() -> int:
	return side

func nick_of(i: int) -> String:
	if side < 0:
		return str(member(pair[i]).get("nick", "P%d" % (i + 1)))
	return Profile.nick if i == side else String(peer.get("nick", Loc.t("Opponent")))

func _pair_reset(e: int) -> void:
	epoch = e
	mods_ready = false
	_his_mods = {}
	locked_who = {}
	shared_stages = {}
	hidden_stages = 0
	peer_sel = {}
	cfg = {}
	go = false
	to_select = false
	votes = ["", ""]
	peer_loaded = {}
	locked = false
	_start_us = 0
	mine.clear(); his.clear(); used.clear()
	_clear_pause()
	if side >= 0:
		_send_mods()

func take_scene() -> String:
	if state == CLOSED:
		return ""
	if fresh_pair:
		fresh_pair = false
		to_lobby = false
		fresh_fight = false
		return "res://scenes/found.tscn"
	if fresh_fight and side < 0:
		fresh_fight = false
		var p := watch()
		if p != "":
			return p
	if to_lobby:
		return "res://scenes/lobby.tscn"
	return ""

static var _build := ""
const BUILD_FILES := ["fight/fighter", "fight/fighter/fighter_base", "fight/fighter/fighter_grabs", "fight/fighter/fighter_motion",
	"fight/fighter/fighter_contact", "fight/fighter/fighter_circuit", "fight/fighter/fighter_guard", "fight/fighter/fighter_objects",
	"fight/fighter/fighter_frames", "fight/fighter/fighter_attacks", "fight/fighter/fighter_damage", "fight/fighter/fighter_reaction",
	"fight/fighter/fighter_cancels", "fight/main", "fight/versus", "fight/pair", "fight/input_buffer", "fight/fight_camera",
	"data/mod_code", "view/sys_fx", "view/trace_fx", "hud/combo_hud", "net/net_state", "net/net_link", "net/net"]
static func build_id() -> String:
	if _build == "":
		var s := ""
		for f: String in BUILD_FILES:
			s += FileAccess.get_file_as_string("res://scripts/%s.gd" % f).replace("\r", "").md5_text()
		_build = (s + Mods.md5(SpriteSkin.char_json("effect"), true)).md5_text().left(12)
	return _build

static func char_id(who: String) -> String:
	var h := Mods.md5(SpriteSkin.char_json(who))
	if Pair.is_pair(who):
		h = (h + Mods.md5(SpriteSkin.char_json(Pair.part(who, 1)))).md5_text()
	return h.left(12)


func _match_message(d: Dictionary) -> void:
	var now_ := _int(d, "e") == epoch
	match str(d.get("m", "")):
		"sel":
			peer_sel = {}
			for k in ["who", "stage"]:
				peer_sel[k] = Mods.clean(d.get(k, ""), 40)
			for k in ["moon", "pal"]:
				peer_sel[k] = clampi(_int(d, k), 0, 255)
			peer_sel["pick"] = bool(_int(d, "pick"))
			peer_sel["ready"] = bool(_int(d, "ready"))
		"mods": _got_mods(d)
		"mods_end": _match_mods()
		"go":
			if side == 1:
				_begin(d)
		"loaded":
			if now_: peer_loaded = d
		"start":
			if side == 1 and now_:
				_start_us = Time.get_ticks_usec()
		"sum":
			if now_:
				_his_sums[_int(d, "f")] = _int(d, "h")
				_compare_sums()
		"vote":
			if now_:
				votes[1 - side] = str(d.get("v", "")).left(8)
				_count_votes()
		"select":
			if side == 1:
				_go_select()
		"pause":
			if now_: _got_pause(maxi(_int(d, "f"), 0), 1 - side)
		"pause_at":
			if now_ and pause_at >= 0:
				pause_at = maxi(pause_at, _int(d, "f"))
		"ready":
			if now_ and pause_at >= 0:
				pause_ready[1 - side] = bool(_int(d, "on"))
				_try_resume()
		"resume":
			if side == 1 and now_ and pause_at >= 0:
				_resume_us = Time.get_ticks_usec() + RESUME_US


const MODS_IN_MSG := 8
const MODS_MAX := 600

func _send_mods() -> void:
	var info := ModNet.info()
	var all := []
	for kind: String in info:
		for id: String in info[kind]:
			all.append([kind, id, info[kind][id]])
	for i in range(0, all.size(), MODS_IN_MSG):
		send_msg({"m": "mods", "l": all.slice(i, i + MODS_IN_MSG)})
	send_msg({"m": "mods_end"})

func _got_mods(d: Dictionary) -> void:
	if _his_mods.is_empty():
		_his_mods = {"rules": {}, "chars": {}, "stages": {}}
	var l = d.get("l")
	if mods_ready or not l is Array:
		return
	for e in l.slice(0, MODS_IN_MSG):
		if not e is Array or e.size() != 3 or not _his_mods.has(str(e[0])):
			continue
		var to: Dictionary = _his_mods[str(e[0])]
		if to.size() >= MODS_MAX:
			continue
		var id := Mods.clean(e[1], 40)
		if str(e[0]) == "stages":
			to[id] = Mods.clean(e[2], 40)
		elif e[2] is Array and e[2].size() == 3:
			to[id] = [Mods.clean(e[2][0], 40), Mods.clean(e[2][1], 12), Mods.clean(e[2][2], 12)]

func _match_mods() -> void:
	if mods_ready:
		return
	_got_mods({})
	var mine := ModNet.info()
	var r := ModNet.compare(mine, _his_mods)
	if r["error"] != "":
		close_match(r["error"], ModNet.compare(_his_mods, mine)["error"])
		return
	locked_who = r["locked"]
	shared_stages = r["stages"]
	hidden_stages = StageView.list().size() - stages().size()
	mods_ready = true

func stages() -> Array:
	var mine: Dictionary = ModNet.info()["stages"]
	return StageView.list().filter(func(s): return not mine.has(s) or shared_stages.has(s) or StageView.vanilla(s))


static func who_ok(w: String) -> bool:
	return Roster.playable(w) and Mods.exists(SpriteSkin.char_json(w))

func start_match(p1: String, p2: String, pal: Array, stage: String) -> void:
	var d := {"m": "go", "e": epoch + 1, "p1": p1, "p2": p2, "pal1": int(pal[0]), "pal2": int(pal[1]), "stage": stage,
		"seed": randi(), "rounds": limits[0], "time": limits[1], "again": false}
	_send_go(d)

func _send_go(d: Dictionary) -> void:
	d["seed0"] = cfg["seed0"] if d["again"] else d["seed"]
	d["c1"] = char_id(d["p1"])
	d["c2"] = char_id(d["p2"])
	d["r"] = _rules_id()
	send_msg(d)
	_begin(d)

static func _rules_id() -> String:
	return JSON.stringify(ModNet.info()["rules"], "", true).md5_text().left(12)

static func _cfg_of(d: Dictionary) -> Dictionary:
	return {"p1": str(d.get("p1", "")).left(40), "p2": str(d.get("p2", "")).left(40), "pal": [clampi(_int(d, "pal1"), 0, 255), clampi(_int(d, "pal2"), 0, 255)],
		"stage": Mods.clean(d.get("stage", ""), 40), "seed": _int(d, "seed"), "seed0": _int(d, "seed0"), "rounds": clampi(_int(d, "rounds", 2), 1, 5),
		"time": clampi(_int(d, "time", 99), 0, 99)}

func _begin(d: Dictionary) -> void:
	var c := _cfg_of(d)
	if not who_ok(c["p1"]) or not who_ok(c["p2"]):
		close_match(Loc.t("Your game doesn't have your opponent's fighter (%s / %s).") % [c["p1"].left(20), c["p2"].left(20)])
		return
	for w: String in [c["p1"], c["p2"]]:
		if locked_who.has(Roster.base(w)):
			close_match(locked_who[Roster.base(w)])
			return
	epoch = _int(d, "e")
	fresh_pair = false
	cfg = c
	my_pick = [c["p1"] if side == 0 else c["p2"], c["pal"][side]]
	mine.clear(); his.clear(); used.clear()
	checked = 0
	votes = ["", ""]
	peer_loaded = {}
	if bool(_int(d, "again")) and _main != null:
		_rematch()
		return
	_menu(c)
	go = true

static func _menu(c: Dictionary) -> void:
	Main.mode = "versus"
	Main.menu_p1 = c["p1"]
	Main.menu_p2 = c["p2"]
	Main.menu_pal = c["pal"].duplicate()
	Main.menu_stage = c["stage"]

func _go_select() -> void:
	stop_fight()
	cfg = {}
	peer_sel = {}
	go = false
	to_select = true

func vote(v: String) -> void:
	if side < 0:
		return
	votes[side] = v
	send_msg({"m": "vote", "v": v, "e": epoch})
	_count_votes()

func _count_votes() -> void:
	if side != 0 or rotating() or votes[0] == "" or votes[1] == "":
		return
	if votes[0] == "again" and votes[1] == "again":
		var d := {"m": "go", "e": epoch + 1, "p1": cfg["p1"], "p2": cfg["p2"], "pal1": cfg["pal"][0], "pal2": cfg["pal"][1],
			"stage": cfg["stage"], "seed": randi(), "rounds": cfg["rounds"], "time": cfg["time"], "again": true}
		_send_go(d)
	else:
		send_msg({"m": "select"})
		_go_select()


var epoch := 0
var votes := ["", ""]
var peer_loaded := {}
var running := false
var frame := 0
var mine := PackedByteArray()
var his := PackedByteArray()
var used := PackedByteArray()
var checked := 0
var bot: Object = null
var read_unfocused := false
var locked := false
var stalled := 0
var rolled := 0
var rolls := 0
var rolls_sum := 0
var rolls_max := 0
var stalls := 0
var skew := 0.0
var _main: Main = null
var _snaps: Array = []
var _snap_at := PackedInt32Array()
var _snap0: Array = []
var _start_us := 0
var _sent_start := false
var _peer_ack := 0
var _peer_frame := 0
var _peer_at := 0
var _peer_adv := 0.0
var _adv := 0.0
var _sum_next := SUM_EVERY
var _my_sums := {}
var _rec_sums := PackedInt64Array()
var _rec_marks: Array = []
var _saved := true
var _his_sums := {}
var _counted := false
var _reader := InputBuffer.new("p1_")
var _steps_was := 1

var _delay := 1
func delay() -> int:
	return _delay

func _pick_delay() -> void:
	_delay = delay_set if delay_set >= 0 else clampi(ceili((rtt / 2.0 + jitter) / 16.67 - 0.25) - 1, 1, 3)

func attach(m: Main) -> void:
	if not alive() or cfg.is_empty():
		return
	_main = m
	if side < 0:
		_seed(m)
		running = false
		frame = 0
		stalled = 0
		watch_bad = false
		watch_fast = false
		return
	if bot_plays:
		bot = BotController.new(1)
	_snaps.resize(RING)
	_snap_at.resize(RING)
	_seed(m)
	_snap0 = NetState.save(m)
	_steps_was = Engine.max_physics_steps_per_frame
	Engine.max_physics_steps_per_frame = 3
	_reset_fight()

func _seed(m: Main) -> void:
	var k := 0
	for r: RandomNumberGenerator in NetState._rngs(m):
		r.seed = int(cfg["seed"]) + k
		k += 1

func _rematch() -> void:
	NetState.load_into(_main, _snap0)
	_seed(_main)
	_main.versus.sync_music()
	_main.snap_interp = true
	_reset_fight()

func _reset_fight() -> void:
	running = false
	_pick_delay()
	frame = 0
	mine.clear(); his.clear(); used.clear()
	_clear_pause()
	_snap_at.fill(-1)
	checked = 0
	stalled = 0; rolled = 0; rolls = 0; rolls_sum = 0; rolls_max = 0; stalls = 0
	skew = 0.0; _adv = 0.0; _peer_adv = 0.0
	_start_us = 0; _sent_start = false
	_peer_ack = 0; _peer_frame = 0; _peer_at = 0
	_sum_next = SUM_EVERY
	_my_sums.clear(); _his_sums.clear()
	_counted = false
	_rec_sums.clear(); _rec_marks.clear()
	_saved = false
	_main.sfx._log.clear()
	send_msg({"m": "loaded", "e": epoch, "c1": char_id(cfg["p1"]), "c2": char_id(cfg["p2"])})

func stop_fight() -> void:
	save_replay()
	running = false
	_clear_pause()
	if _main != null and side >= 0:
		Engine.physics_ticks_per_second = 60
		Engine.max_physics_steps_per_frame = _steps_was
	_main = null
	_snaps.clear()
	_snap0 = []

func _try_start() -> void:
	if peer_loaded.is_empty():
		return
	if peer_loaded.get("c1") != char_id(cfg["p1"]) or peer_loaded.get("c2") != char_id(cfg["p2"]):
		close_match(Loc.t("Fighter data differs: both players need the same build of the game."))
		return
	var now := Time.get_ticks_usec()
	if side == 0:
		if not _sent_start:
			_sent_start = true
			send_msg({"m": "start", "e": epoch})
			_start_us = now + int(rtt * 500.0)
	if _start_us != 0 and now >= _start_us:
		running = true

func tick(m: Main) -> bool:
	pump()
	if not alive() or cfg.is_empty() or _main == null:
		return false
	if side < 0:
		return _watch_tick(m)
	if not running:
		_try_start()
		if not running:
			return false
	if m.versus.state == Versus.OPENING or (m.versus.state == Versus.INTRO and m.versus.t < Versus.INTRO_NUM):
		_pick_delay()
	var held := _held()
	while not held and mine.size() <= frame + delay():
		mine.append(_read(m))
	var n := mini(his.size(), frame)
	var bad := -1
	for f in range(checked, n):
		if his[f] != used[f]:
			bad = f
			break
	checked = maxi(checked, n)
	rolled = 0
	if bad >= 0:
		_roll(m, bad)
	_sums()
	if held:
		_send_input()
		return false
	_sync_speed()
	var ok := frame - his.size() < MAX_AHEAD
	if ok:
		stalled = 0
		_step(m, frame >= his.size() or frame % SUM_EVERY == 0)
	else:
		stalled += 1
		stalls += 1
	_send_input()
	if m.versus.round_no > _rec_marks.size():
		_rec_marks.append(frame)
	if m.versus.state == Versus.RESULT and not _counted:
		_counted = true
		var v: Versus = m.versus
		Profile.add_match("online", v.match_winner == side, v.wins[side], v.round_no)
		if side == 0:
			send_msg({"m": "done", "e": epoch, "w": v.match_winner})
		save_replay()
	return ok

func _read(m: Main) -> int:
	if bot != null:
		if m.versus.state == Versus.ROUND_END:
			return 5
		return bot.next_input(m.p1 if side == 0 else m.p2)
	if locked or not (read_unfocused or DisplayServer.window_is_focused()):
		return 5
	return _reader.read_raw()

func _guess(f: int) -> int:
	if f < his.size():
		return his[f]
	return his[his.size() - 1] if his.size() > 0 else 5

const REPLAY_MIN := 300

func save_replay() -> Replay:
	var n := mini(mini(checked, mine.size()), his.size())
	if side < 0 or _saved or _main == null or cfg.is_empty() or n < REPLAY_MIN or bot_plays:
		return null
	_saved = true
	var r := Replay.new()
	r.cfg = cfg.duplicate(true)
	r.a = (mine if side == 0 else his).slice(0, n)
	r.b = (his if side == 0 else mine).slice(0, n)
	r.sums = _rec_sums.slice(0, n / SUM_EVERY)
	for i in r.sums.size():
		if r.sums[i] == 0:
			r.sums[i] = -1
	r.marks = _rec_marks.duplicate()
	r.nick = [nick_of(0), nick_of(1)]
	r.avatar = [Profile.avatar, str(peer.get("avatar", ""))] if side == 0 else [str(peer.get("avatar", "")), Profile.avatar]
	r.me = me()
	r.date = int(Time.get_unix_time_from_system())
	r.build = build_id()
	r.chars = [char_id(cfg["p1"]), char_id(cfg["p2"])]
	r.rules = ModNet.info()["rules"].duplicate(true)
	var v: Versus = _main.versus
	r.wins = v.wins.duplicate()
	r.winner = v.match_winner if v.state == Versus.RESULT or v.state == Versus.MATCH_END else -1
	r.save()
	return r

func _step(m: Main, save: bool) -> void:
	if save:
		_snaps[frame % RING] = NetState.save(m)
	_snap_at[frame % RING] = frame if save else -1
	var h := _guess(frame)
	if used.size() <= frame:
		used.resize(frame + 1)
	used[frame] = h
	var a: Fighter = m.p1 if side == 0 else m.p2
	a.net_input = mine[frame]
	a.opponent.net_input = h
	m.sfx.net_frame = frame
	m.sim_step()
	frame += 1

func _step_from_snap(m: Main) -> void:
	_step(m, false)
	_snap_at[(frame - 1) % RING] = frame - 1

func _roll(m: Main, to: int) -> void:
	var end := frame
	rolled = end - to
	rolls += 1
	rolls_sum += rolled
	rolls_max = maxi(rolls_max, rolled)
	while _snap_at[to % RING] != to and to > 0:
		to -= 1
	NetState.load_into(m, _snaps[to % RING])
	m.sfx.rewind(to)
	m.resim = true
	frame = to
	var sure := his.size()
	while frame < end:
		if frame == to:
			_step_from_snap(m)
		else:
			_step(m, frame >= sure and (frame - sure) % 3 == 0 or frame % SUM_EVERY == 0)
	m.resim = false
	m.sfx.settle()

func _send_input() -> void:
	var from := mini(_peer_ack, mine.size())
	var cnt := mini(mine.size() - from, 48)
	var b := PackedByteArray()
	b.resize(16)
	b.encode_u8(0, epoch & 255)
	b.encode_u32(1, his.size())
	b.encode_u32(5, frame)
	b.encode_s16(9, clampi(int(_adv * 100.0), -30000, 30000))
	b.encode_u32(11, from)
	b.encode_u8(15, cnt)
	b.append_array(mine.slice(from, from + cnt))
	_send_pair(_packet(T_INPUT, key, b))

func _got_input(b: PackedByteArray, at: int) -> void:
	if b.size() < 23 or b[7] != epoch & 255 or _main == null:
		return
	var from := b.decode_u32(18)
	var cnt := b[22]
	if b.size() < 23 + cnt or from > his.size():
		return
	_peer_ack = clampi(b.decode_u32(8), _peer_ack, mine.size())
	var fr := b.decode_u32(12)
	if fr >= _peer_frame:
		_peer_frame = fr
		_peer_at = at
		_peer_adv = b.decode_s16(16) / 100.0
	if his.size() > frame + RING * 4:
		return
	for i in range(his.size() - from, cnt):
		his.append(b[23 + i])

func _sync_speed() -> void:
	if _peer_at == 0:
		return
	var est := _peer_frame + (Time.get_ticks_usec() - _peer_at) / TICK_US + rtt / 2.0 / 16.667
	_adv = lerpf(_adv, frame - est, 0.08)
	skew = (_adv - _peer_adv) / 2.0
	Engine.physics_ticks_per_second = 60 - (0 if skew < 0.35 else (clampi(ceili(skew * 2.0), 1, 6) if skew < 4.0 else 15))

func _sums() -> void:
	if _sum_next > checked or _sum_next >= frame:
		return
	var s: Array = _snaps[_sum_next % RING] if _snap_at[_sum_next % RING] == _sum_next else []
	if not s.is_empty():
		_my_sums[_sum_next] = NetState.checksum(s)
		_rec_sums.resize(_sum_next / SUM_EVERY)
		_rec_sums[_sum_next / SUM_EVERY - 1] = _my_sums[_sum_next]
		send_msg({"m": "sum", "e": epoch, "f": _sum_next, "h": _my_sums[_sum_next]})
		_last_vals = NetState.sum_values(s)
		_compare_sums()
	_sum_next += SUM_EVERY

var _last_vals: Array = []
func _compare_sums() -> void:
	for f in _my_sums.keys():
		if not _his_sums.has(f):
			continue
		var same: bool = _his_sums[f] == _my_sums[f]
		_his_sums.erase(f)
		_my_sums.erase(f)
		if not same:
			var w := FileAccess.open("user://desync_%s.txt" % ("host" if side == 0 else "guest"), FileAccess.WRITE)
			if w != null:
				w.store_string("tick %d\n%s\n%s\n%s\ninput 1: %s\ninput 2: %s\n" % [f, cfg, _last_vals, build_id(), mine.hex_encode(), his.hex_encode()])
			close_match(Loc.t("Desync at tick %d: match stopped.") % f)
			return


const RESUME_US := 1800000
var pause_at := -1
var pause_by := 0
var pause_ready := [true, true]
var _resume_us := 0

func _clear_pause() -> void:
	pause_at = -1
	pause_ready = [true, true]
	_resume_us = 0

func paused() -> bool:
	return pause_at >= 0

func resume_left() -> float:
	return maxf((_resume_us - Time.get_ticks_usec()) / 1000000.0, 0.0) if _resume_us != 0 else -1.0

func pause() -> bool:
	if side < 0 or not running or pause_at >= 0 or not alive() or _main == null or _main.versus.state == Versus.RESULT:
		return false
	pause_at = frame
	pause_by = side
	pause_ready = [false, false]
	send_msg({"m": "pause", "e": epoch, "f": frame})
	return true

func _got_pause(f: int, by: int) -> void:
	if pause_at < 0:
		pause_by = by
		pause_ready = [false, false]
		_resume_us = 0
	elif pause_by != by:
		pause_by = 0
	pause_at = maxi(maxi(pause_at, f), frame)
	send_msg({"m": "pause_at", "e": epoch, "f": pause_at})

func set_ready(on: bool) -> void:
	if pause_at < 0 or _resume_us != 0 or side < 0 or pause_ready[side] == on:
		return
	pause_ready[side] = on
	send_msg({"m": "ready", "e": epoch, "on": int(on)})
	_try_resume()

func _try_resume() -> void:
	if side == 0 and pause_ready == [true, true] and _resume_us == 0:
		send_msg({"m": "resume", "e": epoch})
		_resume_us = Time.get_ticks_usec() + RESUME_US + int(rtt * 500.0)

func _held() -> bool:
	if pause_at < 0:
		return false
	if _resume_us != 0 and Time.get_ticks_usec() >= _resume_us and frame >= pause_at:
		_clear_pause()
		_peer_at = 0; _peer_frame = 0; _adv = 0.0; _peer_adv = 0.0; skew = 0.0
		Engine.physics_ticks_per_second = 60
		return false
	return frame >= pause_at


const FEED_MAX := 560
const FEED_KEEP := 60 * 60 * 30
const WATCH_BUF := 8
var feed_e := 0
var feed_a := PackedByteArray()
var feed_b := PackedByteArray()
var watch_bad := false
var watch_fast := false
var watch_pause := false
var _w_sums := {}
var _want_us := 0

func _new_feed() -> void:
	feed_e = _int(_fight, "e")
	feed_a.clear(); feed_b.clear()
	_w_sums.clear()
	watch_pause = false
	_want_us = 0

func _watch_note(d: Dictionary) -> void:
	if d["m"] == "wpause":
		watch_pause = bool(_int(d, "on"))
	elif _int(d, "e") == feed_e:
		_w_sums[_int(d, "f")] = _int(d, "h")

func watch_why() -> String:
	var c := _cfg_of(_fight)
	if not who_ok(c["p1"]) or not who_ok(c["p2"]) or char_id(c["p1"]) != _fight.get("c1") or char_id(c["p2"]) != _fight.get("c2") or _rules_id() != _fight.get("r"):
		return Loc.t("You can't watch this fight: the players use mods you don't have.")
	return ""

func can_watch() -> bool:
	return side < 0 and phase == PH_FIGHT and not _fight.is_empty()

func watch() -> String:
	if not can_watch() or watch_why() != "":
		return ""
	stop_fight()
	to_lobby = false
	lost = ""
	var again := not cfg.is_empty() or feed_a.size() > 60
	cfg = _cfg_of(_fight)
	_menu(cfg)
	return "res://scenes/main.tscn" if again else "res://scenes/vs.tscn"

func _feed_part(e: int, from: int) -> PackedByteArray:
	var a := feed_a
	var b := feed_b
	if side >= 0:
		if e != epoch or cfg.is_empty():
			return PackedByteArray()
		a = mine if side == 0 else his
		b = his if side == 0 else mine
	elif e != feed_e:
		return PackedByteArray()
	var n := mini(mini(a.size(), b.size()) - from, FEED_MAX)
	if from < 0 or n <= 0:
		return PackedByteArray()
	var out := PackedByteArray()
	out.resize(10)
	out.encode_u32(0, e)
	out.encode_u32(4, from)
	out.encode_u16(8, n)
	out.append_array(a.slice(from, from + n))
	out.append_array(b.slice(from, from + n))
	return out

func _got_feed(b: PackedByteArray) -> void:
	if side >= 0 or b.size() < 17 or b.decode_u32(7) != feed_e:
		return
	var from := b.decode_u32(11)
	var n := b.decode_u16(15)
	var have := feed_a.size()
	if b.size() != 17 + n * 2 or from > have or from + n <= have or have > FEED_KEEP:
		return
	for i in range(17, b.size()):
		if b[i] & 15 < 1 or b[i] & 15 > 9:
			return
	feed_a.append_array(b.slice(17 + have - from, 17 + n))
	feed_b.append_array(b.slice(17 + n + have - from, 17 + n * 2))
	if n == FEED_MAX:
		_want_us = 0

func _pull(now: int) -> void:
	if side >= 0 or phase != PH_FIGHT or _fight.is_empty() or now - _want_us < 33000:
		return
	_want_us = now
	var l := link_of(pair[0])
	if l != null:
		var b := PackedByteArray()
		b.resize(8)
		b.encode_u32(0, feed_e)
		b.encode_u32(4, feed_a.size())
		_send(_packet(T_WANT, l.sid, b), l.ip, l.port)

func watch_left() -> int:
	return feed_a.size() - frame

func _watch_tick(m: Main) -> bool:
	if watch_bad or cfg["seed"] != _int(_fight, "seed"):
		return false
	var left := watch_left()
	if not running:
		if left < WATCH_BUF:
			stalled += 1
			return false
		running = true
	if left <= 0:
		running = false
		return false
	stalled = 0
	if left > 90 or watch_fast:
		_watch_fast(m)
	else:
		for i in (2 if left > 20 else 1):
			_watch_step(m)
	return true

func _watch_step(m: Main) -> void:
	if frame % SUM_EVERY == 0 and _w_sums.has(frame):
		if _w_sums[frame] != NetState.checksum(NetState.save(m)):
			watch_bad = true
			return
		_w_sums.erase(frame)
	m.p1.net_input = feed_a[frame]
	m.p2.net_input = feed_b[frame]
	m.sim_step()
	frame += 1

func _watch_fast(m: Main) -> void:
	var snd := m.sfx.enabled
	watch_fast = true
	m.sfx.enabled = false
	m.resim = true
	for p in m.sfx._players:
		p.stop()
	var t0 := Time.get_ticks_usec()
	while watch_left() > WATCH_BUF and not watch_bad and Time.get_ticks_usec() - t0 < 30000:
		_watch_step(m)
	m.resim = false
	m.sfx.enabled = snd
	m.snap_interp = true
	if watch_left() <= WATCH_BUF:
		watch_fast = false
		m.versus.sync_music()
