extends Control
## 홈 화면: 바탕 → 위젯·충전 아이콘 → 창 층 → 독·트레이 → 런처 → 알림 → 충전 애니메이션 → 잠금·전원 꺼짐·부팅 화면.
## 엔트리판 홈 장면 + windowManager 자리, 그리고 boot·welcome·lock·poweroff 장면.

var wm: WindowManager
var dock: Dock
var tray: Tray
var launcher: Launcher
var widgets: HomeWidgets
var charge: ChargeIcon
var toasts: Toasts
var center: NotifCenter
var switcher: Switcher
var desk_overview: DeskOverview
var boot: BootScreen
var desktop: Desktop
var drop_zones: DropZones
var shortcut_help: ShortcutHelp
var minis := {}   # kind → MiniWindow (v1.5.0g)
var search: Search
var lock_screen: LockScreen
var off_screen: OffScreen
var wallpaper: TextureRect
var wall_color: ColorRect
var boot_on_start := true
## 홈 시작 애니메이션 진행 0–1: 바탕이 살짝 줄며 자리 잡고, 위젯이 나타나고, 독·트레이가 아래에서 올라오고, 런처 로고가 커진다.
## 환영 화면을 미는 동안 손을 따라가고, 다 밀면 끝까지 간다.
var intro := 1.0: set = set_intro
var _intro_tw: Tween
var _kb_shift := 0.0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	boot_on_start = DisplayServer.get_name() != "headless" and not "--skip-boot" in args and not UI.skip_boot_once
	UI.skip_boot_once = false

	wall_color = ColorRect.new()
	wall_color.name = "WallColor"
	wall_color.color = Color("#0c1226")
	wall_color.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wall_color.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wall_color)
	wallpaper = TextureRect.new()
	wallpaper.name = "Wallpaper"
	wallpaper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wallpaper.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wallpaper.stretch_mode = TextureRect.STRETCH_SCALE
	wallpaper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wallpaper)
	_apply_wallpaper()

	# 위젯·충전 아이콘은 바탕 바로 앞, 모든 창 뒤 (엔트리판 619, chargeIcon)
	widgets = HomeWidgets.new()
	widgets.name = "Widgets"
	widgets.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(widgets)
	desktop = Desktop.new()
	desktop.name = "Desktop"
	add_child(desktop)
	desktop.open_file.connect(open_vfs_path)
	charge = ChargeIcon.new()
	charge.name = "ChargeIcon"
	add_child(charge)

	wm = WindowManager.new()
	wm.name = "Windows"
	add_child(wm)
	wm.mini_requested.connect(open_mini)
	drop_zones = DropZones.new()
	drop_zones.name = "DropZones"
	drop_zones.wm = wm
	add_child(drop_zones)

	dock = Dock.new()
	dock.name = "Dock"
	add_child(dock)
	tray = Tray.new()
	tray.name = "Tray"
	add_child(tray)

	launcher = Launcher.new()
	launcher.name = "Launcher"
	launcher.wm = wm
	add_child(launcher)

	toasts = Toasts.new()
	toasts.name = "Toasts"
	add_child(toasts)
	toasts.unread_changed.connect(_on_unread)
	toasts.unread_changed.connect(func(_n: int): if lock_screen.visible: lock_screen._refresh_notes())
	switcher = Switcher.new()
	switcher.name = "Switcher"
	switcher.wm = wm
	add_child(switcher)
	desk_overview = DeskOverview.new()
	desk_overview.name = "DeskOverview"
	desk_overview.wm = wm
	desk_overview.switcher = switcher
	add_child(desk_overview)
	switcher.overview_requested.connect(func():
		switcher.close(true)
		desk_overview.open())
	search = Search.new()
	search.name = "Search"
	add_child(search)
	shortcut_help = ShortcutHelp.new()
	shortcut_help.name = "ShortcutHelp"
	add_child(shortcut_help)
	center = NotifCenter.new()
	center.name = "NotifCenter"
	center.toasts = toasts
	add_child(center)
	tray.tapped.connect(center.toggle)
	center.action.connect(func(a: String):
		if a == "switcher":
			switcher.open()
		elif a == "lock":
			_on_power("lock")
		elif a == "search":
			open_search())

	# 충전 애니메이션: 엔트리판 960×540 그림을 배율 2/3로 무대(480×270)에 — 여기서는 1280×720을 가운데에
	var charge_layer := TextureRect.new()
	charge_layer.name = "ChargeAnimation"
	charge_layer.size = Vector2(1280, 720)
	charge_layer.position = Vector2(-160, -90)
	charge_layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	charge_layer.stretch_mode = TextureRect.STRETCH_SCALE
	charge_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(charge_layer)
	charge.set_overlay(charge_layer)

	lock_screen = LockScreen.new()
	lock_screen.name = "LockScreen"
	lock_screen.toasts = toasts
	add_child(lock_screen)
	lock_screen.unlocked.connect(_after_unlock)
	lock_screen.unlocked.connect(func(): Flow.on_event("unlock"))
	lock_screen.locked_now.connect(func(): Flow.on_event("lock"))
	off_screen = OffScreen.new()
	off_screen.name = "OffScreen"
	add_child(off_screen)
	off_screen.wake.connect(_on_wake)
	boot = BootScreen.new()
	boot.name = "BootScreen"
	add_child(boot)
	boot.finished.connect(_on_home_start)
	boot.swipe.connect(func(p: float): set_intro(p * 0.55))

	wm.icon_position = func(id: int) -> Vector2:
		if launcher.is_open:
			return launcher.icon_center(id)
		var p := dock.icon_center(id)
		return p if p != Vector2.INF else launcher.icon_center(id)
	wm.changed.connect(_on_windows_changed)
	dock.menu_requested.connect(show_icon_menu)
	launcher.menu_requested.connect(show_icon_menu)
	launcher.search_requested.connect(func(t: String): open_search(t))
	wm.opened.connect(func(id: int): dock.bounce(id))
	wm.opened.connect(_on_app_opened)
	wm.desk_changed.connect(func(i: int): toasts.push("데스크톱", tr("데스크톱 %d") % (i + 1), 0, {"quiet": true}))
	Usage.limit_reached.connect(_on_usage_limit)
	Usage.break_due.connect(func(m: int):
		toasts.push("사용 시간", tr("%d분 동안 계속 썼어요. 눈을 쉬어 주세요") % m, 16, {"quiet": true}))
	UI.request_open.connect(wm.open)
	UI.request_open_path.connect(open_vfs_path)
	UI.request_power.connect(_on_power)
	UI.request_chat.connect(func(key: String):
		wm.open(4)
		var w = wm.windows.get(4)
		if w and w.content.has_method("open_chat"):
			w.content.open_chat(key))
	UI.settings_changed.connect(_on_setting)
	Comm.messages_changed.connect(func(_k: String): _on_unread(toasts.unread))

	if boot_on_start:
		set_intro(0.0)
		boot.start()
	else:
		boot.hide()
		_on_home_start()


