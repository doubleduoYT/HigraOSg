class_name Storage
extends RefCounted
## 저장 공간 (v1.5.0g, 설정 › 정보): 기기 안에 HigraOSg가 쓰는 양을 묶음별로. 지울 수 있는 것은 지우기 단추.
## [[이름, 바이트, 지우기 키("" = 못 지움)], …] 큰 순서

const ITEMS := [
	["내 음악", ["user://music/"], "music"],
	["받은 음악", ["user://web_music/"], "web_music"],
	["사진", ["user://photos/"], ""],
	["녹음", ["user://recordings/"], ""],
	["HGAIM 모델 (받은 것)", ["user://hgaim/"], "hgaim"],
	["사용자 프로필", ["user://profiles/"], ""],
	["파일·설정", ["user://vfs.json", "user://settings.cfg"], ""],
	["문자·HGAI 대화·사용 시간", ["user://messages.json", "user://hgai_history.json", "user://usage.json"], "hgai_history"],
]


static func size_of(path: String) -> int:
	if path.ends_with("/"):
		if not DirAccess.dir_exists_absolute(path):
			return 0
		var n := 0
		for f in DirAccess.get_files_at(path):
			n += size_of(path + f)
		for d in DirAccess.get_directories_at(path):
			n += size_of(path + d + "/")
		return n
	if not FileAccess.file_exists(path):
		return 0
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_length() if f else 0


static func usage() -> Array:
	var out: Array = []
	for it in ITEMS:
		var n := 0
		for p in it[1]:
			n += size_of(p)
		out.append([it[0], n, it[2]])
	out.sort_custom(func(a, b): return a[1] > b[1])
	return out


static func total() -> int:
	var n := 0
	for u in usage():
		n += u[1]
	return n


static func fmt(n: int) -> String:
	if n >= 1024 * 1024:
		return "%.1fMB" % (n / 1048576.0)
	if n >= 1024:
		return "%dKB" % (n / 1024)
	return "%dB" % n


static func _rm_dir(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + f))
	for d in DirAccess.get_directories_at(path):
		_rm_dir(path + d + "/")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path + d))


## 지우기. 지운 바이트
static func clear(key: String) -> int:
	var before := total()
	match key:
		"music":
			for t in Audio.tracks.duplicate():
				if t.get("user", false) and Audio.has_method("remove_user_track"):
					Audio.remove_user_track(Audio.tracks.find(t))
			_rm_dir("user://music/")
		"web_music":
			_rm_dir("user://web_music/")
		"hgaim":
			if Brain.state != "loading":
				_rm_dir("user://hgaim/")
		"hgai_history":
			if FileAccess.file_exists("user://hgai_history.json"):
				DirAccess.remove_absolute(ProjectSettings.globalize_path("user://hgai_history.json"))
	return maxi(0, before - total())


## 지우기 추천: 큰 것 중 지울 수 있는 것 (1MB 넘는 것)
static func suggestions() -> Array:
	return usage().filter(func(u): return u[2] != "" and u[1] > 1024 * 1024)
