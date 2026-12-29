extends Node
## 머리 없이 돌리는 시험: godot --headless --path . res://tests/run_tests.tscn

var fails := 0
var count := 0


func check(cond: bool, what: String) -> void:
	count += 1
	if not cond:
		fails += 1
		printerr("FAIL: ", what)


func _ready() -> void:
	await get_tree().process_frame
	_shell()
	await _windows()
	print("%d checks, %d failed" % [count, fails])
	get_tree().quit(1 if fails > 0 else 0)


func _shell() -> void:
	var s := ShellCore.new()
	check(s.prompt() == "guest@higra:~$ ", "prompt home")
	check(s.run("pwd") == "/home/guest\n", "pwd")
	check(s.run("ls") == "readme.txt  notes.txt  \n", "ls home: " + s.run("ls"))
	check(s.run("ls /") .begins_with("bin/  etc/  home/  tmp/  var/  system/  proc/"), "ls root")
	check(s.run("cat readme.txt").begins_with("Welcome to HigraOSg Terminal."), "cat")
	check(s.run("cat /etc").contains("Is a directory"), "cat dir")
	check(s.run("cat nope") == "cat: nope: No such file or directory\n", "cat missing")
	check(s.run("cd /var/log") == "" and s.prompt() == "guest@higra:/var/log$ ", "cd abs")
	check(s.run("cd ..") == "" and s.cwd == "/var", "cd ..")
	check(s.run("cd") == "" and s.cwd == "/home/guest", "cd home")
	check(s.run("cd readme.txt").contains("Not a directory"), "cd file")
	check(s.run("mkdir work") == "" and s.fs.is_dir("/home/guest/work"), "mkdir")
	check(s.run("mkdir work").contains("File exists"), "mkdir exists")
	check(s.run("mkdir a/b").contains("No such file or directory"), "mkdir no parent")
	s.run("cd work")
	check(s.prompt() == "guest@higra:~/work$ ", "prompt sub")
	s.run("write hi.txt hello world")
	s.run("append hi.txt !")
	check(s.run("cat hi.txt") == "hello world!\n", "write append")
	check(s.run("rm ..").contains("Permission denied"), "rm protected")
	s.run("cd ..")
	check(s.run("rm work").contains("Directory not empty"), "rm not empty")
	s.run("rm work/hi.txt")
	check(s.run("rm work") == "" and not s.fs.exists("/home/guest/work"), "rm")
	check(s.run("tree /proc") == "/proc\n  version\n", "tree")
	check(s.run("uname -a").contains(UI.VERSION + "-beta"), "uname")
	check(s.run("cat /etc/os-release").contains("PRETTY_NAME=HigraOSg Beta " + UI.VERSION), "os-release")
	check(s.run("help") == ShellCore.HELP, "help")
	check(s.run("cat /proc/version") == "HigraKernel 0.3-godot on Godot runtime\n", "proc version")
	check(not (s.run("neofetch") + s.run("uname -a") + s.run("cat /etc/os-release")).to_lower().contains("entry"), "no entry text")
	check(s.run("foo") == "foo: command not found\n", "unknown")
	check(s.run("history").begins_with("1  pwd\n"), "history")
	var opened := []
	s.open_app.connect(func(id: int): opened.append(id))
	s.run("open phone")
	s.run("open messages")
	check(opened == [3, 4], "open apps")
	var p := []
	s.power.connect(func(k: String): p.append(k))
	check(s.run("shutdown -r now").contains("reboot NOW"), "shutdown -r")
	s.run("systemctl poweroff")
	check(p == ["reboot", "poweroff"], "power signals")


func _windows() -> void:
	UI.anim_enabled = false
	var main: Control = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var wm: WindowManager = main.wm
	wm.open(1)
	wm.open(3)
	check(wm.state(1) == 1 and wm.state(3) == 1 and wm.active == 3, "open two")
	wm.focus(1)
	check(wm.get_child(-1).app_id == 1, "focus raises")
	var r := Apps.float_rect(1)
	check(r.size == Vector2(960, 540) * 0.76, "float size")
	wm.toggle_maximize(1)
	check(wm.windows[1].size == UI.STAGE and wm.any_maximized(), "maximize")
	wm.toggle_maximize(1)
	check(wm.windows[1].size.is_equal_approx(r.size), "restore size %s vs %s" % [wm.windows[1].size, r.size])
	wm.minimize(3)
	check(wm.state(3) == 2 and not wm.windows[3].visible and wm.active == 1, "minimize")
	wm.open(3)
	check(wm.state(3) == 1 and wm.windows[3].visible and wm.active == 3, "unminimize")
	check(main.dock.icons[3].dot and main.dock.icons[1].dot and not main.dock.icons[4].dot, "dock dots")
	var shell = wm.windows[1].content
	shell.submit("open messages")
	check(wm.is_open(4), "shell opens messages")
	shell.submit("echo 안녕 HigraOS")
	check(shell.text().contains("안녕 HigraOS\n"), "shell echo korean")
	wm.close(3)
	await get_tree().process_frame
	check(wm.state(3) == 0, "close")
	main.launcher.open_menu(true)
	var shown := []
	for id in main.launcher._icons:
		if main.launcher._icons[id].visible:
			shown.append(id)
	shown.sort()
	check(shown == [1, 4], "switch menu shows open apps")
	# 위젯·충전
	var wd: HomeWidgets = main.widgets
	check(wd.time_label.text.length() > 0 and wd.date_label.text.ends_with("요일"), "widget clock")
	check(HomeWidgets.sky_from_code(0) == "맑음" and HomeWidgets.sky_from_code(2) == "구름조금"
		and HomeWidgets.sky_from_code(3) == "흐림" and HomeWidgets.sky_from_code(61) == "비"
		and HomeWidgets.sky_from_code(67) == "눈비" and HomeWidgets.sky_from_code(73) == "눈", "sky codes")
	wd.weather = {"sky": "맑음", "min": -3, "max": 5}
	wd._show_weather()
	check(wd.sky_label.text == "서울 · 맑음" and wd.temp_label.text == "최저 -3° / 최고 5°", "weather text")
	UI.widgets_enabled = false
	check(not wd.visible, "widgets off")
	UI.widgets_enabled = true
	check(wd.visible, "widgets on")
	main.charge.play_charge()
	check(main.charge.playing(), "charge anim starts")
	await get_tree().create_timer(1.2).timeout
	check(not main.charge.playing(), "charge anim ends")
	main.queue_free()
	await get_tree().process_frame
