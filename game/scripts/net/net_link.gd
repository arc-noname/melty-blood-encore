class_name NetLink
extends Node
##

const PROTO := 5
const PORT := 17420
const PORTS := 8
const SEATS_MAX := 8
const ALPHABET := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
const CODE_LEN := 10
const LOST_US := 7000000
const REL_RESEND_US := 80000
const COUNT_US := 6000000
const RESULT_US := 8000000
const DIRECT_TRY_US := 5000000

enum {T_HELLO = 1, T_WELCOME, T_REFUSE, T_PING, T_PONG, T_INPUT, T_REL, T_ACK, T_BYE, T_WANT, T_FEED}
enum {IDLE, HOSTING, JOINING, LINKED, CLOSED}
enum {PH_LOBBY, PH_SELECT, PH_FIGHT}
const RULES := ["winner stays", "both rotate", "no queue"]
enum {RULE_WINNER, RULE_BOTH, RULE_OFF}

class Peer extends RefCounted:
	var id := 0
	var ip := ""
	var port := 0
	var sid := 0
	var nonce := 0
	var prof := {}
	var rtt := 0.0
	var jitter := 0.0
	var ping_us := 0
	var rel_seq := 0
	var rel_out: Array = []
	var rel_got := 0

	func got_rtt(ms: float) -> void:
		if ms < 0.0 or ms > 5000.0:
			return
		if rtt == 0.0:
			rtt = maxf(ms, 0.01)
		jitter = lerpf(jitter, absf(ms - rtt), 0.1)
		rtt = maxf(lerpf(rtt, ms, 0.1), 0.01)

var state := IDLE
var error := ""
var is_host := false
var port := 0
var links: Array[Peer] = []
var my_id := 1
var _next_id := 2
var _join_ip := ""
var _join_port := 0
var _join_room := -1
var room_no := 0
var _hello_t := 0
var _nonce := 0
var _join_t := 0

var seats := 2
var roster: Array = []         # [{id, nick, avatar, matches, wins, rtt}]
var order: Array = []
var rule := RULE_WINNER
var phase := PH_LOBBY
var pair := [0, 0]
var count_left := -1
var auto := false
var _count_us := 0
var _done_us := 0
var _done_w := -1
var _room_us := 0
var _room_epoch := 0
var _fight := {}

var side := -1
var opp := 0
var key := 0
var peer := {}
var rtt := 0.0
var jitter := 0.0
var lost := ""
var limits := []
var _dir: Peer = null
var _dir_t0 := 0
var _dir_seen := 0

var fresh_pair := false
var fresh_fight := false
var to_lobby := false

var _sock: PacketPeerUDP
var _thread: Thread
var _mx := Mutex.new()
var _run := false
var _in: Array = []
var _rx := {}
var _fwd := {}

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = -100

func _match_message(_d: Dictionary) -> void: pass
func _got_input(_b: PackedByteArray, _at: int) -> void: pass
func _pair_reset(_epoch: int) -> void: pass
func stop_fight() -> void: pass
func _feed_part(_e: int, _from: int) -> PackedByteArray: return PackedByteArray()
func _got_feed(_b: PackedByteArray) -> void: pass
func _new_feed() -> void: pass
func _pull(_now: int) -> void: pass
func _watch_note(_d: Dictionary) -> void: pass

func room() -> bool:
	return seats > 2

func alive() -> bool:
	return state == LINKED and lost == ""

func why() -> String:
	return lost if lost != "" else error

func rotating() -> bool:
	return room() and rule != RULE_OFF and order.size() > 2

func member(id: int) -> Dictionary:
	for m: Dictionary in roster:
		if m["id"] == id:
			return m
	return {}

func link_of(id: int) -> Peer:
	if not is_host:
		return links[0] if not links.is_empty() else null
	for l in links:
		if l.id == id:
			return l
	return null