func _on_setting(k: String) -> void:
	if k == "wallpaper":
		_apply_wallpaper()
	elif k == "portrait" and get_tree().current_scene == self:
		# 화면 방향이 바뀌면 홈을 새로 그린다 (자리를 모두 새 무대 크기로)
		UI.skip_boot_once = true
		get_tree().reload_current_scene.call_deferred()


func _apply_wallpaper() -> void:
	wallpaper.texture = UI.wallpaper_texture()
	wallpaper.visible = wallpaper.texture != null
	wall_color.color = UI.NIGHT


func _on_home_start() -> void:
	_check_update()
	play_intro()
	toasts.start_events()
	if UI.safe_mode:
		toasts.push("안전 모드", tr("%s이 망가져서 처음 값으로 켰어요 (망가진 파일은 .bad로 남겼어요)") % tr(UI.safe_reason), 6)
	var first := not _booted_once
	var lock_now := UI.lock_on_boot and boot_on_start
	if lock_now:
		# 켜자마자 잠금: 홈·창이 비치지 않게 바로 덮는다 (서서히 나타나지 않음)
		if launcher.is_open:
			launcher.close_menu()
		lock_screen.lock(false)
	if first:
		_booted_once = true
		Flow.on_boot()
		DeviceNotify.ask_permission()
		# 되살릴 창·웹 바로 가기는 홈 시작 애니메이션이 끝난 뒤 (잠겼으면 풀린 뒤)에 연다
		var later := func():
			restore_session()
			_open_from_url()
		if lock_now:
			lock_screen.unlocked.connect(later, CONNECT_ONE_SHOT)
		elif _intro_tw and _intro_tw.is_valid():
			_intro_tw.finished.connect(later, CONNECT_ONE_SHOT)
		else:
			later.call()


