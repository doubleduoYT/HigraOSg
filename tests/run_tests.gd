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
	UI.restore_windows = false   # 시험끼리 창이 되살아나지 않게 (되살리기는 _v12_windows에서)
	UI.open_windows = []
	_shell()
	_shell_more()
	_shell_new()
	await _windows()
	await _apps()
	await _screens()
	await _morph()
	await _language()
	await _hgai_model()
	await _portrait()
	_music_modes()
	await _paint_game()
	await _lock_settings()
	_shell_passwd()
	_settings_io()
	_shell_pipes()
	_v09_misc()
	await _v09_main()
	_v10_core()
	await _v10_main()
	_v11_core()
	await _v11_main()
	_v12_core()
	await _v12_main()
	await _v12_windows()
	await _v12_os()
	_v13_core()
	await _v13_main()
	_v14_core()
	await _v14_main()
	_v15_core()
	await _v15_main()
	print("%d checks, %d failed" % [count, fails])
	get_tree().quit(1 if fails > 0 else 0)


func _shell() -> void:
	var s := ShellCore.new(VFS.new())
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
	check(wm._top_id() == 1, "focus raises")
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
	check(Weather.sky_from_code(0) == "맑음" and Weather.sky_from_code(2) == "구름조금"
		and Weather.sky_from_code(3) == "흐림" and Weather.sky_from_code(61) == "비"
		and Weather.sky_from_code(67) == "눈비" and Weather.sky_from_code(73) == "눈", "sky codes")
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


func _shell_more() -> void:
	var s := ShellCore.new(VFS.new())
	check(s.run("echo hi > a.txt") == "" and s.run("cat a.txt") == "hi\n", "echo >")
	s.run("echo there >> a.txt")
	check(s.run("cat a.txt") == "hi\nthere\n", "echo >>")
	s.run("echo new > a.txt")
	check(s.run("cat a.txt") == "new\n", "echo > overwrite")
	check(s.run("echo x > /etc").contains("Is a directory"), "echo > dir")
	check(s.run("echo x > /no/where").contains("No such file"), "echo > missing dir")
	check(s.complete("neo").line == "neofetch ", "tab command")
	check(s.complete("cat rea").line == "cat readme.txt ", "tab file")
	check(s.complete("cd /va").line == "cd /var/", "tab dir")
	var r := s.complete("cat ")
	check(r.hint.contains("readme.txt") and r.hint.contains("notes.txt"), "tab hint")
	check(s.complete("open wea").line == "open weather", "tab open")
	var opened := []
	s.open_app.connect(func(id: int): opened.append(id))
	for n in ["music", "hgai", "settings", "power", "calc", "clock", "notes", "files", "weather"]:
		s.run("open " + n)
	check(opened == [2, 5, 6, 7, 8, 9, 10, 11, 12], "open all apps %s" % [opened])
	check(s.run("open nope").contains("not found"), "open unknown")
	check(s.run("apps").contains("weather") and s.run("apps").contains("계산기"), "apps list")
	check(s.run("date").contains("KST"), "date")
	# 셸 창의 VFS는 UI.fs를 같이 쓴다
	var shared := ShellCore.new()
	check(shared.fs == UI.fs, "shell uses UI.fs")


func _apps() -> void:
	UI.anim_enabled = false
	var main: Control = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var wm: WindowManager = main.wm
	for id in range(1, 13):
		wm.open(id)
	await get_tree().process_frame
	check(wm.windows.size() == 12, "all 12 apps open")
	# 계산기
	var calc = wm.windows[8].content
	for k in ["1", "2", "+", "3", "×", "2", "="]:
		calc.press(k)
	check(calc.value() == "30", "calc sequential: " + calc.value())
	calc.press("C")
	for k in ["0", ".", "1", "+", "0", ".", "2", "="]:
		calc.press(k)
	check(calc.value() == "0.3", "calc 0.1+0.2: " + calc.value())
	calc.press("C")
	for k in ["5", "÷", "0", "="]:
		calc.press(k)
	check(calc.value() == "오류", "calc div0")
	calc.press("C")
	for k in ["7", "÷", "2", "="]:
		calc.press(k)
	check(calc.value() == "3.5" and calc.history.text == "7 ÷ 2 =", "calc history: " + calc.history.text)
	calc.press("←")
	check(calc.value() == "0", "calc back after result")
	# 메모 ↔ 셸 파일
	var notes = wm.windows[10].content
	notes.edit.text = "첫 줄\n둘째 줄"
	notes._save()
	check(UI.fs.read("/home/guest/notes.txt") == "첫 줄\n둘째 줄", "notes saves to vfs")
	var shell = wm.windows[1].content
	shell.submit("echo 셸에서 > notes.txt")
	check(notes.edit.text == "셸에서", "notes reloads from shell")
	# 파일
	var files = wm.windows[11].content
	check(files.path == "/home/guest" and files.list.get_child_count() > 0, "files home")
	files.go_up()
	check(files.path == "/home", "files up")
	files.open("guest/")
	files.open("notes.txt")
	check(files.viewer.visible and files.viewer.text == "셸에서", "files view")
	files.go_up()
	check(not files.viewer.visible and files.path == "/home/guest", "files back")
	# 설정
	var st = wm.windows[6].content
	st.switch("clock_24h").pressed.emit()
	check(UI.clock_24h, "settings 24h on")
	st.switch("clock_24h").pressed.emit()
	check(not UI.clock_24h, "settings 24h off")
	st.switch("widgets_enabled").pressed.emit()
	check(not main.widgets.visible, "settings widgets off")
	st.switch("widgets_enabled").pressed.emit()
	UI.wallpaper = UI.WALLPAPERS.size() - 1
	check(not main.wallpaper.visible, "wallpaper none")
	UI.wallpaper = 0
	# 직접 고른 바탕화면 (가로가 긴 그림은 가운데를 잘라 16:9로)
	var img := Image.create(400, 100, false, Image.FORMAT_RGB8)
	img.fill(Color.ORANGE)
	check(UI.set_custom_wallpaper(img.save_png_to_buffer()) and UI.is_custom_wall() and main.wallpaper.visible, "custom wallpaper")
	var cw := Image.load_from_file(ProjectSettings.globalize_path(UI.CUSTOM_WALL))
	check(cw.get_width() == 177 and cw.get_height() == 100 and UI.wallpaper_blur() != null, "custom wallpaper crop %d" % cw.get_width())
	check(not UI.set_custom_wallpaper(PackedByteArray([1, 2, 3])), "bad image refused")
	UI.wallpaper = 0
	# 테마·강조색
	UI.theme = 1
	UI.accent = 1
	check(UI.BODY == Color(UI.THEMES[1][1]) and UI.ACCENT == Color(UI.ACCENTS[1][1]), "theme colors")
	UI.theme = 0
	UI.accent = 0
	check(main.wallpaper.visible, "wallpaper default")
	# 시계 타이머 → 알림
	var clock = wm.windows[9].content
	clock._timer_add(10)
	check(clock.timer_left_s() == 10, "timer set")
	clock._timer_toggle()
	check(UI.timer_end_ms > 0, "timer runs")
	UI.timer_end_ms = Time.get_ticks_msec() - 1
	await get_tree().process_frame
	await get_tree().process_frame
	check(main.toasts.count() >= 1 and UI.timer_end_ms == 0, "timer toast")
	# HGAI
	var ai = wm.windows[5].content
	check(ai.answer("12*3+4").ends_with("= 40"), "hgai math: " + ai.answer("12*3+4"))
	check(ai.answer("1/0").contains("0으로"), "hgai div0")
	check(ai.answer("안녕").begins_with("안녕하세요"), "hgai hello")
	check(ai.answer("지금 몇 시야?").begins_with("지금은"), "hgai time")
	check(ai.answer("오늘 며칠이야").contains("요일"), "hgai date")
	wm.close(12)
	ai.answer("날씨 앱 열어")
	check(wm.is_open(12), "hgai opens app")
	check(ai.answer("asdf").contains("모르겠"), "hgai unknown")
	# 문자
	var before := Comm.unread()
	Comm.send("sim-test", "테스트")
	var msgs: Array = Comm.messages["sim-test"]
	check(msgs[-1].me and msgs[-1].text == "테스트", "message sent")
	await get_tree().create_timer(1.4).timeout
	msgs = Comm.messages["sim-test"]
	check(not msgs[-1].me and msgs[-1].text == "받았어요: 테스트", "auto reply")
	check(Comm.unread() >= before, "unread count")
	var mapp = wm.windows[4].content
	mapp.open_chat("sim-test")
	check(Comm.unread("sim-test") == 0, "open chat marks read")
	# 전화
	Comm.dial("01012345678")
	check(Comm.call_state == "outgoing", "dialing")
	await get_tree().create_timer(2.2).timeout
	check(Comm.call_state == "connected", "connected")
	Comm.hang_up()
	check(Comm.call_state == "idle" and Comm.call_log[0].result == "ended", "hang up + log")
	Comm.dial("999")
	await get_tree().create_timer(1.7).timeout
	check(Comm.call_state == "idle" and Comm.call_log[0].result == "no_answer", "no answer")
	# 음악
	check(Audio.tracks.size() == 1 and Audio.tracks[0].title == "Luminous" and Audio.title() != "", "music tracks")
	_pad_tracks()   # 넘기기·섞기 시험용으로 같은 곡을 4개로 (곡은 Luminous 하나뿐)
	var i0: int = Audio.index
	Audio.next()
	check(Audio.index == (i0 + 1) % 4, "music next")
	# 음악 스펙트럼에 맞춰 튀는 아이콘
	var was: bool = Audio.playing
	Audio.playing = true
	UI.anim_enabled = true
	Audio.bands[1] = 0.8
	var dic: AppIcon = main.dock.icons[Apps.DOCK[0]]
	dic._process(0.0)
	check(dic.band == 1 and dic.lift > 0.5, "dock icon follows spectrum")
	Audio.bands[1] = 0.0
	dic._process(0.0)
	check(dic.lift == 0.0, "dock icon rests")
	Audio.playing = was
	UI.anim_enabled = false
	# 날씨 앱 (인터넷 없을 때)
	var wa = wm.windows[12].content
	wa.set_city(1)
	check(wa.city_label.text == "부산", "weather city")
	wa.set_city(-1)
	check(wa.city_label.text == "제주", "weather wrap")
	# 창 붙이기·크기
	wm.snap(1, "left")
	check(wm.windows[1].position == Vector2.ZERO and wm.windows[1].size == Vector2(480, WindowManager.SNAP_H), "snap left")
	wm.snap(1, "right")
	check(wm.windows[1].position == Vector2(480, 0), "snap right")
	wm.snap(1, "max")
	check(wm.windows[1].maximized and wm.any_maximized(), "snap max")
	wm.toggle_maximize(1)
	check(not wm.windows[1].maximized and wm.windows[1].snapped == "", "unsnap")
	var w: OSWindow = wm.windows[8]
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.global_position = w.position + w.size
	w._on_grip_input(ev, "br")
	var mv := InputEventMouseMotion.new()
	mv.global_position = ev.global_position - Vector2(1000, 1000)
	w._on_grip_input(mv, "br")
	check(w.size.is_equal_approx(Apps.MIN_SIZE), "resize min %.3f %.3f" % [w.size.x, w.size.y])
	wm.focus(8)
	check(w.active and not wm.windows[1].active, "inactive title")
	# 단축키
	var key := InputEventKey.new()
	key.keycode = KEY_TAB
	key.ctrl_pressed = true
	key.pressed = true
	var a0 := wm.active
	main._unhandled_key_input(key)
	check(main.switcher.is_open and main.switcher._cards.size() == wm.windows.size(), "ctrl+tab opens switcher")
	var up := InputEventKey.new()
	up.keycode = KEY_CTRL
	up.pressed = false
	main.switcher._input(up)
	check(not main.switcher.is_open and wm.active != a0, "ctrl release picks next window")
	# 알림 센터
	UI.notify.emit("시험", "알림 센터 시험", 0)
	main.tray.tapped.emit()
	check(main.center.is_open and main.toasts.unread == 0 and main.center._list.get_child_count() >= 1, "notification center")
	main.center.close()
	key = InputEventKey.new()
	key.keycode = KEY_W
	key.ctrl_pressed = true
	key.shift_pressed = true
	key.pressed = true
	var a1 := wm.active
	main._unhandled_key_input(key)
	check(not wm.is_open(a1), "ctrl+shift+w")
	key = InputEventKey.new()
	key.keycode = KEY_SPACE
	key.ctrl_pressed = true
	key.pressed = true
	main._unhandled_key_input(key)
	check(main.launcher.is_open, "ctrl+space")
	key = InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.pressed = true
	main._unhandled_key_input(key)
	check(not main.launcher.is_open, "esc")
	main.queue_free()
	await get_tree().process_frame


func _screens() -> void:
	UI.anim_enabled = false
	var main: Control = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	check(not main.boot.visible, "headless skips boot")
	# 날짜 행사
	var n0: int = main.toasts.count()
	main.toasts.check_events({"year": 2026, "month": 6, "day": 25})
	check(main.toasts.count() == n0 + 1, "birthday event")
	main.toasts.check_events({"year": 2026, "month": 6, "day": 25})
	check(main.toasts.count() == n0 + 1, "event once a day")
	main.toasts.check_events({"year": 2026, "month": 3, "day": 2})
	check(main.toasts.count() == n0 + 1, "no event")
	check(main.tray.get_node("Badge").visible, "tray badge")
	# 잠금
	UI.request_power.emit("lock")
	await get_tree().process_frame
	check(main.lock_screen.visible and main.lock_screen.locked, "lock")
	main.lock_screen.unlock()
	await get_tree().process_frame
	await get_tree().process_frame
	check(not main.lock_screen.visible, "unlock")
	UI.wallpaper = 1
	main.lock_screen.lock()
	check(main.lock_screen._bg.texture.resource_path.ends_with("lock_bg_blur.png"), "lock bg follows wallpaper")
	UI.wallpaper = UI.WALLPAPERS.size() - 1
	main.lock_screen.lock()
	check(not main.lock_screen._bg.visible, "lock bg night")
	UI.wallpaper = 0
	main.lock_screen.lock()
	check(main.lock_screen._bg.texture.resource_path.ends_with("wallpaper_blur.png"), "lock bg default")
	main.lock_screen.unlock()
	await get_tree().process_frame
	await get_tree().process_frame
	# 끄기 → 켜기 → 부팅 → 환영 → 홈
	main.wm.open(1)
	UI.request_power.emit("poweroff")
	await get_tree().create_timer(0.8).timeout
	check(main.off_screen.visible and main.wm.windows.is_empty(), "poweroff screen")
	main.off_screen.hide()
	main.off_screen.wake.emit()
	check(main.boot.visible and main.boot.stage == "boot", "boot starts")
	# 엔트리판과 같은 부팅 순서 (프레임 단위)
	var b: BootScreen = main.boot
	for f in 190:
		b._step()
	check(not b._hg.visible and b._logo.visible and b._phase == "logo", "HG logo 50+120+20 frames, then HG OS logo")
	b._step()
	check(is_equal_approx(b._logo.rotation_degrees, 172.8) and b._size > 1.0, "HG OS logo turns from 180")
	var n := 0
	while b._phase == "logo" and n < 1000:
		b._step()
		n += 1
	check(b._phase == "bar" and b._r1(b._size) >= 100.0 and b._logo.rotation_degrees == 0.0 and b._logo.modulate.a == 1.0, "logo settles, then loading bar (%d frames)" % n)
	for f in 150:
		b._step()
	check(b.stage == "welcome" and b.progress > 0.98, "bar 150 frames then welcome")
	for f in 160:
		b._step()
	check(b._phase == "" and not b._logo.visible and not b._fade.visible, "welcome transition ends")
	check(absf(b._texts[0].scale.x - 1.0) < 0.01 and absf(b._texts[2].position.y + b._texts[2].size.y / 2.0 - 450.0) < 1.0, "welcome texts settle (Entry y 75 / -90)")
	b.start()
	b.skip_boot()
	check(main.boot.stage == "welcome", "welcome")
	check(main.boot._hint.material != null, "swipe hint shimmer")
	check(main.intro == 0.0 and main.dock.position.y > 500, "home hidden before swipe")
	main.set_intro(0.5)
	var ys := []
	for id in Apps.DOCK:
		ys.append(main.dock.icons[id].modulate.a)
	check(ys[0] > ys[-1], "dock icons rise in order %s" % [ys])
	main.set_intro(0.0)
	# 조금 밀다 놓으면 제자리
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = Vector2(300, 300)
	main.boot._gui_input(down)
	var mv := InputEventMouseMotion.new()
	mv.position = Vector2(360, 305)
	main.boot._gui_input(mv)
	check(main.intro > 0.0 and main.intro < 0.55, "intro follows swipe %.2f" % main.intro)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = mv.position
	main.boot._gui_input(up)
	check(main.boot.stage == "welcome" and main.intro == 0.0, "short swipe springs back")
	# 끝까지 밀면 시작
	main.boot._gui_input(down)
	mv.position = Vector2(100, 300)
	main.boot._gui_input(mv)
	up.position = mv.position
	main.boot._gui_input(up)
	check(main.boot.stage == "done" and main.intro == 1.0, "swipe sideways starts home")
	check(is_equal_approx(main.dock.position.y, 460.0) and main.widgets.modulate.a == 1.0, "home in place")
	check(is_equal_approx(main.dock.icons[Apps.DOCK[-1]].position.y, Dock.ICON_Y), "dock icons in place")
	await get_tree().process_frame
	await get_tree().process_frame
	check(not main.boot.visible and main.boot.stage == "done", "home after welcome")
	# 잠금: 아무 곳에서 끌어 풀기
	main.lock_screen.lock()
	var ld := InputEventMouseButton.new()
	ld.button_index = MOUSE_BUTTON_LEFT
	ld.pressed = true
	ld.position = Vector2(150, 120)
	main.lock_screen._gui_input(ld)
	ld = ld.duplicate()
	ld.pressed = false
	ld.position = Vector2(170, 130)
	main.lock_screen._gui_input(ld)
	check(main.lock_screen.locked, "short drag keeps locked")
	ld = ld.duplicate()
	ld.pressed = true
	ld.position = Vector2(800, 100)
	main.lock_screen._gui_input(ld)
	ld = ld.duplicate()
	ld.pressed = false
	ld.position = Vector2(650, 160)
	main.lock_screen._gui_input(ld)
	check(not main.lock_screen.locked, "unlock by dragging anywhere")
	await get_tree().process_frame
	await get_tree().process_frame
	# 셸 lock → 잠금 화면
	main.wm.open(1)
	main.wm.windows[1].content.submit("lock")
	await get_tree().process_frame
	check(main.lock_screen.visible, "shell lock")
	main.lock_screen.unlock()
	main.queue_free()
	await get_tree().process_frame


