extends Control
## 계산기 (앱 8, 엔트리판 618): 4칸 × 5줄 (C ← . ÷ / 7 8 9 × / 4 5 6 − / 1 2 3 + / 0 =).
## 먼저 누른 연산부터 차례로 계산, 결과는 소수 9자리에서 반올림(0.1+0.2), 0으로 나누면 "오류".
## 위 작은 줄에 앞의 값과 연산. Godot판: 키보드로도 입력.

var display: Label
var history: Label
var entry := "0"
var acc = null        # 앞의 값 (float)
var op := ""
var fresh := true     # 다음 숫자가 새로 시작


func _ready() -> void:
	var v := UI.app_root(self, 10, 6)
	var screen := PanelContainer.new()
	screen.add_theme_stylebox_override("panel", UI.box(UI.DISPLAY, 10))
	v.add_child(screen)
	var sv := VBoxContainer.new()
	screen.add_child(sv)
	history = UI.label(" ", 14, UI.DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	display = UI.label("0", 30, UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	display.clip_text = true
	sv.add_child(history)
	sv.add_child(display)
	var g := GridContainer.new()
	g.columns = 4
	g.size_flags_vertical = Control.SIZE_EXPAND_FILL
	g.size_flags_stretch_ratio = 4
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	v.add_child(g)
	var bottom := HBoxContainer.new()
	bottom.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bottom.add_theme_constant_override("separation", 6)
	v.add_child(bottom)
	for k in ["C", "←", ".", "÷", "7", "8", "9", "×", "4", "5", "6", "−", "1", "2", "3", "+", "0", "="]:
		var col := UI.BUTTON
		if k in ["÷", "×", "−", "+"]:
			col = UI.BUTTON_OP
		elif k == "=":
			col = UI.BUTTON_EQ
		elif k == "C":
			col = UI.BUTTON_CLEAR
		var b := UI.button(k, col, 19)
		b.name = "Key" + str(k.unicode_at(0))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		b.pressed.connect(press.bind(k))
		(bottom if k in ["0", "="] else g).add_child(b)
	focus_mode = Control.FOCUS_ALL


func on_focus() -> void:
	grab_focus()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		var map := {KEY_ENTER: "=", KEY_KP_ENTER: "=", KEY_BACKSPACE: "←", KEY_ESCAPE: "C", KEY_DELETE: "C"}
		var ch := char(event.unicode) if event.unicode > 0 else ""
		var k := ""
		if map.has(event.keycode):
			k = map[event.keycode]
		elif ch in ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "."]:
			k = ch
		elif ch in ["+", "-", "*", "/", "="]:
			k = {"+": "+", "-": "−", "*": "×", "/": "÷", "=": "="}[ch]
		if k != "":
			press(k)
			accept_event()


func press(k: String) -> void:
	Audio.sfx("tap")
	match k:
		"C":
			entry = "0"
			acc = null
			op = ""
			fresh = true
		"←":
			if entry == "오류" or fresh:
				entry = "0"
			else:
				entry = entry.substr(0, entry.length() - 1)
				if entry == "" or entry == "-":
					entry = "0"
		".":
			if fresh or entry == "오류":
				entry = "0."
				fresh = false
			elif not entry.contains("."):
				entry += "."
		"+", "−", "×", "÷":
			if entry == "오류":
				return
			if acc != null and not fresh:
				_apply()
				if entry == "오류":
					_show()
					return
			else:
				acc = entry.to_float()
			acc = entry.to_float()
			op = k
			fresh = true
		"=":
			if acc != null and op != "" and entry != "오류":
				var shown := "%s %s %s =" % [fmt(acc), op, entry]
				_apply()
				history.text = shown
				acc = null
				op = ""
				fresh = true
				_show(false)
				return
		_:
			if fresh or entry == "0" or entry == "오류":
				entry = k
				fresh = false
			elif entry.length() < 15:
				entry += k
	_show()


func _apply() -> void:
	var b := entry.to_float()
	var r: float
	match op:
		"+":
			r = acc + b
		"−":
			r = acc - b
		"×":
			r = acc * b
		"÷":
			if b == 0:
				entry = "오류"
				acc = null
				op = ""
				return
			r = acc / b
		_:
			r = b
	entry = fmt(r)
	acc = r


static func fmt(x: float) -> String:
	var r := snappedf(x, 0.000000001)
	if absf(r - roundf(r)) < 1e-12 and absf(r) < 1e15:
		return str(int(roundf(r)))
	var s := String.num(r, 9)
	if s.contains("."):
		s = s.rstrip("0").rstrip(".")
	return s


func _show(update_history := true) -> void:
	display.text = entry
	if update_history:
		history.text = ("%s %s" % [fmt(acc), op]) if acc != null and op != "" else " "


func value() -> String:
	return entry