## 남은 홈 시작 애니메이션을 끝까지 (이미 밀어 둔 만큼부터)
func play_intro() -> void:
	if _intro_tw and _intro_tw.is_valid():
		_intro_tw.kill()
	if intro < 0.3:
		charge.slide_in()
	if not UI.anim_enabled:
		set_intro(1.0)
		return
	_intro_tw = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_intro_tw.tween_method(set_intro, intro, 1.0, 0.4 + 0.5 * (1.0 - intro))


func set_intro(t: float) -> void:
	intro = clampf(t, 0.0, 1.0)
	if not is_node_ready():
		return
	var e := 1.0 - pow(1.0 - intro, 3.0)
	# 엇갈려 나오게: 바탕 → 위젯 → 독·트레이 → 로고
	var w := clampf(intro / 0.7, 0.0, 1.0)
	var d := clampf((intro - 0.15) / 0.85, 0.0, 1.0)
	var back := 1.0 + 2.2 * pow(d - 1.0, 3.0) + 1.2 * pow(d - 1.0, 2.0)   # 살짝 넘쳤다 돌아옴
	wallpaper.pivot_offset = UI.stage / 2.0
	wallpaper.scale = Vector2.ONE * (1.12 - 0.12 * e)
	widgets.modulate.a = w
	widgets.position.x = (1.0 - (1.0 - pow(1.0 - w, 3.0))) * 50.0
	var inset := UI.safe_insets()
	dock.position.y = UI.portrait_pick(460.0, UI.stage.y - 80) - inset.w + (1.0 - back) * 110.0
	tray.position.y = UI.portrait_pick(465.0, UI.stage.y - 148) - inset.w + (1.0 - back) * 180.0
	# 독의 앱 아이콘은 왼쪽부터 하나씩 차례로 튀어 올라온다
	for i in dock.order.size():
		if not dock.icons.has(dock.order[i]):
			continue
		var ic: AppIcon = dock.icons[dock.order[i]]
		var k := clampf((intro - 0.3 - 0.09 * i) / 0.34, 0.0, 1.0)
		var kb := 1.0 + 2.6 * pow(k - 1.0, 3.0) + 1.6 * pow(k - 1.0, 2.0)
		ic.position.y = Dock.ICON_Y + (1.0 - kb) * 70.0
		ic.modulate.a = k
	charge.modulate.a = w
	launcher.set_logo_scale(d)


func _process(d: float) -> void:
	charge.beat = Audio.band(0) * 9.0 if Audio.playing else 0.0   # 낮은 음에 맞춰 튐
	Usage.tick(foreground_app(), d)
	_keyboard_shift()
	_auto_lock(d)
	_glass_watch(d)
	_clip_acc += d
	if _clip_acc >= 2.0:
		_clip_acc = 0.0
		Clip.poll()


var _clip_acc := 0.0


## 유리 효과를 켰는데 화면이 느리면 (초당 24장 아래가 4초) 저절로 끈다
var _slow_sec := 0.0


func _glass_watch(d: float) -> void:
	if not UI.glass_on() or boot.visible:
		_slow_sec = 0.0
		return
	_slow_sec = _slow_sec + d if Engine.get_frames_per_second() < 24 else 0.0
	if _slow_sec >= 4.0:
		glass_too_slow()


func glass_too_slow() -> void:
	_slow_sec = 0.0
	UI.glass = false
	toasts.push("화면", "화면이 느려서 유리 효과를 껐어요 (설정 › 화면에서 다시 켤 수 있어요)", 6, {"quiet": true})


