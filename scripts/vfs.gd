class_name VFS
extends RefCounted
## 셸 가상 파일 시스템. 엔트리판 리스트 `셸 FS 경로`·`셸 FS 종류`(d/f)·`셸 FS 내용`과 같은 처음 내용.
## 엔트리판은 세 리스트를 같은 번호로 맞췄고, 여기서는 경로 → {kind, content} 사전 하나에 순서를 따로 둔다
## (ls·tree가 엔트리판과 같은 차례로 보이게).

const HOME := "/home/guest"
## 쓰기 전용으로 지킬 경로 (엔트리판 rm의 Permission denied 목록)
const PROTECTED := ["/", "/bin", "/etc", "/home", "/home/guest", "/tmp", "/var", "/var/log"]

signal changed

var order: Array[String] = []
var nodes := {}


func _init() -> void:
	reset()


func reset() -> void:
	order.clear()
	nodes.clear()
	for d in ["/", "/bin", "/etc", "/home", "/home/guest", "/tmp", "/var", "/var/log"]:
		_add(d, "d", "")
	_add("/etc/hostname", "f", "higra")
	var ver: String = ProjectSettings.get_setting("application/config/version", UI.VERSION)
	_add("/etc/os-release", "f", "NAME=HigraOSg\nPRETTY_NAME=HigraOSg Beta %s\nVERSION=%s-beta\nID=higraosg\nTERMINAL=GodotLinux-0.2" % [ver, ver])
	_add("/home/guest/readme.txt", "f", "Welcome to HigraOSg Terminal. Type help to see OS and filesystem commands.")
	_add("/home/guest/notes.txt", "f", "Files in this virtual filesystem survive simulated reboot and power cycles during this run.")
	_add("/var/log/boot.log", "f", "HigraKernel: boot sequence initialized\nlauncher.service: started\nterminal.service: installed")
	for d in ["/system", "/system/apps", "/proc"]:
		_add(d, "d", "")
	_add("/etc/motd", "f", "HigraOSg virtual console")
	_add("/system/apps/terminal.app", "f", "name=Terminal\nversion=0.2\nscene=shell")
	_add("/system/apps/phone.app", "f", "name=PC\nversion=Beta\nscene=call")
	_add("/system/apps/messages.app", "f", "name=Messages\nversion=Beta\nscene=mesg")
	_add("/proc/version", "f", "HigraKernel 0.3-godot on Godot runtime")
	_add("/var/log/power.log", "f", "power-on: project started")


func _add(path: String, kind: String, content: String) -> void:
	if not nodes.has(path):
		order.append(path)
	nodes[path] = {"kind": kind, "content": content}


func exists(path: String) -> bool:
	return nodes.has(path)


func is_dir(path: String) -> bool:
	return nodes.has(path) and nodes[path]["kind"] == "d"


func read(path: String) -> String:
	return nodes[path]["content"]


static func parent(path: String) -> String:
	var i := path.rfind("/")
	return "/" if i <= 0 else path.substr(0, i)


## 엔트리판 `셸 경로 해석`: ~/, /, .., . 처리. 중간 조각이 없는 폴더면 "" (무효)
func resolve(cwd: String, arg: String) -> String:
	var target := cwd
	var rest := arg
	if arg.begins_with("/"):
		target = "/"
	elif arg == "~" or arg.begins_with("~/"):
		target = HOME
		rest = arg.substr(1)
	var parts := rest.split("/", false)
	for i in parts.size():
		var p: String = parts[i]
		if p == "..":
			target = parent(target)
		elif p != "." and p != "":
			target = ("/" + p) if target == "/" else (target + "/" + p)
			if i < parts.size() - 1 and not is_dir(target):
				return ""
	return target


## 바로 아래 항목 (폴더는 이름 뒤 "/"), 엔트리판 ls 차례
func children(dir: String) -> Array[String]:
	var prefix := "/" if dir == "/" else dir + "/"
	var out: Array[String] = []
	for p in order:
		if p != dir and p.begins_with(prefix) and p.length() > prefix.length():
			var name := p.substr(prefix.length())
			if not name.contains("/"):
				out.append(name + ("/" if nodes[p]["kind"] == "d" else ""))
	return out


## 아래 모든 항목 (tree)
func descendants(dir: String) -> Array[String]:
	var prefix := "/" if dir == "/" else dir + "/"
	var out: Array[String] = []
	for p in order:
		if p.begins_with(prefix) and p.length() > prefix.length():
			out.append(p.substr(prefix.length()) + ("/" if nodes[p]["kind"] == "d" else ""))
	return out


func write(path: String, kind: String, content: String) -> void:
	_add(path, kind, content)
	nodes[path]["t"] = int(Time.get_unix_time_from_system())
	changed.emit()


## 고친 때 (유닉스 초, 모르면 0) · 크기 (글자 바이트)
func mtime(path: String) -> int:
	return int(nodes[path].get("t", 0)) if nodes.has(path) else 0


func size_of(path: String) -> int:
	return str(nodes[path].get("content", "")).to_utf8_buffer().size() if nodes.has(path) else 0


## 이름 바꾸기 (같은 폴더 안). 폴더면 아래 것도 같이
func rename(src: String, new_name: String) -> bool:
	new_name = new_name.strip_edges()
	if not exists(src) or src in PROTECTED or new_name == "" or new_name.contains("/") or new_name in [".", ".."]:
		return false
	var dst := ("/" if parent(src) == "/" else parent(src) + "/") + new_name
	if exists(dst):
		return false
	var subs: Array = Array(descendants(src)) if is_dir(src) else []
	var i := order.find(src)
	nodes[dst] = nodes[src]
	order[i] = dst
	nodes.erase(src)
	for sub in subs:
		var rel := str(sub).trim_suffix("/")
		var j := order.find(src + "/" + rel)
		nodes[dst + "/" + rel] = nodes[src + "/" + rel]
		nodes.erase(src + "/" + rel)
		order[j] = dst + "/" + rel
	changed.emit()
	return true