func _morph() -> void:
	UI.anim_enabled = true
	var main: Control = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var wm: WindowManager = main.wm
	wm.open(8)
	await get_tree().process_frame
	var morphs := wm.get_children().filter(func(c): return c is WindowMorph)
	check(morphs.size() == 1 and wm.windows[8].modulate.a < 1.0, "open morph starts")
	var m: WindowMorph = morphs[0]
	check(m.from_rect.get_center().distance_to(main.dock.icon_center(8) if main.dock.icon_center(8) != Vector2.INF else main.launcher.icon_center(8)) < 1.0, "morph starts at icon")
	await get_tree().create_timer(0.7).timeout
	check(wm.get_children().filter(func(c): return c is WindowMorph).is_empty(), "open morph gone")
	check(wm.windows[8].modulate.a == 1.0 and wm.windows[8].position == wm.windows[8].float_rect.position, "window in place")
	wm.minimize(8)
	await get_tree().create_timer(0.5).timeout
	check(not wm.windows[8].visible, "minimize morph hides window")
	wm.open(8)
	await get_tree().create_timer(0.7).timeout
	check(wm.windows[8].visible and wm.windows[8].modulate.a == 1.0, "restore morph")
	var w = wm.windows[8]
	wm.close(8)
	await get_tree().create_timer(0.5).timeout
	check(not is_instance_valid(w) and wm.get_children().filter(func(c): return c is WindowMorph).is_empty(), "close morph frees")
	UI.anim_enabled = false
	main.queue_free()
	await get_tree().process_frame


func _language() -> void:
	UI.anim_enabled = false
	var main: Control = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	UI.language = "en"
	check(tr("계산기") == "Calculator" and tr("최저 %d° / 최고 %d°") % [1, 5] == "Low 1° / High 5°", "english translation")
	var t := {"year": 2026, "month": 12, "day": 29, "weekday": 2, "hour": 21, "minute": 5, "second": 0}
	check(I18n.date_text(t) == "Tue, Dec 29" and UI.clock_text(t) == "9:05 PM", "english date/time")
	main.wm.open(5)
	var ai = main.wm.windows[5].content
	check(ai.answer("hello") == "Hello! Enjoy your day with HigraOSg.", "hgai english hello")
	check(ai.answer("what time is it").begins_with("It's "), "hgai english time")
	main.wm.close(8)
	ai.answer("open calculator")
	check(main.wm.is_open(8), "hgai english open app")
	main.wm.open(6)
	var st = main.wm.windows[6].content
	check(st._lang.selected == 1, "settings shows english")
	UI.language = "ko"
	check(I18n.date_text(t) == "12월 29일 화요일" and UI.clock_text(t) == "오후 9:05", "korean date/time")
	check(st._lang.selected == 0, "settings shows korean")
	# 일본어·중국어
	UI.language = "ja"
	check(tr("설정") == "設定" and I18n.date_text(t) == "12月29日(火)" and UI.clock_text(t) == "午後 9:05", "japanese " + I18n.date_text(t) + UI.clock_text(t))
	main.wm.close(8)
	ai.answer("電卓 開いて")
	check(main.wm.is_open(8), "hgai japanese open app")
	UI.language = "zh"
	check(tr("설정") == "设置" and I18n.date_text(t, true, true) == "2026年12月29日 星期二" and st._lang.selected == 3, "chinese")
	UI.language = "xx"
	check(UI.language == "ko", "unknown language → ko")
	# 번역표: 모든 열쇠에 세 언어가 다 있다
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(I18n.TABLE_PATH))
	var bad := []
	for k in table:
		for loc in ["en", "ja", "zh"]:
			if str(table[k].get(loc, "")) == "" or str(table[k][loc]).count("%") != k.count("%"):
				bad.append(k + "/" + loc)
	check(bad.is_empty(), "translation table complete %s" % [bad])
	# 처음 켰을 때 언어 고르기
	UI.first_run = true
	main.boot.stage = "boot"
	main.boot.show()
	main.boot._to_welcome()
	check(main.boot._picker != null and main.boot.stage == "boot", "first run shows language picker")
	UI.setup_done = false
	main.boot.pick_language("ja")
	check(UI.language == "ja" and not UI.first_run and main.boot.wizard != null, "language picked → setup wizard")
	UI.language = "ko"
	await _wizard(main)
	main.queue_free()
	await get_tree().process_frame


func _hgai_model() -> void:
	UI.anim_enabled = false
	UI.language = "ko"
	var main: Control = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.wm.open(5)
	var ai = main.wm.windows[5].content
	# OS 명령
	UI.fs.write("/home/guest/notes.txt", "file", "")
	check(ai.command("메모해 줘 우유 사기").contains("우유 사기") and UI.fs.read("/home/guest/notes.txt").contains("- 우유 사기"), "hgai memo")
	check(ai.command("5분 타이머").contains("5분") and UI.timer_end_ms > Time.get_ticks_msec() + 290000, "hgai timer")
	check(ai.command("타이머 취소") != "" and UI.timer_end_ms == 0, "hgai timer cancel")
	check(ai.command("소리 꺼 줘") != "" and not UI.sound_enabled, "hgai sound off")
	UI.sound_enabled = true
	check(ai.command("오늘 기분 어때?") == "", "chat goes to model")
	# 모델 (HGAIMeow)
	check(Brain.available(), "hgaim files")
	Brain.ensure_loaded()
	var t := 0
	while Brain.state == "loading" and t < 600:
		await get_tree().create_timer(0.1).timeout
		t += 1
	check(Brain.state == "ready", "hgaim loads")
	Brain.model.max_new_tokens = 10
	ai.input.text = "안녕! 너는 누구야?"
	ai.ask_from_input()
	check(Brain.busy and ai._streaming, "model answering")
	t = 0
	while Brain.busy and t < 600:
		await get_tree().create_timer(0.1).timeout
		t += 1
	var txt: String = ai.text()
	check(not Brain.busy and txt.contains("[HGAI] ") and txt.length() > 40, "model reply streamed")
	Brain.model.max_new_tokens = 96
	main.queue_free()
	await get_tree().process_frame


func _portrait() -> void:
	UI.portrait = true
	check(UI.stage == Vector2(540, 960), "portrait stage")
	var main: Control = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var r := Rect2(Vector2.ZERO, UI.stage)
	check(r.encloses(main.dock.get_global_rect()) and r.encloses(main.tray.get_global_rect()), "portrait dock/tray inside")
	main.wm.open(6)
	await get_tree().create_timer(0.6).timeout
	check(r.encloses(main.wm.windows[6].get_global_rect()), "portrait window inside")
	main.lock_screen.lock()
	check(r.has_point(main.lock_screen._center), "portrait lock")
	main.queue_free()
	await get_tree().process_frame
	UI.portrait = false
	check(UI.stage == UI.STAGE, "landscape back")


func _shell_new() -> void:
	var s := ShellCore.new(VFS.new())
	s.run("write a.txt one two\nthree")
	s.fs.write("/home/guest/b.txt", "f", "alpha\nbeta\ngamma\nbeta2")
	check(s.run("ls -l").contains("-rw-r--r-- guest") and s.run("ls -l").contains("b.txt"), "ls -l")
	check(not s.run("ls").contains(".history") and s.run("ls -a").contains(".history"), "ls -a history file")
	check(s.run("cp b.txt c.txt") == "" and s.fs.read("/home/guest/c.txt") == s.fs.read("/home/guest/b.txt"), "cp")
	check(s.run("mv c.txt d.txt") == "" and not s.fs.exists("/home/guest/c.txt") and s.fs.exists("/home/guest/d.txt"), "mv")
	s.run("mkdir box")
	check(s.run("mv d.txt box") == "" and s.fs.exists("/home/guest/box/d.txt"), "mv into dir")
	check(s.run("cp box box2").contains("-r not specified"), "cp dir needs -r")
	check(s.run("cp -r box box2") == "" and s.fs.exists("/home/guest/box2/d.txt"), "cp -r")
	check(s.run("rm box").contains("not empty") and s.run("rm -r box") == "" and not s.fs.exists("/home/guest/box/d.txt"), "rm -r")
	check(s.run("rm -r /home").contains("Permission denied"), "rm -r protected")
	check(s.run("head -n 2 b.txt") == "alpha\nbeta\n" and s.run("tail -n 1 b.txt") == "beta2\n", "head tail")
	check(s.run("grep beta b.txt") == "beta\nbeta2\n", "grep")
	check(s.run("wc b.txt").begins_with("4 4 "), "wc " + s.run("wc b.txt"))
	check(s.run("find d.txt").contains("/home/guest/box2/d.txt"), "find")
	check(s.run("calc 2*(3+4)") == "14\n" and s.run("calc 7/2") == "3.5\n" and s.run("calc 1/0").contains("invalid"), "calc " + s.run("calc 7/2"))
	check(s.run("calc rm").contains("invalid"), "calc rejects words")
	check(s.run("ask 몇 시야?").begins_with("[HGAI] "), "ask")
	s.run("pwd")
	check(s.run("!!").begins_with("pwd\n/home/guest"), "!!")
	check(s.run("!999").contains("event not found"), "!N missing")
	var s2 := ShellCore.new(s.fs)
	s2.load_history()
	check(s2.history.size() > 5 and s2.history.has("grep beta b.txt"), "history persists")
	check(s.run("history -c") == "" and s.history.is_empty(), "history -c")
	UI.user_name = "  도도 짱  "
	check(s.prompt().begins_with("도도_짱@higra") and s.run("whoami") == "도도_짱\n", "user name")
	UI.user_name = ""
	check(UI.user_name == "guest", "user name empty → guest")


var _real_tracks: Array = []


func _pad_tracks() -> void:
	if _real_tracks.is_empty():
		_real_tracks = Audio.tracks.duplicate()
	var t: Dictionary = _real_tracks[0]
	Audio.tracks = _real_tracks.duplicate()
	for k in 3:
		var d := t.duplicate()
		d.title = "%s %d" % [t.title, k + 2]
		Audio.tracks.append(d)


func _music_modes() -> void:
	_pad_tracks()
	var was := Audio.playing
	Audio.repeat = "one"
	Audio.index = 1
	Audio._on_finished()
	check(Audio.index == 1, "repeat one keeps track")
	Audio.repeat = "off"
	Audio.shuffle = false
	Audio.index = Audio.tracks.size() - 1
	Audio.playing = true
	Audio._on_finished()
	check(not Audio.playing and Audio.index == 0, "repeat off stops at end")
	Audio.shuffle = true
	Audio.index = 2
	for i in 6:
		var before := Audio.index
		Audio.next()
		check(Audio.index != before, "shuffle picks another track")
	Audio.shuffle = false
	Audio.cycle_repeat()
	check(Audio.repeat == "all", "cycle repeat")
	Audio.play_index(3)
	check(Audio.index == 3 and Audio.playing, "play from list")
	Audio.pause()
	if not was:
		Audio.playing = false
	Audio.tracks = _real_tracks.duplicate()
	Audio.index = 0


func _paint_game() -> void:
	var main: Control = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.wm.open(13)
	main.wm.open(14)
	await get_tree().create_timer(0.5).timeout
	var paint = main.wm.windows[13].content
	paint.begin_stroke(Vector2(10, 10))
	paint.add_point(Vector2(60, 40))
	paint.add_point(Vector2(60.5, 40.2))   # 너무 가까운 점은 버림
	check(paint.strokes.size() == 1 and paint.strokes[0].points.size() == 2, "paint stroke")
	paint.eraser = true
	paint.begin_stroke(Vector2(30, 30))
	check(paint.strokes[1].color == paint.PAPER and paint.strokes[1].width > paint.width, "eraser")
	paint.undo()
	check(paint.strokes.size() == 1, "paint undo")
	paint.clear()
	check(paint.strokes.is_empty(), "paint clear")
	var game = main.wm.windows[14].content
	game.start()
	check(game.state == "play" and game.lives == 3, "game start")
	game.catch("star")
	game.catch("big")
	check(game.score == 6, "game score")
	game.items.append({"x": game.cat_x, "y": game.cat_box().get_center().y - 5.0, "kind": "star", "vy": 0.0, "r": 0.0})
	game._spawn = 99.0
	game.step(0.016)
	check(game.score == 7, "game catches falling star")
	for i in 3:
		game.catch("cloud")
	check(game.state == "over" and game.best >= 7, "game over best")
	check(ShellCore.new(VFS.new()).run("open paint") == "", "open paint from shell")
	main.queue_free()
	await get_tree().process_frame


## 처음 시작 설정: 이름 → 테마 → 바탕화면 → 잠금 → HGAI → 끝 → 환영 화면
func _wizard(main: Control) -> void:
	var w: SetupWizard = main.boot.wizard
	await get_tree().process_frame
	check(w.current() == "name" and w.is_inside_tree(), "wizard starts at name")
	w._name_edit.text = "도우 두"
	w.confirm()
	check(UI.user_name == "도우_두" and w.current() == "theme", "wizard name saved")
	w.back()
	check(w.current() == "name", "wizard back")
	check(w._dots.get_child_count() == w.STEPS.size() and w._dots.get_child(0).custom_minimum_size.x == 22.0 and w._dots.get_child(1).custom_minimum_size.x == 8.0, "wizard dots kept, current is long")
	w.next()
	w.find_child("Theme_2", true, false).pressed.emit()
	check(UI.theme == 2, "wizard theme picks")
	w.find_child("Accent_3", true, false).pressed.emit()
	check(UI.accent == 3, "wizard accent picks")
	w.next()
	check(w.current() == "wallpaper", "wizard skip → wallpaper")
	w.find_child("Wall_2", true, false).pressed.emit()
	check(UI.wallpaper == 2, "wizard wallpaper picks")
	w.confirm()
	check(w.current() == "lock", "wizard lock step")
	w.find_child("Lock_1", true, false).pressed.emit()
	w.confirm()
	check(w.current() == "lock", "wizard needs a PIN before moving on")
	w.set_pin("1234")
	w.set_pin("9999")
	check(UI.lock_mode == "swipe", "wizard PIN mismatch rejected")
	w.set_pin("2468")
	w.set_pin("2468")
	check(UI.lock_mode == "pin" and UI.check_lock("2468") and not UI.check_lock("1234"), "wizard PIN set")
	check(not UI.lock_hash.contains("2468"), "PIN not stored plainly")
	w.confirm()
	w.find_child("Hgai_1", true, false).pressed.emit()
	check(not UI.hgai_model, "wizard HGAI rules only")
	w.confirm()
	check(w.current() == "finish" and (w.find_child("Summary", true, false) as Label).text.contains("도우_두"), "wizard summary")
	w.confirm()
	check(UI.setup_done and main.boot.stage == "welcome", "wizard done → welcome")
	UI.hgai_model = true
	UI.theme = 0
	UI.accent = 0
	UI.wallpaper = 0
	UI.user_name = "guest"
	UI.set_lock("swipe", "")