## 휴대폰 가상 키보드가 올라오면 입력 칸이 가려지지 않게 화면을 위로 민다
func _keyboard_shift() -> void:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		return
	var kb := DisplayServer.virtual_keyboard_get_height()
	var target := 0.0
	if kb > 0:
		var focus := get_viewport().gui_get_focus_owner()
		if focus and (focus is LineEdit or focus is TextEdit):
			var win_h := float(DisplayServer.window_get_size().y)
			var scale := UI.stage.y / win_h
			var visible_bottom := UI.stage.y - kb * scale
			var bottom := focus.get_global_rect().end.y + 8
			target = maxf(0.0, bottom - visible_bottom)
	if absf(target - _kb_shift) > 0.5:
		_kb_shift = lerpf(_kb_shift, target, 0.3)
		position.y = -_kb_shift


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo:
		return
	if boot.visible or lock_screen.visible or off_screen.visible:
		return
	var k: InputEventKey = event
	if k.ctrl_pressed and k.shift_pressed and k.keycode == KEY_W:
		if wm.active:
			wm.close(wm.active)
		get_viewport().set_input_as_handled()
	elif k.ctrl_pressed and k.alt_pressed and k.keycode == KEY_UP:
		# Ctrl+Alt+↑ 데스크톱 모아 보기
		if desk_overview.is_open:
			desk_overview.close()
		else:
			desk_overview.open()
		get_viewport().set_input_as_handled()
	elif k.ctrl_pressed and k.alt_pressed and k.keycode in [KEY_LEFT, KEY_RIGHT]:
		# Ctrl+Alt+←/→ 데스크톱 바꾸기, Shift를 같이 누르면 앞 창을 들고 감
		var dir := -1 if k.keycode == KEY_LEFT else 1
		if k.shift_pressed and wm.windows.has(wm.active):
			var id := wm.active
			wm.move_to_desk(id, wm.desk + dir)
			wm.switch_desk(wm.desk + dir)
			wm.focus(id)
		else:
			wm.switch_desk(wm.desk + dir)
		get_viewport().set_input_as_handled()
	elif k.ctrl_pressed and k.keycode == KEY_TAB:
		# Ctrl+Tab: 창 모아 보기 (Ctrl을 누른 채 Tab으로 고르고, 떼면 그 창으로)
		if switcher.is_open:
			switcher.select_next(-1 if k.shift_pressed else 1)
		else:
			switcher.open(true)
		get_viewport().set_input_as_handled()
	elif k.ctrl_pressed and k.keycode == KEY_SPACE:
		if launcher.is_open:
			launcher.close_menu()
		else:
			launcher.open_menu(false)
		get_viewport().set_input_as_handled()
	elif (k.ctrl_pressed and k.shift_pressed and k.keycode == KEY_SLASH) or k.keycode == KEY_F1:
		# Ctrl+? (Ctrl+Shift+/)·F1 단축키 안내 (v1.5.0g)
		if shortcut_help.is_open:
			shortcut_help.close()
		else:
			shortcut_help.open()
		get_viewport().set_input_as_handled()
	elif k.ctrl_pressed and (k.keycode == KEY_K or k.keycode == KEY_SLASH):
		# Ctrl+K 찾기, Ctrl+Shift+K·Ctrl+/ 명령 막대 (">"로 시작)
		open_search(">" if k.shift_pressed or k.keycode == KEY_SLASH else "")
		get_viewport().set_input_as_handled()
	elif launcher.is_open and not k.ctrl_pressed and not k.alt_pressed and k.unicode > 32:
		# 런처를 연 채 글자를 치면 찾기로
		launcher.close_menu()
		open_search(char(k.unicode))
		get_viewport().set_input_as_handled()
	elif k.alt_pressed and k.keycode in [KEY_BRACKETLEFT, KEY_BRACKETRIGHT] and wm.active >= 0 and wm.windows.has(wm.active):
		# Alt+[ 왼쪽 반, Alt+] 오른쪽 반 (두 창 나란히)
		wm.snap(wm.active, "left" if k.keycode == KEY_BRACKETLEFT else "right")
		get_viewport().set_input_as_handled()
	elif k.alt_pressed and k.keycode == KEY_LEFT:
		go_back()
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_ESCAPE and launcher.is_open:
		launcher.close_menu()
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventKey or event is InputEventScreenTouch:
		_idle_ms = 0
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		_two_finger(event)
		_edge_swipe(event)
	# Ctrl+Tab·Ctrl+Space는 글 상자가 먼저 먹으므로 여기서 받는다
	if event is InputEventKey and event.pressed and event.ctrl_pressed and event.keycode in [KEY_TAB, KEY_SPACE, KEY_K, KEY_SLASH]:
		_unhandled_key_input(event)


func _on_unread(n: int) -> void:
	tray.set_unread(n + Comm.unread())


