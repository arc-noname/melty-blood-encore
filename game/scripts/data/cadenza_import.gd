class_name CadenzaImport
extends RefCounted

const ID := "cadenza"
const K := 0xE3DF59AC
const HEAD := 0x7B9
const FILE_MAX := 16 << 20
const NEED := ["01.p", "04.p", "10.p"]
const MUSIC_WAV := {"found": ["81", 0.03, 0.0, 0.0], "vs": ["97", 0.0, 0.0, 0.44], "select_full": ["82", 0.0, 0.0, 0.04]}
const MUSIC_OGG := {"menu_abyss": ["80", 3.95], "online_wanderer": ["95", 3.321], "result": ["71", 0.967]}
const VOICE := {75: [75, 0], 77: [77, 0], 78: [78, 0], 79: [79, 0], 80: [80, 0], 81: [81, 0], 82: [82, 0], 83: [83, 0], 84: [84, 0],
	85: [85, 0], 89: [89, 0], 90: [90, 0], 92: [101, 0], 93: [93, 0.77], 94: [102, 0], 96: [104, 0]}
const VOICE_REST := {86: [86, 0], 91: [91, 0], 95: [100, 0], 97: [105, 0], 98: [106, 0], 99: [107, 0]}
const FACES := {0: ["Sion Eltnam", [0, 1, 2, 3, 4, 5, 6, 7]], 1: ["Arcueid", [0, 1, 2, 3, 5]], 2: ["Ciel", [0, 1, 2, 3]], 3: ["Akiha", [0, 1, 2, 3, 4, 5]],
	5: ["Hisui", [0, 1, 2, 3, 4]], 6: ["Kohaku", [0, 1, 2, 3, 4]], 7: ["Shiki Tohno", [0, 1, 2, 3, 4, 5]], 8: ["Miyako", [0, 1, 2]], 9: ["Wallachia", [0, 1]],
	10: ["Nero Chaos", [0, 1]], 11: ["Sion Tatari", [0, 1, 2, 3, 4]], 12: ["Red Arcueid", [0, 1, 2]], 13: ["Vermilion Akiha", [0, 1, 2]],
	14: ["Mech-Hisui", [0, 1]], 15: ["Shiki Nanaya", [0]], 17: ["Satsuki", [0, 1, 2, 3, 4, 5, 6]], 18: ["Len", [0, 1, 2, 3, 4]], 20: ["Neco-Arc", [0, 1, 2]],
	22: ["Aoko", [0, 1, 2]], 23: ["White Len", [0, 1, 2, 3, 4, 5, 6, 7, 8]], 25: ["Neco-Arc Chaos", [0, 1, 2, 3, 4, 5, 6, 7, 9, 10]], 28: ["Kouma Kishima", [0]]}
const CELL := Vector2i(112, 144)

var progress := 0.0
var done := false
var error := ""
var count := 0
var _src := ""
var _out := ""
var _thread: Thread
var _mx := Mutex.new()

static func find_dir(path: String) -> String:
	path = path.replace("\\", "/").trim_suffix("/")
	if not DirAccess.dir_exists_absolute(path):
		path = path.get_base_dir()
	var at := [path]
	for d in DirAccess.get_directories_at(path):
		at.append(path + "/" + d)
	for p: String in at:
		if NEED.all(func(n): return _is_archive(p + "/" + n)):
			return p
	return ""

static func _is_archive(p: String) -> bool:
	var f := FileAccess.open(p, FileAccess.READ)
	return f != null and f.get_buffer(10) == "PKFileInfo".to_ascii_buffer()

func start(src: String, mods_root: String) -> void:
	_src = src
	_out = mods_root + ID + "/"
	_thread = Thread.new()
	_thread.start(_run)

func finish() -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null

func _run() -> void:
	error = _all()
	done = true