## ---- 휴지통 (v1.1.0g): ~/.trash 로 옮기고 원래 자리를 기억. 30일 지나면 비움 ----
const TRASH := HOME + "/.trash"
const TRASH_DAYS := 30


func trash(path: String) -> String:
	if not exists(path) or path in PROTECTED or path == TRASH or path.begins_with(TRASH + "/"):
		return ""
	if not is_dir(TRASH):
		_add(TRASH, "d", "")
	var name := path.get_file()
	var dst := TRASH + "/" + name
	var k := 2
	while exists(dst):
		dst = TRASH + "/%s (%d)%s" % [name.get_basename(), k, ("." + name.get_extension()) if name.get_extension() != "" else ""]
		k += 1
	var from := path
	var tmp_name := dst.get_file()
	if tmp_name != name:
		# 같은 이름이 휴지통에 있으면 먼저 이름을 바꿔 옮긴다
		if not rename(path, tmp_name):
			return ""
		path = parent(path) + "/" + tmp_name if parent(path) != "/" else "/" + tmp_name
	if not move(path, TRASH):
		return ""
	nodes[dst]["from"] = from
	nodes[dst]["deleted"] = int(Time.get_unix_time_from_system())
	changed.emit()
	return dst


## 휴지통에서 원래 자리로 (자리가 없거나 같은 이름이 있으면 홈으로). 되살린 경로
func restore(trashed: String) -> String:
	if not exists(trashed) or parent(trashed) != TRASH:
		return ""
	var from: String = nodes[trashed].get("from", HOME + "/" + trashed.get_file())
	var dir := parent(from)
	if not is_dir(dir):
		dir = HOME
	var name := from.get_file()
	if trashed.get_file() != name and not exists(dir + "/" + name):
		rename(trashed, name)
		trashed = TRASH + "/" + name
	if not move(trashed, dir):
		return ""
	var back := ("/" if dir == "/" else dir + "/") + trashed.get_file()
	nodes[back].erase("from")
	nodes[back].erase("deleted")
	return back


## 휴지통 비우기 (older_than_days ≥ 0이면 그보다 오래된 것만). 지운 수
func empty_trash(older_than_days := -1) -> int:
	if not is_dir(TRASH):
		return 0
	var now := int(Time.get_unix_time_from_system())
	var n := 0
	for c in children(TRASH):
		var p := TRASH + "/" + c.trim_suffix("/")
		if older_than_days >= 0 and now - int(nodes[p].get("deleted", now)) < older_than_days * 86400:
			continue
		for sub in Array(descendants(p)):
			nodes.erase(p + "/" + str(sub).trim_suffix("/"))
			order.erase(p + "/" + str(sub).trim_suffix("/"))
		nodes.erase(p)
		order.erase(p)
		n += 1
	if n > 0:
		changed.emit()
	return n


func remove(path: String) -> void:
	nodes.erase(path)
	order.erase(path)
	changed.emit()


## 파일·폴더를 다른 폴더 안으로 옮기기 (파일 앱에서 끌어 놓기). 같은 이름이 있거나 제 안으로는 안 됨
func move(src: String, dst_dir: String) -> bool:
	if not exists(src) or not is_dir(dst_dir) or src == "/" or parent(src) == dst_dir:
		return false
	if dst_dir == src or dst_dir.begins_with(src + "/"):
		return false
	var dst := ("/" if dst_dir == "/" else dst_dir + "/") + src.get_file()
	if exists(dst):
		return false
	var subs: Array = Array(descendants(src)) if is_dir(src) else []
	_add(dst, nodes[src]["kind"], nodes[src].get("content", ""))
	for mk in ["t", "from", "deleted"]:
		if nodes[src].has(mk):
			nodes[dst][mk] = nodes[src][mk]
	for sub in subs:
		var from: String = src + "/" + str(sub).trim_suffix("/")
		_add(dst + "/" + str(sub).trim_suffix("/"), nodes[from]["kind"], nodes[from].get("content", ""))
	for sub in subs:
		var from2: String = src + "/" + str(sub).trim_suffix("/")
		nodes.erase(from2)
		order.erase(from2)
	nodes.erase(src)
	order.erase(src)
	changed.emit()
	return true


func to_json() -> String:
	var items := []
	for p in order:
		var meta := {}
		for mk in ["t", "from", "deleted"]:
			if nodes[p].has(mk):
				meta[mk] = nodes[p][mk]
		items.append([p, nodes[p]["kind"], nodes[p]["content"]] + ([meta] if not meta.is_empty() else []))
	return JSON.stringify({"version": 1, "items": items})


func load_json(text: String) -> void:
	var data = JSON.parse_string(text)
	if not (data is Dictionary and data.get("items") is Array):
		return
	order.clear()
	nodes.clear()
	for it in data["items"]:
		if it is Array and (it.size() == 3 or it.size() == 4):
			_add(str(it[0]), str(it[1]), str(it[2]))
			if it.size() == 4 and it[3] is Dictionary:
				for mk in ["t", "from", "deleted"]:
					if it[3].has(mk):
						nodes[str(it[0])][mk] = it[3][mk]
	# 시스템 파일은 늘 새 버전 내용 (저장본이 예전 버전이어도)
	var fresh := VFS.new()
	for p in ["/etc/os-release", "/proc/version"]:
		_add(p, "f", fresh.read(p))
