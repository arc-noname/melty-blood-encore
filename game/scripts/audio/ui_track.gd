class_name UiTrack
extends RefCounted

static func open(path: String, loop_at := -1.0) -> AudioStream:
	var name := path.get_file().get_basename()
	var base := path.get_basename()
	var w := base + ".wav"
	if Mods.exists(w):
		return AudioStreamWAV.load_from_file(Mods.file(w))
	if not Mods.exists(path):
		return null
	var o := AudioStreamOggVorbis.load_from_file(Mods.file(path))
	if o != null and loop_at >= 0.0:
		var l = Mods.json("res://ui_music/loops.json") if Mods.exists("res://ui_music/loops.json") else null
		var at = l.get(name) if l is Dictionary else null
		o.loop = true
		o.loop_offset = float(at) if at is float else loop_at
	return o