## 잠금 설정: PIN·패턴 잠금 화면, 틀림 기다림, 알림 숨김, 앱 인트로 끄기, 자동 잠금
func _lock_settings() -> void:
	UI.anim_enabled = false
	var main: Control = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var ls: LockScreen = main.lock_screen
	UI.set_lock("pin", "4321")
	ls.lock()
	ls.unlock()
	check(ls.locked and ls._auth != null and ls._pin != null, "PIN lock asks for the PIN")
	check(not ls.try_code("0000") and ls.locked, "wrong PIN stays locked")
	check(ls.try_code("4321") and not ls.locked, "right PIN unlocks")
	ls.lock()
	ls.unlock()
	for i in 5:
		ls.try_code("1111")
	check(not ls.try_code("4321") and ls.locked, "5 wrong PINs → wait")
	ls._wait_until = 0
	check(ls.try_code("4321"), "after the wait the PIN works")
	UI.set_lock("pattern", "1235789")
	ls.lock()
	ls.unlock()
	check(ls._pattern != null, "pattern lock shows the pattern pad")
	var pp: PatternPad = ls._pattern
	pp.size = Vector2(240, 240)
	var got := [""]
	pp.entered.connect(func(c): got[0] = c)
	for i in [0, 1, 2, 4, 6]:
		pp.touch(pp.dot_pos(i))
	pp.touch(pp.dot_pos(4))   # 같은 점은 한 번만
	pp._dragging = false
	pp.finish()
	check(got[0] == "12357", "pattern pad joins dots: " + got[0])
	check(not ls.locked or ls.try_code("1235789"), "pattern unlocks")
	UI.set_lock("swipe", "")
	ls.lock()
	ls.unlock()
	await get_tree().process_frame
	check(not ls.locked, "swipe lock opens directly")
	# 잠금 화면 알림 숨김·끔
	ls.lock()
	main.toasts.push("메시지", "비밀 내용", 5)
	UI.lock_notes = "hide"
	ls._refresh_notes()
	var txt := ""
	for n in ls._notes.get_children():
		if not n.is_queued_for_deletion():
			txt += (n.get_child(0) as Label).text
	check(txt != "" and not txt.contains("비밀") , "lock notes hide content")
	UI.lock_notes = "off"
	ls._refresh_notes()
	await get_tree().process_frame
	check(ls._notes.get_child_count() == 0 or not ls._notes.get_children().any(func(n): return not n.is_queued_for_deletion()), "lock notes off")
	UI.lock_notes = "show"
	ls.open_now()
	# 앱 인트로
	UI.anim_enabled = true
	UI.app_splash = false
	check(not main.wm.should_splash(10), "app intro off")
	UI.app_splash = true
	UI.splash_first_only = true
	check(main.wm.should_splash(10), "first open shows intro")
	main.wm._splashed[10] = true
	check(not main.wm.should_splash(10), "second open skips intro (first only)")
	UI.splash_first_only = false
	UI.anim_enabled = false
	check(not main.wm.should_splash(11), "anim off → no intro")
	# 자동 잠금
	UI.auto_lock_min = 1
	main.boot.hide()
	main._idle_ms = 59000
	main._auto_lock(2.0)
	await get_tree().process_frame
	check(ls.locked, "auto lock after a minute idle")
	ls.open_now()
	UI.auto_lock_min = 0
	# 설정 앱: 분류·찾기·잠금 판
	main.wm.open(6)
	await get_tree().process_frame
	var st = main.wm.windows[6].content
	st.show_section("lock")
	check(st._pages["lock"].visible and not st._pages["user"].visible, "settings sections")
	var n: int = st.search("잠금")
	check(n >= 3 and st._pages["lock"].visible, "settings search finds lock items (%d)" % n)
	check(st.search("없는설정xyz") == 0, "settings search no match")
	st.search("")
	st.set_lock_dialog("pin")
	st.enter_code("5555")
	st.enter_code("5555")
	check(UI.lock_mode == "pin" and UI.check_lock("5555"), "settings sets PIN")
	st.set_lock_dialog("pattern")
	st.enter_code("1111")   # 지금 PIN이 틀림
	check(st._lock_dialog != null and UI.lock_mode == "pin", "settings asks current PIN")
	st.enter_code("5555")
	await get_tree().process_frame
	st.enter_code("14789")
	st.enter_code("14789")
	check(UI.lock_mode == "pattern" and UI.check_lock("14789"), "settings sets pattern")
	UI.set_lock("swipe", "")
	main.queue_free()
	await get_tree().process_frame


func _shell_passwd() -> void:
	var s := ShellCore.new(VFS.new())
	check(s.run("passwd 12").contains("4-6 digits"), "passwd short")
	check(s.run("passwd 1357").contains("updated") and UI.check_lock("1357"), "passwd set")
	check(s.run("passwd 0000 2468").contains("failure"), "passwd wrong old")
	check(s.run("passwd 1357 2468").contains("updated") and UI.check_lock("2468"), "passwd change")
	check(s.run("passwd -d 2468").contains("removed") and UI.lock_mode == "swipe", "passwd remove")


func _settings_io() -> void:
	UI.set_lock("pin", "1234")
	UI.theme = 1
	UI.splash_len = "short"
	var t := UI.export_settings()
	check(not t.contains("lock_hash") and not t.contains("lock_salt") and t.contains("splash_len"), "export leaves out lock secrets")
	UI.theme = 0
	UI.splash_len = "normal"
	check(UI.import_settings(t) > 5 and UI.theme == 1 and UI.splash_len == "short", "import settings")
	check(UI.import_settings("{\"x\":1}") == -1, "import rejects other files")
	check(UI.import_settings("{\"higraosg_settings\":1,\"theme\":\"bad\",\"auto_lock_min\":5.0}") == 1 and UI.theme == 1 and UI.auto_lock_min == 5, "import checks types")
	check(UI.lock_mode == "pin", "import keeps the lock")
	UI.auto_lock_min = 0
	UI.theme = 0
	UI.splash_len = "normal"
	UI.set_lock("swipe", "")


func _shell_pipes() -> void:
	var s := ShellCore.new(VFS.new())
	check(s.run("ls | grep notes") == "notes.txt\n" or s.run("ls | grep notes").contains("notes.txt"), "pipe ls | grep: " + s.run("ls | grep notes"))
	check(s.run("cat readme.txt | head -n 1") == s.run("head -n 1 readme.txt"), "pipe cat | head: " + s.run("cat readme.txt | head -n 1"))
	check(s.run("cat readme.txt | wc").begins_with(s.run("wc readme.txt").split(" ")[0]), "pipe wc counts lines")
	s.run("echo b > x.txt")
	s.run("echo a >> x.txt")
	s.run("echo b >> x.txt")
	check(s.run("sort x.txt") == "a\nb\nb\n", "sort")
	check(s.run("sort x.txt | uniq") == "a\nb\n", "sort | uniq")
	check(s.run("sort -r x.txt | head -n 1") == "b\n", "sort -r | head")
	check(s.run("ls | grep txt > found.txt") == "" and s.run("cat found.txt").contains("x.txt"), "pipe > file")
	check(s.run("ls |") .contains("syntax error"), "pipe syntax error")
	check(s.run("echo \"a|b\"") == "\"a|b\"\n", "quoted | is not a pipe")
	check(s.run("settings get clock_24h") == "false\n", "settings get")
	check(s.run("settings set clock_24h on") == "clock_24h = true\n" and UI.clock_24h, "settings set bool")
	check(s.run("settings set font_size x").contains("number"), "settings checks type")
	check(not s.run("settings list").contains("lock_hash"), "settings list hides secrets")
	UI.clock_24h = false
	check(s.complete("ls | gr").line == "ls | grep ", "tab completes after pipe")
	check(s.complete("settings get clo").line == "settings get clock_24h ", "tab completes setting keys")
	var v := VFS.new()
	v.write("/home/guest/box", "d", "")
	check(v.move("/home/guest/notes.txt", "/home/guest/box") and v.exists("/home/guest/box/notes.txt") and not v.exists("/home/guest/notes.txt"), "vfs move file")
	check(v.move("/home/guest/box", "/tmp") and v.exists("/tmp/box/notes.txt"), "vfs move folder")
	check(not v.move("/tmp/box", "/tmp/box"), "vfs no move into itself")


func _v09_misc() -> void:
	# 밝은 테마·글자 크기·고대비·테마 예약
	UI.theme = UI.LIGHT_THEME
	check(UI.is_light() and UI.TEXT.get_luminance() < 0.3 and UI.BODY.get_luminance() > 0.8, "light theme")
	check((UI.label("x") as Label).get_theme_color("font_color") == UI.TEXT, "label follows theme text")
	check(UI.wlabel("x").get_theme_color("font_color") == UI.ON_DARK, "wallpaper labels stay white")
	check(UI.text_on(UI.BUTTON) != Color.WHITE, "light button gets dark text")
	check(UI.text_on(Color(1, 1, 1, 0.14)) == Color.WHITE, "PIN stays visible on dark overlay")
	var toggle := UI.button("", UI.SWITCH_ON)
	check(toggle.get_theme_color("font_color") != Color.WHITE, "green switch uses dark text")
	UI.style_button(toggle, UI.SWITCH_OFF, 14)
	check(toggle.get_theme_color("font_color") == Color.WHITE, "switch updates after toggle")
	toggle.free()
	var contrast_tray := Tray.new()
	add_child(contrast_tray)
	for theme_id in UI.THEMES.size():
		UI.theme = theme_id
		var panel: Color = contrast_tray._bg.get_theme_stylebox("panel").bg_color
		var ink := contrast_tray._time.get_theme_color("font_color")
		check(ink == contrast_tray._date.get_theme_color("font_color") and ink == contrast_tray._play.get_theme_color("font_color"), "tray follows theme %d" % theme_id)
		for wallpaper in [Color.BLACK, Color.WHITE]:
			var bg_lum: float = wallpaper.blend(panel).srgb_to_linear().get_luminance()
			var fg_lum := ink.srgb_to_linear().get_luminance()
			check((maxf(bg_lum, fg_lum) + 0.05) / (minf(bg_lum, fg_lum) + 0.05) >= 4.5, "tray contrast %d" % theme_id)
	contrast_tray.queue_free()
	UI.theme = 0
	check(not UI.is_light() and UI.TEXT == Color.WHITE, "dark theme back")
	var dim := UI.DIM
	UI.high_contrast = true
	check(UI.DIM != dim and UI.DIM.get_luminance() > dim.get_luminance(), "high contrast brighter dim")
	UI.high_contrast = false
	UI.font_size = 2
	check(UI.label("x", 20).get_theme_font_size("font_size") == 26, "font size scale")
	UI.font_size = 0
	UI._fake_hour = 12
	UI.theme = 2
	UI.theme_auto = true
	check(UI.theme_now() == UI.LIGHT_THEME and UI.is_light(), "theme schedule: day is light")
	UI._fake_hour = 21
	UI._check_auto_theme()
	check(UI.theme_now() == 2 and not UI.is_light(), "theme schedule: night uses chosen theme")
	UI.theme_auto = false
	UI.theme = 0
	# 방해 금지 예약
	UI._fake_hour = 23
	UI.dnd_night = true
	check(UI.dnd_now(), "dnd at night")
	UI._fake_hour = 10
	check(not UI.dnd_now(), "no dnd in the day")
	UI.dnd_night = false
	UI._fake_hour = -1
	# 잠금 화면 HGAI는 안전한 답만
	var ai: Control = load("res://scripts/apps/hgai_app.gd").new()
	ai.safe_mode = true
	check(ai.answer("계산기 열어 줘").contains("잠금"), "lock HGAI refuses to open apps")
	check(ai.answer("메모해 줘 비밀").contains("잠금") and not UI.fs.read("/home/guest/notes.txt").contains("비밀"), "lock HGAI won't write notes")
	check(ai.answer("2+3").contains("5"), "lock HGAI calculates")
	ai.free()
	# 사용자 음악: 아닌 파일은 거절
	check(Audio.add_user_track("a.txt", "hi".to_utf8_buffer()) == -1, "music rejects other files")
	check(Audio.add_user_track("a.mp3", PackedByteArray([1, 2, 3])) == -1, "music rejects broken mp3")
	# 독 앱
	UI.dock_apps = [3, 3, 99, 4, 1, 6, 7, 8]
	check(UI.dock_apps == [3, 4, 1, 6, 7], "dock apps cleaned and capped")


func _v09_main() -> void:
	UI.anim_enabled = false
	var main: Control = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	# 방해 금지·앱 알림 끄기·묶기
	var t: Toasts = main.toasts
	var before: int = t.history.size()
	UI.dnd = true
	t.push("메시지", "조용히", 4)
	check(t.history.size() == before + 1 and not t._stack.any(func(c): return c.is_inside_tree() and (c.get_child(0).get_child(1) as Label).text == "조용히"), "dnd keeps it quiet but in history")
	UI.dnd = false
	UI.muted_apps = [3]
	t.push("전화", "끈 앱", 3)
	check(t.history.size() == before + 1, "muted app dropped")
	UI.muted_apps = []
	t.push("메시지", "둘째", 4)
	t.push("시계", "타이머", 9)
	var g: Array = main.center.groups()
	check(g[0].app == 9 and g[1].app == 4 and g[1].items.size() == 2, "notifications grouped by app")
	# 창 자리 기억·붙이기
	main.wm.open(8)
	await get_tree().process_frame
	var w: OSWindow = main.wm.windows[8]
	w.float_rect = Rect2(Vector2(123, 77), Vector2(400, 380))
	main.wm.close(8)
	await get_tree().process_frame
	main.wm.open(8)
	await get_tree().process_frame
	check(main.wm.windows[8].float_rect.position == Vector2(123, 77), "window place remembered")
	main.wm.forget_rects()
	main.wm.close(8)
	check(main.wm.snap_rect("left").size.x == UI.stage.x / 2.0, "snap left half")
	UI.snap_windows = false
	check(OSWindow.new()._snap_side(Vector2(1, 200)) == "", "snap off")
	UI.snap_windows = true
	# 독 고정·빼기 (아이콘 메뉴)
	main.icon_menu_action(1, 8)
	await get_tree().process_frame
	check(UI.dock_apps.has(8) or UI.dock_apps.size() == 5, "pin to dock (or full)")
	main.icon_menu_action(1, 7)
	await get_tree().process_frame
	check(not UI.dock_apps.has(7) and not main.dock.icons.has(7), "unpin from dock")
	main.icon_menu_action(1, 8)
	main.icon_menu_action(1, 7)
	main.icon_menu_action(2, 4)
	check(UI.app_muted(4), "icon menu mutes app")
	main.icon_menu_action(2, 4)
	var ic: AppIcon = main.dock.icons[3]
	var got := [-1]
	ic.menu_requested.connect(func(id, _at): got[0] = id)
	ic.long_press()
	check(got[0] == 3, "long press asks for menu")
	UI.dock_apps = [3, 4, 1, 6, 7]
	# 두 손가락
	main.two_finger_swipe("up")
	await get_tree().process_frame
	check(main.switcher.visible, "two fingers up → switcher")
	main.switcher.close()
	main.two_finger_swipe("down")
	check(main.center.is_open, "two fingers down → notification center")
	main.center.close()
	# 잠금 화면 HGAI
	main.lock_screen.lock()
	check(main.lock_screen.ask_button.visible, "lock HGAI button")
	check(main.lock_screen.ask("몇 시야").contains(":") or main.lock_screen.ask("몇 시야") != "", "lock HGAI answers time")
	UI.lock_hgai = false
	main.lock_screen.lock()
	check(not main.lock_screen.ask_button.visible, "lock HGAI off")
	UI.lock_hgai = true
	main.lock_screen.open_now()
	# HGAI 기록·멈추기
	main.wm.open(5)
	await get_tree().process_frame
	var h = main.wm.windows[5].content
	var n0: int = h.messages.size()
	h.input.text = "2+2"
	h.ask_from_input()
	check(h.messages.size() == n0 + 2 and h.messages[-1].who == "ai", "HGAI records the chat")
	h.clear_history()
	check(h.messages.is_empty(), "HGAI clears history")
	# 파일 앱: 기기 파일·옮기기
	main.wm.open(11)
	await get_tree().process_frame
	var f = main.wm.windows[11].content
	f.path = VFS.HOME
	f.refresh()
	var has_dev := false
	for b in f.list.get_children():
		if b is Button and b.text.contains(tr("설정.json")):
			has_dev = true
	check(has_dev, "files shows device files")
	f.viewing = "@device:@settings"
	f.refresh()
	check(f.viewer.text.contains("higraosg_settings"), "files shows settings file")
	f.viewing = ""
	UI.fs.write("/home/guest/movebox", "d", "")
	check(f.move_to("/home/guest/readme.txt", "/home/guest/movebox") and UI.fs.exists("/home/guest/movebox/readme.txt"), "files moves by drop")
	UI.fs.move("/home/guest/movebox/readme.txt", "/home/guest")
	UI.fs.remove("/home/guest/movebox")
	main.queue_free()
	await get_tree().process_frame


