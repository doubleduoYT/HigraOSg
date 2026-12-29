class_name VFS
extends RefCounted
## 셸 가상 파일 시스템. 엔트리판 리스트 `셸 FS 경로`·`셸 FS 종류`(d/f)·`셸 FS 내용`과 같은 처음 내용.
## 엔트리판은 세 리스트를 같은 번호로 맞췄고, 여기서는 경로 → {kind, content} 사전 하나에 순서를 따로 둔다
## (ls·tree가 엔트리판과 같은 차례로 보이게).

const HOME := "/home/guest"
## 쓰기 전용으로 지킬 경로 (엔트리판 rm의 Permission denied 목록)
const PROTECTED := ["/", "/bin", "/etc", "/home", "/home/guest", "/tmp", "/var", "/var/log"]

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
	_add("/etc/os-release", "f", "NAME=HigraOSg\nPRETTY_NAME=HigraOSg Beta %s\nVERSION=%s-beta\nID=higraosg\nTERMINAL=GodotLinux-0.2" % [UI.VERSION, UI.VERSION])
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


func remove(path: String) -> void:
	nodes.erase(path)
	order.erase(path)