static func addresses() -> Array:
	var out := []
	for a: String in IP.get_local_addresses():
		var v := ip_int(a)
		if v < 0 or a.begins_with("127.") or a.begins_with("169.254.") or a == "0.0.0.0":
			continue
		var o1 := v >> 24
		var o2 := (v >> 16) & 255
		var nm := Loc.t("internet")
		var rank := 3
		if o1 == 100 and o2 >= 64 and o2 < 128:
			nm = "Tailscale"; rank = 0
		elif o1 == 26:
			nm = "Radmin VPN"; rank = 1
		elif o1 == 25:
			nm = "Hamachi"; rank = 1
		elif o1 == 192 and o2 == 168 or o1 == 10 or o1 == 172 and o2 >= 16 and o2 < 32:
			nm = Loc.t("local network"); rank = 2 if o1 != 172 else 4
		out.append({"ip": a, "name": nm, "rank": rank})
	out.sort_custom(func(x, y): return x["rank"] < y["rank"])
	return out

static func ip_int(a: String) -> int:
	var p := a.split(".")
	if p.size() != 4:
		return -1
	var v := 0
	for s in p:
		if not s.is_valid_int() or s.length() > 3 or int(s) < 0 or int(s) > 255:
			return -1
		v = v << 8 | int(s)
	return v

static func ip_str(v: int) -> String:
	return "%d.%d.%d.%d" % [v >> 24 & 255, v >> 16 & 255, v >> 8 & 255, v & 255]

static func make_code(ip: String, p: int, no: int) -> String:
	var v := ip_int(ip)
	if v < 0 or p < PORT or p >= PORT + PORTS:
		return ""
	var x := (no & 1023) << 35 | (v << 3 | p - PORT) ^ _code_mask(no)
	x = x << 5 | _check(x)
	var s := ""
	for i in CODE_LEN:
		s = ALPHABET[x & 31] + s
		x >>= 5
	return s.left(5) + "-" + s.right(5)

static func _code_mask(no: int) -> int:
	var h := (no & 1023) + 1
	for i in 4:
		h = (h * 0x2545F491 + 0x3C6EF35F) & 0x7FFFFFFFF
		h ^= h >> 13
	return h

static func _check(x: int) -> int:
	var c := 7
	while x > 0:
		c = (c * 11 + (x & 31)) % 31
		x >>= 5
	return c

static func clean_code(s: String) -> String:
	var out := ""
	for c in s.to_upper().replace("O", "0").replace("I", "1").replace("L", "1"):
		if ALPHABET.contains(c):
			out += c
	return out.left(CODE_LEN)

static func parse_code(s: String) -> Array:
	var c := clean_code(s)
	if c.length() != CODE_LEN:
		return []
	var x := 0
	for ch in c:
		x = x << 5 | ALPHABET.find(ch)
	if _check(x >> 5) != (x & 31):
		return []
	var no := x >> 40
	var v := (x >> 5 & 0x7FFFFFFFF) ^ _code_mask(no)
	return [ip_str(v >> 3), PORT + (v & 7), no]

static func parse_addr(s: String) -> Array:
	var p := s.strip_edges().split(":")
	if p.size() > 2 or ip_int(p[0]) < 0:
		return []
	var pt := PORT
	if p.size() == 2:
		if not p[1].is_valid_int() or int(p[1]) < 1 or int(p[1]) > 65535:
			return []
		pt = int(p[1])
	return [ip_str(ip_int(p[0])), pt]


func host(first := 0) -> bool:
	is_host = true
	var r := RandomNumberGenerator.new()
	r.randomize()
	room_no = r.randi() & 1023
	for k in range(first, PORTS):
		if _open(PORT + k):
			port = PORT + k
			state = HOSTING
			order = [1]
			_push_room()
			return true
	_fail(Loc.t("Couldn't bind port %d–%d: close other copies of the game.") % [PORT, PORT + PORTS - 1])
	return false

