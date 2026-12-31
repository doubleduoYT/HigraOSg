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
  open APP                 open an app (see apps)
  exit                     close Terminal and return home
  lock                     lock the screen
  passwd [OLD] NEW | -d OLD  set, change or remove the lock PIN (4-6 digits)
  settings [list|get K|set K V]  show or change settings
  sort [-r] / uniq [FILE]   sort lines, drop repeated lines
  CMD | CMD, CMD > FILE     pipe output to grep/head/tail/wc/cat/sort/uniq, or save it
  logout                   return to the welcome screen
  reboot | restart         reboot HigraOSg
  poweroff | halt          turn HigraOSg off
  shutdown [-r|-h] now     reboot or power off
  systemctl reboot         reboot through systemctl
  systemctl poweroff       power off through systemctl
  music [play|pause|next|prev|open]  control Music
  uptime | neofetch        show HigraOSg information
  date                     show the date and time
  cal [YYYY-MM] / cal next  calendar (* = event), next 30 days
  cal add DATE [HH:MM] text add an event (also: cal add tomorrow 15:00 …)

Virtual filesystem commands:
  pwd, ls [-l] [-a], cd, cat, mkdir, touch, write, append, rm [-r], tree
  cp SRC DST, mv SRC DST, head|tail [-n N] FILE, wc FILE, grep WORD FILE
  find [DIR] NAME, echo, whoami, id, hostname, uname, clear
  history [-c], !!, !N      show, clear or rerun earlier commands
  calc EXPR                calculate (e.g. calc 2*(3+4))
  ask TEXT                 ask HGAI (simple commands)
  echo TEXT > FILE, echo TEXT >> FILE   write or append with echo
  Tab completes commands and paths
