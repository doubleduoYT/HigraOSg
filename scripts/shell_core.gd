class_name ShellCore
extends RefCounted
## 셸 명령 (엔트리판 함수 `셸 명령 실행`과 같은 명령·같은 출력 글). 화면과 따로 두어 시험하기 쉽게 한다.
## 화면 밖의 일(창 열기, 전원, 음악)은 신호로 알린다.

signal open_app(id: int)
signal power(kind: String)        # "lock" "logout" "reboot" "poweroff" "exit"
signal music(cmd: String)         # "play" "pause" "next" "prev" "open"
signal clear_screen

const HELP := """HigraOSg terminal commands:
  help                     show this help
  apps                     list installed OS apps
  open APP                 open home, phone, or messages
  exit                     close Terminal and return home
  lock                     lock the screen
  logout                   return to the welcome screen
  reboot | restart         reboot HigraOSg
  poweroff | halt          turn HigraOSg off
  shutdown [-r|-h] now     reboot or power off
  systemctl reboot         reboot through systemctl
  systemctl poweroff       power off through systemctl
  music [play|pause|next|prev|open]  control Music
  uptime | neofetch        show HigraOSg information

Virtual filesystem commands:
  pwd, ls, cd, cat, mkdir, touch, write, append, rm, tree
  echo, history, whoami, id, hostname, uname, clear
"""
const REBOOT := "Broadcast message from root@higra:\nThe system is going down for reboot NOW!\n\n[ OK ] Syncing virtual filesystems\n[ OK ] Stopping terminal.service\nRestarting HigraOSg %s...\n"
const POWEROFF := "Broadcast message from root@higra:\nThe system is going down for poweroff NOW!\n\n[ OK ] Syncing virtual filesystems\n[ OK ] Stopping HigraOSg services\nPowering off.\n"

var fs := VFS.new()
var user := "guest"
var host := "higra"
var cwd := VFS.HOME
var history: Array[String] = []
var music_state := "paused"
var music_track := 1
var started_ms := Time.get_ticks_msec()


func prompt() -> String:
	var shown := cwd
	if cwd == VFS.HOME:
		shown = "~"
	elif cwd.begins_with(VFS.HOME + "/"):
		shown = "~" + cwd.substr(VFS.HOME.length())
	return "%s@%s:%s$ " % [user, host, shown]


func banner() -> String:
	return "HigraOSg Terminal 0.2\nHigraOSg Beta\nType help for available commands.\n\n"


## 한 줄을 실행하고 화면에 붙일 글을 돌려준다 (줄 끝 "\n" 포함)
func run(line: String) -> String:
	if line.length() > 0:
		history.append(line)
	var sp := line.find(" ")
	var cmd := (line if sp < 0 else line.substr(0, sp)).to_lower()
	var arg := "" if sp < 0 else line.substr(sp + 1)
	var low := arg.to_lower()
	match cmd:
		"":
			return ""
		"music":
			return _music(low)
		"help":
			return HELP
		"apps":
			return "Installed HigraOSg apps:\n  terminal    Terminal 0.2\n  phone       Phone Alpha\n  messages    Messages Alpha\n"
		"open":
			match low:
				"home", "launcher":
					power.emit("exit")
					return ""
				"phone", "call":
					open_app.emit(3)
					return ""
				"messages", "mesg":
					open_app.emit(4)
					return ""
				"terminal", "shell":
					return "terminal: already running\n"
			return "open: app not found: %s\n" % arg
		"exit":
			power.emit("exit")
			return ""
		"lock":
			power.emit("lock")
			return "lock\n"
		"logout":
			power.emit("logout")
			return "logout\n"
		"reboot", "restart":
			power.emit("reboot")
			return REBOOT % UI.VERSION
		"poweroff", "halt":
			power.emit("poweroff")
			return POWEROFF
		"shutdown":
			if low == "-r" or low == "-r now":
				power.emit("reboot")
				return REBOOT % UI.VERSION
			power.emit("poweroff")
			return POWEROFF
		"systemctl":
			match low:
				"reboot":
					power.emit("reboot")
					return REBOOT % UI.VERSION
				"poweroff":
					power.emit("poweroff")
					return POWEROFF
				"status":
					return "higraosg.target - HigraOSg graphical session\n   Active: active (running)\n terminal.service - active\n launcher.service - active\n"
			return "systemctl: unsupported operation: %s\n" % arg
		"uptime":
			return "up %s seconds, session active\n" % str(snappedf((Time.get_ticks_msec() - started_ms) / 1000.0, 0.1))
		"neofetch":
			return ("       /\\       guest@higra\n      /  \\      OS: HigraOSg Beta %s\n     / /\\ \\     Host: Higra Virtual Device\n"
				+ "    / ____ \\    Kernel: HigraKernel 0.3-godot\n   /_/    \\_\\   Shell: GodotLinux 0.2\n                UI: Higra Launcher Alpha\n") % UI.VERSION
		"status":
			return "HigraOSg is running. power=on session=graphical\n"
		"whoami":
			return user + "\n"
		"id":
			return "uid=1000(guest) gid=1000(guest) groups=1000(guest),27(system)\n"
		"hostname":
			return "higra\n"
		"uname":
			return "HigraOSg higra %s-beta #1 Godot SMP hg-godot-virtual\n" % UI.VERSION
		"clear":
			clear_screen.emit()
			return ""
		"pwd":
			return cwd + "\n"
		"echo":
			return arg + "\n"
		"ls":
			return _ls(arg)
		"cd":
			return _cd(arg)
		"cat":
			return _cat(arg)
		"mkdir":
			return _make(arg, "d", "mkdir", "mkdir: cannot create directory '%s'")
		"touch":
			return _make(arg, "f", "touch", "touch: cannot touch '%s'")
		"write", "append":
			return _write(cmd, arg)
		"rm":
			return _rm(arg)
		"tree":
			return _tree(arg)
		"history":
			var out := ""
			for i in history.size():
				out += "%d  %s\n" % [i + 1, history[i]]
			return out
	return "%s: command not found\n" % cmd


