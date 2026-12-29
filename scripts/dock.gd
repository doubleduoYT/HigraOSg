class_name Dock
extends Control
## 작은 독 (엔트리판 613·616): 가운데 아래, 자주 쓰는 앱 5개, 열린 앱 아래 표시점. 최대화하면 숨는다(617).
## 자리·크기는 엔트리판 화면(960×540)에서 잰 값.

const ICON := 50.0
const STEP := 60.0

var icons := {}


func _ready() -> void:
	position = Vector2(304, 460)
	size = Vector2(350, 72)
	var bg := TextureRect.new()
	bg.texture = preload("res://assets/entry/dock.png")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var n := Apps.DOCK.size()
	var x0 := (size.x - (n - 1) * STEP) / 2.0 - ICON / 2.0
	for i in n:
		var id: int = Apps.DOCK[i]
		var ic := AppIcon.new()
		ic.setup(id, ICON)
		ic.position = Vector2(x0 + i * STEP, 9)
		ic.tapped.connect(func(x: int): UI.request_open.emit(x))
		add_child(ic)
		icons[id] = ic


func icon_center(id: int) -> Vector2:
	if icons.has(id):
		return icons[id].global_position + icons[id].size / 2.0
	return Vector2.INF


func show_dots(wm: WindowManager) -> void:
	for id in icons:
		icons[id].set_dot(wm.is_open(id))
