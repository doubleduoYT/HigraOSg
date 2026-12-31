class_name ShortcutHelp
extends Control
## 단축키 안내 (v1.5.0g): Ctrl+Shift+/ (Ctrl+?) 또는 F1. 아무 데나 누르거나 Esc로 닫는다.

const KEYS := [
	["Ctrl+Space", "런처 열기·닫기"],
	["Ctrl+K", "찾기"],
	["Ctrl+/ · Ctrl+Shift+K", "명령 막대"],
	["Ctrl+Shift+/ · F1", "단축키 안내"],
	["Ctrl+Tab", "창 모아 보기 (Tab으로 고르기)"],
	["Ctrl+Shift+W", "앞 창 닫기"],
	["Alt+[ · Alt+]", "앞 창을 왼쪽·오른쪽 반으로"],
	["Alt+←", "뒤로 가기"],
	["Ctrl+Alt+↑", "데스크톱 모아 보기"],
	["Ctrl+Alt+← · →", "데스크톱 바꾸기 (Shift: 앞 창도 함께)"],
	["Esc", "런처·찾기 닫기"],
	["두 손가락 위로 · 아래로", "창 모아 보기 · 알림 센터"],
	["세로 모드 아래 가장자리에서 위로", "창 모아 보기"],
]

var is_open := false
var panel: PanelContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			close())
	panel = PanelContainer.new()
	panel.name = "Panel"
	var st := UI.box(Color(0.08, 0.11, 0.2, 0.97), 16, Color(1, 1, 1, 0.2), 1)
	for side in ["left", "right", "top", "bottom"]:
		st.set("content_margin_" + side, 14)
	panel.add_theme_stylebox_override("panel", st)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)
	v.add_child(UI.wlabel("단축키", 20))
	var g := GridContainer.new()
	g.name = "Keys"
	g.columns = 2
	g.add_theme_constant_override("h_separation", 18)
	g.add_theme_constant_override("v_separation", 4)
	v.add_child(g)
	for k in KEYS:
		var a := UI.wlabel(k[0], 14, UI.ACCENT.lightened(0.3))
		a.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED if not k[0].contains("손가락") and not k[0].contains("세로") else Node.AUTO_TRANSLATE_MODE_INHERIT
		g.add_child(a)
		g.add_child(UI.wlabel(k[1], 14))


func open() -> void:
	is_open = true
	visible = true
	move_to_front()
	await get_tree().process_frame
	panel.reset_size()
	var s := panel.size
	if s.y > UI.stage.y - 20:
		panel.scale = Vector2.ONE * (UI.stage.y - 20) / s.y
	else:
		panel.scale = Vector2.ONE
	panel.position = (UI.stage - s * panel.scale) / 2.0


func close() -> void:
	is_open = false
	visible = false


func _unhandled_key_input(e: InputEvent) -> void:
	if is_open and e is InputEventKey and e.pressed:
		close()
		get_viewport().set_input_as_handled()