func join(ip: String, p: int, no := -1) -> bool:
	is_host = false
	_join_room = no
	_join_ip = ip
	_join_port = p
	_nonce = randi() | 1
	if not _open(0):
		_fail(Loc.t("Couldn't open a socket."))
		return false
	state = JOINING
	_join_t = Time.get_ticks_usec()
	return true

func _open(p: int) -> bool:
	var s := PacketPeerUDP.new()
	if s.bind(p, "0.0.0.0", 1 << 20) != OK:
		return false
	_sock = s
	_run = true
	_thread = Thread.new()
	_thread.start(_listen, Thread.PRIORITY_HIGH)
	return true

func _listen() -> void:
	while _run:
		_mx.lock()
		while _sock.get_available_packet_count() > 0:
			var b := _sock.get_packet()
			if b.size() < 7 or b[0] != 0x4C or b[1] != 0x44:
				continue
			var ip := _sock.get_packet_ip()
			var pt := _sock.get_packet_port()
			var now := Time.get_ticks_usec()
			var id := b.decode_u32(3)
			if b[2] == T_PING:
				if _rx.has(id):
					_rx[id] = now
					b[2] = T_PONG
					_sock.set_dest_address(ip, pt)
					_sock.put_packet(b)
			elif b[2] == T_INPUT and _fwd.has(id):
				var f: Array = _fwd[id]
				for i in 2:
					if f[i][0] == ip and f[i][1] == pt:
						_sock.set_dest_address(f[1 - i][0], f[1 - i][1])
						_sock.put_packet(b)
						break
			elif _in.size() < 1024:
				_in.append([b, ip, pt, now])
		_mx.unlock()
		OS.delay_usec(500)

func _packet(type: int, id: int, body := PackedByteArray()) -> PackedByteArray:
	var b := PackedByteArray([0x4C, 0x44, type, 0, 0, 0, 0])
	b.encode_u32(3, id)
	b.append_array(body)
	return b

func _send(b: PackedByteArray, ip: String, p: int) -> void:
	if _sock == null or ip == "":
		return
	_mx.lock()
	_sock.set_dest_address(ip, p)
	_sock.put_packet(b)
	_mx.unlock()

func _heard(id: int) -> int:
	_mx.lock()
	var t: int = _rx.get(id, 0)
	_mx.unlock()
	return t

func _hear(id: int, at := 0) -> void:
	_mx.lock()
	_rx[id] = maxi(_rx.get(id, 0), at)
	_mx.unlock()

func _forget(id: int) -> void:
	_mx.lock()
	_rx.erase(id)
	_mx.unlock()

static func _profile() -> Dictionary:
	Profile.ensure()
	var s: Dictionary = Profile.stats["online"]
	return {"v": PROTO, "id": Net.build_id(), "nick": Profile.nick, "avatar": Profile.avatar, "matches": s["matches"], "wins": s["wins"]}

static func _clean_profile(d: Dictionary) -> Dictionary:
	var av := str(d.get("avatar", "")).left(16)
	return {"nick": Profile.clean_nick(str(d.get("nick", "")).left(64)), "avatar": av if av.is_valid_filename() else "",
		"matches": clampi(_int(d, "matches"), 0, 999999), "wins": clampi(_int(d, "wins"), 0, 999999)}

static func _int(d: Dictionary, k: String, def := 0) -> int:
	var v = d.get(k, def)
	return int(v) if v is int or v is float or v is bool else def

static func _dict(b: PackedByteArray, from: int) -> Dictionary:
	if b.size() > 4096 or b.size() < from + 8:
		return {}
	var v = bytes_to_var(b.slice(from))
	return v if v is Dictionary else {}

func close(reason := "", his_why := "") -> void:
	if state == CLOSED:
		return
	for l in links:
		for i in 3:
			_send(_packet(T_BYE, l.sid, his_why.to_utf8_buffer()), l.ip, l.port)
	_shut(reason)

func _fail(reason: String) -> void:
	_shut(reason)

func _shut(reason: String) -> void:
	state = CLOSED
	error = reason
	stop_fight()
	_run = false
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
	if _sock != null:
		_sock.close()
		_sock = null
	links.clear()

