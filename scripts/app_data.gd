class_name AppData
extends RefCounted
## 설정 › 앱 (v1.1.0g): 앱마다 쓰는 저장 공간과 "데이터 지우기".
## 앱의 데이터 = 기기 파일(user://) + 가상 파일. 지우면 앱이 처음처럼 된다 (설정은 그대로).

## {앱 번호: [[종류 "user"|"vfs", 경로], …]} — 폴더는 "/"로 끝남
const DATA := {
	1: [["vfs", "/home/guest/.history"]],
	2: [["user", "user://music/"], ["user", "user://web_music/"]],
	4: [["user", "user://messages.json"]],
	5: [["user", "user://hgai_history.json"], ["user", "user://hgaim/"]],
	10: [["vfs", "/home/guest/notes.txt"], ["vfs", "/home/guest/notes/"]],
	13: [["user", "user://paint.png"]],
	14: [["user", "user://game.cfg"]],
	15: [["vfs", "/home/guest/calendar.txt"]],
	16: [["user", "user://usage.json"]],
	18: [["user", "user://photos/"]],
	19: [["vfs", "/home/guest/todo.txt"]],
	20: [["user", "user://recordings/"]],
	21: [["vfs", "/home/guest/budget.txt"]],
	22: [["vfs", "/home/guest/contacts.txt"]],
	23: [["vfs", "/home/guest/diary.txt"]],
}


static func has_data(app_id: int) -> bool:
	return DATA.has(Apps.base(app_id))


## 쓰는 바이트
static func size_of(app_id: int) -> int:
	var total := 0
	for d in DATA.get(Apps.base(app_id), []):
		if d[0] == "vfs":
			var p := str(d[1]).trim_suffix("/")
			if UI.fs.exists(p):
				total += UI.fs.size_of(p)
				if UI.fs.is_dir(p):
					for sub in UI.fs.descendants(p):
						total += UI.fs.size_of(p + "/" + str(sub).trim_suffix("/"))
		else:
			total += _user_size(str(d[1]))
	return total


static func _user_size(p: String) -> int:
	if p.ends_with("/"):
		if not DirAccess.dir_exists_absolute(p):
			return 0
		var t := 0
		for f in DirAccess.get_files_at(p):
			t += _user_size(p + f)
		for sd in DirAccess.get_directories_at(p):
			t += _user_size(p + sd + "/")
		return t
	if not FileAccess.file_exists(p):
		return 0
	var f := FileAccess.open(p, FileAccess.READ)
	return f.get_length() if f else 0


static func human(bytes: int) -> String:
	if bytes >= 1048576:
		return "%.1f MB" % (bytes / 1048576.0)
	if bytes >= 1024:
		return "%d KB" % (bytes / 1024)
	return "%d B" % bytes


## 데이터 지우기
static func clear(app_id: int) -> void:
	var id := Apps.base(app_id)
	for d in DATA.get(id, []):
		var p := str(d[1])
		if d[0] == "vfs":
			var vp := p.trim_suffix("/")
			if vp == "/home/guest/notes.txt":
				UI.fs.write(vp, "f", "")
			elif UI.fs.exists(vp):
				for sub in Array(UI.fs.descendants(vp)):
					UI.fs.remove(vp + "/" + str(sub).trim_suffix("/"))
				UI.fs.remove(vp)
		else:
			_remove_user(p)
	match id:
		2:
			Audio.tracks = Audio.tracks.filter(func(t): return not t.get("user", false))
			Audio.index = mini(Audio.index, Audio.tracks.size() - 1)
			Audio.music_changed.emit()
		4:
			Comm.messages = {}
			Comm.messages_changed.emit("")
		16:
			Usage.reload()
		5:
			Brain.unload()


static func _remove_user(p: String) -> void:
	if p.ends_with("/"):
		if not DirAccess.dir_exists_absolute(p):
			return
		for f in DirAccess.get_files_at(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p + f))
		for sd in DirAccess.get_directories_at(p):
			_remove_user(p + sd + "/")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	elif FileAccess.file_exists(p):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