func _on_windows_changed() -> void:
	dock.show_dots(wm)
	_save_open_windows()
	tray.show_music(wm.is_open(2))
	# 최대화한 창이 있으면 독·트레이를 숨긴다 (엔트리판 617)
	var hide := wm.any_maximized()
	for n in [dock, tray]:
		create_tween().tween_property(n, "modulate:a", 0.0 if hide else 1.0, 0.18)
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE if hide else Control.MOUSE_FILTER_STOP
	if wm.active == 4 or wm.active == 0:
		_on_unread(toasts.unread)


func _on_power(kind: String) -> void:
	match kind:
		"exit":
			wm.close(1)
		"lock":
			if launcher.is_open:
				launcher.close_menu()
			lock_screen.lock()
		"logout":
			wm.close_all()
			Audio.pause()
			off_screen.show_as("logout")
		"reboot":
			await get_tree().create_timer(0.6).timeout
			wm.close_all()
			Audio.pause()
			set_intro(0.0)
			boot.start()
		"guest":
			if UI.guest:
				exit_guest()
			else:
				enter_guest()
		"switch_user":
			show_user_menu()
		"poweroff":
			await get_tree().create_timer(0.6).timeout
			wm.close_all()
			Audio.pause()
			off_screen.show_as("off")


func _on_wake() -> void:
	if off_screen.mode == "logout":
		lock_screen.lock()
	else:
		set_intro(0.0)
		boot.start()


## 자동 잠금: 손대지 않은 시간
var _idle_ms := 0


func _auto_lock(delta: float) -> void:
	if UI.auto_lock_min <= 0 or lock_screen.locked or boot.visible or off_screen.visible:
		_idle_ms = 0
		return
	_idle_ms += int(delta * 1000.0)
	if _idle_ms >= UI.auto_lock_min * 60000:
		_idle_ms = 0
		_on_power("lock")


## 손님 모드: 창을 닫고, 내 알림은 감추고, 빈 가상 파일로. 나갈 때 손님 것은 버리고 잠금(PIN이 있으면)
var _owner_history: Array = []
var guest_badge: Label


func enter_guest() -> void:
	wm.close_all()
	_owner_history = toasts.history.duplicate()
	toasts.history.clear()
	toasts.clear_unread()
	UI.enter_guest()
	_show_guest_badge()
	toasts.push("손님 모드", "손님 모드예요. 나가면 손님이 만든 파일과 설정은 지워져요", 0, {"quiet": true})


## ---- 사용자 바꾸기 (v1.5.0g) ----
var user_menu: PopupMenu


func show_user_menu() -> void:
	if user_menu:
		user_menu.queue_free()
	user_menu = PopupMenu.new()
	user_menu.name = "UserMenu"
	for p in UI.profiles:
		var i := user_menu.item_count
		user_menu.add_radio_check_item(UI.profile_name(int(p.id)), int(p.id))
		user_menu.set_item_checked(i, int(p.id) == UI.profile)
	if UI.profiles.size() < UI.PROFILES_MAX:
		user_menu.add_separator()
		user_menu.add_item(tr("사용자 더하기…"), 99)
	user_menu.id_pressed.connect(func(id: int):
		if id == 99:
			wm.open(6)
			var w = wm.windows.get(6)
			if w and w.content.has_method("show_section"):
				w.content.show_section("user")
		else:
			switch_user(id))
	add_child(user_menu)
	user_menu.position = Vector2i(get_viewport().get_mouse_position())
	user_menu.popup()


func switch_user(id: int) -> bool:
	wm.close_all()
	for k in minis.keys():
		if is_instance_valid(minis[k]):
			minis[k].close()
	if not UI.switch_profile(id):
		return false
	toasts.history.clear()
	toasts.clear_unread()
	toasts.history_changed.emit()
	toasts.push("사용자", TranslationServer.translate("%s(으)로 바꿨어요") % UI.profile_name(id), 0, {"quiet": true})
	if lock_screen.has_auth():
		lock_screen.lock()
	return true


func exit_guest() -> void:
	wm.close_all()
	UI.exit_guest()
	toasts.history = _owner_history
	_owner_history = []
	toasts.history_changed.emit()
	_show_guest_badge()
	if lock_screen.has_auth():
		lock_screen.lock()