func close_match(reason: String, his_why := "") -> void:
	if not room():
		close(reason, his_why)
		return
	if is_host:
		auto = false
		_end_pair(his_why if his_why != "" else reason, my_id)
	else:
		send_msg({"m": "bad", "why": his_why if his_why != "" else reason})
	_broken(reason)

func quit_match() -> void:
	if is_host:
		_member_quit(my_id)
	elif not links.is_empty():
		send_to(links[0], {"m": "quit"})

func _broken(reason: String) -> void:
	stop_fight()
	lost = reason if reason != "" else Loc.t("Match stopped.")

func drop() -> void:
	close()
	if Net.cur == self:
		Net.cur = null
	queue_free()

var router := "not needed for Tailscale"
var router_ip := ""
var _upnp: UPNP
var _router_task := -1

func open_router() -> void:
	if _router_task >= 0 or _upnp != null or not is_host or _sock == null:
		return
	router = Loc.t("looking for a router…")
	_router_task = WorkerThreadPool.add_task(_map_port)

func _map_port() -> void:
	var u := UPNP.new()
	if u.discover(2000, 2, "InternetGatewayDevice") != UPNP.UPNP_RESULT_SUCCESS or u.get_gateway() == null or not u.get_gateway().is_valid_gateway():
		router = Loc.t("the router doesn't support UPnP")
		return
	if u.add_port_mapping(port, port, "Melty Blood Encore", "UDP", 0) != UPNP.UPNP_RESULT_SUCCESS:
		router = Loc.t("the router refused")
		return
	_upnp = u
	var ip := u.query_external_address()
	if ip_int(ip) < 0:
		router = Loc.t("port open, external address unknown")
		return
	router_ip = ip
	router = Loc.t("port open: %s") % ip

func _close_router() -> void:
	if _router_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_router_task)
		_router_task = -1
	if _upnp != null:
		_upnp.delete_port_mapping(port, "UDP")
		_upnp = null

func _exit_tree() -> void:
	_close_router()
	close()
	if Net.cur == self:
		Net.cur = null


func _process(_dt: float) -> void:
	pump()

func pump() -> void:
	if _sock == null:
		return
	_mx.lock()
	var got := _in
	_in = []
	_mx.unlock()
	for g in got:
		_receive(g[0], g[1], g[2], g[3])
		if _sock == null:
			return
	var now := Time.get_ticks_usec()
	if state == JOINING:
		if now - _hello_t > 200000:
			_hello_t = now
			var me := _profile()
			me["room"] = _join_room
			_send(_packet(T_HELLO, _nonce, var_to_bytes(me)), _join_ip, _join_port)
		if now - _join_t > 12000000:
			_fail(Loc.t("No answer from %s:%d. Check the code, the VPN and the host's firewall.") % [_join_ip, _join_port])
		return
	for l: Peer in links.duplicate():
		_ping(l, l.sid, now)
		for r in l.rel_out:
			if now - int(r[2]) > REL_RESEND_US + int(l.rtt * 1000.0):
				r[2] = now
				_send(r[1], l.ip, l.port)
		if now - _heard(l.sid) > LOST_US:
			_gone(l, Loc.t("Lost connection to your opponent.") if not room() else Loc.t("Connection lost: %s.") % str(l.prof.get("nick", "")))
			if _sock == null:
				return
	_path(now)
	if is_host:
		_host_step(now)
	_pull(now)

func _ping(l: Peer, id: int, now: int) -> void:
	if now - l.ping_us > 100000:
		l.ping_us = now
		var b := PackedByteArray()
		b.resize(8)
		b.encode_u64(0, now)
		_send(_packet(T_PING, id, b), l.ip, l.port)