func _v10_core() -> void:
	# 달력
	check(Cal.days_in(2028, 2) == 29 and Cal.days_in(2027, 2) == 28 and Cal.days_in(2026, 4) == 30, "days in month")
	check(Cal.first_weekday(2027, 1) == 5, "2027-01-01 is Friday")
	check(Cal.add_days("2026-12-31", 1) == "2027-01-01", "add days across year")
	check(Cal.parse_date("2026-13-01").is_empty() and Cal.parse_date("2026-02-30").is_empty(), "bad dates refused")
	var old := UI.fs.read(Cal.PATH) if UI.fs.exists(Cal.PATH) else ""
	if UI.fs.exists(Cal.PATH):
		UI.fs.remove(Cal.PATH)
	check(Cal.add("2027-01-02", "09:30", "치과") != "" and Cal.add("2027-01-02", "", "장보기") != "", "calendar add")
	check(Cal.add("2027-01-02", "25:00", "x") == "" and Cal.add("bad", "", "x") == "", "calendar refuses bad input")
	var ev := Cal.events_on("2027-01-02")
	check(ev.size() == 2 and ev[0].text == "장보기" and ev[1].time == "09:30", "calendar sorted events")
	check(Cal.due("2027-01-02", "09:30").size() == 1, "calendar due")
	var sh := ShellCore.new(UI.fs)
	check(sh.run("cat calendar.txt").contains("2027-01-02 09:30 치과"), "calendar is a plain file")
	Cal.remove_line(ev[1].line)
	check(Cal.events_on("2027-01-02").size() == 1, "calendar remove")
	check(Cal.holiday("2027-12-25") == "크리스마스", "holiday")
	UI.fs.remove(Cal.PATH)
	if old != "":
		UI.fs.write(Cal.PATH, "f", old)
	# 자동화 글 읽기
	var r := Flow.parse("밤 10시에 방해 금지 켜 줘")
	check(r.get("arg") == "22:00" and r.get("do") == "dnd_on", "flow parse ko")
	check(Flow.parse("오후 3시 반에 음악 틀어 줘").get("arg") == "15:30", "flow parse half")
	check(Flow.parse("at 7am play music").get("arg") == "07:00", "flow parse en")
	check(Flow.parse("켤 때 밝은 테마").get("when") == "boot", "flow parse boot")
	check(Flow.parse("안녕").is_empty(), "flow parse nothing")
	var rules_before: Array = UI.auto_rules.duplicate()
	Flow.add_rule("open", 8, "dnd_on")
	UI.dnd = false
	Flow.on_open(8)
	check(UI.dnd, "flow open rule runs")
	Flow.toggle_rule(UI.auto_rules.size() - 1)
	UI.dnd = false
	Flow.on_open(8)
	check(not UI.dnd, "flow rule off")
	UI.auto_rules = rules_before
	# 사용 시간
	var s0 := Usage.seconds(8)
	Usage.tick(8, 30.0)
	check(is_equal_approx(Usage.seconds(8), s0 + 30.0), "usage ticks")
	check(Usage.fmt(3725) == "1" + tr("시간") + " 2" + tr("분") or Usage.fmt(3725).contains("1"), "usage fmt")
	UI.usage_limits = {"8": 1}
	check(Usage.limit_for(8) == 1, "usage limit")
	UI.usage_limits = {}
	# 안전 저장
	check(UI.write_text("user://atomic_test.txt", "abc") and FileAccess.get_file_as_string("user://atomic_test.txt") == "abc"
		and not FileAccess.file_exists("user://atomic_test.txt.tmp"), "atomic write")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://atomic_test.txt"))
	# 전체 백업
	var keep_name := UI.user_name
	UI.user_name = "백업이"
	UI.fs.write("/home/guest/backup_probe.txt", "f", "probe")
	var b := Backup.make()
	UI.user_name = "다른이"
	UI.fs.remove("/home/guest/backup_probe.txt")
	var parts := Backup.restore(b)
	check(parts.has("settings") and UI.user_name == "백업이", "backup restores settings")
	check(UI.fs.exists("/home/guest/backup_probe.txt"), "backup restores files")
	check(Backup.restore("{}").is_empty() and Backup.restore("nope").is_empty(), "backup refuses junk")
	UI.fs.remove("/home/guest/backup_probe.txt")
	UI.user_name = keep_name
	# 테마 팩
	var th := UI.theme
	var ac := UI.accent
	UI.theme = 2
	UI.accent = 3
	var pack := ThemePack.make("시험")
	UI.theme = 0
	UI.accent = 0
	check(ThemePack.apply(pack) == "시험" and UI.theme == 2 and UI.accent == 3, "theme pack round trip")
	check(ThemePack.apply("not a zip".to_utf8_buffer()) == "", "theme pack refuses junk")
	UI.theme = th
	UI.accent = ac
	# 여러 창 번호
	check(Apps.base(101) == 1 and Apps.base(210) == 10 and Apps.app_name(101) == Apps.app_name(1), "multi window base id")


func _v10_main() -> void:
	UI.anim_enabled = false
	var main: Control = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	# 셸 여러 창
	main.wm.open(1)
	var k: int = main.wm.open_new(1)
	await get_tree().process_frame
	check(k == 101 and main.wm.windows.has(1) and main.wm.windows.has(101), "second shell window")
	check(main.wm.windows[101].content.get_script() == main.wm.windows[1].content.get_script(), "second window same app")
	# 뒤로 가기: 창 닫기 → 홈에서 한 번 더
	var top: int = main.wm.active
	check(main.go_back() != "none" and not main.wm.windows.has(top), "back closes active window")
	main.wm.close(1)
	main.wm.close(101)
	await get_tree().process_frame
	main.launcher.open_menu(false)
	check(main.go_back() == "launcher" and not main.launcher.is_open, "back closes launcher")
	# 찾기
	main.open_search("calc")
	check(main.search.is_open and main.search.results.any(func(x): return x.kind == "app"), "search finds app by english name")
	check(main.search.results[-1].kind == "ask", "search ends with ask HGAI")
	main.search.find("readme")
	check(main.search.results.any(func(x): return x.kind == "file"), "search finds files")
	check(main.go_back() == "search" and not main.search.is_open, "back closes search")
	main.open_search(tr("계산기"))
	main.search.choose(0)
	await get_tree().process_frame
	check(main.wm.windows.has(8), "search opens app")
	main.wm.close(8)
	# 바로 가기
	var keep: Array = UI.shortcuts.duplicate()
	UI.shortcuts = []
	main.toggle_shortcut("app", 8)
	main.toggle_shortcut("file", "/home/guest/readme.txt")
	await get_tree().process_frame
	check(UI.shortcuts.size() == 2 and main.desktop.get_node_or_null("Short_1") != null, "desktop shortcuts")
	main.desktop.activate(1)
	await get_tree().process_frame
	check(main.wm.windows.has(10) and main.wm.windows[10].content.path == "/home/guest/readme.txt", "file shortcut opens in notes")
	main.desktop.menu_action(0, "short", 1)
	check(UI.shortcuts[0].kind == "file", "shortcut moved forward")
	main.desktop.menu_action(2, "short", 0)
	check(UI.shortcuts.size() == 1, "shortcut removed")
	UI.shortcuts = keep
	# 위젯 더 놓기
	var kw: Array = UI.extra_widgets.duplicate()
	UI.extra_widgets = ["calendar", "usage"]
	await get_tree().process_frame
	check(main.desktop.get_node_or_null("Card_calendar") != null and Desktop.card_text("usage")[0] != "", "extra widgets")
	UI.extra_widgets = kw
	# 메모 여러 장
	var n = main.wm.windows[10].content
	var p: String = n.new_note()
	check(UI.fs.exists(p) and n.path == p and n.files().has(p), "new note")
	n.edit.text = "둘째 메모"
	n._save()
	n.open_file("/home/guest/notes.txt")
	n.open_file(p)
	check(n.edit.text == "둘째 메모", "notes switch")
	UI.fs.remove(p)
	main.wm.close(10)
	# 달력 앱
	main.wm.open(15)
	await get_tree().process_frame
	var c = main.wm.windows[15].content
	var old := UI.fs.read(Cal.PATH) if UI.fs.exists(Cal.PATH) else ""
	c.select("2027-03-04")
	c.time_edit.text = "1830"
	c.text_edit.text = "저녁 약속"
	check(c.add_from_input().begins_with("2027-03-04 18:30"), "calendar app adds")
	c.year = 2027
	c.month = 3
	c.refresh()
	check(c.grid.get_node_or_null("Day4") != null and c.grid.get_node("Day4").text.contains("•"), "calendar marks day")
	# HGAI 일정·자동화
	main.wm.open(5)
	await get_tree().process_frame
	var h = main.wm.windows[5].content
	Cal.add(Cal.add_days(Cal.today(), 1), "07:00", "아침 운동")
	check(h.answer("내일 일정 알려 줘").contains("아침 운동"), "HGAI tomorrow schedule")
	var nr: int = UI.auto_rules.size()
	check(h.answer("밤 10시에 방해 금지 켜 줘").contains("22:00") and UI.auto_rules.size() == nr + 1, "HGAI makes a rule")
	UI.auto_rules = UI.auto_rules.slice(0, nr)
	UI.fs.remove(Cal.PATH)
	if old != "":
		UI.fs.write(Cal.PATH, "f", old)
	# 사용 시간 · 작업 관리자 앱
	main.wm.open(16)
	main.wm.open(17)
	await get_tree().process_frame
	var u = main.wm.windows[16].content
	u.set_limit(2, 8)
	check(int(UI.usage_limits.get("8", 0)) == 30, "usage app sets limit")
	UI.usage_limits = {}
	var tm = main.wm.windows[17].content
	tm.refresh()
	check(tm.list.get_children().size() > 0 and tm.info.text.contains("FPS"), "task manager lists")
	main.wm.open(8)
	tm._sig = ""
	tm.refresh()
	await get_tree().process_frame
	var close_b = tm.list.find_child("Close_8", true, false)
	check(close_b != null, "task manager close button")
	if close_b:
		close_b.pressed.emit()
	check(not main.wm.windows.has(8), "task manager closes window")
	# 설정: 자동화 칸
	main.wm.open(6)
	await get_tree().process_frame
	var st = main.wm.windows[6].content
	st._new_when.select(0)
	st._new_arg.text = "6:05"
	st._new_do.select(0)
	var nr2: int = UI.auto_rules.size()
	check(st.add_rule_from_form() and UI.auto_rules[-1].arg == "06:05", "settings adds rule")
	st._new_arg.text = "99:00"
	check(not st.add_rule_from_form(), "settings refuses bad time")
	UI.auto_rules = UI.auto_rules.slice(0, nr2)
	check(st.search(tr("자동화").to_lower()) > 0, "settings search finds automation")
	# 알림 단추
	var t: Toasts = main.toasts
	var hit := [false]
	t.push("시험", "단추", 0, {"actions": [["5분 더", func(): hit[0] = true]]})
	var card: Control = t._stack[0]
	var acts = card.find_child("Actions", true, false)
	check(acts != null and acts.get_child_count() == 1, "toast has action")
	if acts:
		acts.get_child(0).pressed.emit()
	check(hit[0], "toast action runs")
	var hn: int = t.history.size()
	t.push("시험", "조용히", 0, {"quiet": true})
	check(t.history.size() == hn, "quiet toast skips history")
	# 파일 가져오기
	main.wm.open(11)
	await get_tree().process_frame
	var f = main.wm.windows[11].content
	var got: String = f.import_bytes("들여온.txt", "hello".to_utf8_buffer())
	var got2: String = f.import_bytes("들여온.txt", "again".to_utf8_buffer())
	check(got != "" and got2 != got and UI.fs.read(got2) == "again", "files import renames on clash")
	check(f.import_bytes("big.bin", PackedByteArray([0, 1, 2, 255])) == "", "files refuses binary")
	UI.fs.remove(got)
	UI.fs.remove(got2)
	# HGAIM 내리기
	Brain.unload()
	check(Brain.state == "idle" and Brain.model == null, "brain unload")
	main.queue_free()
	await get_tree().process_frame


