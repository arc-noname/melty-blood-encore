extends SceneTree

var _jobs: Array = []

func _init() -> void:
	var who := ""
	var to := ProjectSettings.globalize_path("res://").path_join("../unpacked").simplify_path() + "/"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--who="): who = a.substr(6).strip_edges().to_lower()
		elif a.begins_with("--to="): to = a.substr(5).trim_suffix("/") + "/"
	for dir: String in Mods._links:
		var d := dir.split("/")
		if who != "" and dir != who and d[0] != who and (d.size() < 2 or d[1].trim_suffix("_f").trim_suffix("_h") != who and d[1] != who):
			continue
		DirAccess.make_dir_recursive_absolute(to + dir)
		for f in Mods.files("res://" + dir + "/"):
			_jobs.append(["res://" + dir + "/" + f, to + dir + "/" + f])
	if not _jobs.is_empty():
		WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(_one, _jobs.size()))
	print("unpacked %d files to %s" % [_jobs.size(), to])
	quit()

func _one(i: int) -> void:
	var from := Mods.own(_jobs[i][0])
	var to: String = _jobs[i][1]
	if to.get_extension() == "png" and from.get_extension() == "webp":
		Image.load_from_file(from).save_png(to)
		return
	var f := FileAccess.open(to, FileAccess.WRITE)
	if f != null:
		f.store_buffer(FileAccess.get_file_as_bytes(from))