func _path(now: int) -> void:
	if side < 0 or links.is_empty():
		return
	if is_host or opp == 1:
		var l := link_of(opp)
		if l != null:
			rtt = l.rtt
			jitter = l.jitter
		return
	if _dir != null and (now - _dir_t0 < DIRECT_TRY_US or now - _dir_seen < DIRECT_TRY_US):
		_ping(_dir, key, now)
	if direct():
		rtt = _dir.rtt
		jitter = _dir.jitter
	else:
		rtt = links[0].rtt + float(member(opp).get("rtt", 0.0))
		jitter = links[0].jitter * 1.5

func direct() -> bool:
	return is_host or opp == 1 or _dir != null and Time.get_ticks_usec() - _dir_seen < 700000

func _send_pair(b: PackedByteArray) -> void:
	var l: Peer = _dir if _dir != null and direct() else link_of(opp)
	if l != null:
		_send(b, l.ip, l.port)

func _find(id: int, ip: String) -> Peer:
	for l in links:
		if l.sid == id and l.ip == ip:
			return l
	return null

func _receive(b: PackedByteArray, ip: String, p: int, at: int) -> void:
	var id := b.decode_u32(3)
	match b[2]:
		T_HELLO:
			if is_host:
				_hello(b, id, ip, p)
			return
		T_WELCOME:
			if state == JOINING and id == _nonce and ip == _join_ip:
				var d := _dict(b, 7)
				if _int(d, "sid") != 0:
					var l := Peer.new()
					l.id = 1
					l.ip = ip; l.port = p
					l.sid = _int(d, "sid") & 0xFFFFFFFF
					l.prof = _clean_profile(d)
					links = [l]
					my_id = _int(d, "you", 2)
					seats = clampi(_int(d, "seats", 2), 2, SEATS_MAX)
					peer = l.prof
					_hear(l.sid, Time.get_ticks_usec())
					state = LINKED
			return
		T_REFUSE:
			if state == JOINING and id == _nonce:
				_fail(Loc.t(b.slice(7, 207).get_string_from_utf8()))
			return
		T_INPUT:
			if key != 0 and id == key and side >= 0:
				_got_input(b, at)
			return
	if b[2] == T_PONG and _dir != null and id == key and key != 0:
		if b.size() >= 15:
			_dir_seen = at
			_dir.port = p if ip == _dir.ip else _dir.port
			_dir.got_rtt((at - b.decode_u64(7)) / 1000.0)
		return
	var l := _find(id, ip)
	if l == null:
		return
	if l.port != p:
		l.port = p
		_set_relay()
	_hear(l.sid, at)
	match b[2]:
		T_PONG:
			if b.size() >= 15:
				l.got_rtt((at - b.decode_u64(7)) / 1000.0)
		T_REL: _got_rel(l, b)
		T_ACK:
			if b.size() >= 11:
				var n := b.decode_u32(7)
				l.rel_out = l.rel_out.filter(func(r): return int(r[0]) > n)
		T_BYE:
			var reason := Mods.clean(b.slice(7, 1200).get_string_from_utf8(), 400)
			if reason == "":
				reason = Loc.t("Your opponent left.") if not room() else (Loc.t("%s left the room.") % str(l.prof.get("nick", "")) if is_host else Loc.t("The host closed the room."))
			_gone(l, reason)
		T_WANT:
			if b.size() >= 15:
				var part := _feed_part(b.decode_u32(7), b.decode_u32(11))
				if not part.is_empty():
					_send(_packet(T_FEED, l.sid, part), l.ip, l.port)
		T_FEED:
			if not is_host or l.id == pair[0]:
				_got_feed(b)