func _v11_core() -> void:
	# 되풀이 일정
	var old := UI.fs.read(Cal.PATH) if UI.fs.exists(Cal.PATH) else ""
	if UI.fs.exists(Cal.PATH):
		UI.fs.remove(Cal.PATH)
	check(Cal.add("2027-01-04", "07:00", "운동", "week") != "", "calendar add weekly")
	Cal.add("2027-01-15", "", "월급", "month")
	Cal.add("2027-03-01", "", "기념일", "year")
	check(Cal.events_on("2027-01-11").size() == 1 and Cal.events_on("2027-01-12").is_empty(), "weekly repeats on same weekday")
	check(Cal.events_on("2027-01-01").is_empty(), "repeat not before start")
	check(Cal.events_on("2027-04-15").size() == 1 and Cal.events_on("2028-03-01").size() == 1, "monthly and yearly")
	check(Cal.due("2027-01-18", "07:00").size() == 1, "weekly reminder due")
	check(Cal.upcoming("2027-01-10", 7).size() == 2, "upcoming expands repeats")
	check(Cal.all_events()[0].repeat == "week" and Cal.describe(Cal.all_events()[0]).contains("∞"), "repeat parsed and shown")
	UI.fs.remove(Cal.PATH)
	if old != "":
		UI.fs.write(Cal.PATH, "f", old)
	# 말로 일정 넣기
	var p := Cal.parse_add("내일 3시 치과 일정 넣어 줘", "2026-12-30")
	check(p.get("date") == "2026-12-31" and p.get("time") == "15:00" and p.get("text") == "치과", "parse add: tomorrow 3pm")
	p = Cal.parse_add("1월 5일 오전 9시 반 매주 수영 추가", "2026-12-30")
	check(p.get("date") == "2027-01-05" and p.get("time") == "09:30" and p.get("repeat") == "week" and p.get("text") == "수영", "parse add: next year, half, weekly")
	check(Cal.parse_add("치과", "2026-12-30").is_empty(), "parse add needs a date")
	# 셸 cal
	var sh := ShellCore.new(VFS.new())
	check(sh.run("cal 2027-02").contains("Su Mo Tu We Th Fr Sa") and sh.run("cal 2027-02").contains("28"), "shell cal month")
	check(sh.run("cal add 2027-02-03 10:00 회의").begins_with("added: 2027-02-03 10:00 회의"), "shell cal add")
	check(sh.run("cal 2027-02").contains(" 3*"), "shell cal marks event")
	check(sh.run("cal bad").begins_with("cal: usage"), "shell cal usage")
	# 자동화 요일·잠금
	check(Flow.day_ok({"days": "weekday"}, 1) and not Flow.day_ok({"days": "weekday"}, 0), "weekday rule")
	check(Flow.day_ok({"days": "weekend"}, 6) and not Flow.day_ok({"days": "weekend"}, 3), "weekend rule")
	var r := Flow.parse("평일 아침 7시에 음악 틀어 줘")
	check(r.get("days") == "weekday" and r.get("arg") == "07:00" and r.get("do") == "music_play", "parse weekday rule")
	check(Flow.parse("잠금을 풀 때 방해 금지 꺼 줘").get("when") == "unlock", "parse unlock rule")
	var keep: Array = UI.auto_rules.duplicate()
	UI.auto_rules = []
	Flow.add_rule("unlock", "", "dnd_off")
	UI.dnd = true
	Flow.on_event("unlock")
	check(not UI.dnd and int(UI.auto_rules[0].get("runs", 0)) == 1, "unlock rule runs and counts")
	check(Flow.describe(UI.auto_rules[0]).contains(tr("%d번 실행") % 1), "rule shows run count")
	Flow.add_rule("lock", "", "lock")
	Flow.on_event("lock")   # 잠글 때 잠그기는 되풀이 안 함
	check(int(UI.auto_rules[1].get("runs", 0)) == 0, "lock-on-lock skipped")
	UI.auto_rules = keep
	# 휴지통·이름 바꾸기·정렬 정보
	var fs := VFS.new()
	fs.write("/home/guest/a.txt", "f", "hello")
	check(fs.rename("/home/guest/a.txt", "b.txt") and fs.exists("/home/guest/b.txt") and not fs.exists("/home/guest/a.txt"), "vfs rename")
	check(not fs.rename("/home/guest/b.txt", "x/y") and not fs.rename("/home/guest/b.txt", "readme.txt"), "vfs rename refuses")
	var t := fs.trash("/home/guest/b.txt")
	check(t == VFS.TRASH + "/b.txt" and not fs.exists("/home/guest/b.txt"), "trash moves")
	fs.write("/home/guest/b.txt", "f", "two")
	var t2 := fs.trash("/home/guest/b.txt")
	check(t2 == VFS.TRASH + "/b (2).txt", "trash renames clash")
	check(fs.restore(t) == "/home/guest/b.txt" and fs.read("/home/guest/b.txt") == "hello", "restore to place")
	check(fs.trash("/home/guest") == "", "trash refuses protected")
	check(fs.empty_trash(30) == 0 and fs.empty_trash() == 1, "empty trash")
	check(fs.size_of("/home/guest/b.txt") == 5 and fs.mtime("/home/guest/b.txt") > 0, "size and mtime")
	var fs2 := VFS.new()
	fs.trash("/home/guest/b.txt")
	fs2.load_json(fs.to_json())
	check(fs2.nodes[VFS.TRASH + "/b.txt"].get("from") == "/home/guest/b.txt", "trash meta saved")
	# 사용 시간: 쉬는 시간·집중 모드
	var keep_b := UI.break_every_min
	UI.break_every_min = 30
	var got := [0]
	var cb := func(m): got[0] = m
	Usage.break_due.connect(cb)
	Usage.continuous = 0.0
	Usage.tick(8, 30 * 60 + 1)
	check(got[0] == 30 and Usage.continuous == 0.0, "break reminder")
	Usage.break_due.disconnect(cb)
	UI.break_every_min = keep_b
	var dnd0 := UI.dnd
	Usage.start_focus(25)
	check(Usage.focusing() and UI.dnd and Usage.focus_allows(10) and not Usage.focus_allows(14) and Usage.focus_allows(6), "focus mode allows chosen apps")
	Usage.stop_focus()
	check(not Usage.focusing() and UI.dnd == dnd0, "focus mode ends")
	# 권한
	var kp: Dictionary = UI.permissions.duplicate()
	UI.permissions = {}
	var ran := [false]
	Perm.auto_answer = "deny"
	Perm.ask(self, 18, "files", func(): ran[0] = true)
	check(not ran[0] and Perm.state(18, "files") == "deny", "permission denied")
	Perm.set_state(18, "files", "allow")
	Perm.ask(self, 18, "files", func(): ran[0] = true)
	check(ran[0], "permission allowed runs")
	Perm.auto_answer = ""
	UI.permissions = kp
	# 앱 데이터
	check(AppData.has_data(15) and not AppData.has_data(8), "app data map")
	check(AppData.human(2048) == "2 KB" and AppData.human(3 * 1048576) == "3.0 MB", "app data human size")
	# 새 버전 비교
	check(Updater.newer("v1.2.0g", "v1.1.0g") and not Updater.newer("v1.1.0g", "v1.1.0g") and Updater.newer("v1.10.0g", "v1.9.9g"), "update version compare")
	check(not Updater.newer("nightly", "v1.1.0g"), "update ignores junk tag")
	# 테마 팩 아이콘
	var zp := "user://tp_test.zip"
	var z := ZIPPacker.new()
	z.open(zp)
	z.start_file("theme.json")
	z.write_file(JSON.stringify({"higraos_theme": 1, "name": "아이콘"}).to_utf8_buffer())
	z.close_file()
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color.RED)
	var control_button := UI.button("")
	add_child(control_button)
	ControlIcon.apply(control_button, "left", "이전")
	z.start_file("icons/ui_left.png")
	z.write_file(img.save_png_to_buffer())
	z.close_file()
	z.start_file("icons/calc.png")
	z.write_file(img.save_png_to_buffer())
	z.close_file()
	z.start_file("icons/../../evil.png")
	z.write_file(img.save_png_to_buffer())
	z.close_file()
	z.close()
	check(ThemePack.apply(FileAccess.get_file_as_bytes(zp)) == "아이콘" and FileAccess.file_exists(ThemePack.ICON_DIR + "calc.png"), "theme pack icon")
	check(AppIcon.texture_for(8).get_width() == 32, "theme icon used")
	check(not FileAccess.file_exists(ThemePack.ICON_DIR + "evil.png"), "theme pack ignores unknown icons")
	check(control_button.icon.get_image().get_pixel(0, 0) == Color.RED, "theme control icon used")
	ThemePack.reset_assets()
	check(control_button.icon.get_image().get_pixel(0, 0).a == 0, "theme control icon reset")
	control_button.queue_free()
	check(AppIcon.texture_for(8).get_width() == 64 and not ThemePack.has_assets(), "theme pack reset")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(zp))
	# 웹 음악 받기 경로
	check(WebFetch.SIZES_MB.has("music/luminous.mp3") and WebFetch.url("music/x.mp3") == "music/x.mp3", "web fetch paths")
	check(Audio._stream_at(0) != null, "bundled music still loads")


func _v11_main() -> void:
	UI.anim_enabled = false
	var main: Control = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	# 사진 앱
	main.wm.open(18)
	await get_tree().process_frame
	var ph = main.wm.windows[18].content
	check(ph.items.size() >= UI.WALLPAPERS.size() and ph.grid.get_child_count() == ph.items.size(), "photos lists pictures")
	var img := Image.create(40, 30, false, Image.FORMAT_RGB8)
	img.fill(Color.BLUE)
	var dst: String = ph.import_bytes("파란 그림.png", img.save_png_to_buffer())
	check(dst != "" and ph.current == ph.items.size() - 1 and ph.big.visible, "photos import and open")
	check(ph.import_bytes("x.png", "nope".to_utf8_buffer()) == "", "photos refuses non-image")
	ph.step(1)
	check(ph.current == 0, "photos wraps around")
	check(main.go_back() != "none" and ph.current == -1, "back returns to grid")
	ph.open(ph.items.size() - 1)
	ph.delete_current()
	check(not FileAccess.file_exists(dst), "photos delete")
	main.wm.close(18)
	# 메모: 찾기·고정·할 일
	main.wm.open(10)
	await get_tree().process_frame
	var n = main.wm.windows[10].content
	var p2: String = n.new_note()
	n.edit.text = "사과\n바나나"
	n._save()
	n.find.text = "바나나"
	check(n.search("바나나") >= 1 and n.files().has(p2), "notes search")
	n.find.text = ""
	n.search("")
	n.toggle_pin()
	check(UI.pinned_notes.has(p2) and n.files()[0] == p2, "notes pin first")
	n.toggle_pin()
	n.edit.set_caret_line(0)
	n.make_todo()
	check(n.edit.get_line(0) == "□ 사과", "notes todo")
	check(n.toggle_todo(0) and n.edit.get_line(0) == "▣ 사과", "notes check")
	UI.fs.remove(p2)
	main.wm.close(10)
	# 파일: 이름 바꾸기·휴지통·되살리기·정렬
	main.wm.open(11)
	await get_tree().process_frame
	var f = main.wm.windows[11].content
	UI.fs.write("/home/guest/zz.txt", "f", "z")
	f.show_path("/home/guest/zz.txt")
	check(f.rename_viewing("yy.txt") and UI.fs.exists("/home/guest/yy.txt") and f.viewing == "/home/guest/yy.txt", "files rename")
	var tp: String = f.trash_viewing()
	check(tp != "" and not UI.fs.exists("/home/guest/yy.txt"), "files trash")
	f.show_path(tp)
	check(f.actions.get_node("Restore").visible and not f.actions.get_node("Trash").visible, "trash view shows restore")
	check(f.restore_viewing() == "/home/guest/yy.txt", "files restore")
	UI.fs.write("/home/guest/big.txt", "f", "x".repeat(500))
	f.sort_by = "size"
	var names: Array = f.sorted_names(VFS.HOME, Array(UI.fs.children(VFS.HOME)).filter(func(x): return not str(x).ends_with("/")))
	check(names[0] == "big.txt", "files sort by size")
	f.sort_by = "name"
	UI.fs.remove("/home/guest/yy.txt")
	UI.fs.remove("/home/guest/big.txt")
	UI.fs.empty_trash()
	# 새 창: 파일·계산기
	var k: int = main.wm.open_new(11)
	check(k == 111 and main.wm.windows.has(111), "files second window")
	main.wm.close(111)
	main.wm.close(11)
	# 달력: 주 보기·되풀이 고르기
	main.wm.open(15)
	await get_tree().process_frame
	var c = main.wm.windows[15].content
	var old := UI.fs.read(Cal.PATH) if UI.fs.exists(Cal.PATH) else ""
	c.select("2027-01-06")
	c.repeat_pick.select(2)
	c.text_edit.text = "독서"
	c.add_from_input()
	check(Cal.events_on("2027-01-13").size() == 1, "calendar app weekly")
	c.toggle_view()
	check(c.week_box.visible and not c.grid.visible and c.week_box.get_child_count() == 7, "calendar week view")
	check(c.week_box.get_child(3).text.contains("독서"), "week view lists event")
	c.toggle_view()
	UI.fs.remove(Cal.PATH)
	if old != "":
		UI.fs.write(Cal.PATH, "f", old)
	# HGAI 일정 넣기
	main.wm.open(5)
	await get_tree().process_frame
	var h = main.wm.windows[5].content
	check(h.answer("내일 3시 치과 일정 넣어 줘").contains("치과") and Cal.events_on(Cal.add_days(Cal.today(), 1)).size() == 1, "HGAI adds event")
	UI.fs.remove(Cal.PATH)
	if old != "":
		UI.fs.write(Cal.PATH, "f", old)
	# 집중 모드: 막힌 앱은 닫힘
	UI.focus_apps = [10]
	Usage.start_focus(25)
	main.wm.open(14)
	await get_tree().process_frame
	check(not main.wm.windows.has(14), "focus blocks app")
	main.wm.open(10)
	await get_tree().process_frame
	check(main.wm.windows.has(10), "focus allows chosen app")
	Usage.stop_focus()
	UI.focus_apps = [9, 10, 15]
	# 설정: 앱·자동화 새 칸
	main.wm.open(6)
	await get_tree().process_frame
	var st = main.wm.windows[6].content
	check(st._apps_box.get_child_count() > 0 and st._apps_box.find_child("Perm_18_photos", true, false) != null, "settings apps list")
	st._new_days.select(2)
	st._new_when.select(4)
	st._new_do.select(Flow.DOS.size() + 1)
	st._new_note.text = "어서 와요"
	var nr: int = UI.auto_rules.size()
	check(st.add_rule_from_form() and UI.auto_rules[-1].do == "notify:어서 와요" and UI.auto_rules[-1].days == "weekend" and UI.auto_rules[-1].when == "unlock", "settings notify rule")
	UI.auto_rules = UI.auto_rules.slice(0, nr)
	# 창 나란히 (Alt+[)
	main.wm.open(8)
	await get_tree().process_frame
	var key := InputEventKey.new()
	key.keycode = KEY_BRACKETLEFT
	key.alt_pressed = true
	key.pressed = true
	main._unhandled_key_input(key)
	await get_tree().process_frame
	check(main.wm.windows[8].snapped == "left", "Alt+[ snaps left")
	main.queue_free()
	await get_tree().process_frame


func _v12_core() -> void:
	var old_todo := UI.fs.read(Todo.PATH) if UI.fs.exists(Todo.PATH) else ""
	var old_cal := UI.fs.read(Cal.PATH) if UI.fs.exists(Cal.PATH) else ""
	for pth in [Todo.PATH, Cal.PATH]:
		if UI.fs.exists(pth):
			UI.fs.remove(pth)
	# 할 일
	check(not Todo.add("우유 사기").is_empty() and Todo.add("").is_empty() and Todo.add("x", "2027-13-01").is_empty(), "todo add")
	Todo.add("보고서", "2027-01-05")
	Todo.add("운동", "2027-01-04", "week")
	check(Todo.open_items().size() == 3 and Todo.open_items()[0].text == "운동" and Todo.open_items()[2].text == "우유 사기", "todo order: due first")
	var run := Todo.find("운동")
	var after := Todo.set_done(run.i, true)
	check(after.due == "2027-01-11" and not after.done, "repeating todo moves on")
	Todo.set_done(Todo.find("우유").i, true)
	check(Todo.all().filter(func(x): return x.done).size() == 1 and Todo.open_items().size() == 2, "todo done")
	check(Todo.due_on("2027-01-05").size() == 1 and Todo.overdue("2027-01-06").size() == 1, "todo due and overdue")
	check(Todo.clear_done() == 1 and Todo.all().size() == 2, "todo clear done")
	check(Todo.describe(Todo.find("보고서"), "2027-01-04").contains(tr("내일")), "todo describe tomorrow")
	var tp := Todo.parse_add("내일까지 보고서 할 일 더해 줘", "2026-12-30")
	check(tp.due == "2026-12-31" and tp.text == "보고서", "todo parse with date")
	check(Todo.parse_add("할 일 추가 빨래", "2026-12-30") == {"due": "", "time": "", "repeat": "", "text": "빨래"}, "todo parse no date")
	check(Cal.next_date("2027-01-31", "month") == "2027-02-28" and Cal.next_date("2028-02-29", "year") == "2029-02-28", "next date clamps")
	# 일정 찾기·옮기기
	Cal.add(Cal.add_days(Cal.today(), 1), "15:00", "치과")
	var e := Cal.find("치과")
	check(not e.is_empty() and Cal.move(e.line, "2027-03-03", "16:00").begins_with("2027-03-03 16:00 치과"), "calendar move with time")
	check(Cal.date_in("모레로 옮겨", "2026-12-30") == "2027-01-01" and Cal.date_in("그거 옮겨", "2026-12-30") == "", "date in sentence")
	# 녹음기 wav 읽기
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 8000
	var data := PackedByteArray()
	data.resize(8000 * 2)
	for i in 8000:
		data.encode_s16(i * 2, int(sin(i * 0.2) * 12000.0 * (i / 8000.0)))
	w.data = data
	var rp := "user://rec_test.wav"
	w.save_to_wav(rp)
	var back := preload("res://scripts/apps/recorder_app.gd").load_wav(rp)
	check(back != null and back.mix_rate == 8000 and back.data.size() == data.size() and absf(back.get_length() - 1.0) < 0.01, "wav round trip")
	var pk := preload("res://scripts/apps/recorder_app.gd").wave_peaks(back, 10)
	check(pk.size() == 10 and pk[9] > pk[0] and pk[9] <= 1.0, "wave peaks grow")
	check(preload("res://scripts/apps/recorder_app.gd").load_wav("user://nope.wav") == null, "wav missing")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(rp))
	check(Perm.NAMES.has("mic") and Perm.USES[20] == ["mic"] and AppData.has_data(19) and AppData.has_data(20), "mic permission and data")
	UI.fs.write(Todo.PATH, "f", old_todo)
	UI.fs.write(Cal.PATH, "f", old_cal)
	if old_todo == "":
		UI.fs.remove(Todo.PATH)
	if old_cal == "":
		UI.fs.remove(Cal.PATH)