func _all() -> String:
	for d in ["ui_music", "sprites/avatars", "sprites/common/se"]:
		if DirAccess.make_dir_recursive_absolute(_out + d) != OK:
			return Loc.t("Could not create the folder %s") % (_out + d)
	var ar := Archive.open(_src + "/10.p")
	if ar == null:
		return Loc.t("Couldn't open the archive: %s") % "10.p"
	var loops := {}
	for n: String in MUSIC_OGG:
		if FileAccess.file_exists("res://ui_music/%s.ogg" % n) and n == "result":
			continue
		var b := ar.read(MUSIC_OGG[n][0] + ".OGG")
		if _ogg(b) == null:
			return Loc.t("Couldn't open the archive: %s") % ("10.p / " + str(MUSIC_OGG[n][0]))
		_save("ui_music/%s.ogg" % n, b)
		loops[n] = MUSIC_OGG[n][1]
	for n: String in MUSIC_WAV:
		var c: Array = MUSIC_WAV[n]
		var pcm := _pcm(_ogg(ar.read(c[0] + ".OGG")), c[1], c[2], c[3], true)
		if pcm.is_empty():
			return Loc.t("Couldn't open the archive: %s") % ("10.p / " + str(c[0]))
		_save("ui_music/%s.wav" % n, _wav(pcm, 2))
	_save("ui_music/loops.json", JSON.stringify(loops).to_utf8_buffer())
	progress = 0.15
	ar = Archive.open(_src + "/04.p")
	if ar == null:
		return Loc.t("Couldn't open the archive: %s") % "04.p"
	var voice := VOICE.duplicate()
	for n: int in VOICE_REST:
		var f := FileAccess.open("res://sprites/common/se/SE%03d.wav" % n, FileAccess.READ)
		if f == null or f.get_buffer(28).decode_u32(24) == 22050:
			voice[n] = VOICE_REST[n]
	for n: int in voice:
		var pcm := _pcm(_ogg(ar.read("SE%03d.OGG" % voice[n][0])), 0.0, voice[n][1], 0.0, false)
		if not pcm.is_empty():
			_save("sprites/common/se/SE%03d.wav" % n, _wav(pcm, 1))
	progress = 0.25
	ar = Archive.open(_src + "/01.p")
	if ar == null:
		return Loc.t("Couldn't open the archive: %s") % "01.p"
	var jobs := []
	for n: int in FACES:
		jobs.append([n, ar.read("AC_FACE%02d_00.EX3" % n), ar.read("AC_FACE%02d_M.EX3" % n)])
	var good := {}
	var g := WorkerThreadPool.add_group_task(func(i: int):
		var ok := _face(jobs[i][0], jobs[i][1], jobs[i][2])
		_mx.lock()
		if ok:
			good[jobs[i][0]] = true
		progress += 0.75 / jobs.size()
		_mx.unlock(), jobs.size())
	WorkerThreadPool.wait_for_group_task_completion(g)
	var add := []
	for n: int in FACES:
		if good.has(n):
			for k: int in FACES[n][1]:
				add.append({"id": "%02d_%d" % [n, k], "char": n, "name": FACES[n][0]})
	_save("sprites/avatars/avatars.patch.json", JSON.stringify({"+": add}).to_utf8_buffer())
	_save("mod.json", JSON.stringify({"id": ID, "category": "music", "private": true, "name": "Act Cadenza", "version": "1.0",
		"desc": "Menu music, announcer and icons. Built from the files of your own copy of Act Cadenza. Do not share this folder: it holds someone else's music, voices and art."}, "\t").to_utf8_buffer())
	if good.is_empty():
		return Loc.t("Couldn't open the archive: %s") % "01.p"
	return ""

func _save(rel: String, b: PackedByteArray) -> void:
	var f := FileAccess.open(_out + rel, FileAccess.WRITE)
	if f != null:
		f.store_buffer(b)
		_mx.lock()
		count += 1
		_mx.unlock()


class Archive extends RefCounted:
	var f: FileAccess
	var at := {}
	var plain := false

	static func open(p: String) -> Archive:
		var a := Archive.new()
		a.f = FileAccess.open(p, FileAccess.READ)
		if a.f == null or a.f.get_buffer(10) != "PKFileInfo".to_ascii_buffer():
			return null
		a.f.seek(0x10)
		a.plain = a.f.get_32() == 1
		var n := a.f.get_32() ^ K
		if n > 20000 or 0x18 + n * 0x48 > a.f.get_length():
			return null
		a.f.seek(0x18)
		for i in n:
			var e := a.f.get_buffer(0x48)
			var nm := PackedByteArray()
			for j in 63:
				var c := e[j] ^ ((0x4E + i * 3 * j) & 255)
				if c == 0:
					break
				nm.append(c)
			var size := e.decode_u32(0x44) ^ K
			var off := e.decode_u32(0x40)
			if size <= FILE_MAX and off + size <= a.f.get_length():
				a.at[nm.get_string_from_ascii().to_upper()] = [off, size, nm]
		return a

	func read(name: String) -> PackedByteArray:
		if not at.has(name):
			return PackedByteArray()
		f.seek(at[name][0])
		var b := f.get_buffer(at[name][1])
		if not plain:
			var k: PackedByteArray = at[name][2]
			for j in mini(b.size(), HEAD):
				b[j] = b[j] ^ ((k[j % k.size()] + j + 3) & 255)
		return b


static func _ogg(b: PackedByteArray) -> AudioStreamOggVorbis:
	return AudioStreamOggVorbis.load_from_buffer(b) if b.size() > 64 and b.slice(0, 4) == "OggS".to_ascii_buffer() else null

const RATE := 44100

static func _pcm(o: AudioStreamOggVorbis, from: float, to: float, pad: float, stereo: bool) -> PackedByteArray:
	if o == null:
		return PackedByteArray()
	var ch := 2 if stereo else 1
	var n := int(((to if to > 0.0 else o.get_length()) - from) * RATE)
	var skip := int(from * RATE)
	var lead := int(pad * RATE)
	var out := PackedByteArray()
	out.resize((lead + n) * ch * 2)
	var p := o.instantiate_playback()
	p.start(0.0)
	var w := lead * ch * 2
	var i := -skip
	while i < n:
		var a: PackedVector2Array = p.mix_audio(AudioServer.get_mix_rate() / RATE, 4096)
		if a.is_empty():
			break
		for v in a:
			if i >= 0 and i < n:
				if stereo:
					out.encode_s16(w, clampi(roundi(v.x * 32767.0), -32768, 32767))
					out.encode_s16(w + 2, clampi(roundi(v.y * 32767.0), -32768, 32767))
				else:
					out.encode_s16(w, clampi(roundi((v.x + v.y) * 16383.5), -32768, 32767))
				w += ch * 2
			i += 1
	return out