func _hello(b: PackedByteArray, id: int, ip: String, p: int) -> void:
	var l: Peer = null
	for x in links:
		if x.nonce == id and x.ip == ip:
			l = x
	if l == null:
		var d := _dict(b, 7)
		if _int(d, "v") != PROTO or str(d.get("id", "")) != Net.build_id():
			_send(_packet(T_REFUSE, id, "Game versions differ: everyone needs the same one.".to_utf8_buffer()), ip, p)
			return
		var no := _int(d, "room", -1)
		if no != -1 and no != room_no:
			_send(_packet(T_REFUSE, id, "This code is from an earlier room: ask for the new one.".to_utf8_buffer()), ip, p)
			return
		if links.size() >= seats - 1:
			_send(_packet(T_REFUSE, id, "The room is already full.".to_utf8_buffer()), ip, p)
			return
		l = Peer.new()
		l.id = _next_id
		_next_id += 1
		l.ip = ip; l.port = p
		l.nonce = id
		l.sid = (randi() | 1) & 0xFFFFFFFF
		l.prof = _clean_profile(d)
		links.append(l)
		_hear(l.sid, Time.get_ticks_usec())
		state = LINKED
	var w := _profile()
	w["sid"] = l.sid
	w["you"] = l.id
	w["seats"] = seats
	_send(_packet(T_WELCOME, id, var_to_bytes(w)), ip, p)
	if not order.has(l.id) and l.rel_seq == 0:
		order.append(l.id)
		_push_room()
		if not room():
			_start_pair()
		elif phase == PH_FIGHT and not _fight.is_empty():
			send_to(l, _fight)


func send_to(l: Peer, d: Dictionary) -> void:
	if l == null or _sock == null:
		return
	l.rel_seq += 1
	var b := PackedByteArray([0, 0, 0, 0])
	b.encode_u32(0, l.rel_seq)
	b.append_array(var_to_bytes(d))
	var pk := _packet(T_REL, l.sid, b)
	l.rel_out.append([l.rel_seq, pk, Time.get_ticks_usec()])
	_send(pk, l.ip, l.port)

func send_msg(d: Dictionary) -> void:
	if state != LINKED or side < 0 or lost != "":
		return
	d["k"] = key
	if is_host:
		_observe(my_id, d)
	send_to(link_of(opp), d)

func _got_rel(l: Peer, b: PackedByteArray) -> void:
	if b.size() < 11:
		return
	var n := b.decode_u32(7)
	var fresh := n == l.rel_got + 1
	if fresh:
		l.rel_got = n
	var a := PackedByteArray([0, 0, 0, 0])
	a.encode_u32(0, l.rel_got)
	_send(_packet(T_ACK, l.sid, a), l.ip, l.port)
	if fresh:
		_message(l, _dict(b, 11))

func _message(l: Peer, d: Dictionary) -> void:
	var m := str(d.get("m", ""))
	if is_host:
		match m:
			"play": set_play(l.id, bool(_int(d, "on")))
			"quit": _member_quit(l.id)
			_:
				if _int(d, "k") != key or key == 0 or not l.id in pair:
					return
				var to: int = pair[1] if l.id == pair[0] else pair[0]
				_observe(l.id, d)
				if to == my_id:
					_match_message(d)
				elif link_of(to) != null:
					send_to(link_of(to), d)
		return
	match m:
		"room": _got_room(d)
		"pair": _got_pair(d)
		"unpair": _broken(Mods.clean(d.get("why", ""), 400))
		"lobby": to_lobby = true
		"wgo":
			_fight = d
			fresh_fight = true
			_new_feed()
		"wsum", "wpause": _watch_note(d)
		_:
			if side >= 0 and lost == "" and key != 0 and _int(d, "k") == key:
				_match_message(d)


func set_play(id: int, on: bool) -> void:
	if not is_host:
		send_to(link_of(1), {"m": "play", "on": int(on)})
		return
	if on and not order.has(id):
		order.append(id)
	elif not on and not (phase != PH_LOBBY and id in pair):
		order.erase(id)
	_push_room()

func start_queue(on := true) -> void:
	auto = on
	_count_us = 0
	if on and phase == PH_LOBBY and order.size() > 1:
		_start_pair()
	else:
		_push_room()

func set_rule(r: int) -> void:
	rule = posmod(r, RULES.size())
	_push_room()