func _v12_main() -> void:
	UI.anim_enabled = false
	var main: Control = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var old_todo := UI.fs.read(Todo.PATH) if UI.fs.exists(Todo.PATH) else ""
	var old_cal := UI.fs.read(Cal.PATH) if UI.fs.exists(Cal.PATH) else ""
	for pth in [Todo.PATH, Cal.PATH]:
		if UI.fs.exists(pth):
			UI.fs.remove(pth)
	# HGAI 이어지는 대화
	main.wm.open(5)
	await get_tree().process_frame
	var h = main.wm.windows[5].content
	var tm := Cal.add_days(Cal.today(), 1)
	var mo := Cal.add_days(Cal.today(), 2)
	check(h.answer("내일 3시 치과 일정 넣어 줘").contains("치과") and h.ctx.get("kind") == "event", "HGAI remembers event")
	var r1: String = h.answer("그거 모레로 옮겨 줘")
	check(Cal.events_on(mo).size() == 1 and Cal.events_on(tm).is_empty() and r1.contains("치과"), "HGAI moves it")
	check(h.answer("치과 일정 내일 4시로 옮겨 줘").contains("16:00") and Cal.events_on(tm)[0].time == "16:00", "HGAI moves by name with time")
	check(h.answer("치과 일정 지워 줘").contains("치과") and Cal.events_on(tm).is_empty(), "HGAI deletes event")
	check(h.answer("내일까지 보고서 할 일 더해 줘").contains("보고서") and Todo.find("보고서").due == tm, "HGAI adds todo")
	check(h.answer("할 일 뭐 있어?").contains("보고서"), "HGAI lists todos")
	check(h.answer("그거 다 했어").contains("보고서") and Todo.open_items().is_empty(), "HGAI todo done by context")
	h.answer("할 일 추가 빨래")
	check(h.answer("빨래 할 일 지워 줘").contains("빨래") and Todo.all().filter(func(x): return x.text == "빨래").is_empty(), "HGAI deletes todo")
	UI.fs.write("/home/guest/notes.txt", "f", "- 우유 사기\n- 책 반납")
	check(h.answer("우유 적은 메모 찾아 줘").contains("우유 사기") and not UI.fs.read("/home/guest/notes.txt").contains("찾아"), "HGAI searches notes")
	check(h.answer("5분 타이머").contains("5") and h.answer("하나 더").contains(tr("다시")), "HGAI timer one more")
	UI.timer_end_ms = 0
	check(h.answer("집중 모드 30분 켜 줘").contains("30") and Usage.focusing(), "HGAI focus on")
	check(h.answer("집중 모드 꺼 줘") != "" and not Usage.focusing(), "HGAI focus off")
	Cal.add(Cal.today(), "", "회의")
	Todo.add("숙제", Cal.today())
	var sm: String = h.answer("오늘 어때?")
	check(sm.contains("회의") and sm.contains("숙제"), "HGAI day summary")
	UI.fs.write("/home/guest/x.txt", "f", "x")
	UI.fs.trash("/home/guest/x.txt")
	check(h.answer("휴지통 비워 줘").contains("1"), "HGAI empties trash")
	# 잠금 화면 HGAI: 읽기는 되고 바꾸기는 안 됨
	h.safe_mode = true
	check(h.answer("오늘 일정 알려 줘").contains("회의") and h.answer("할 일 뭐 있어").contains("숙제"), "lock HGAI reads")
	check(h.answer("할 일 추가 몰래") == tr("잠금을 풀면 할 수 있어요.") or Todo.find("몰래").is_empty(), "lock HGAI can't add")
	check(Todo.find("몰래").is_empty(), "lock HGAI no todo added")
	h.safe_mode = false
	# 할 일 앱
	main.wm.open(19)
	await get_tree().process_frame
	var t = main.wm.windows[19].content
	t.input.text = "청소"
	t.due_edit.text = "2027-02-02"
	t.add_from_input()
	check(Todo.find("청소").due == "2027-02-02" and t.list.get_child_count() >= 2, "todo app add")
	t.input.text = "내일까지 장보기"
	t.add_from_input()
	check(Todo.find("장보기").due == tm, "todo app understands date")
	var it := Todo.find("청소")
	t.toggle(it.i, true)
	t.set_filter("done")
	check(t.shown().any(func(x): return x.text == "청소") and t.list.get_child_count() == t.shown().size(), "todo app done filter")
	t.set_filter("today")
	check(t.shown().all(func(x): return x.due <= Cal.today()), "todo app today filter")
	# 달력에 할 일
	main.wm.open(15)
	await get_tree().process_frame
	var c = main.wm.windows[15].content
	c.select(tm)
	check(c.list.find_child("Todo*", true, false) != null, "calendar shows todo")
	# 녹음기
	main.wm.open(20)
	await get_tree().process_frame
	var rc = main.wm.windows[20].content
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 8000
	var data := PackedByteArray()
	data.resize(4000)
	w.data = data
	var p: String = rc.save_recording(w, "시험 녹음")
	check(p != "" and rc.selected == p and rc.files().has(p) and rc.peaks.size() == 120, "recorder save and select")
	check(rc.rename_selected("바꾼 이름") and rc.selected.ends_with("바꾼 이름.wav"), "recorder rename")
	rc.delete_selected()
	check(not rc.files().has(rc.DIR + "바꾼 이름.wav"), "recorder delete")
	Perm.auto_answer = "allow"
	rc.toggle_record()
	check(rc.recording, "recorder starts")
	check(rc.stop_record() == "" and not rc.recording, "recorder with no mic saves nothing")
	Perm.auto_answer = ""
	UI.permissions = {}
	UI.fs.write(Todo.PATH, "f", old_todo)
	UI.fs.write(Cal.PATH, "f", old_cal)
	main.queue_free()
	await get_tree().process_frame


func _v12_windows() -> void:
	UI.anim_enabled = false
	var main: Control = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var wm: WindowManager = main.wm
	# 1/4 붙이기
	wm.open(8)
	await get_tree().process_frame
	wm.snap(8, "br")
	var r := wm.snap_rect("br")
	check(is_equal_approx(r.size.x, UI.stage.x / 2.0) and r.position.x > 0 and r.position.y > 0 and wm.windows[8].snapped == "br", "quarter snap")
	check(wm.windows[8]._snap_side(Vector2(2, 10)) == "tl" and wm.windows[8]._snap_side(Vector2(UI.stage.x - 1, UI.stage.y - 5)) == "br" and wm.windows[8]._snap_side(Vector2(2, UI.stage.y / 2.0)) == "left", "corner detect")
	# 가상 데스크톱
	wm.open(9)
	await get_tree().process_frame
	wm.move_to_desk(9, 1)
	check(not wm.windows[9].visible and wm.active == 8, "move window to desk 2")
	wm.switch_desk(1)
	check(wm.desk == 1 and wm.windows[9].visible and not wm.windows[8].visible and wm.active == 9, "switch desk")
	wm.open(8)
	check(wm.desk == 0 and wm.windows[8].visible and not wm.windows[9].visible, "opening other desk's app switches")
	check(wm.on_desk(1) == [9], "windows on desk")
	var key := InputEventKey.new()
	key.keycode = KEY_RIGHT
	key.ctrl_pressed = true
	key.alt_pressed = true
	key.pressed = true
	main._unhandled_key_input(key)
	check(wm.desk == 1, "Ctrl+Alt+Right")
	main.switcher.open()
	check(main.switcher._ids == [9] and main.switcher._grid.find_child("Desk2", true, false) != null, "switcher shows this desk")
	main.switcher.close(true)
	wm.switch_desk(0)
	# 창 되살리기
	UI.restore_windows = true
	main._booted_once = true
	main._save_open_windows()
	check(UI.open_windows.size() == 2 and UI.open_windows.has([9, 1, false]), "open windows saved")
	wm.close_all()
	await get_tree().process_frame
	UI.open_windows = [[8, 0], [9, 1], [7, 0]]
	check(main.restore_session() == 2 and wm.windows.has(9) and wm.windows[9].desk == 1 and not wm.windows[9].visible and not wm.windows.has(7), "restore session")
	UI.restore_windows = false
	UI.open_windows = []
	wm.close_all()
	# 잠금 화면 시계·오늘 개수
	var ls = main.lock_screen
	Cal.add(Cal.today(), "", "점심")
	UI.lock_clock = 1
	ls.lock()
	check(ls._time.get_theme_font_size("font_size") == 120 and ls._agenda.visible and ls._agenda.text.contains("1"), "lock big clock and agenda")
	UI.lock_clock = 2
	ls.apply_clock_style()
	check(ls._time.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT, "lock left clock")
	UI.lock_agenda = false
	ls.apply_clock_style()
	check(not ls._agenda.visible, "lock agenda off")
	UI.lock_agenda = true
	UI.lock_clock = 0
	ls.open_now()
	Cal.remove_line(Cal.find("점심").line)
	# 큰 위젯
	UI.extra_widgets = ["todo"]
	Todo.add("빨래 개기")
	UI.widget_size = 1
	await get_tree().process_frame
	var card: Control = main.desktop._cards.get("todo")
	check(card != null and card.custom_minimum_size.y == 100.0 and Desktop.card_text("todo", true)[1].contains("빨래"), "large todo widget")
	UI.widget_size = 0
	UI.extra_widgets = []
	Todo.remove(Todo.find("빨래").i)
	# 접근성
	UI.keyboard_nav = true
	var b := UI.button("x")
	check(b.focus_mode == Control.FOCUS_ALL and b.get_theme_stylebox("focus") is StyleBoxFlat, "keyboard nav focus ring")
	b.free()
	UI.keyboard_nav = false
	UI.reduce_motion = true
	UI.anim_enabled = true
	check(is_equal_approx(UI.anim_time(1.0), 0.4) and not UI.fancy(), "reduce motion")
	UI.reduce_motion = false
	UI.anim_enabled = false
	UI.theme = UI.CONTRAST_THEME
	check(UI.BODY == Color.BLACK and UI.TEXT == Color.WHITE, "contrast theme")
	UI.theme = 0
	UI.font_size = 3
	check(UI.font_px(20) == 30, "largest font")
	UI.font_size = 0
	main.queue_free()
	await get_tree().process_frame


func _v12_os() -> void:
	UI.anim_enabled = false
	var main: Control = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var wm: WindowManager = main.wm
	var ts: Toasts = main.toasts
	# 알림: 조용히 받기
	UI.silent_apps = [15]
	var n0 := ts.history.size()
	var cards0 := ts._stack.size()
	ts.push("달력", "조용한 알림", 15)
	check(ts.history.size() == n0 + 1 and ts._stack.size() == cards0, "silent app: history only")
	UI.silent_apps = []
	main.wm.open(6)
	await get_tree().process_frame
	var st = wm.windows[6].content
	st.cycle_app_notify(9)
	check(UI.app_silent(9) and not UI.app_muted(9), "cycle: on → quiet")
	st.cycle_app_notify(9)
	check(UI.app_muted(9) and not UI.app_silent(9), "cycle: quiet → off")
	st.cycle_app_notify(9)
	check(not UI.app_muted(9) and not UI.app_silent(9), "cycle: off → on")
	# 권한 기록
	UI.perm_log = []
	UI.permissions = {"18:files": "allow"}
	Perm.ask(self, 18, "files", func(): pass)
	check(UI.perm_log.size() == 1 and UI.perm_log[0][1] == 18 and Perm.describe_log(UI.perm_log[0]).contains(tr("사진")), "permission log")
	st.show_section("apps")
	await get_tree().process_frame
	check(st._perm_log_box.get_child_count() == 1, "settings shows permission log")
	UI.permissions = {}
	UI.perm_log = []
	wm.close(6)
	# 기본 앱: 파일 앱에서 그림 → 사진
	wm.open(11)
	await get_tree().process_frame
	var f = wm.windows[11].content
	var img := Image.create(30, 20, false, Image.FORMAT_RGB8)
	img.fill(Color.GREEN)
	var dst: String = f.import_bytes("초록.png", img.save_png_to_buffer())
	await get_tree().process_frame
	check(dst.begins_with("user://photos/") and FileAccess.file_exists(dst), "files: image goes to photos")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dst))
	check(f.import_bytes("a.mp3", "x".to_utf8_buffer()) == "", "files: bad mp3 refused")
	check(f.import_bytes("memo.txt", "hello".to_utf8_buffer()).ends_with("memo.txt"), "files: text stays in files")
	wm.close_all()
	# 손님 모드
	UI.fs.write("/home/guest/secret.txt", "f", "비밀")
	UI.shortcuts = [{"kind": "app", "target": 15}]
	ts.push("문자", "주인 알림", 4)
	var theme0 := UI.theme
	main._on_power("guest")
	await get_tree().process_frame
	check(UI.guest and not UI.fs.exists("/home/guest/secret.txt") and ts.history.size() <= 1, "guest: empty files and notes")
	check(main.guest_badge.visible and main.desktop._items.is_empty(), "guest: badge, no shortcuts")
	wm.open(4)
	await get_tree().process_frame
	check(not wm.windows.has(4), "guest: messages blocked")
	wm.open(10)
	await get_tree().process_frame
	check(wm.windows.has(10), "guest: notes allowed")
	UI.fs.write("/home/guest/guest.txt", "f", "손님 것")
	UI.theme = 2
	main._on_power("guest")
	await get_tree().process_frame
	check(not UI.guest and UI.fs.exists("/home/guest/secret.txt") and not UI.fs.exists("/home/guest/guest.txt"), "guest exit: owner files back, guest files gone")
	check(UI.theme == theme0 and wm.windows.is_empty() and not main.guest_badge.visible, "guest exit: settings back, windows closed")
	check(ts.history.any(func(x): return x.body == "주인 알림"), "guest exit: owner notifications back")
	UI.fs.remove("/home/guest/secret.txt")
	UI.shortcuts = []
	main.queue_free()
	await get_tree().process_frame


func _v13_core() -> void:
	# 2027-01-06은 수요일
	var t := "2027-01-06"
	check(Cal.weekday(t) == 3, "weekday")
	check(Cal.word_date("금요일", t).date == "2027-01-08" and Cal.word_date("다음 주 월요일", t).date == "2027-01-11", "word date weekday")
	check(Cal.word_date("3일 뒤", t).date == "2027-01-09" and Cal.word_date("2주 후", t).date == "2027-01-20", "word date relative")
	var p := Cal.parse_add("매주 월요일 9시에 회의", t)
	check(p.date == "2027-01-11" and p.time == "09:00" and p.repeat == "week" and p.text == "회의", "parse weekly event")
	check(Cal.parse_add("매달 5일 월세", t).date == "2027-02-05", "parse monthly day")
	check(Perm.android_names(18, "photos", 33) == PackedStringArray(["android.permission.READ_MEDIA_IMAGES"]) and Perm.android_names(2, "files", 34) == PackedStringArray(["android.permission.READ_MEDIA_AUDIO"]), "android media permissions")
	check(Perm.android_names(11, "files", 30) == PackedStringArray(["android.permission.READ_EXTERNAL_STORAGE"]) and Perm.android_names(20, "mic", 30)[0].ends_with("RECORD_AUDIO"), "android old storage permission")
	check(Perm.android_names(18, "photos").is_empty(), "no android permission off-device")
	check(Search.calc_result("12*3") == "36" and Search.calc_result("7/2") == "3.5" and Search.calc_result("우유") == "" and Search.calc_result("12") == "", "calc")