"""
const REBOOT := "Broadcast message from root@higra:\nThe system is going down for reboot NOW!\n\n[ OK ] Syncing virtual filesystems\n[ OK ] Stopping terminal.service\nRestarting HigraOSg %s...\n"
const POWEROFF := "Broadcast message from root@higra:\nThe system is going down for poweroff NOW!\n\n[ OK ] Syncing virtual filesystems\n[ OK ] Stopping HigraOSg services\nPowering off.\n"

var fs: VFS
var user: String:
	get:
		return UI.user_name
var host := "higra"
var cwd := VFS.HOME
var history: Array[String] = []
var started_ms := Time.get_ticks_msec()


func _init(f: VFS = null) -> void:
	fs = f if f else UI.fs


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
	# !! 와 !N: 앞 명령 다시 (다시 쓴 줄을 먼저 보여 줌)
	if line == "!!" or (line.begins_with("!") and line.substr(1).is_valid_int()):
		var n := history.size() if line == "!!" else line.substr(1).to_int()
		if n < 1 or n > history.size():
			history.append(line)
			return "%s: event not found\n" % line
		var again := history[n - 1]
		return again + "\n" + run(again)
	if line.length() > 0:
		history.append(line)
		if history.size() > 200:
			history.pop_front()
		save_history()
	return _pipeline(line)


## 앞 명령의 출력 (파이프 | 뒤의 grep·head·tail·wc·cat·sort·uniq가 읽음)
var _stdin := ""
var _has_stdin := false


## 따옴표 밖의 기호 위치들
static func _split_outside_quotes(line: String, sep: String) -> PackedStringArray:
	var parts := PackedStringArray()
	var cur := ""
	var q := ""
	for ch in line:
		if q != "":
			if ch == q:
				q = ""
		elif ch == "\"" or ch == "'":
			q = ch
		elif ch == sep:
			parts.append(cur)
			cur = ""
			continue
		cur += ch
	parts.append(cur)
	return parts


## "명령 | 명령 > 파일": 출력을 다음 명령의 입력으로, 마지막 출력을 파일로 (echo 하나만이면 echo가 직접)
func _pipeline(line: String) -> String:
	var stages := _split_outside_quotes(line, "|")
	var target := ""
	var appending := false
	var last := stages[stages.size() - 1]
	var first_cmd := line.strip_edges().split(" ", false)[0].to_lower() if line.strip_edges() != "" else ""
	if not (stages.size() == 1 and first_cmd == "echo"):
		var red := _split_outside_quotes(last, ">")
		if red.size() >= 2:
			appending = red.size() >= 3 and red[red.size() - 2].strip_edges() == ""
			target = red[red.size() - 1].strip_edges()
			last = last.substr(0, last.find(">"))
			stages[stages.size() - 1] = last
			if target == "":
				return "shell: missing file after >\n"
	var out := ""
	_has_stdin = false
	for i in stages.size():
		var st := stages[i].strip_edges()
		if st == "" and stages.size() > 1:
			_has_stdin = false
			return "shell: syntax error near '|'\n"
		out = _exec(st)
		_stdin = out
		_has_stdin = true
	_has_stdin = false
	_stdin = ""
	if target != "":
		var p := fs.resolve(cwd, target)
		if p == "" or fs.is_dir(p) or not fs.is_dir(VFS.parent(p)):
			return "shell: %s: cannot write\n" % target
		var old := fs.read(p) if fs.exists(p) and appending else ""
		var body := out.trim_suffix("\n")
		fs.write(p, "f", (old + ("\n" if old != "" else "") + body) if appending else body)
		return ""
	return out


func _exec(line: String) -> String:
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
			var out := "Installed HigraOSg apps:\n"
			for n in ["terminal", "music", "phone", "messages", "hgai", "settings", "power", "calc", "clock", "notes", "files", "weather", "paint", "game", "calendar", "usage", "taskman", "photos", "todo", "recorder", "budget", "contacts", "diary"]:
				out += "  %-11s %s\n" % [n, Apps.app_name(Apps.OPEN_NAMES[n])]
			return out
		"open":
			match low:
				"home", "launcher":
					power.emit("exit")
					return ""
				"terminal", "shell":
					return "terminal: already running\n"
			if Apps.OPEN_NAMES.has(low):
				open_app.emit(Apps.OPEN_NAMES[low])
				return ""
			return "open: app not found: %s\n" % arg
		"cal":
			return _cal(arg)
		"date":
			var t := Time.get_datetime_dict_from_system()
			return "%04d-%02d-%02d %02d:%02d:%02d KST\n" % [t.year, t.month, t.day, t.hour, t.minute, t.second]
		"exit":
			power.emit("exit")
			return ""
		"lock":
			power.emit("lock")
			return "lock\n"
		"passwd":
			return _passwd(arg.split(" ", false))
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
			return "uid=1000(%s) gid=1000(%s) groups=1000(%s),27(system)\n" % [user, user, user]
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
			return _echo(arg)
		"ls":
			return _ls(arg)
		"cd":
			return _cd(arg)
		"cat":
			if arg == "" and _has_stdin:
				return _stdin
			return _cat(arg)
		"sort":
			var ls := _input_lines("sort", arg)
			if ls.size() == 1 and str(ls[0]).ends_with("\n") and str(ls[0]).begins_with("sort:"):
				return ls[0]
			ls.sort()
			if low.begins_with("-r"):
				ls.reverse()
			return "" if ls.is_empty() else "\n".join(ls) + "\n"
		"uniq":
			var ls := _input_lines("uniq", arg)
			var outl: Array = []
			for l in ls:
				if outl.is_empty() or outl[-1] != l:
					outl.append(l)
			return "" if outl.is_empty() else "\n".join(outl) + "\n"
		"settings":
			return _settings(arg.split(" ", false))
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
		"cp", "mv":
			return _copy(cmd, arg)
		"head", "tail":
			return _head(cmd, arg)
		"wc":
			return _wc(arg)
		"grep":
			return _grep(arg)
		"find":
			return _find(arg)
		"calc", "expr":
			if arg == "":
				return "calc: missing expression\n"
			return _calc(arg)
		"ask":
			if arg == "":
				return "ask: missing question\n"
			var h: Control = load("res://scripts/apps/hgai_app.gd").new()
			var a: String = h.answer(arg)
			h.free()
			return "[HGAI] " + a + "\n"
		"history":
			if low == "-c":
				history.clear()
				save_history()
				return ""
			var out := ""
			for i in history.size():
				out += "%d  %s\n" % [i + 1, history[i]]
			return out
	return "%s: command not found\n" % cmd


func _echo(arg: String) -> String:
	var app := arg.find(">>")
	var over := arg.find(">")
	if over < 0:
		return arg + "\n"
	var appending := app >= 0 and app == over
	var text := arg.substr(0, over).strip_edges()
	var file := arg.substr(over + (2 if appending else 1)).strip_edges()
	if file == "":
		return "echo: missing file after >\n"
	var p := fs.resolve(cwd, file)
	if fs.is_dir(p):
		return "echo: %s: Is a directory\n" % file
	if p == "" or not fs.is_dir(VFS.parent(p)):
		return "echo: %s: No such file or directory\n" % file
	var old := fs.read(p) if fs.exists(p) else ""
	fs.write(p, "f", (old + ("\n" if old != "" else "") + text) if appending else text)
	return ""


const COMMANDS := ["help", "apps", "open", "exit", "lock", "logout", "reboot", "restart", "poweroff", "halt", "shutdown",
	"systemctl", "music", "uptime", "neofetch", "status", "whoami", "id", "hostname", "uname", "clear", "pwd", "echo",
	"ls", "cd", "cat", "mkdir", "touch", "write", "append", "rm", "tree", "history", "date", "cp", "mv", "head", "tail",
	"wc", "grep", "find", "calc", "ask", "passwd", "sort", "uniq", "settings", "cal"]
const HISTORY_FILE := VFS.HOME + "/.history"


## 명령 기록은 숨김 파일 ~/.history에 (ls -a로 보임) — 셸을 다시 열어도 이어진다
func load_history() -> void:
	history.clear()
	if fs.exists(HISTORY_FILE):
		for l in fs.read(HISTORY_FILE).split("\n", false):
			history.append(l)


func save_history() -> void:
	if fs.is_dir(VFS.HOME):
		fs.write(HISTORY_FILE, "f", "\n".join(history))


## Tab 자동 완성: 첫 낱말은 명령, 그 뒤는 경로(또는 open 앱 이름). 고친 줄을 돌려주고, 후보가 여럿이면 hint에 목록
func complete(line: String) -> Dictionary:
	var sp := line.rfind(" ")
	var word := line.substr(sp + 1)
	var head := line.substr(0, sp + 1)
	var cands: Array[String] = []
	var after_pipe := head.strip_edges().ends_with("|")
	var hs := head.split(" ", false)
	if sp < 0 or after_pipe:
		for c in COMMANDS:
			if c.begins_with(word):
				cands.append(c + " ")
	elif hs.size() >= 1 and hs[-1] == "settings":
		for c in ["list", "get", "set"]:
			if c.begins_with(word):
				cands.append(c + " ")
	elif hs.size() >= 2 and hs[-2] == "settings" and hs[-1] in ["get", "set"]:
		for k in SETTING_KEYS:
			if k.begins_with(word):
				cands.append(k + " ")
	elif line.begins_with("open ") or line.begins_with("music "):
		var pool: Array = Apps.OPEN_NAMES.keys() if line.begins_with("open ") else ["play", "pause", "next", "prev", "open"]
		for n in pool:
			if str(n).begins_with(word):
				cands.append(str(n))
	else:
		var slash := word.rfind("/")
		var dir_part := word.substr(0, slash + 1)
		var base := word.substr(slash + 1)
		var dir := cwd if dir_part == "" else fs.resolve(cwd, dir_part)
		if dir != "" and fs.is_dir(dir):
			for n in fs.children(dir):
				if n.begins_with(base):
					cands.append(dir_part + n + ("" if n.ends_with("/") else " "))
	if cands.is_empty():
		return {"line": line, "hint": ""}
	if cands.size() == 1:
		return {"line": head + cands[0], "hint": ""}
	var common: String = cands[0]
	for c in cands:
		while not c.begins_with(common):
			common = common.substr(0, common.length() - 1)
	var hint := ""
	for c in cands:
		hint += c.strip_edges() + "  "
	return {"line": head + common, "hint": hint.strip_edges()}


func _music(low: String) -> String:
	match low:
		"play", "resume":
			Audio.play()
			music.emit("play")
			return "music: playing %s\n" % Audio.title()
		"pause":
			Audio.pause()
			music.emit("pause")
			return "music: paused\n"
		"next":
			Audio.next()
			music.emit("next")
			return "music: next track (%s)\n" % Audio.title()
		"prev", "previous":
			Audio.prev()
			music.emit("prev")
			return "music: previous track (%s)\n" % Audio.title()
		"open":
			open_app.emit(2)
			return ""
	return "music: track %d %s / %s\n" % [Audio.index + 1, Audio.title(), "playing" if Audio.playing else "paused"]


func _ls(arg: String) -> String:
	var long := false
	var all := false
	var rest: Array[String] = []
	for w in arg.split(" ", false):
		if w.begins_with("-") and w.length() > 1:
			long = long or w.contains("l")
			all = all or w.contains("a")
		else:
			rest.append(w)
	var target := " ".join(rest)
	var p := fs.resolve(cwd, target)
	if not fs.exists(p):
		return "ls: cannot access '%s': No such file or directory\n" % target
	if not fs.is_dir(p):
		return (_long_line(p, p) if long else p + "\n")
	var out := ""
	for name in fs.children(p):
		if name.begins_with(".") and not all:
			continue
		if long:
			var full := (p if p == "/" else p + "/") + name.trim_suffix("/")
			out += _long_line(full, name)
		else:
			out += name + "  "
	return out if long else out + "\n"


func _long_line(full: String, shown: String) -> String:
	var d := fs.is_dir(full)
	var n := fs.children(full).size() if d else fs.read(full).to_utf8_buffer().size()
	return "%s %-6s %6d  %s\n" % ["drwxr-xr-x" if d else "-rw-r--r--", user, n, shown]


func _two(cmd: String, arg: String) -> Array:
	var w := Array(arg.split(" ", false)).filter(func(x): return not x.begins_with("-"))
	if w.size() < 2:
		return []
	return [w[0], w[w.size() - 1]]


func _copy(cmd: String, arg: String) -> String:
	var w := _two(cmd, arg)
	if w.is_empty():
		return "%s: missing file operand\n" % cmd
	var src := fs.resolve(cwd, w[0])
	var dst := fs.resolve(cwd, w[1])
	if not fs.exists(src):
		return "%s: cannot stat '%s': No such file or directory\n" % [cmd, w[0]]
	if fs.is_dir(dst):
		dst = (dst if dst == "/" else dst + "/") + src.get_file()
	if dst == src:
		return "%s: '%s' and '%s' are the same file\n" % [cmd, w[0], w[1]]
	if cmd == "mv" and src in VFS.PROTECTED:
		return "mv: cannot move '%s': Permission denied\n" % w[0]
	if dst.begins_with(src + "/"):
		return "%s: cannot %s '%s' into itself\n" % [cmd, "copy" if cmd == "cp" else "move", w[0]]
	if not fs.is_dir(VFS.parent(dst)):
		return "%s: cannot create '%s': No such file or directory\n" % [cmd, w[1]]
	if fs.is_dir(src):
		if cmd == "cp" and not arg.split(" ", false).has("-r"):
			return "cp: -r not specified; omitting directory '%s'\n" % w[0]
		fs.write(dst, "d", "")
		for sub in fs.descendants(src):
			var s2 := src + "/" + sub.trim_suffix("/")
			fs.write(dst + "/" + sub.trim_suffix("/"), "d" if fs.is_dir(s2) else "f", "" if fs.is_dir(s2) else fs.read(s2))
	else:
		fs.write(dst, "f", fs.read(src))
	if cmd == "mv":
		_remove_tree(src)
	return ""


func _calc(arg: String) -> String:
	var expr := arg.replace("×", "*").replace("÷", "/").replace("x", "*").strip_edges()
	var ok := RegEx.create_from_string("^[0-9+\\-*/(). %]+$").search(expr) != null
	if ok:
		var e := Expression.new()
		# 정수끼리 나눌 때도 소수가 나오게 숫자를 실수로
		var fexpr := RegEx.create_from_string("(\\d+(?:\\.\\d+)?)").sub(expr, "$1.0", true).replace(".0.0", ".0")
		fexpr = RegEx.create_from_string("(\\d+\\.\\d+)\\.0").sub(fexpr, "$1", true)
		if e.parse(fexpr) == OK:
			var r = e.execute()
			if not e.has_execute_failed() and (r is float or r is int) and is_finite(float(r)):
				return preload("res://scripts/apps/calc_app.gd").fmt(float(r)) + "\n"
	return "calc: invalid expression\n"


func _remove_tree(p: String) -> void:
	if fs.is_dir(p):
		var subs := fs.descendants(p)
		subs.reverse()
		for sub in subs:
			fs.remove(p + "/" + sub.trim_suffix("/"))
	fs.remove(p)


func _file_arg(cmd: String, file: String) -> String:
	if file == "":
		return "%s: missing file operand\n" % cmd
	var p := fs.resolve(cwd, file)
	if not fs.exists(p):
		return "%s: %s: No such file or directory\n" % [cmd, file]
	if fs.is_dir(p):
		return "%s: %s: Is a directory\n" % [cmd, file]
	return ""


func _head(cmd: String, arg: String) -> String:
	var n := 10
	var w := arg.split(" ", false)
	if w.size() >= 2 and w[0] == "-n" and w[1].is_valid_int():
		n = maxi(0, w[1].to_int())
		w = w.slice(2)
	var file := " ".join(w)
	var lines: PackedStringArray
	if file == "" and _has_stdin:
		lines = _stdin.trim_suffix("\n").split("\n")
	else:
		var err := _file_arg(cmd, file)
		if err != "":
			return err
		lines = fs.read(fs.resolve(cwd, file)).split("\n")
	var part := lines.slice(0, n) if cmd == "head" else lines.slice(maxi(0, lines.size() - n))
	return "\n".join(part) + "\n"


func _wc(arg: String) -> String:
	var t: String
	if arg == "" and _has_stdin:
		t = _stdin.trim_suffix("\n")
	else:
		var err := _file_arg("wc", arg)
		if err != "":
			return err
		t = fs.read(fs.resolve(cwd, arg))
	return "%d %d %d %s\n" % [t.count("\n") + (1 if t != "" else 0), RegEx.create_from_string("\\S+").search_all(t).size(),
		t.to_utf8_buffer().size(), arg]


func _grep(arg: String) -> String:
	if _has_stdin and (arg.rfind(" ") < 0 or arg.begins_with("\"") and arg.ends_with("\"")):
		var w := arg.strip_edges().trim_prefix("\"").trim_suffix("\"").to_lower()
		var o := ""
		for l in _stdin.trim_suffix("\n").split("\n"):
			if l.to_lower().contains(w):
				o += l + "\n"
		return o
	var sp := arg.rfind(" ")
	if sp < 0:
		return "grep: usage: grep WORD FILE\n"
	var word := arg.substr(0, sp).strip_edges().trim_prefix("\"").trim_suffix("\"")
	var file := arg.substr(sp + 1)
	var err := _file_arg("grep", file)
	if err != "":
		return err
	var out := ""
	for l in fs.read(fs.resolve(cwd, file)).split("\n"):
		if l.to_lower().contains(word.to_lower()):
			out += l + "\n"
	return out


func _find(arg: String) -> String:
	var w := arg.split(" ", false)
	var dir := cwd
	var name := ""
	if w.size() >= 2:
		dir = fs.resolve(cwd, w[0])
		name = w[1]
	elif w.size() == 1:
		name = w[0]
	if not fs.is_dir(dir):
		return "find: '%s': No such file or directory\n" % (w[0] if w.size() > 0 else "")
	var out := ""
	for sub in fs.descendants(dir):
		var base := sub.trim_suffix("/").get_file()
		if name == "" or base.matchn(name) or base.to_lower().contains(name.to_lower()):
			out += ((dir if dir == "/" else dir + "/") + sub) + "\n"
	return out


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
	var recursive := false
	for flag in ["-r ", "-rf ", "-fr ", "-R "]:
		if arg.begins_with(flag):
			recursive = true
			arg = arg.substr(flag.length()).strip_edges()
	if arg == "":
		return "rm: missing operand\n"
	var p := fs.resolve(cwd, arg)
	if not fs.exists(p):
		return "rm: cannot remove '%s': No such file or directory\n" % arg
	if p in VFS.PROTECTED:
		return "rm: cannot remove '%s': Permission denied\n" % arg
	if fs.is_dir(p) and fs.children(p).size() > 0:
		if recursive:
			for sub in fs.descendants(p):
				if (p + "/" + sub.trim_suffix("/")) in VFS.PROTECTED:
					return "rm: cannot remove '%s': Permission denied\n" % arg
			_remove_tree(p)
			return ""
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


## passwd: 잠금 PIN. 이미 PIN·패턴이 있으면 지금 코드를 먼저 (HigraOSg 안의 잠금일 뿐)
func _passwd(a: PackedStringArray) -> String:
	var has := UI.lock_hash != ""
	if a.is_empty():
		return "passwd: lock is %s\nusage: passwd [OLD] NEW  |  passwd -d OLD\n" % (UI.lock_mode if has else "swipe (no PIN)")
	if a[0] == "-d":
		if not has:
			return "passwd: no PIN set\n"
		if a.size() < 2 or not UI.check_lock(a[1]):
			return "passwd: authentication failure\n"
		UI.set_lock("swipe", "")
		return "passwd: lock removed (swipe to unlock)\n"
	var new_code: String = a[-1]
	if has and (a.size() < 2 or not UI.check_lock(a[0])):
		return "passwd: authentication failure\n"
	if not new_code.is_valid_int() or new_code.length() < 4 or new_code.length() > 6 or new_code.begins_with("-"):
		return "passwd: PIN must be 4-6 digits\n"
	UI.set_lock("pin", new_code)
	return "passwd: PIN updated\n"


func _input_lines(cmd: String, arg: String) -> Array:
	if arg.strip_edges().begins_with("-"):
		arg = arg.strip_edges().substr(2).strip_edges()
	if arg == "" and _has_stdin:
		var t := _stdin.trim_suffix("\n")
		return [] if t == "" else Array(t.split("\n"))
	var err := _file_arg(cmd, arg)
	if err != "":
		return [err]
	var t2 := fs.read(fs.resolve(cwd, arg))
	return [] if t2 == "" else Array(t2.split("\n"))


## settings: 셸에서 설정 보기·바꾸기 (잠금 비밀값은 빼고)
const SETTING_KEYS := ["anim_enabled", "app_splash", "splash_len", "splash_first_only", "clock_24h", "widgets_enabled",
	"sound_enabled", "wallpaper", "language", "hgai_model", "theme", "accent", "theme_auto", "font_size", "high_contrast",
	"portrait", "user_name", "auto_lock_min", "lock_on_boot", "lock_notes", "lock_music", "lock_sound",
	"drag_fade", "snap_windows", "dnd", "dnd_night", "lock_hgai"]


func _settings(a: PackedStringArray) -> String:
	if a.is_empty() or a[0] == "list":
		var o := ""
		for k in SETTING_KEYS:
			o += "%-18s %s\n" % [k, str(UI.get(k))]
		return o
	if a.size() < 2 or not a[1] in SETTING_KEYS:
		return "usage: settings list | settings get KEY | settings set KEY VALUE\n"
	var k := a[1]
	if a[0] == "get":
		return str(UI.get(k)) + "\n"
	if a[0] != "set" or a.size() < 3:
		return "usage: settings set KEY VALUE\n"
	var raw := " ".join(a.slice(2))
	var cur = UI.DEFAULTS[k]
	var v
	if cur is bool:
		if raw.to_lower() in ["true", "on", "1", "yes"]:
			v = true
		elif raw.to_lower() in ["false", "off", "0", "no"]:
			v = false
		else:
			return "settings: %s takes on/off\n" % k
	elif cur is int:
		if not raw.is_valid_int():
			return "settings: %s takes a number\n" % k
		v = raw.to_int()
	else:
		v = raw
	UI.set(k, v)
	return "%s = %s\n" % [k, str(UI.get(k))]


## cal: 이달 달력(일정 있는 날 *)과 오늘 일정 · cal 2027-01 · cal add 2027-01-05 09:00 운동 · cal next
func _cal(arg: String) -> String:
	var path := Cal.PATH
	var text := fs.read(path) if fs.exists(path) and not fs.is_dir(path) else ""
	var evs := Cal.all_events(text)
	var a := arg.strip_edges()
	var today := Cal.today()
	if a.begins_with("add "):
		var p := Cal.parse_add(a.substr(4))
		if p.is_empty():
			return "cal: usage: cal add YYYY-MM-DD [HH:MM] text\n"
		var line: String = p.date + (" " + p.time if p.time != "" else "") + (" every:" + p.repeat if p.repeat != "" else "") + " " + p.text
		fs.write(path, "f", (text.trim_suffix("\n") + "\n" if text.strip_edges() != "" else "") + line + "\n")
		return "added: %s\n" % line
	if a == "next":
		var out := ""
		for x in Cal.upcoming(today, 30, evs):
			out += "%s %s\n" % [x[0], Cal.describe(x[1])]
		return out if out != "" else "no events in the next 30 days\n"
	var d := Cal.parse_date(today)
	var y: int = d.year
	var m: int = d.month
	if a != "":
		var p2 := a.split("-")
		if p2.size() == 2 and p2[0].is_valid_int() and p2[1].is_valid_int() and int(p2[1]) >= 1 and int(p2[1]) <= 12:
			y = int(p2[0])
			m = int(p2[1])
		else:
			return "cal: usage: cal [YYYY-MM] | cal next | cal add YYYY-MM-DD [HH:MM] text\n"
	var out2 := Cal.month_text(y, m, evs)
	var todays := Cal.events_on(today, evs)
	if a == "" and not todays.is_empty():
		out2 += "today:\n"
		for e in todays:
			out2 += "  %s\n" % Cal.describe(e)
	return out2
