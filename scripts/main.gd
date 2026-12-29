extends Control
## 홈 화면: 바탕 → 창 층 → 독·트레이 → 런처 → 전원 덮개. 엔트리판 홈 장면 + windowManager 자리.

var wm: WindowManager
var dock: Dock
var tray: Tray
var launcher: Launcher
var widgets: HomeWidgets
var charge: ChargeIcon
var overlay: ColorRect
var overlay_label: Label


func _ready() -> void:
	var bg := TextureRect.new()
	bg.name = "Wallpaper"
	bg.texture = preload("res://assets/entry/wallpaper.png")  # 엔트리판 home bg1
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	# 위젯·충전 아이콘은 바탕 바로 앞, 모든 창 뒤 (엔트리판 619, chargeIcon)
	widgets = HomeWidgets.new()
	widgets.name = "Widgets"
	widgets.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(widgets)
	charge = ChargeIcon.new()
	charge.name = "ChargeIcon"
	add_child(charge)

	wm = WindowManager.new()
	wm.name = "Windows"
	add_child(wm)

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

	overlay = ColorRect.new()
	overlay.name = "PowerOverlay"
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.color = Color.BLACK
	overlay.visible = false
	add_child(overlay)
	overlay_label = Label.new()
	overlay_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	overlay_label.add_theme_font_size_override("font_size", 26)
	overlay.add_child(overlay_label)
	overlay.gui_input.connect(_on_overlay_input)

	wm.icon_position = func(id: int) -> Vector2:
		var p := dock.icon_center(id)
		return p if p != Vector2.INF else launcher.icon_center(id)
	wm.changed.connect(_on_windows_changed)
	UI.request_open.connect(wm.open)
	UI.request_power.connect(_on_power)


func _on_windows_changed() -> void:
	dock.show_dots(wm)
	tray.show_music(wm.is_open(2))
	# 최대화한 창이 있으면 독·트레이를 숨긴다 (엔트리판 617)
	var hide := wm.any_maximized()
	for n in [dock, tray]:
		create_tween().tween_property(n, "modulate:a", 0.0 if hide else 1.0, 0.18)
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE if hide else Control.MOUSE_FILTER_STOP


func _on_power(kind: String) -> void:
	match kind:
		"exit":
			wm.close(1)
		"lock":
			_show_overlay("잠김\n\n누르면 풀림", "lock")
		"logout":
			wm.close_all()
			_show_overlay("HigraOS\n\n누르면 다시 로그인", "logout")
		"reboot":
			_reboot()
		"poweroff":
			await get_tree().create_timer(0.85).timeout
			wm.close_all()
			_show_overlay("전원 꺼짐\n\n누르면 켜짐", "off")


func _reboot() -> void:
	await get_tree().create_timer(0.85).timeout
	wm.close_all()
	_show_overlay("HigraOS\n\n다시 시작하는 중…", "reboot")
	await get_tree().create_timer(1.6).timeout
	overlay.visible = false


func _show_overlay(text: String, kind: String) -> void:
	overlay_label.text = text
	overlay.set_meta("kind", kind)
	overlay.visible = true
	overlay.move_to_front()


func _on_overlay_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and overlay.get_meta("kind", "") != "reboot":
		overlay.visible = false
