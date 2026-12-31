class_name Dock
extends Control
## 작은 독 (엔트리판 613·616): 가운데 아래, 자주 쓰는 앱 5개, 열린 앱 아래 표시점. 최대화하면 숨는다(617).
## 자리·크기는 엔트리판 화면(960×540)에서 잰 값.

const ICON := 50.0
const STEP := 60.0
const ICON_Y := 9.0

var icons := {}
## 독에 놓인 차례 (UI.dock_apps)
var order: Array = []
var _bg: TextureRect


signal menu_requested(id: int, at: Vector2)


func _on_setting(k: String) -> void:
	if k == "dock_apps":
		build_icons()
	if k in ["theme", "glass", "reduce_motion", ""]:
		_bg.self_modulate = Color.WHITE if UI.theme_now() == 0 else Color(UI.DOCK, 1.0).lightened(0.35)
		if UI.glass_on():
			_bg.self_modulate.a = 0.7


func _ready() -> void:
	position = UI.portrait_pick(Vector2(304, 460), Vector2(UI.stage.x - 360, UI.stage.y - 80))
	size = Vector2(350, 72)
	var gl := Glass.make(22)
	add_child(gl)
	var bg := TextureRect.new()
	bg.texture = preload("res://assets/entry/dock.png")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_bg = bg
	_on_setting("theme")
	UI.settings_changed.connect(_on_setting)
	build_icons()


## 설정 › 독 앱(UI.dock_apps)으로 아이콘을 다시 놓기
func build_icons() -> void:
	for id in icons:
		icons[id].queue_free()
	icons.clear()
	order = UI.dock_apps.duplicate()
	var n := order.size()
	var x0 := (size.x - (n - 1) * STEP) / 2.0 - ICON / 2.0
	for i in n:
		var id: int = order[i]
		var ic := AppIcon.new()
		ic.setup(id, ICON)
		ic.position = Vector2(x0 + i * STEP, ICON_Y)
		ic.hover_grow = true
		ic.band = i + 1   # 왼쪽부터 낮은 음 → 높은 음 (0칸은 충전 아이콘)
		ic.tapped.connect(func(x: int): UI.request_open.emit(x))
		ic.menu_requested.connect(func(x: int, at: Vector2): menu_requested.emit(x, at))
		add_child(ic)
		icons[id] = ic


func icon_center(id: int) -> Vector2:
	if icons.has(id):
		return icons[id].global_position + icons[id].size / 2.0
	return Vector2.INF


func show_dots(wm: WindowManager) -> void:
	for id in icons:
		icons[id].set_dot(wm.is_open(id))


func bounce(id: int) -> void:
	if icons.has(id):
		icons[id].bounce()
