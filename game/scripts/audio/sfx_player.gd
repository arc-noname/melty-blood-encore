class_name SfxPlayer
extends Node

signal common_started(path: String)
const VOICES := 24
var enabled := true
var volume_db := Settings.SFX_BASE_DB
var _players: Array[AudioStreamPlayer] = []
var _owner: Array = []
var _key: Array = []
static var _cache := {}
static var _pre := {}
var _next := 0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = &"SFX"
		add_child(p)
		_players.append(p)
		_owner.append("")
		_key.append(null)

func play_event(ev: Dictionary) -> float:
	var bank := int(ev["bank"])
	if bank == 4:
		if not _again(null, String(ev.get("dir", ""))):
			_stop_own(String(ev.get("dir", "")))
		return 0.0
	var prob := int(ev.get("prob", 0))
	if prob > 0 and _rng.randi_range(0, 511) > prob:
		return 0.0
	var id := int(ev["id"]) + (_rng.randi_range(0, int(ev.get("n", 1)) - 1) if int(ev.get("n", 1)) > 1 else 0)
	var stream: AudioStream = null
	var path := ""
	if bank == 0:
		path = COMMON_DIR + "SE%03d.wav" % id
		if not Mods.exists(path):
			path = COMMON_DIR + "SE%03d.wav" % int(ev["id"])
		stream = _load(path)
	elif bank == 1:
		var se: Dictionary = ev.get("se", {})
		var fn: String = se.get(str(id), se.get(str(int(ev["id"])), ""))
		if fn != "":
			path = String(ev["dir"]) + "se/" + fn
			stream = _load(path)
	if stream == null:
		return 0.0
	var who := String(ev.get("dir", "")) if bank == 1 else ""
	if _again(stream, who):
		return _length(path, stream)
	if bank == 0:
		common_started.emit(COMMON_DIR + "SE%03d.wav" % (id if Mods.exists(COMMON_DIR + "SE%03d.wav" % id) else int(ev["id"])))
	if ev.get("stop", false):
		_stop_own(String(ev.get("dir", "")))
	if enabled:
		_play(stream, who, float(ev.get("db", 0.0)))
	return _length(path, stream)

func _length(path: String, stream: AudioStream) -> float:
	if not Mods.replaced(path):
		return stream.get_length()
	var key := "len " + path
	if not _cache.has(key):
		_cache[key] = AudioStreamWAV.load_from_file(ProjectSettings.globalize_path(path))
	return _cache[key].get_length() if _cache[key] != null else stream.get_length()

var net_frame := -1
var _log: Array = []
var _old: Array = []
const LOG_KEEP := 40
const SAME_NEAR := 10

func rewind(from: int) -> void:
	_old = _log.filter(func(r): return r[0] >= from)
	_log = _log.filter(func(r): return r[0] < from)

func settle() -> void:
	for r in _old:
		for i in VOICES:
			if r[1] != null and _key[i] == r[1] and _owner[i] == r[2] and _players[i].playing:
				_players[i].stop()
	_old.clear()
	while not _log.is_empty() and _log[0][0] < net_frame - LOG_KEEP:
		_log.pop_front()

func _again(stream: AudioStream, who: String) -> bool:
	if net_frame < 0:
		return false
	_log.append([net_frame, stream, who])
	for i in _old.size():
		if _old[i][1] == stream and _old[i][2] == who and absi(_old[i][0] - net_frame) <= SAME_NEAR:
			_old.remove_at(i)
			return true
	return false

func _stop_own(who: String) -> void:
	for i in VOICES:
		if _owner[i] != "" and _owner[i] == who:
			_players[i].stop()

const COMMON_DIR := "res://sprites/common/se/"

func _play(stream: AudioStream, owner := "", db := 0.0) -> void:
	if stream == null:
		return
	var ch := -1
	for i in VOICES:
		if _key[i] == stream and _owner[i] == owner and _players[i].playing:
			ch = i
			break
	if ch < 0:
		ch = _next
		for i in VOICES:
			if not _players[(_next + i) % VOICES].playing:
				ch = (_next + i) % VOICES
				break
		_next = (ch + 1) % VOICES
	var p := _players[ch]
	_owner[ch] = owner
	_key[ch] = stream
	p.stream = stream
	p.volume_db = volume_db + db
	p.play()

static func preload_dir(dir: String) -> void:
	if _pre.has(dir) or Mods.files(dir).is_empty() or not SpriteSkin.hook():
		return
	var j := DirJob.new()
	j.dir = dir
	j.task = WorkerThreadPool.add_task(j.read)
	_pre[dir] = j

class DirJob extends RefCounted:
	var dir := ""
	var got := {}
	var task := -1
	func read() -> void:
		for f in Mods.files(dir):
			if SpriteSkin.quitting:
				return
			if f.to_lower().ends_with(".wav"):
				got[dir + f] = AudioStreamWAV.load_from_file(Mods.file(dir + f))

static func collect() -> void:
	for dir in _pre:
		var j: DirJob = _pre[dir]
		if j != null and WorkerThreadPool.is_task_completed(j.task):
			WorkerThreadPool.wait_for_task_completion(j.task)
			_cache.merge(j.got)
			_pre[dir] = null

static func forget() -> void:
	stop_preload()
	_cache.clear()
	_pre.clear()

static func stop_preload() -> void:
	for dir in _pre:
		if _pre[dir] != null:
			WorkerThreadPool.wait_for_task_completion(_pre[dir].task)
			_pre[dir] = null

func _load(path: String) -> AudioStream:
	if not _cache.has(path):
		collect()
	if _cache.has(path):
		return _cache[path]
	var s: AudioStream = null
	var abs := Mods.file(path)
	if Mods.exists(path):
		s = AudioStreamWAV.load_from_file(abs)
	_cache[path] = s
	return s
