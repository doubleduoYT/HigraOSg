class_name PinPad
extends VBoxContainer
## 숫자 4–6자리 입력판 (잠금 화면·설정·처음 시작 설정이 함께 씀). 화면 키보드 대신 큰 단추, 실제 키보드 숫자도 받음.
## 4자리 이상에서 확인(✓) 또는 Enter → entered(code)

signal entered(code: String)

const MIN_LEN := 4
const MAX_LEN := 6
var code := ""
## 낮은 화면(가로 540)에서 단추를 낮게
var compact := false
var _dots: HBoxContainer
var _title: Label


func _ready() -> void:
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 4 if compact else 8)
	focus_mode = Control.FOCUS_ALL
	_title = UI.wlabel("", 17, UI.ON_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	add_child(_title)
	_dots = HBoxContainer.new()
	_dots.alignment = BoxContainer.ALIGNMENT_CENTER
	_dots.custom_minimum_size.y = 20 if compact else 26
	_dots.add_theme_constant_override("separation", 8)
	for i in MAX_LEN:
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(12, 12)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_dots.add_child(dot)
	add_child(_dots)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 5 if compact else 8)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_child(grid)
	for k in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "←", "0", "✓"]:
		var b := UI.button(k, UI.BUTTON_OP if k == "✓" else Color(1, 1, 1, 0.14), 20, 16)
		b.name = "Key_" + ("ok" if k == "✓" else ("back" if k == "←" else k))
		b.custom_minimum_size = Vector2(56, 36) if compact else Vector2(58, 50)
		b.pressed.connect(press.bind(k))
		grid.add_child(b)
	_refresh()


func set_title(t: String) -> void:
	_title.text = t


func clear() -> void:
	code = ""
	_refresh()


func press(k: String) -> void:
	match k:
		"←":
			code = code.left(-1) if code.length() > 0 else ""
		"✓":
			if code.length() >= MIN_LEN:
				var c := code
				code = ""
				_refresh()
				entered.emit(c)
				return
		_:
			if code.length() < MAX_LEN:
				code += k
	Audio.sfx("tap")
	_refresh()


func _refresh() -> void:
	for i in MAX_LEN:
		var dot := _dots.get_child(i)
		dot.visible = i < maxi(MIN_LEN, code.length())
		dot.add_theme_stylebox_override("panel", UI.box(UI.ACCENT if i < code.length() else Color.TRANSPARENT, 6, UI.ON_DARK, 1))


func _unhandled_key_input(e: InputEvent) -> void:
	if not is_visible_in_tree() or not e.pressed:
		return
	if e.keycode >= KEY_0 and e.keycode <= KEY_9:
		press(str(e.keycode - KEY_0))
	elif e.keycode >= KEY_KP_0 and e.keycode <= KEY_KP_9:
		press(str(e.keycode - KEY_KP_0))
	elif e.keycode == KEY_BACKSPACE:
		press("←")
	elif e.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		press("✓")
	else:
		return
	get_viewport().set_input_as_handled()