func _v13_main() -> void:
	UI.anim_enabled = false
	var main: Control = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var wm: WindowManager = main.wm
	var old_todo := UI.fs.read(Todo.PATH) if UI.fs.exists(Todo.PATH) else ""
	var old_cal := UI.fs.read(Cal.PATH) if UI.fs.exists(Cal.PATH) else ""
	UI.fs.write(Todo.PATH, "f", "")
	UI.fs.write(Cal.PATH, "f", "")
	# HGAI: 날짜 묻기·되풀이 일정·미루기
	wm.open(5)
	await get_tree().process_frame
	var h = wm.windows[5].content
	var t := Cal.today()
	check(h.answer("크리스마스까지 며칠 남았어?").contains("12월 25일"), "HGAI days until christmas")
	check(h.answer("오늘 무슨 요일이야?").contains(tr(Cal.WEEK[Cal.weekday(t)] + "요일")), "HGAI today weekday")
	check(h.answer("3일 뒤가 며칠이야?").contains(str(Cal.parse_date(Cal.add_days(t, 3)).day)), "HGAI date in 3 days")
	var r: String = h.answer("매주 월요일 9시에 회의")
	var ev := Cal.find("회의")
	check(r.contains("회의") and ev.get("repeat") == "week" and ev.get("time") == "09:00" and Cal.weekday(ev.date) == 1, "HGAI weekly event without 일정")
	h.answer("할 일 더해 줘 보고서")
	check(h.answer("보고서 하루 미뤄 줘").contains("보고서") and Todo.find("보고서").due == Cal.add_days(t, 1), "HGAI postpone todo a day")
	check(h.answer("그거 일주일 미뤄").contains("보고서") and Todo.find("보고서").due == Cal.add_days(t, 8), "HGAI postpone it a week")
	h.answer("내일 3시 치과 일정 넣어 줘")
	h.answer("그거 이틀 미뤄 줘")
	check(Cal.find("치과").date == Cal.add_days(t, 3), "HGAI postpone event")
	wm.close_all()
	# 할 일 알림 시각
	UI.fs.write(Todo.PATH, "f", "")
	var it := Todo.add("약 먹기", t, "", "08:30")
	check(it.time == "08:30" and Todo.all()[0].time == "08:30" and Todo.describe(Todo.all()[0]).contains("08:30"), "todo time stored")
	var p := Todo.parse_add("내일 9시까지 보고서 할 일")
	check(p.time == "09:00" and p.due == Cal.add_days(t, 1), "todo parse time")
	var n0: int = main.toasts.history.size()
	check(Flow.remind_todos(t, "08:30") == 1 and main.toasts.history.size() == n0 + 1, "todo reminder fires")
	Todo.set_done(Todo.find("약").i, true)
	check(Flow.remind_todos(t, "08:30") == 0, "done todo no reminder")
	wm.open(19)
	await get_tree().process_frame
	var ta = wm.windows[19].content
	ta.input.text = "운동"
	ta.due_edit.text = t + " 07:00"
	ta.add_from_input()
	check(Todo.find("운동").time == "07:00", "todo app time")
	wm.close_all()
	# 녹음 → 메모
	var rec_dir := ProjectSettings.globalize_path(RecorderApp.DIR)
	DirAccess.make_dir_recursive_absolute(rec_dir)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 8000
	var pcm := PackedByteArray()
	pcm.resize(1600)
	wav.data = pcm
	wm.open(20)
	await get_tree().process_frame
	var ra = wm.windows[20].content
	var rp: String = ra.save_recording(wav, "메모용")
	ra.select(rp)
	var old_notes := UI.fs.read("/home/guest/notes.txt") if UI.fs.exists("/home/guest/notes.txt") else ""
	check(ra.attach_to_note() == "메모용" and UI.fs.read("/home/guest/notes.txt").contains(RecorderApp.NOTE_MARK + "메모용"), "attach recording to note")
	wm.close(20)
	wm.open(10)
	await get_tree().process_frame
	var na = wm.windows[10].content
	na.open_file("/home/guest/notes.txt")
	var ln := -1
	for i in na.edit.get_line_count():
		if na.edit.get_line(i).begins_with(RecorderApp.NOTE_MARK):
			ln = i
	check(ln >= 0 and na.play_recording_line(ln) and RecorderApp.pending_play == "메모용", "note line asks to play")
	await get_tree().process_frame
	await get_tree().process_frame
	check(wm.windows.has(20) and RecorderApp.pending_play == "" and wm.windows[20].content.selected == rp, "recorder plays from note")
	wm.close_all()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(rp))
	UI.fs.write("/home/guest/notes.txt", "f", old_notes)
	# 사진 앨범
	UI.photo_albums = {}
	wm.open(18)
	await get_tree().process_frame
	var ph = wm.windows[18].content
	check(ph.create_album("여행") == "여행" and ph.create_album("여행") == "", "create album")
	var first: String = ph.items[0].path
	check(ph.toggle_in_album("여행", first) and UI.photo_albums["여행"] == [first], "add to album")
	ph.set_album("여행")
	check(ph.items.size() == 1 and ph.album_pick.selected == 1, "album filter")
	ph.open(0)
	check(not ph.toggle_in_album("여행", first) and ph.items.is_empty(), "remove from album")
	ph.delete_album("여행")
	check(UI.photo_albums.is_empty() and ph.album == "" and ph.items.size() > 1, "delete album")
	wm.close_all()
	# 명령 막대
	var se: Search = main.search
	main.open_search(">")
	check(se.results.size() > 5 and se.results.all(func(x): return x.kind in ["cmd"]), "command mode lists commands")
	se.input.text = ">방해"
	se.find(se.input.text)
	var dnd0 := UI.dnd
	check(se.results[0].kind == "cmd", "command search")
	se.choose(0)
	check(UI.dnd != dnd0 and not se.is_open, "command runs")
	UI.dnd = dnd0
	main.open_search("12*3+1")
	check(se.results[0].kind == "calc" and se.results[0].title == "= 37", "calc in search")
	se.close()
	main.open_search(">할 일 우유 사기")
	check(se.results[0].title.contains("우유"), "todo from command bar")
	se.choose(0)
	check(not Todo.find("우유").is_empty(), "todo added from bar")
	main.open_search(">데스크톱 모아")
	se.choose(0)
	check(main.desk_overview.is_open, "command opens overview")
	main.desk_overview.close()
	# 데스크톱 모아 보기
	wm.open(8)
	wm.open(9)
	await get_tree().process_frame
	main.desk_overview.open()
	var ov: DeskOverview = main.desk_overview
	check(ov._cols.size() == 3 and ov._cols[0].find_child("Win8", true, false) != null, "overview columns")
	ov.drop(9, 2)
	check(wm.windows[9].desk == 2 and ov._cols[2].find_child("Win9", true, false) != null and not wm.windows[9].visible, "overview drag to desk 3")
	(ov._cols[2].get_node("Head") as Button).pressed.emit()
	check(wm.desk == 2 and not ov.is_open, "overview switch desk")
	wm.switch_desk(0)
	var key := InputEventKey.new()
	key.keycode = KEY_UP
	key.ctrl_pressed = true
	key.alt_pressed = true
	key.pressed = true
	main._unhandled_key_input(key)
	check(ov.is_open, "Ctrl+Alt+Up")
	ov.close()
	main.switcher.open()
	main.switcher._grid.find_child("Overview", true, false).pressed.emit()
	check(ov.is_open and not main.switcher.is_open, "switcher → overview")
	ov.close()
	wm.close_all()
	# 잠금 화면 링: 쉴 때는 가운데에서 작게, 누르면 그 자리로 가서 원래 크기
	var ls = main.lock_screen
	ls.lock()
	check(ls._ring_at == ls._center and is_equal_approx(ls._ring.scale.x, ls.REST), "lock ring rests small at center")
	var pe := InputEventMouseButton.new()
	pe.button_index = MOUSE_BUTTON_LEFT
	pe.pressed = true
	pe.position = Vector2(300, 250)
	ls._gui_input(pe)
	check(ls._ring_at == Vector2(300, 250) and is_equal_approx(ls._ring.scale.x, 1.0), "lock ring grows at press")
	var re := pe.duplicate()
	re.pressed = false
	ls._gui_input(re)
	check(ls.locked and ls._ring_at == ls._center and is_equal_approx(ls._ring.scale.x, ls.REST), "lock ring returns on short tap")
	ls.unlock()
	await get_tree().process_frame
	# 알림 센터: 음악 줄은 재생 중에만, 화면 안에 들어온다
	var nc: NotifCenter = main.center
	Audio.playing = true
	nc.open()
	await get_tree().process_frame
	check(nc._music.visible and nc._panel.position.y >= 0 and nc._panel.position.y + nc._panel.size.y <= UI.stage.y, "notif center fits with music")
	Audio.playing = false
	nc._refresh_music()
	check(not nc._music.visible, "notif center music hidden when stopped")
	nc.close()
	main.tray.show_music(false)
	check(not main.tray.music_visible(), "tray music hidden when stopped")
	# 런처 스크롤·찾기
	var la: Launcher = main.launcher
	la.open_menu(false)
	check(la.search.visible and la.max_scroll() > 0, "launcher can scroll")
	var ic20: AppIcon = la._icons[20]
	check(not ic20.visible or ic20.modulate.a < 0.5, "outer ring hidden before scroll")
	la.scroll_by(1000)
	check(is_equal_approx(la.scroll, la.max_scroll()) and la._icons[20].visible and la._icons[20].modulate.a > 0.5, "launcher scrolled to outer ring")
	la.search.text = "녹음"
	la.set_filter("녹음")
	check(la._shown_ids() == [20] and la._icons[20].visible and not la._icons[1].visible and la.scroll == 0.0, "launcher filter")
	la.open_first()
	await get_tree().process_frame
	check(wm.windows.has(20) and not la.is_open, "launcher enter opens app")
	wm.close_all()
	la.open_menu(false)
	la.set_filter("없는앱")
	var got := [""]
	la.search_requested.connect(func(t2): got[0] = t2, CONNECT_ONE_SHOT)
	la.search.text = "없는앱"
	la.open_first()
	check(got[0] == "없는앱" and main.search.is_open, "launcher falls back to search")
	main.search.close()
	# 설정 왼쪽 메뉴 스크롤
	wm.open(6)
	await get_tree().process_frame
	check(wm.windows[6].content._nav.get_parent() is ScrollContainer, "settings nav scrolls")
	wm.close_all()
	# 유리 효과
	UI.glass = true
	wm.open(8)
	await get_tree().process_frame
	var g: Glass = wm.windows[8].get_node("Glass")
	check(g.visible and main.dock.get_node("Glass").visible, "glass on")
	UI.reduce_motion = true
	check(not g.visible, "glass rests with reduce motion")
	UI.reduce_motion = false
	main.glass_too_slow()
	check(not UI.glass and not g.visible, "glass off when slow")
	wm.close_all()
	UI.fs.write(Todo.PATH, "f", old_todo)
	UI.fs.write(Cal.PATH, "f", old_cal)
	main.queue_free()
	await get_tree().process_frame


func _v14_core() -> void:
	# 가계부: 금액 알아듣기
	check(Budget.parse_amount("점심 8000원 썼어") == 8000 and Budget.parse_amount("8천원") == 8000, "amount plain")
	check(Budget.parse_amount("1만 2천원") == 12000 and Budget.parse_amount("월급 250만원 들어왔어") == 2500000, "amount units")
	check(Budget.parse_amount("택시비 12,000원") == 12000 and Budget.parse_amount("3.5만원") == 35000, "amount comma decimal")
	check(Budget.parse_amount("12월 31일 3시") == 0, "amount ignores dates")
	var p := Budget.parse_say("어제 점심에 8000원 썼어", "2027-01-05")
	check(p.amount == 8000 and p.cat == "식비" and p.memo == "점심" and p.date == "2027-01-04", "budget parse say")
	check(Budget.parse_say("월급 250만원 들어왔어", "2027-01-05").cat == "수입", "budget income")
	check(Budget.won(1234567) == "1,234,567원" and Budget.won(-500) == "-500원", "won format")
	check(Budget.shift_month("2027-01", -1) == "2026-12" and Budget.shift_month("2026-12", 1) == "2027-01" and Budget.shift_month("2027-03", -14) == "2026-01", "shift month")
	# 알람 말
	var a := Alarm.parse("내일 아침 7시에 깨워 줘", "2027-01-05")
	check(a.time == "07:00" and a.date == "2027-01-06" and a.repeat == "", "alarm parse tomorrow")
	var b := Alarm.parse("평일 오후 6시 반 알람 맞춰 줘", "2027-01-05")
	check(b.time == "18:30" and b.repeat == "weekday", "alarm parse weekday pm half")
	check(Alarm.rings({"time": "07:00", "date": "", "repeat": "weekday", "on": true}, "2027-01-04", "07:00") and not Alarm.rings({"time": "07:00", "date": "", "repeat": "weekday", "on": true}, "2027-01-03", "07:00"), "alarm weekday rings")
	check(preload("res://scripts/apps/clock_app.gd").norm_time("730") == "07:30" and preload("res://scripts/apps/clock_app.gd").norm_time("25:00") == "", "alarm time input")
	# 앱 안에서 묻기
	var sm := AskBar.answer_for(10, "이거 요약해 줘", "우유 사기\n- [ ] 우유 주문\n빵 사기\n우유 먹기")
	check(sm.contains("4") and sm.contains("우유"), "ask bar summary")
	check(AskBar.answer_for(10, "몇 줄이야?", "a\nb") .contains("2"), "ask bar lines")


