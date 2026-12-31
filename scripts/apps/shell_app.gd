extends Control
## 셸 앱 (엔트리판 셸 장면 + 622 빠른 출력). 검은 바탕 초록 글자, 고정폭 글꼴. 아래 줄에서 입력하고 Enter.
## 엔트리판에서 생긴 "긴 출력이 몇 글자만 나오다 멈춤", "다시 열면 Enter가 안 먹음" 같은 문제는 여기서는 생기지 않는다
## (출력은 한 번에 붙이고, 입력은 LineEdit 하나가 받는다).

var core := ShellCore.new()
var out: RichTextLabel
var input: LineEdit
var prompt_label: Label
var _hist_i := -1


func _ready() -> void:
	core.load_history()
	var bg := Panel.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.add_theme_stylebox_override("panel", UI.box(UI.TERMINAL_BG, 8))
	add_child(bg)

	out = RichTextLabel.new()
	out.name = "Output"
	out.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	out.offset_left = 8
	out.offset_top = 6
	out.offset_right = -8
	out.offset_bottom = -36
	out.scroll_following = true
	out.selection_enabled = true
	out.bbcode_enabled = false
	out.add_theme_font_override("normal_font", UI.mono)
	out.add_theme_font_size_override("normal_font_size", 15)
	out.add_theme_color_override("default_color", UI.TERMINAL_FG)
	add_child(out)

	prompt_label = Label.new()
	prompt_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	prompt_label.offset_left = 8
	prompt_label.offset_top = -32
	prompt_label.offset_bottom = -6
	prompt_label.add_theme_font_override("font", UI.mono)
	prompt_label.add_theme_font_size_override("font_size", 15)
	prompt_label.add_theme_color_override("font_color", UI.TERMINAL_FG)
	add_child(prompt_label)

	input = LineEdit.new()
	input.name = "Input"
	input.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	input.offset_top = -34
	input.offset_bottom = -4
	input.offset_right = -8
	input.flat = true
	input.caret_blink = true
	input.add_theme_font_override("font", UI.mono)
	input.add_theme_font_size_override("font_size", 15)
	input.add_theme_color_override("font_color", UI.TERMINAL_FG)
	input.add_theme_color_override("caret_color", UI.TERMINAL_FG)
	input.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	input.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	input.text_submitted.connect(submit)
	input.gui_input.connect(_on_key)
	add_child(input)

	core.clear_screen.connect(func(): out.clear())
	core.open_app.connect(func(id: int): UI.request_open.emit(id))
	core.power.connect(func(kind: String): UI.request_power.emit(kind))
	out.add_text(core.banner())
	_update_prompt()
	on_focus()


func _update_prompt() -> void:
	prompt_label.text = core.prompt()
	await get_tree().process_frame
	input.offset_left = 8 + prompt_label.size.x


func on_focus() -> void:
	if is_inside_tree() and input:
		input.call_deferred("grab_focus")


func submit(line: String) -> void:
	out.add_text(core.prompt() + line + "\n")
	var result := core.run(line.strip_edges())
	if result != "":
		out.add_text(result)
	input.clear()
	_hist_i = -1
	_update_prompt()


func _on_key(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_TAB:
		tab_complete()
		input.accept_event()
		return
	# 위·아래 화살표로 이전 명령 (엔트리판에는 없던 편의)
	if event is InputEventKey and event.pressed and core.history.size() > 0:
		if event.keycode == KEY_UP:
			_hist_i = core.history.size() - 1 if _hist_i < 0 else max(0, _hist_i - 1)
		elif event.keycode == KEY_DOWN and _hist_i >= 0:
			_hist_i += 1
			if _hist_i >= core.history.size():
				_hist_i = -1
				input.clear()
				input.accept_event()
				return
		else:
			return
		input.text = core.history[_hist_i]
		input.caret_column = input.text.length()
		input.accept_event()


func tab_complete() -> void:
	var r := core.complete(input.text)
	if r.hint != "":
		out.add_text(core.prompt() + input.text + "\n" + r.hint + "\n")
	input.text = r.line
	input.caret_column = input.text.length()


func text() -> String:
	return out.get_parsed_text()