func _push_room() -> void:
	if not is_host:
		return
	_room_us = Time.get_ticks_usec()
	roster.clear()
	var me_ := _clean_profile(_profile())
	me_["id"] = my_id
	me_["rtt"] = 0.0
	roster.append(me_)
	for l in links:
		var x: Dictionary = l.prof.duplicate()
		x["id"] = l.id
		x["rtt"] = snappedf(l.rtt, 0.1)
		roster.append(x)
	if not room():
		return
	var d := {"m": "room", "seats": seats, "rule": rule, "phase": phase, "pair": pair, "order": order, "left": count_left, "list": roster}
	for l in links:
		send_to(l, d)

func _got_room(d: Dictionary) -> void:
	seats = clampi(_int(d, "seats", 2), 2, SEATS_MAX)
	rule = clampi(_int(d, "rule"), 0, RULES.size() - 1)
	phase = clampi(_int(d, "phase"), 0, PH_FIGHT)
	count_left = clampi(_int(d, "left", -1), -1, 99)
	order = _ids(d.get("order"), SEATS_MAX)
	var p := _ids(d.get("pair"), 2)
	pair = p if p.size() == 2 else [0, 0]
	roster.clear()
	if d.get("list") is Array:
		for x in d["list"].slice(0, SEATS_MAX):
			if x is Dictionary:
				var m := _clean_profile(x)
				m["id"] = _int(x, "id")
				m["rtt"] = clampf(float(_int(x, "rtt")), 0.0, 5000.0)
				roster.append(m)

static func _ids(v: Variant, n: int) -> Array:
	return v.slice(0, n).filter(func(x): return x is int) if v is Array else []

func _host_step(now: int) -> void:
	if not room():
		return
	var was := count_left
	count_left = -1
	if phase == PH_LOBBY and auto and order.size() > 1:
		if _count_us == 0:
			_count_us = now + COUNT_US
		count_left = maxi(ceili((_count_us - now) / 1000000.0), 0)
		if now >= _count_us:
			_start_pair()
			return
	else:
		_count_us = 0
	if phase == PH_FIGHT and _done_w >= 0 and rotating() and now - _done_us > RESULT_US:
		_rotate(_done_w)
		return
	if count_left != was or now - _room_us > 1000000:
		_push_room()

func _start_pair() -> void:
	_count_us = 0
	count_left = -1
	pair = [order[0], order[1]]
	_forget(key)
	key = (randi() | 1) & 0xFFFFFFFF
	phase = PH_SELECT
	_done_w = -1
	_fight = {}
	fresh_fight = false
	_set_relay()
	_push_room()
	var own := {}
	for i in 2:
		var o: int = pair[1 - i]
		var d := {"m": "pair", "s": i, "k": key, "e": _room_epoch, "opp": o, "peer": member(o), "rounds": Settings.vs_rounds, "time": Settings.vs_time}
		if pair[i] == my_id:
			own = d
			continue
		if o != my_id:
			d["ip"] = link_of(o).ip
			d["port"] = link_of(o).port
		send_to(link_of(pair[i]), d)
	if own.is_empty():
		side = -1
	else:
		_got_pair(own)

func _set_relay() -> void:
	_mx.lock()
	_fwd.clear()
	if is_host and key != 0 and phase != PH_LOBBY and not my_id in pair and link_of(pair[0]) != null and link_of(pair[1]) != null:
		_fwd[key] = pair.map(func(i): return [link_of(i).ip, link_of(i).port])
	_mx.unlock()

func _got_pair(d: Dictionary) -> void:
	stop_fight()
	side = clampi(_int(d, "s"), 0, 1)
	opp = _int(d, "opp")
	if not is_host:
		_forget(key)
	key = _int(d, "k")
	peer = _clean_profile(d["peer"] if d.get("peer") is Dictionary else {})
	limits = [clampi(_int(d, "rounds", 2), 1, 5), clampi(_int(d, "time", 99), 0, 99)]
	lost = ""
	to_lobby = false
	_dir = null
	_dir_seen = 0
	var ip := str(d.get("ip", ""))
	if ip_int(ip) >= 0:
		_dir = Peer.new()
		_dir.ip = ip
		_dir.port = clampi(_int(d, "port"), 1, 65535)
		_dir_t0 = Time.get_ticks_usec()
		_hear(key)
	fresh_pair = true
	_pair_reset(_int(d, "e"))