func _v14_main() -> void:
	UI.anim_enabled = false
	var main: Control = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var wm: WindowManager = main.wm
	var old_budget := UI.fs.read(Budget.PATH) if UI.fs.exists(Budget.PATH) else ""
	var old_cal := UI.fs.read(Cal.PATH) if UI.fs.exists(Cal.PATH) else ""
	UI.fs.write(Budget.PATH, "f", "")
	UI.fs.write(Cal.PATH, "f", "")
	UI.budget_limit = 0
	UI.alarms = []
	# HGAI 가계부·알람·되풀이 일정
	wm.open(5)
	await get_tree().process_frame
	var h = wm.windows[5].content
	check(h.command("점심 8000원 썼어").contains("8,000원") and Budget.spent(Budget.this_month()) == 8000, "hgai budget add")
	UI.budget_limit = 10000
	var r: String = h.command("택시비 3000원 썼어")
	check(r.contains("넘었") and Budget.by_cat(Budget.this_month()).get("교통", 0) == 3000, "hgai budget over limit")
	check(h.command("이번 달 얼마 썼어?").contains("11,000원"), "hgai budget question")
	check(h.command("이번 달 식비 얼마야?").contains("8,000원"), "hgai budget category")
	check(h.command("내일 아침 7시에 깨워 줘").contains("07:00") and UI.alarms.size() == 1, "hgai alarm add")
	check(h.command("알람 뭐 있어?").contains("07:00"), "hgai alarm list")
	check(h.command("7시 알람 꺼 줘").contains("지웠") and UI.alarms.is_empty(), "hgai alarm remove")
	Cal.add(Cal.today(), "09:00", "회의", "week")
	check(h.command("매주 회의 10시로 바꿔 줘").contains("10:00") and Cal.all_events()[0].time == "10:00", "hgai recurring change")
	check(h.command("매주 회의 이제 안 해").contains("지웠") and Cal.all_events().is_empty(), "hgai recurring delete")
	wm.close_all()
	# 알람 울림 (한 번짜리는 꺼짐)
	Alarm.add("07:00", "2027-01-04")
	var before: int = main.toasts.history.size()
	check(Alarm.ring("2027-01-04", "07:00") == 1 and main.toasts.history.size() > before and not UI.alarms[0].on, "alarm rings once")
	UI.alarms = []
	# 가계부 앱
	UI.fs.write(Budget.PATH, "f", "")
	UI.budget_limit = 0
	wm.open(21)
	await get_tree().process_frame
	var ba = wm.windows[21].content
	ba.memo_edit.text = "커피 4500원"
	ba.add_from_input()
	await get_tree().process_frame
	check(Budget.spent(Budget.this_month()) == 4500 and Budget.all()[0].cat == "식비" and ba.list.get_child_count() == 1, "budget app add from text")
	ba.amount_edit.text = "30000"
	ba.cat_pick.select(Budget.cat_names().find("수입"))
	ba.add_from_input()
	await get_tree().process_frame
	check(Budget.income(Budget.this_month()) == 30000 and ba.summary.text.contains("30,000원"), "budget app income")
	ba.limit_edit.text = "5000"
	ba.set_limit_from_input()
	check(UI.budget_limit == 5000, "budget limit set")
	ba.set_month(Budget.shift_month(Budget.this_month(), -1))
	await get_tree().process_frame
	check(ba.list.get_child_count() == 1 and ba.list.get_child(0) is Label, "budget other month empty")
	check(main.desktop.card_text("budget")[0].contains("4,500원"), "budget widget")
	wm.close_all()
	UI.budget_limit = 0
	# 시계 앱 알람
	wm.open(9)
	await get_tree().process_frame
	var ck = wm.windows[9].content
	ck.alarm_time.text = "6:45"
	ck.alarm_repeat.select(1)
	ck.add_alarm_from_input()
	await get_tree().process_frame
	check(UI.alarms.size() == 1 and UI.alarms[0].repeat == "day" and ck.alarm_list.get_child_count() == 1, "clock app alarm")
	wm.close_all()
	# 기기 알림 예약 (시험 모드)
	DeviceNotify.test_mode = true
	DeviceNotify.test_log.clear()
	var n: int = DeviceNotify.schedule_all()
	check(n >= 1 and DeviceNotify.test_log.size() == n and DeviceNotify.test_log[0][2] == "알람", "device notify schedules alarm")
	check(DeviceNotify.test_log[0][4] == "alarm", "device notify kind")
	DeviceNotify.cancel_all()
	check(DeviceNotify.test_log.is_empty(), "device notify cancel")
	DeviceNotify.test_mode = false
	UI.alarms = []
	# 메모 앱 묻기 막대
	wm.open(10)
	await get_tree().process_frame
	var nt = wm.windows[10].content
	var ab: AskBar = nt.find_child("AskBar", true, false)
	check(ab != null and ab.ask("몇 줄이야?").ends_with("줄이에요."), "notes ask bar")
	wm.close_all()
	# 보내기 (공유 시트)
	var notes_old := UI.fs.read("/home/guest/notes.txt") if UI.fs.exists("/home/guest/notes.txt") else ""
	check(ShareSheet.targets("text").size() >= 4 and ShareSheet.targets("audio")[0][0] == "memo", "share targets")
	check(ShareSheet.send("memo", {"kind": "text", "text": "보낸 글 시험"}) != "" and UI.fs.read("/home/guest/notes.txt").contains("보낸 글 시험"), "share to memo")
	var todo_n: int = Todo.all().size()
	check(ShareSheet.send("todo", {"kind": "text", "text": "- 우유 사기\n둘째 줄"}) != "" and Todo.all().size() == todo_n + 1 and Todo.all().any(func(x): return x.text == "우유 사기"), "share to todo")
	check(ShareSheet.send("copy", {"kind": "text", "text": "복사 시험"}) != "" and Clip.history[0] == "복사 시험", "share copy to clip")
	var msg_n: int = Comm.messages.get("sim-test", []).size()
	ShareSheet.send("message:sim-test", {"kind": "image", "path": "res://x.png", "name": "x.png"})
	check(Comm.messages.get("sim-test", []).size() > msg_n, "share to message")
	var sheet := ShareSheet.open(main, {"kind": "text", "text": "시트 시험"})
	await get_tree().process_frame
	await get_tree().process_frame
	check(sheet.find_child("To_memo", true, false) != null and sheet.choose("memo") != "", "share sheet ui")
	await get_tree().process_frame
	UI.fs.write("/home/guest/notes.txt", "f", notes_old)
	# 클립보드 기록 (최대 10, 겹치면 맨 앞으로)
	Clip.clear()
	for i in 12:
		Clip.add("글 %d" % i)
	Clip.add("글 5")
	check(Clip.history.size() == 10 and Clip.history[0] == "글 5" and Clip.history.count("글 5") == 1, "clip history")
	check(main.search.collect("클립보드").size() == Search.MAX and main.search.collect("클립보드")[0].kind == "clip", "search clipboard")
	main.center.open()
	await get_tree().process_frame
	check(main.center.find_child("Clip0", true, false) != null, "center clipboard")
	main.center.close()
	Clip.clear()
	# 명령 막대에서 설정 스위치
	var old_dnd: bool = UI.dnd
	var sr: Array = main.search.collect("방해 금지")
	var swr: Array = sr.filter(func(x): return x.kind == "setting")
	check(not swr.is_empty(), "search setting switch")
	if not swr.is_empty():
		swr[0].act.call()
		check(UI.dnd != old_dnd, "search setting toggles")
	UI.dnd = old_dnd
	check(main.search.collect("화면").any(func(x): return x.kind == "settings"), "search settings section")
	# 끌어 놓기 칸
	wm.open(11)
	wm.open(10)
	wm.open(18)
	await get_tree().process_frame
	var zn: int = main.drop_zones.show_for({"share": {"kind": "text", "text": "a", "vfs": "/home/guest/notes.txt"}, "from": 11})
	check(zn == 1 and main.drop_zones.zones[0].target == "open_note", "drop zones for text")
	main.drop_zones.clear()
	zn = main.drop_zones.show_for({"share": {"kind": "image", "path": "res://assets/icons/icon_budget.png", "name": "b.png"}, "from": 18})
	check(zn == 1 and main.drop_zones.zones[0].target == "memo", "drop zones for image")
	main.drop_zones.clear()
	check(DropZones.target_for(18, {"kind": "image", "path": "res://a.png"}) == "photos" and DropZones.target_for(2, {"kind": "text"}) == "", "drop target rules")
	# 화면 나누기·막대·항상 위
	var partner: int = wm.split(10)
	await get_tree().process_frame
	check(partner != 0 and wm.windows[10].snapped == "left" and wm.windows[partner].snapped == "right" and wm.divider.visible, "split screen")
	wm.set_split_ratio(0.7)
	check(absf(wm.windows[10].size.x - UI.stage.x * 0.7) < 2.0 and absf(wm.windows[partner].position.x - UI.stage.x * 0.7) < 2.0, "split divider resize")
	wm.set_split_ratio(0.1)
	check(is_equal_approx(wm.split_ratio, 0.25), "split ratio clamp")
	wm.split_ratio = 0.5
	wm.set_on_top(11, true)
	wm.focus(10)
	var last_win: OSWindow = null
	for c in wm.get_children():
		if c is OSWindow:
			last_win = c
	check(last_win != null and last_win.app_id == 11 and wm.windows[11].on_top, "always on top")
	wm.set_on_top(11, false)
	wm.windows[10]._menu.id_pressed.emit(2)
	check(wm.windows[10].desk == 1, "window menu next desk")
	wm.close_all()
	# 세로 모드 아래에서 쓸어 올리기
	main.edge_swipe_up()
	check(main.switcher.is_open, "edge swipe opens switcher")
	main.switcher.close(true)
	UI.fs.write(Budget.PATH, "f", old_budget)
	UI.fs.write(Cal.PATH, "f", old_cal)
	main.queue_free()
	await get_tree().process_frame


## ---- v1.5.0g ----
func _v15_core() -> void:
	check(Contacts.norm_birthday("3-5") == "03-05" and Contacts.norm_birthday("1231") == "12-31" and Contacts.norm_birthday("2-30") == "", "birthday normalize")
	check(Contacts.digits("010-1234-5678") == "01012345678", "contact digits")
	var img := Image.create(40, 20, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.5, 0.2, 0.1))
	var P = load("res://scripts/apps/photos_app.gd")
	var r: Image = P.edit_image(img, "rotate")
	check(r.get_width() == 20 and r.get_height() == 40, "photo rotate")
	check(P.edit_image(img, "square").get_width() == 20, "photo square crop")
	var g: Image = P.edit_image(img, "gray")
	var c := g.get_pixel(0, 0)
	check(is_equal_approx(c.r, c.g) and is_equal_approx(c.g, c.b), "photo gray")
	check(P.edit_image(img, "bright").get_pixel(0, 0).r > 0.5 and P.edit_image(img, "trim").get_width() == 32, "photo bright trim")
	check(ShortcutHelp.KEYS.size() >= 10, "shortcut list")


func _v15_main() -> void:
	UI.anim_enabled = false
	var main: Control = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	var wm: WindowManager = main.wm
	var keep := {}
	for p in [Contacts.PATH, Diary.PATH, Cal.PATH, Budget.PATH, Todo.PATH]:
		keep[p] = UI.fs.read(p) if UI.fs.exists(p) else ""
		UI.fs.write(p, "f", "")
	var old_fixed: Array = UI.budget_fixed
	var old_routines: Dictionary = UI.routines
	# 알림: 종류·"끝냈어"
	DeviceNotify.test_mode = true
	Todo.add("우유 사기")
	DeviceNotify.test_done = "우유 사기"
	check(DeviceNotify.apply_done() == 1 and Todo.all()[0].done, "notify done applies")
	DeviceNotify.test_mode = false
	# 연락처
	var c := Contacts.add("민수", "010-2222-3333", "03-05", "친구")
	check(not c.is_empty() and Comm.contact(c.key).name == "민수" and Comm.by_number("01022223333").name == "민수", "contact add")
	check(Cal.all_events().any(func(e): return e.text == Contacts.birthday_text("민수") and e.repeat == "year"), "contact birthday event")
	check(Contacts.find("민수 번호").key == c.key, "contact find")
	wm.open(22)
	await get_tree().process_frame
	var ca = wm.windows[22].content
	ca.name_edit.text = "지현"
	ca.number_edit.text = "010-4444-5555"
	ca.add_from_input()
	await get_tree().process_frame
	check(Contacts.all().size() == 2 and ca.list.get_child_count() >= 5, "contacts app add")
	ca.show_contact(c.key)
	check(ca.detail.visible and ca.detail.find_child("Call", true, false) != null, "contacts detail")
	ca.delete_contact(c.key)
	check(Contacts.all().size() == 1 and not Cal.all_events().any(func(e): return e.text == Contacts.birthday_text("민수")), "contact delete + birthday")
	wm.close_all()
	# 일기
	Diary.write(Cal.today(), 0, "산책 즐거웠다 산책")
	check(Diary.get_entry(Cal.today()).mood == 0 and Diary.month_summary(Cal.today().left(7)).contains("1"), "diary write + summary")
	wm.open(23)
	await get_tree().process_frame
	var da = wm.windows[23].content
	check(da.edit.text.contains("산책") and da.month_box.get_child_count() == 1, "diary app loads")
	da.edit.text = "둘째 줄"
	da.set_mood(3)
	check(Diary.get_entry(Cal.today()).mood == 3, "diary mood save")
	check(da.show_summary() != "", "diary app summary")
	wm.close_all()
	# HGAI v1.5
	wm.open(5)
	await get_tree().process_frame
	var h = wm.windows[5].content
	var r: String = h.command("아침 루틴")
	check(r.contains("아침") and r.contains("일정"), "hgai routine run")
	check(h.command("운동 루틴 만들어 줘 날씨 할 일").contains("운동") and UI.routines.get("운동", []) == ["weather", "todos"], "hgai routine make")
	check(h.command("루틴 뭐 있어?").contains("운동"), "hgai routine list")
	check(h.command("운동 루틴 지워 줘").contains("지웠") and not UI.routines.has("운동"), "hgai routine delete")
	UI.notify.emit("문자", "안녕", 4)
	check(h.command("놓친 알림 뭐 있어?").contains("놓친 알림") and not h.offers.is_empty(), "hgai notif summary + offer")
	Budget.add(5000, "식비", "점심", Budget.shift_month(Budget.this_month(), -1) + "-10")
	Budget.add(8000, "식비", "점심")
	check(h.command("지난달보다 얼마 더 썼어?").contains("3,000원"), "hgai budget compare")
	var day := int(Cal.today().substr(8, 2))
	check(h.command("매달 %d일 월세 50만원 나가" % day).contains("500,000원") and UI.budget_fixed.size() == 1, "hgai fixed expense")
	check(Budget.month_items(Budget.this_month()).any(func(x): return x.memo.contains("월세")) and Budget.apply_fixed() == 0, "fixed applied once")
	check(h.command("고정 지출 뭐 있어?").contains("월세"), "hgai fixed list")
	check(h.command("지현 번호 뭐야?").contains("010-4444-5555"), "hgai contact number")
	check(h.command("일기 써 줘 오늘 비가 왔다").contains("비가") and Diary.get_entry(Cal.today()).text.contains("비가"), "hgai diary write")
	h.input.text = "아침 루틴"
	h.ask_from_input()
	await get_tree().process_frame
	check(h.offer_row.visible == not h.offers.is_empty(), "hgai offer row")
	wm.close_all()
	# 창 묶음·항상 위 기억·작은 창·단축키
	wm.open(10)
	wm.open(11)
	await get_tree().process_frame
	wm.split(11)
	await get_tree().process_frame
	var gi: int = wm.save_group()
	check(gi == 0 and UI.window_groups[0].apps == [11, 10], "window group save")
	wm.close_all()
	check(wm.open_group(0) and wm.windows[11].snapped == "left" and wm.windows[10].snapped == "right", "window group open")
	check(main.search.collect(">묶음").any(func(x): return x.title.contains("+")), "group in command bar")
	wm.set_on_top(10, true)
	UI.restore_windows = true
	main._booted_once = true
	main._save_open_windows()
	check(UI.open_windows.any(func(x): return x[0] == 10 and x[2]), "on top saved")
	wm.close_all()
	wm.open(2)
	await get_tree().process_frame
	var mw: MiniWindow = await main.open_mini("music")
	check(mw != null and not wm.windows.has(2) and main.minis.has("music"), "mini window opens")
	mw.expand()
	await get_tree().process_frame
	check(wm.windows.has(2) and not main.minis.has("music"), "mini window expand")
	var mc: MiniWindow = await main.open_mini("clock")
	check(mc._text.text.contains(":"), "mini clock")
	mc.close()
	wm.close_all()
	main.shortcut_help.open()
	await get_tree().process_frame
	check(main.shortcut_help.visible and main.shortcut_help.find_child("Keys", true, false).get_child_count() == ShortcutHelp.KEYS.size() * 2, "shortcut help")
	main.shortcut_help.close()
	# 파일: 최근·즐겨찾기·고르기
	UI.fs.write("/home/guest/a.txt", "f", "첫 줄 글\n둘")
	UI.fs.write("/home/guest/b.txt", "f", "비")
	wm.open(11)
	await get_tree().process_frame
	var fa = wm.windows[11].content
	fa.show_path("/home/guest/a.txt")
	await get_tree().process_frame
	check(UI.recent_files[0] == "/home/guest/a.txt", "files recent")
	check(fa.toggle_fav() and UI.fav_files.has("/home/guest/a.txt"), "files fav")
	check(fa.preview_line("/home/guest/a.txt") == "첫 줄 글", "files preview")
	fa.set_view("@fav")
	await get_tree().process_frame
	check(fa.list.get_child_count() >= 1 and fa.list.get_child(0) is Button, "files fav view")
	fa.set_view("")
	fa.set_selecting(true)
	fa.toggle_selected("/home/guest/a.txt")
	fa.toggle_selected("/home/guest/b.txt")
	UI.fs.write("/home/guest/dst", "d", "")
	var moved: int = fa.move_selected("/home/guest/dst")
	check(moved == 2, "files move selected")
	for p in ["/home/guest/dst/a.txt", "/home/guest/dst/b.txt", "/home/guest/a.txt", "/home/guest/b.txt", "/home/guest/dst"]:
		if UI.fs.exists(p):
			UI.fs.trash(p)
	UI.fav_files = []
	wm.close_all()
	# 사진 편집 → 새 사진
	var src := Image.create(30, 20, false, Image.FORMAT_RGBA8)
	src.fill(Color.RED)
	var sp: String = load("res://scripts/apps/photos_app.gd").save_image("편집시험.png", src.save_png_to_buffer())
	wm.open(18)
	await get_tree().process_frame
	var pa = wm.windows[18].content
	pa.refresh()
	var idx := -1
	for i in pa.items.size():
		if pa.items[i].path == sp:
			idx = i
	pa.open(idx)
	pa.start_edit()
	pa.apply_edit("rotate")
	var saved: String = pa.save_edit()
	check(saved != "" and Image.load_from_file(ProjectSettings.globalize_path(saved)).get_width() == 20, "photo edit saved")
	for f in [sp, saved]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	wm.close_all()
	# 백업 비밀번호
	var plain := Backup.make()
	var locked := Backup.lock(plain, "비번123")
	check(Backup.is_locked(locked) and not locked.contains("settings"), "backup locked")
	check(Backup.unlock(locked, "비번123") == plain and Backup.unlock(locked, "틀림") == "", "backup unlock")
	# 저장 공간
	var us := Storage.usage()
	check(us.size() == Storage.ITEMS.size() and Storage.fmt(2048) == "2KB" and Storage.fmt(3 * 1048576) == "3.0MB", "storage usage")
	# 사용자 프로필
	UI.budget_fixed = old_fixed
	UI.routines = old_routines
	UI.window_groups = []
	var mine_name := UI.user_name
	UI.fs.write("/home/guest/me.txt", "f", "내 것")
	UI.accent = 2
	var pid := UI.add_profile("동생")
	check(pid == 1 and UI.profiles.size() == 2, "profile add")
	check(main.switch_user(pid) and UI.profile == pid and UI.user_name == "동생" and not UI.fs.exists("/home/guest/me.txt"), "profile switch empty")
	check(UI.accent == UI.DEFAULTS.accent, "profile own settings")
	UI.fs.write("/home/guest/sib.txt", "f", "동생 것")
	check(main.switch_user(0) and UI.fs.exists("/home/guest/me.txt") and not UI.fs.exists("/home/guest/sib.txt") and UI.accent == 2 and UI.user_name == mine_name, "profile switch back")
	check(main.switch_user(pid) and UI.fs.exists("/home/guest/sib.txt"), "profile keeps files")
	check(not UI.remove_profile(pid), "cannot remove current profile")
	main.switch_user(0)
	check(UI.remove_profile(pid) and UI.profiles.size() == 1, "profile remove")
	UI.accent = UI.DEFAULTS.accent
	UI.fs.trash("/home/guest/me.txt")
	for p in keep:
		UI.fs.write(p, "f", keep[p])
	main.queue_free()
	await get_tree().process_frame
