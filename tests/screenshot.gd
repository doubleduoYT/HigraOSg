extends Node
## 화면 찍기 (화면 있는 실행에서만):
## godot --path . res://tests/screenshot.tscn -- out.png --no-save --skip-boot [launcher|widgets|charge|apps|ai|boot|welcome|swipe|lock] [en]

func _shot(out: String, quit := true) -> void:
	get_viewport().get_texture().get_image().save_png(out)
	if quit:
		get_tree().quit()


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://shot.png"
	if "portrait" in args:
		UI.portrait = true
	var main: Control = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	for code in ["en", "ja", "zh"]:
		if code in args:
			UI.language = code
	await get_tree().create_timer(0.3).timeout
	if "boot" in args:
		# 부팅 순서대로 여러 장: out_1.png …
		main.boot.start()
		var last := 0.0
		var i := 0
		for at in [0.6, 3.6, 5.0, 7.5, 8.75, 8.9, 9.1, 10.0]:
			await get_tree().create_timer(at - last).timeout
			last = at
			i += 1
			_shot(out.replace(".png", "_%d.png" % i), false)
		get_tree().quit()
		return
	if "welcome" in args:
		main.boot.start()
		main.boot.skip_boot()
		await get_tree().create_timer(1.0).timeout
		_shot(out)
		return
	if "swipe" in args:
		# 환영 화면을 반쯤 민 모습
		main.boot.start()
		main.boot.skip_boot()
		await get_tree().create_timer(1.0).timeout
		var down := InputEventMouseButton.new()
		down.button_index = MOUSE_BUTTON_LEFT
		down.pressed = true
		down.position = Vector2(200, 300)
		main.boot._gui_input(down)
		var mv := InputEventMouseMotion.new()
		mv.position = Vector2(330, 300)
		main.boot._gui_input(mv)
		await get_tree().create_timer(0.1).timeout
		_shot(out)
		return
	if "intro" in args:
		# 홈 시작 애니메이션 중간 (독 아이콘이 차례로 올라오는 중)
		await get_tree().create_timer(1.2).timeout
		main.set_intro(0.62)
		await get_tree().create_timer(0.1).timeout
		_shot(out)
		return
	if "morph" in args:
		# 독의 전화 아이콘이 창이 되는 과정을 여러 장으로 (out_0.png …)
		await get_tree().create_timer(1.0).timeout
		main.wm.open(3)
		for i in 5:
			await get_tree().create_timer(0.05).timeout
			get_viewport().get_texture().get_image().save_png(out.replace(".png", "_%d.png" % i))
		get_tree().quit()
		return
	if "setup" in args or "setuplock" in args:
		UI.setup_done = false
		main.boot.start()
		main.boot.skip_boot()
		await get_tree().create_timer(0.6).timeout
		var w: SetupWizard = main.boot.wizard
		if "setuplock" in args:
			w._go(3)
			await get_tree().process_frame
			w.find_child("Lock_1", true, false).pressed.emit()
			w.set_pin("2468")
		else:
			w._go(1)
		await get_tree().create_timer(0.6).timeout
		_shot(out)
		return
	if "pinlock" in args or "patternlock" in args:
		UI.set_lock("pin" if "pinlock" in args else "pattern", "1235")
		main.lock_screen.lock()
		main.lock_screen.unlock()
		await get_tree().create_timer(0.3).timeout
		if "pinlock" in args:
			main.lock_screen._pin.press("1")
			main.lock_screen._pin.press("2")
		else:
			var pp: PatternPad = main.lock_screen._pattern
			for i in [0, 1, 2, 4, 6]:
				pp.touch(pp.dot_pos(i))
		await get_tree().create_timer(0.4).timeout
		_shot(out)
		return
	if "settingslock" in args:
		await get_tree().create_timer(1.0).timeout
		main.wm.open(6)
		await get_tree().create_timer(1.6).timeout
		main.wm.windows[6].content.show_section("lock")
		await get_tree().create_timer(0.3).timeout
		_shot(out)
		return
	if "v10" in args:
		# 달력·사용 시간·작업 관리자, 바탕화면 바로 가기·위젯
		UI.shortcuts = [{"kind": "app", "target": 15}, {"kind": "file", "target": "/home/guest/readme.txt"}]
		UI.extra_widgets = ["calendar", "usage"]
		Cal.add(Cal.today(), "18:30", "저녁 약속")
		Cal.add(Cal.add_days(Cal.today(), 2), "", "치과")
		Usage.tick(5, 1500)
		Usage.tick(2, 900)
		await get_tree().create_timer(1.0).timeout
		for id in [16, 17, 15]:
			main.wm.open(id)
			await get_tree().create_timer(1.6).timeout
		if not UI.portrait:
			for x in [[16, Rect2(380, 30, 330, 330)], [17, Rect2(600, 150, 340, 300)], [15, Rect2(330, 60, 380, 420)]]:
				main.wm.windows[x[0]].position = x[1].position
				main.wm.windows[x[0]].size = x[1].size
		await get_tree().create_timer(1.2).timeout
		_shot(out)
		return
	if "v11" in args:
		# 달력 주 보기·되풀이, 메모 할 일, 파일 휴지통, 사진
		Cal.add(Cal.today(), "07:00", "운동", "week")
		Cal.add(Cal.add_days(Cal.today(), 1), "15:00", "치과")
		UI.fs.write("/home/guest/notes.txt", "f", "□ 우유 사기\n▣ 숙제\n□ 달력 정리")
		UI.fs.write("/home/guest/old.txt", "f", "old")
		UI.fs.trash("/home/guest/old.txt")
		await get_tree().create_timer(1.0).timeout
		for id in [18, 11, 10, 15]:
			main.wm.open(id)
			await get_tree().create_timer(1.6).timeout
		main.wm.windows[15].content.toggle_view()
		main.wm.windows[11].content.show_path(VFS.TRASH)
		if not UI.portrait:
			main.wm.snap(18, "left")
			main.wm.snap(15, "right")
		await get_tree().create_timer(1.0).timeout
		_shot(out)
		return
	if "launcher13" in args:
		await get_tree().create_timer(1.0).timeout
		main.launcher.open_menu(false)
		await get_tree().create_timer(1.0).timeout
		if "scrolled" in args:
			main.launcher.scroll_by(1000)
		if "find" in args:
			main.launcher.search.text = "메"
			main.launcher.set_filter("메")
		await get_tree().create_timer(0.6).timeout
		_shot(out)
		return
	if "cmdbar" in args:
		await get_tree().create_timer(1.0).timeout
		main.open_search(">")
		await get_tree().create_timer(0.6).timeout
		_shot(out)
		return
	if "overview" in args:
		await get_tree().create_timer(1.0).timeout
		for id in [8, 9, 10, 11]:
			main.wm.open(id)
			await get_tree().create_timer(1.2).timeout
		main.wm.move_to_desk(10, 1)
		main.wm.move_to_desk(11, 2)
		main.desk_overview.open()
		await get_tree().create_timer(0.8).timeout
		_shot(out)
		return
	if "glass" in args:
		UI.glass = true
		await get_tree().create_timer(1.0).timeout
		main.wm.open(9)
		await get_tree().create_timer(1.6).timeout
		_shot(out)
		return
	if "albums" in args:
		UI.photo_albums = {"여행": [], "가족": []}
		await get_tree().create_timer(1.0).timeout
		main.wm.open(18)
		await get_tree().create_timer(1.6).timeout
		main.wm.windows[18].content.set_album("여행")
		await get_tree().create_timer(0.5).timeout
		_shot(out)
		return
	if "v12" in args:
		# 할 일·녹음기·큰 위젯·고대비
		Todo.add("보고서 쓰기", Cal.add_days(Cal.today(), 1))
		Todo.add("운동", Cal.today(), "week")
		Todo.add("우유 사기")
		Cal.add(Cal.today(), "15:00", "치과")
		UI.extra_widgets = ["todo", "calendar"]
		UI.widget_size = 1
		if "contrast" in args:
			UI.theme = UI.CONTRAST_THEME
		await get_tree().create_timer(1.0).timeout
		for id in [19, 20]:
			main.wm.open(id)
			await get_tree().create_timer(1.6).timeout
		if not UI.portrait:
			main.wm.snap(19, "tr")
			main.wm.snap(20, "br")
		await get_tree().create_timer(1.0).timeout
		_shot(out)
		return
	if "lockring" in args:
		await get_tree().create_timer(1.0).timeout
		main.lock_screen.lock()
		await get_tree().create_timer(1.5).timeout
		_shot(out.replace(".png", "_rest.png"))
		var pe := InputEventMouseButton.new()
		pe.button_index = MOUSE_BUTTON_LEFT
		pe.pressed = true
		pe.position = Vector2(250, 300)
		main.lock_screen._gui_input(pe)
		await get_tree().create_timer(0.5).timeout
		_shot(out)
		return
	if "lockstyle" in args:
		Cal.add(Cal.today(), "15:00", "치과")
		Todo.add("보고서 쓰기", Cal.today())
		UI.lock_clock = 2
		await get_tree().create_timer(1.0).timeout
		main.lock_screen.lock()
		await get_tree().create_timer(1.5).timeout
		_shot(out)
		return
	if "desks" in args:
		await get_tree().create_timer(1.0).timeout
		for id in [8, 9, 10]:
			main.wm.open(id)
			await get_tree().create_timer(1.2).timeout
		main.wm.move_to_desk(10, 1)
		main.switcher.open()
		await get_tree().create_timer(1.0).timeout
		_shot(out)
		return
	if "settings_apps" in args:
		await get_tree().create_timer(1.0).timeout
		main.wm.open(6)
		await get_tree().create_timer(1.6).timeout
		main.wm.windows[6].content.show_section("apps")
		await get_tree().create_timer(0.8).timeout
		_shot(out)
		return
	if "desk" in args:
		UI.shortcuts = [{"kind": "app", "target": 15}, {"kind": "app", "target": 16}, {"kind": "file", "target": "/home/guest/readme.txt"}]
		UI.extra_widgets = ["calendar", "usage"]
		Cal.add(Cal.add_days(Cal.today(), 2), "", "치과")
		Usage.tick(5, 1500)
		await get_tree().create_timer(2.5).timeout
		_shot(out)
		return
	if "search" in args:
		await get_tree().create_timer(1.0).timeout
		main.open_search("메")
		await get_tree().create_timer(0.6).timeout
		_shot(out)
		return
	if "music2" in args:
		# 좁은 음악·그림판 창 (세로 모드에서는 화면 그대로)
		await get_tree().create_timer(1.0).timeout
		main.wm.open(2)
		await get_tree().create_timer(1.6).timeout
		main.wm.open(13)
		await get_tree().create_timer(1.6).timeout
		if not UI.portrait:
			main.wm.windows[2].float_rect = Rect2(20, 20, 360, 300)
			main.wm.windows[2].position = Vector2(20, 20)
			main.wm.windows[2].size = Vector2(360, 300)
			main.wm.windows[13].position = Vector2(400, 20)
			main.wm.windows[13].size = Vector2(360, 330)
		await get_tree().create_timer(0.4).timeout
		_shot(out)
		return
	if "light" in args:
		UI.theme = UI.LIGHT_THEME
		await get_tree().create_timer(1.0).timeout
		main.wm.open(8)
		await get_tree().create_timer(1.6).timeout
		main.wm.open(6)
		await get_tree().create_timer(1.6).timeout
		main.wm.windows[6].content.show_section("display")
		await get_tree().create_timer(0.3).timeout
		_shot(out)
		return
	if "grouped" in args:
		await get_tree().create_timer(1.0).timeout
		UI.dnd = true
		for i in 3:
			UI.notify.emit("메시지", "새 메시지가 왔어요", 4)
		UI.notify.emit("타이머", "시간이 다 됐어요", 9)
		main.center.open()
		await get_tree().create_timer(0.6).timeout
		_shot(out)
		return
	if "lockask" in args:
		main.lock_screen.lock()
		await get_tree().create_timer(0.4).timeout
		main.lock_screen.toggle_ask()
		main.lock_screen.ask("2+3*4")
		await get_tree().create_timer(0.4).timeout
		_shot(out)
		return
	if "picker" in args:
		UI.first_run = true
		main.boot.start()
		main.boot.skip_boot()
		await get_tree().create_timer(0.8).timeout
		_shot(out)
		return
	if "portrait" in args:
		await get_tree().create_timer(1.0).timeout
		main.wm.open(5)
		await get_tree().create_timer(1.6).timeout
		_shot(out)
		return
	if "paintgame" in args:
		await get_tree().create_timer(1.0).timeout
		main.wm.open(13)
		await get_tree().create_timer(1.5).timeout
		var paint = main.wm.windows[13].content
		for k in 3:
			paint.color = Color(paint.COLORS[2 + k * 2])
			paint.begin_stroke(Vector2(40 + k * 30, 60))
			for i in 40:
				paint.add_point(Vector2(40 + k * 30 + i * 8, 60 + 40 * sin(i / 5.0 + k)))
		main.wm.open(14)
		await get_tree().create_timer(1.5).timeout
		var game = main.wm.windows[14].content
		game.start()
		for i in 120:
			game.step(0.03)
		game.queue_redraw()
		main.launcher.open_menu(false)
		await get_tree().create_timer(0.8).timeout
		_shot(out)
		return
	if "splash" in args:
		await get_tree().create_timer(1.0).timeout
		main.wm.open(8)
		await get_tree().create_timer(0.45).timeout
		_shot(out)
		return
	if "center" in args:
		await get_tree().create_timer(1.0).timeout
		UI.notify.emit("메시지", "새 메시지가 왔어요", 4)
		main.wm.open(2)
		Audio.play()
		await get_tree().create_timer(0.8).timeout
		main.center.open()
		await get_tree().create_timer(0.6).timeout
		_shot(out)
		return
	if "v15" in args:
		await get_tree().create_timer(1.0).timeout
		Contacts.add("민수", "010-2222-3333", "03-05", "친구")
		Diary.write(Cal.today(), 1, "산책을 했다. 날씨가 좋았다.")
		for id in [22, 23]:
			main.wm.open(id)
			await get_tree().create_timer(1.5).timeout
		main.wm.split(23)
		await get_tree().create_timer(0.8).timeout
		await main.open_mini("clock")
		main.wm.open(5)
		await get_tree().create_timer(1.5).timeout
		var h = main.wm.windows[5].content
		h.input.text = "아침 루틴"
		h.ask_from_input()
		await get_tree().create_timer(0.8).timeout
		_shot(out)
		return
	if "split" in args:
		await get_tree().create_timer(1.0).timeout
		Clip.add("복사한 글 하나")
		for id in [11, 10]:
			main.wm.open(id)
			await get_tree().create_timer(1.5).timeout
		main.wm.split(10)
		await get_tree().create_timer(0.8).timeout
		main.wm.set_split_ratio(0.6)
		main.drop_zones.show_for({"share": {"kind": "text", "text": "a"}, "from": 11})
		ShareSheet.open(main, {"kind": "image", "path": "res://assets/icons/icon_budget.png", "name": "budget.png"})
		await get_tree().create_timer(0.6).timeout
		_shot(out)
		return
	if "switcher" in args:
		await get_tree().create_timer(1.0).timeout
		for id in [8, 3, 6]:
			main.wm.open(id)
			await get_tree().create_timer(2.0).timeout
		main.switcher.open(true)
		await get_tree().create_timer(0.6).timeout
		_shot(out)
		return
	if "lock" in args:
		Audio.play()
		main.lock_screen.lock()
		await get_tree().create_timer(0.3).timeout
		UI.notify.emit("메시지", "새 메시지가 왔어요", 4)
		await get_tree().create_timer(0.6).timeout
		_shot(out)
		return
	if "widgets" in args:
		main.widgets.weather = {"sky": "구름조금", "min": -2, "max": 6}  # 찍기용 보기 값 (실제 값 아님)
		main.widgets._show_weather()
		await get_tree().create_timer(1.0).timeout
		_shot(out)
		return
	if "charge" in args:
		await get_tree().create_timer(0.7).timeout
		main.charge.play_charge()
		await get_tree().create_timer(0.45).timeout
		_shot(out)
		return
	if "apps" in args:
		for id in [9, 8, 4]:
			main.wm.open(id)
		var calc = main.wm.windows[8].content
		for k in ["1", "2", "×", "3", "+", "4"]:
			calc.press(k)
		await get_tree().create_timer(0.5).timeout
		main.wm.snap(9, "left")
		main.wm.snap(4, "right")
		main.wm.focus(8)
		main.wm.windows[4].content.open_chat("sim-info")
		await get_tree().create_timer(0.5).timeout
		UI.notify.emit("가상 테스트", "받았어요: 안녕!", 4)
		await get_tree().create_timer(0.6).timeout
		_shot(out)
		return
	if "ai" in args:
		main.wm.open(12)
		main.wm.open(5)
		await get_tree().create_timer(0.4).timeout
		main.wm.snap(5, "left")
		main.wm.snap(12, "right")
		var ai = main.wm.windows[5].content
		for q in ["12*3+4", "지금 몇 시야?"]:
			ai.input.text = q
			ai.ask_from_input()
		while Brain.state != "ready":
			await get_tree().create_timer(0.2).timeout
		await get_tree().create_timer(1.0).timeout
		ai.input.text = "안녕! 너는 누구야?"
		ai.ask_from_input()
		while Brain.busy:
			await get_tree().create_timer(0.2).timeout
		ai.input.text = "고양이는 왜 귀여워?"
		ai.ask_from_input()
		while Brain.busy:
			await get_tree().create_timer(0.2).timeout
		await get_tree().create_timer(0.3).timeout
		_shot(out)
		return
	main.wm.open(3)
	main.wm.open(1)
	var shell = main.wm.windows[1].content
	for c in ["neofetch", "ls /", "echo 안녕하세요, HigraOSg!"]:
		shell.submit(c)
	if "launcher" in args:
		main.launcher.open_menu(false)
	await get_tree().create_timer(0.8).timeout
	_shot(out)