func _observe(from: int, d: Dictionary) -> void:
	match str(d.get("m", "")):
		"go":
			if from != pair[0]:
				return
			_room_epoch = _int(d, "e")
			_fight = d.duplicate(true)
			_fight["m"] = "wgo"
			phase = PH_FIGHT
			_done_w = -1
			if room():
				fresh_fight = not my_id in pair
				_to_watchers(_fight)
				_new_feed()
				_push_room()
		"select":
			if from == pair[0]:
				phase = PH_SELECT
				_fight = {}
				fresh_fight = false
				if room():
					_to_watchers({"m": "lobby"})
					if not my_id in pair:
						to_lobby = true
					_push_room()
		"done":
			if from == pair[0] and _done_w < 0:
				_done_w = clampi(_int(d, "w"), 0, 2)
				_done_us = Time.get_ticks_usec()
		"sum":
			if room() and from == pair[0]:
				_to_watchers({"m": "wsum", "e": _int(d, "e"), "f": _int(d, "f"), "h": _int(d, "h")})
		"pause", "resume":
			if room():
				_to_watchers({"m": "wpause", "on": int(str(d["m"]) == "pause")})
		"bad":
			if room():
				auto = false
				_end_pair(Mods.clean(d.get("why", ""), 400), from)

func _to_watchers(d: Dictionary) -> void:
	for l in links:
		if not l.id in pair:
			send_to(l, d)
	if not my_id in pair and d["m"] in ["wsum", "wpause"]:
		_watch_note(d)

func _end_pair(reason: String, except := 0) -> void:
	if phase == PH_LOBBY:
		return
	for id: int in pair:
		if id == except:
			continue
		if id == my_id:
			_broken(reason)
		elif link_of(id) != null:
			send_to(link_of(id), {"m": "unpair", "why": reason})
	_to_watchers({"m": "lobby"})
	if not my_id in pair:
		to_lobby = true
	_free_pair()

func _free_pair() -> void:
	phase = PH_LOBBY
	pair = [0, 0]
	_fight = {}
	fresh_fight = false
	_done_w = -1
	_forget(key)
	key = 0
	_count_us = 0
	_set_relay()
	_push_room()

func _member_quit(id: int) -> void:
	order.erase(id)
	if id in pair and phase != PH_LOBBY:
		_end_pair(Loc.t("%s left the match.") % str(member(id).get("nick", "")), id)
	else:
		_push_room()

func _rotate(w: int) -> void:
	order = next_order(order, pair, w, rule)
	for l in links:
		send_to(l, {"m": "lobby"})
	to_lobby = true
	auto = true
	_free_pair()

static func next_order(q: Array, two: Array, w: int, r: int) -> Array:
	var rest := q.filter(func(i): return not i in two)
	var win: int = two[1] if w == 1 else two[0]
	var lose: int = two[0] if w == 1 else two[1]
	if r == RULE_WINNER and w < 2:
		return ([win] + rest + [lose]).filter(func(i): return q.has(i))
	if r == RULE_OFF:
		return q
	return (rest + [win, lose]).filter(func(i): return q.has(i))

func _gone(l: Peer, reason: String) -> void:
	if not is_host or not room():
		_fail(reason)
		return
	links.erase(l)
	_forget(l.sid)
	order.erase(l.id)
	if links.is_empty():
		state = HOSTING
	if l.id in pair and phase != PH_LOBBY:
		_end_pair(reason, l.id)
	else:
		_push_room()

func enter_lobby() -> void:
	to_lobby = false
	if fresh_pair:
		return
	stop_fight()
	side = -1
	opp = 0
	lost = ""
	_pair_reset(0)