func _show_guest_badge() -> void:
	if guest_badge == null:
		guest_badge = UI.wlabel("손님 모드", 14, UI.ON_DARK, HORIZONTAL_ALIGNMENT_CENTER)
		guest_badge.name = "GuestBadge"
		guest_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var st := UI.box(Color(0.6, 0.35, 0.1, 0.85), 10)
		guest_badge.add_theme_stylebox_override("normal", st)
		guest_badge.size = Vector2(110, 24)
		add_child(guest_badge)
	guest_badge.position = Vector2((UI.stage.x - 110) / 2.0, 4)
	guest_badge.visible = UI.guest
	move_child(guest_badge, -1)


## 다시 켜면 열려 있던 창 되살리기 (v1.2.0g, 설정 › 화면에서 끄기). 전원·안전 모드는 빼고
var _restoring := false


func _save_open_windows() -> void:
	if _restoring or not _booted_once or not UI.restore_windows or UI.guest:
		return
	var out: Array = []
	for k in wm.windows:
		if Apps.base(k) != 7:
			out.append([k, wm.windows[k].desk, wm.windows[k].on_top])
	if out != UI.open_windows:
		UI.open_windows = out


func restore_session() -> int:
	if not UI.restore_windows or UI.safe_mode:
		return 0
	_restoring = true
	var n := 0
	var list: Array = UI.open_windows.duplicate()
	for x in list:
		var key: int = x[0]
		if wm.windows.has(key) or Apps.base(key) == 7:
			continue
		var was := wm.desk
		wm.desk = x[1]
		wm.open(key)
		wm.desk = was
		if wm.windows.has(key):
			wm.windows[key].visible = wm.windows[key].desk == wm.desk
			if x.size() > 2 and x[2]:
				wm.set_on_top(key, true)
			n += 1
	_restoring = false
	wm.active = wm._top_id()
	_save_open_windows()
	return n


## 웹 앱 바로 가기 (index.html?open=hgai 등, tools/pwa_shortcuts.py)
func _open_from_url() -> void:
	if not OS.has_feature("web"):
		return
	var name := str(JavaScriptBridge.eval("new URLSearchParams(location.search).get('open') || ''")).to_lower()
	if Apps.OPEN_NAMES.has(name):
		wm.open(Apps.OPEN_NAMES[name])


## 새 버전 확인 (설정에서 켰을 때 하루 한 번)
func _check_update() -> void:
	var tag: String = await Updater.check(self)
	if tag != "":
		toasts.push("HigraOSg", tr("새 버전 %s이 나왔어요") % tag, 6, {"actions": [["보러 가기", func(): OS.shell_open(Updater.PAGE)]]})


## 찾기 열기 (Ctrl+K, 런처에서 글자 치기, 알림 센터 빠른 설정)
func open_search(text := "") -> void:
	if boot.visible or lock_screen.visible or off_screen.visible:
		return
	search.open(self, text)


## 가상 파일 열기 (바로 가기·찾기): 글 파일은 메모로, 폴더는 파일 앱으로
func open_vfs_path(p: String) -> void:
	if not UI.fs.exists(p):
		toasts.push("파일", "파일이 없어요 (옮겼거나 지웠어요)", 0, {"quiet": true})
		return
	if not UI.fs.is_dir(p) and p.get_extension() in ["txt", "md", ""] and UI.open_text_with == 10:
		wm.open(10)
		var w = wm.windows.get(10)
		if w and w.content.has_method("open_file"):
			w.content.open_file(p)
		return
	wm.open(11)
	var f = wm.windows.get(11)
	if f and f.content.has_method("show_path"):
		f.content.show_path(p)


## 지금 쓰고 있는 앱 (사용 시간): 잠금·부팅·꺼짐이면 0
func foreground_app() -> int:
	if boot.visible or lock_screen.visible or off_screen.visible or not wm.active:
		return 0
	if not wm.windows.has(wm.active) or wm.windows[wm.active].minimized:
		return 0
	return Apps.base(wm.active)


var _booted_once := false


func _on_app_opened(key: int) -> void:
	var id := Apps.base(key)
	if UI.guest and id in UI.GUEST_BLOCKED:
		wm.close(key)
		toasts.push("손님 모드", tr("손님 모드에서는 %s을(를) 열 수 없어요") % tr(Apps.app_name(id)), 0, {"quiet": true})
		return
	if not Usage.focus_allows(id):
		wm.close(key)
		toasts.push("집중 모드", tr("지금은 %s을(를) 열 수 없어요 (%s 남음)") % [tr(Apps.app_name(id)), Usage.fmt(Usage.focus_left_sec())], 16,
			{"quiet": true, "actions": [["집중 끝내기", func():
				Usage.stop_focus()
				wm.open(key)]]})
		return
	Flow.on_open(id)
	if Usage.over_limit(id):
		toasts.push("사용 시간", tr("오늘 정한 %s 시간을 넘었어요") % tr(Apps.app_name(id)), 0,
			{"quiet": true, "actions": [["5분 더", func(): Usage.add_minutes(id, 5)]]})