func _music(low: String) -> String:
	match low:
		"play", "resume":
			music_state = "playing"
			music.emit("play")
			return "music: playing\n"
		"pause":
			music_state = "paused"
			music.emit("pause")
			return "music: paused\n"
		"next":
			music_track += 1
			music.emit("next")
			return "music: next track\n"
		"prev", "previous":
			music_track = max(1, music_track - 1)
			music.emit("prev")
			return "music: previous track\n"
		"open":
			open_app.emit(2)
			return ""
	return "music: track %d / %s\n" % [music_track, music_state]


func _ls(arg: String) -> String:
	var p := fs.resolve(cwd, arg)
	if not fs.exists(p):
		return "ls: cannot access '%s': No such file or directory\n" % arg
	if not fs.is_dir(p):
		return p + "\n"
	var out := ""
	for name in fs.children(p):
		out += name + "  "
	return out + "\n"


func _cd(arg: String) -> String:
	if arg == "":
		cwd = VFS.HOME
		return ""
	var p := fs.resolve(cwd, arg)
	if not fs.exists(p):
		return "cd: %s: No such file or directory\n" % arg
	if not fs.is_dir(p):
		return "cd: %s: Not a directory\n" % arg
	cwd = p
	return ""


func _cat(arg: String) -> String:
	if arg == "":
		return "cat: missing operand\n"
	var p := fs.resolve(cwd, arg)
	if not fs.exists(p):
		return "cat: %s: No such file or directory\n" % arg
	if fs.is_dir(p):
		return "cat: %s: Is a directory\n" % arg
	return fs.read(p) + "\n"


func _make(arg: String, kind: String, cmd: String, fail: String) -> String:
	if arg == "":
		return "%s: missing %soperand\n" % [cmd, "" if kind == "d" else "file "]
	var p := fs.resolve(cwd, arg)
	if fs.exists(p):
		if kind == "d":
			return (fail % arg) + ": File exists\n"
		return ""  # touch: 있으면 그대로 (엔트리판과 같음)
	if p == "" or not fs.is_dir(VFS.parent(p)):
		return (fail % arg) + ": No such file or directory\n"
	fs.write(p, kind, "")
	return ""


func _write(cmd: String, arg: String) -> String:
	var sp := arg.find(" ")
	var first := arg if sp < 0 else arg.substr(0, sp)
	var rest := "" if sp < 0 else arg.substr(sp + 1)
	if first == "":
		return "%s: missing file operand\n" % cmd
	var p := fs.resolve(cwd, first)
	if fs.exists(p):
		if fs.is_dir(p):
			return "%s: %s: Is a directory\n" % [cmd, first]
		fs.write(p, "f", (fs.read(p) + rest) if cmd == "append" else rest)
		return ""
	if p == "" or not fs.is_dir(VFS.parent(p)):
		return "%s: %s: No such file or directory\n" % [cmd, first]
	fs.write(p, "f", rest)
	return ""


func _rm(arg: String) -> String:
	if arg == "":
		return "rm: missing operand\n"
	var p := fs.resolve(cwd, arg)
	if not fs.exists(p):
		return "rm: cannot remove '%s': No such file or directory\n" % arg
	if p in VFS.PROTECTED:
		return "rm: cannot remove '%s': Permission denied\n" % arg
	if fs.is_dir(p) and fs.children(p).size() > 0:
		return "rm: cannot remove '%s': Directory not empty\n" % arg
	fs.remove(p)
	return ""


func _tree(arg: String) -> String:
	var p := fs.resolve(cwd, arg)
	if not fs.exists(p):
		return "tree: %s: No such file or directory\n" % arg
	var out := p + "\n"
	if fs.is_dir(p):
		for name in fs.descendants(p):
			out += "  " + name + "\n"
	return out
