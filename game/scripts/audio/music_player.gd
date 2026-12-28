class_name MusicPlayer
extends Node

const DIR := "res://music/"

var tracks: Array = []
var index := -1
var volume_db := Settings.MUSIC_BASE_DB
var muted := false
var player: AudioStreamPlayer

func _ready() -> void:
	player = AudioStreamPlayer.new()
	player.bus = &"Music"
	add_child(player)
	if not Mods.exists(DIR + "music.json"):
		return
	var d: Dictionary = Mods.json(DIR + "music.json")
	for t in d["tracks"]:
		if t["loop"]:
			tracks.append(t)

func available() -> bool:
	return not tracks.is_empty()

func play_id(id: int) -> void:
	for i in tracks.size():
		if int(tracks[i]["id"]) == id:
			play_index(i)
			return
	if available():
		play_index(0)

func play_stage(nm: String) -> void:
	var m = StageView.info(nm).get("music")
	if m is String:
		m = {"file": m}
	if not m is Dictionary or not m.has("file"):
		play_id(int(m) if m is float else (int(nm.substr(2)) if nm.begins_with("bg") else 1))
		return
	var path := StageView.DIR + nm + "/" + str(m["file"])
	for i in tracks.size():
		if tracks[i].get("path", "") == path:
			play_index(i)
			return
	tracks.append({"id": -1, "file": m["file"], "path": path, "title": Loc.of(m, "title") if m.has("title") else StageView.title(nm), "loop": true,
		"loop_pos": float(m.get("loop_pos", 0.0))})
	play_index(tracks.size() - 1)

func play_index(i: int) -> void:
	if not available():
		return
	index = posmod(i, tracks.size())
	var t: Dictionary = tracks[index]
	var stream := AudioStreamOggVorbis.load_from_file(Mods.file(t.get("path", DIR + t["file"])))
	if stream == null:
		return
	stream.loop = true
	stream.loop_offset = float(t["loop_pos"])
	player.stream = stream
	_apply_volume()
	player.play()

func next(step := 1) -> void:
	play_index(index + step)

func toggle_mute() -> void:
	muted = not muted
	_apply_volume()

func change_volume(delta_db: float) -> void:
	volume_db = clampf(volume_db + delta_db, -40.0, 0.0)
	_apply_volume()

var ducked := false
func duck(on: bool) -> void:
	if on != ducked:
		ducked = on
		_apply_volume()

func _apply_volume() -> void:
	player.volume_db = -80.0 if muted or ducked else volume_db

func status() -> String:
	if not available():
		return Loc.t("music: none")
	if index < 0:
		return Loc.t("music: off")
	var t: Dictionary = tracks[index]
	return "♪ %s  [%d/%d] %s%d%%" % [t["title"], index + 1, tracks.size(),
		"MUTE " if muted else "", Settings.music * 100 / Settings.VOL_STEPS]