static func _wav(pcm: PackedByteArray, ch: int) -> PackedByteArray:
	var h := StreamPeerBuffer.new()
	h.put_data("RIFF".to_ascii_buffer()); h.put_u32(36 + pcm.size()); h.put_data("WAVEfmt ".to_ascii_buffer())
	h.put_u32(16); h.put_u16(1); h.put_u16(ch); h.put_u32(RATE); h.put_u32(RATE * ch * 2); h.put_u16(ch * 2); h.put_u16(16)
	h.put_data("data".to_ascii_buffer()); h.put_u32(pcm.size())
	var b := h.data_array
	b.append_array(pcm)
	return b


static func llif(b: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	if b.size() < 0x4C or b.slice(0, 4) != "LLIF".to_ascii_buffer():
		return out
	var want := b.decode_u32(0x44)
	if want > FILE_MAX:
		return out
	var p := 0x48
	var end := b.size()
	while out.size() < want:
		var left := range(256)
		var right := []
		right.resize(256)
		right.fill(0)
		if p >= end:
			return PackedByteArray()
		var c := 0
		var cnt := b[p]
		p += 1
		while true:
			if cnt > 127:
				c += cnt - 127
				cnt = 0
			if c >= 256:
				break
			for _i in cnt + 1:
				if c > 255 or p + 1 >= end:
					return PackedByteArray()
				left[c] = b[p]
				p += 1
				if left[c] != c:
					right[c] = b[p]
					p += 1
				c += 1
			if c >= 256:
				break
			if p >= end:
				return PackedByteArray()
			cnt = b[p]
			p += 1
		if p + 2 > end:
			return PackedByteArray()
		var size := b[p] << 8 | b[p + 1]
		p += 2
		if p + size > end:
			return PackedByteArray()
		var full := []
		full.resize(256)
		for i in range(p, p + size):
			var x := b[i]
			if full[x] == null:
				_expand(x, left, right, full, 0)
			out.append_array(full[x])
		p += size
	return out.slice(0, want)

static func _expand(x: int, left: Array, right: Array, full: Array, depth: int) -> PackedByteArray:
	if full[x] == null:
		var r := PackedByteArray()
		if left[x] == x or depth > 64:
			r.append(x)
		else:
			r.append_array(_expand(left[x], left, right, full, depth + 1))
			r.append_array(_expand(right[x], left, right, full, depth + 1))
		full[x] = r
	return full[x]

static func _bmp(b: PackedByteArray) -> Array:
	if b.size() < 54 or b[0] != 0x42 or b[1] != 0x4D:
		return []
	var w := b.decode_s32(18)
	var h := b.decode_s32(22)
	var bpp := b.decode_u16(28) / 8
	var stride := (w * bpp + 3) & ~3
	if w < 1 or h < 1 or w > 4096 or h > 4096 or not bpp in [1, 3, 4] or b.decode_u32(10) + stride * h > b.size():
		return []
	return [w, h, bpp, b.decode_u32(10), stride]

func _face(n: int, ex: PackedByteArray, mask: PackedByteArray) -> bool:
	var a := llif(ex)
	var m := llif(mask)
	var ia := _bmp(a)
	var im := _bmp(m)
	if ia.is_empty() or im.is_empty() or ia[2] < 3 or ia[0] != im[0] or ia[1] != im[1]:
		return false
	for k: int in FACES[n][1]:
		var x0 := 8 + 128 * (k % 4)
		var y0 := 14 + 172 * (k / 4)
		if x0 + CELL.x > ia[0] or y0 + CELL.y > ia[1]:
			return false
		var px := PackedByteArray()
		px.resize(CELL.x * CELL.y * 4)
		var w := 0
		for y in range(y0, y0 + CELL.y):
			var pa: int = ia[3] + (ia[1] - 1 - y) * ia[4] + x0 * ia[2]
			var pm: int = im[3] + (im[1] - 1 - y) * im[4] + x0 * im[2]
			for x in CELL.x:
				px[w] = a[pa + 2]
				px[w + 1] = a[pa + 1]
				px[w + 2] = a[pa]
				px[w + 3] = (m[pm] - 128) * 2 + 1 if m[pm] > 128 else 0
				pa += ia[2]
				pm += im[2]
				w += 4
		_save("sprites/avatars/%02d_%d.png" % [n, k], Image.create_from_data(CELL.x, CELL.y, false, Image.FORMAT_RGBA8, px).save_png_to_buffer())
	return true