func _on_usage_limit(id: int) -> void:
	if wm.windows.has(id):
		wm.minimize(id)
	toasts.push("사용 시간", tr("오늘 %s을 %s 썼어요. 잠깐 쉬어 가요") % [tr(Apps.app_name(id)), Usage.fmt(Usage.seconds(id))], 0,
		{"actions": [["5분 더", func():
			Usage.add_minutes(id, 5)
			wm.open(id)]]})


## 안드로이드 뒤로 가기 (데스크톱은 Alt+←): 메뉴·알림 센터 → 앞 창 닫기 → 홈에서는 두 번 눌러 나가기
var _back_at := -10000


func go_back() -> String:
	if icon_menu and icon_menu.visible:
		icon_menu.hide()
		return "menu"
	if off_screen.visible or boot.visible:
		return "none"
	if lock_screen.visible:
		if lock_screen.has_auth():
			lock_screen._cancel_auth()
			return "auth"
		return "none"
	if search.is_open:
		search.close()
		return "search"
	if launcher.is_open:
		launcher.close_menu()
		return "launcher"
	if center.is_open:
		center.close()
		return "center"
	if switcher.is_open:
		switcher.close()
		return "switcher"
	if desk_overview.is_open:
		desk_overview.close()
		return "overview"
	if wm.active and wm.windows.has(wm.active) and not wm.windows[wm.active].minimized:
		var w = wm.windows[wm.active]
		if w.content and w.content.has_method("go_back") and w.content.go_back():
			return "app"
		wm.close(wm.active)
		return "window"
	var now := Time.get_ticks_msec()
	if now - _back_at < 2000:
		if not Engine.is_editor_hint() and OS.has_feature("mobile"):
			get_tree().quit()
		return "quit"
	_back_at = now
	toasts.push("HigraOSg", "한 번 더 누르면 나가요", 0, {"quiet": true})
	return "again"


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back()
		return
	# 기기 알림 (v1.4.0g): 뒤로 가면 앞으로 이틀 알릴 것을 기기에 맡기고, 돌아오면 거둔다
	if what == NOTIFICATION_APPLICATION_PAUSED:
		DeviceNotify.schedule_all()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		DeviceNotify.cancel_all()
		if DeviceNotify.apply_done() > 0:
			UI.notify_ex.emit("할 일", "알림에서 끝낸 할 일을 표시했어요", 19, {"quiet": true})
	# 앱이 뒤로 갔다 오면(휴대폰) 자동 잠금이 켜져 있을 때 잠근다
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and UI.auto_lock_min > 0 and is_instance_valid(lock_screen) \
			and not lock_screen.locked and not boot.visible and OS.has_feature("mobile"):
		_on_power("lock")


## 두 손가락으로 위로 쓸면 창 모아 보기, 아래로 쓸면 알림 센터
var _touches := {}
var _two_start := Vector2.INF


