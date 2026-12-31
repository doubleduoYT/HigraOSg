class_name OffScreen
extends Control
## 전원 꺼짐 (엔트리판 poweroff 장면): 검은 화면에 안내. 화면을 누르거나 Space 키를 누르면 `wake` → 부팅.
## 로그아웃도 같은 화면(글만 다름)을 쓴다.

signal wake

var _label: Label
var mode := "off"


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	visible = false
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_label = UI.wlabel("", 22, UI.ON_DARK_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_label)


func show_as(kind: String) -> void:
	mode = kind
	if kind == "logout":
		_label.text = tr("%s님이 로그아웃했어요\n\n화면을 누르거나 Space 키를 누르면 다시 로그인해요") % UI.user_name
	else:
		_label.text = "⏻\nHigraOSg의 전원이 꺼졌습니다.\n\n화면을 누르거나 Space 키를 누르면 다시 켜져요"
	show()
	move_to_front()
	grab_focus()
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.4 if UI.anim_enabled else 0.0)


func _gui_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton and event.pressed) or \
			(event is InputEventKey and event.pressed and event.keycode in [KEY_SPACE, KEY_ENTER]):
		accept_event()
		hide()
		wake.emit()