func _two_finger(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			_touches[e.index] = e.position
		else:
			_touches.erase(e.index)
		_two_start = _touch_mid() if _touches.size() == 2 else Vector2.INF
	elif e is InputEventScreenDrag and _touches.has(e.index):
		_touches[e.index] = e.position
		if _touches.size() == 2 and _two_start != Vector2.INF:
			var dy := _touch_mid().y - _two_start.y
			if dy < -90.0:
				_two_start = Vector2.INF
				two_finger_swipe("up")
			elif dy > 90.0:
				_two_start = Vector2.INF
				two_finger_swipe("down")


## 세로 모드에서 화면 맨 아래 가장자리부터 한 손가락으로 위로 쓸면 창 모아 보기 (v1.4.0g)
const EDGE_PX := 28.0
var _edge_start := Vector2.INF


func _edge_swipe(e: InputEvent) -> void:
	var h := get_viewport().get_visible_rect().size.y
	if e is InputEventScreenTouch:
		_edge_start = e.position if e.pressed and e.index == 0 and UI.portrait and e.position.y >= h - EDGE_PX else Vector2.INF
	elif e is InputEventScreenDrag and e.index == 0 and _edge_start != Vector2.INF and _touches.size() <= 1:
		if _edge_start.y - e.position.y > 80.0:
			_edge_start = Vector2.INF
			edge_swipe_up()


## 작은 창 열기 (v1.5.0g): 그 앱 창은 닫는다
func open_mini(kind: String) -> MiniWindow:
	if minis.has(kind) and is_instance_valid(minis[kind]):
		return minis[kind]
	var m := MiniWindow.new()
	m.kind = kind
	m.closed.connect(func(k: String): minis.erase(k))
	add_child(m)
	move_child(m, wm.get_index() + 1)
	await get_tree().process_frame
	m.reset_size()
	m.position = Vector2(UI.stage.x - m.size.x - 16, 52 + UI.safe_insets().y + 76 * minis.size())   # 창 제목 표시줄 단추를 가리지 않게
	minis[kind] = m
	var id := MiniWindow.app_for(kind)
	if wm.windows.has(id):
		wm.close(id)
	return m


func edge_swipe_up() -> void:
	if lock_screen.locked or boot.visible or switcher.is_open:
		return
	if launcher.is_open:
		launcher.close_menu()
	switcher.open()
	UI.buzz(15)


func _touch_mid() -> Vector2:
	var m := Vector2.ZERO
	for k in _touches:
		m += _touches[k]
	return m / maxf(1, _touches.size())


func two_finger_swipe(dir: String) -> void:
	if lock_screen.locked or boot.visible:
		return
	if dir == "up":
		switcher.open()
	else:
		center.open()


## 아이콘 메뉴: 열기 · 독에 고정/빼기 · 알림 끄기/켜기
var icon_menu: PopupMenu


func show_icon_menu(id: int, at: Vector2) -> void:
	if icon_menu:
		icon_menu.queue_free()
	icon_menu = PopupMenu.new()
	icon_menu.name = "IconMenu"
	icon_menu.add_item(tr("열기"), 0)
	var pinned := UI.dock_apps.has(id)
	icon_menu.add_item(tr("독에서 빼기") if pinned else tr("독에 고정"), 1)
	if not pinned and UI.dock_apps.size() >= UI.DOCK_MAX:
		icon_menu.set_item_disabled(1, true)
		icon_menu.set_item_tooltip(1, tr("독이 가득 찼어요 (5개)"))
	icon_menu.add_item(tr("알림 켜기") if UI.app_muted(id) else tr("알림 끄기"), 2)
	if id in Apps.MULTI:
		icon_menu.add_item(tr("새 창"), 3)
	var has_short := UI.shortcuts.any(func(s): return s.kind == "app" and s.target == id)
	icon_menu.add_item(tr("바탕화면에서 빼기") if has_short else tr("바탕화면에 놓기"), 4)
	icon_menu.id_pressed.connect(icon_menu_action.bind(id))
	add_child(icon_menu)
	icon_menu.position = Vector2i(at) + Vector2i(get_viewport().get_visible_rect().position)
	icon_menu.popup()
	Audio.sfx("tap")


func icon_menu_action(action: int, id: int) -> void:
	match action:
		0:
			UI.request_open.emit(id)
		1:
			var d: Array = UI.dock_apps.duplicate()
			if d.has(id):
				d.erase(id)
			else:
				d.append(id)
			UI.dock_apps = d
		2:
			var m: Array = UI.muted_apps.duplicate()
			if m.has(id):
				m.erase(id)
			else:
				m.append(id)
			UI.muted_apps = m
		3:
			wm.open_new(id)
		4:
			toggle_shortcut("app", id)


## 바탕화면 바로 가기 놓기·빼기
func toggle_shortcut(kind: String, target: Variant) -> void:
	var list: Array = UI.shortcuts.duplicate()
	for i in list.size():
		if list[i].kind == kind and list[i].target == target:
			list.remove_at(i)
			UI.shortcuts = list
			return
	if list.size() >= 8:
		toasts.push("HigraOSg", "바로 가기는 8개까지 놓을 수 있어요", 0, {"quiet": true})
		return
	list.append({"kind": kind, "target": target})
	UI.shortcuts = list


func _after_unlock() -> void:
	toasts.check_events()
