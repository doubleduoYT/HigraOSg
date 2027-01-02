class_name SetupWizard
extends Control
## 처음 시작 설정: 이름 → 테마·강조색 → 바탕화면 → 잠금 방식 → HGAI 모델 → 다 됐어요.
## 단계마다 건너뛰기·뒤로 가기, 위쪽 점으로 진행 표시. 고르는 즉시 설정에 들어가 미리 보인다.
## 처음 켤 때(부팅 화면의 언어 고르기 뒤)와 설정 › 정보 › "처음 설정 다시 하기"에서 연다.

signal done

const STEPS := ["name", "theme", "wallpaper", "lock", "hgai", "finish"]
var step := 0
var _dots: HBoxContainer
var _body: VBoxContainer
var _page: VBoxContainer
var _moving: Tween
var _title: Label
var _sub: Label
var _back: Button
var _next: Button
var _name_edit: LineEdit
## 잠금 단계: PIN을 두 번 받는다
var _pin_first := ""
var _lock_pick := "swipe"
var _lock_msg: Label


func _ready() -> void:
	name = "SetupWizard"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := TextureRect.new()
	bg.name = "Bg"
	bg.texture = UI.wallpaper_blur()
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.05, 0.12, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var w := minf(UI.stage.x - 40, 560)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	root.position = Vector2((UI.stage.x - w) / 2.0, 22)
	root.size = Vector2(w, UI.stage.y - 44)
	add_child(root)
	_dots = HBoxContainer.new()
	_dots.name = "Dots"
	_dots.alignment = BoxContainer.ALIGNMENT_CENTER
	_dots.add_theme_constant_override("separation", 8)
	_dots.custom_minimum_size.y = 14
	root.add_child(_dots)
	# 단계 점: 한 번만 만들고 색·길이만 바꾼다 (지금 단계는 길쭉하게)
	for i in STEPS.size():
		var d := Panel.new()
		d.name = "Dot%d" % i
		d.custom_minimum_size = Vector2(8, 8)
		d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_dots.add_child(d)
	# 넘길 때 옆으로 미끄러지는 판 (Control 안이라 컨테이너가 자리를 되돌리지 않음)
	var holder := Control.new()
	holder.name = "PageHolder"
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.clip_contents = true
	root.add_child(holder)
	_page = VBoxContainer.new()
	_page.name = "Page"
	_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_page.add_theme_constant_override("separation", 10)
	holder.add_child(_page)
	_title = UI.wlabel("", 26, UI.ON_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	_page.add_child(_title)
	_sub = UI.wlabel("", 15, UI.ON_DARK_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_page.add_child(_sub)
	_body = VBoxContainer.new()
	_body.alignment = BoxContainer.ALIGNMENT_CENTER
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 10)
	_page.add_child(_body)
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 10)
	root.add_child(nav)
	_back = UI.button("뒤로", UI.BUTTON, 16, 12)
	_back.name = "Back"
	_back.custom_minimum_size = Vector2(100, 42)
	_back.pressed.connect(back)
	nav.add_child(_back)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav.add_child(gap)
	var skip := UI.button("건너뛰기", UI.BUTTON, 16, 12)
	skip.name = "Skip"
	skip.custom_minimum_size = Vector2(100, 42)
	skip.pressed.connect(next)
	nav.add_child(skip)
	_next = UI.button("다음", UI.BUTTON_OP, 16, 12)
	_next.name = "Next"
	_next.custom_minimum_size = Vector2(110, 42)
	_next.pressed.connect(confirm)
	nav.add_child(_next)
	_show()
	if UI.anim_enabled:
		modulate.a = 0.0
		create_tween().tween_property(self, "modulate:a", 1.0, 0.35)


func current() -> String:
	return STEPS[step]


## 다음: 지금 단계의 입력을 받아들이고 넘어감
func confirm() -> void:
	match current():
		"name":
			UI.user_name = _name_edit.text
		"lock":
			if _lock_pick != "swipe" and UI.lock_mode != _lock_pick:
				_lock_msg.text = tr("PIN이나 패턴을 먼저 정하세요")
				return
		"finish":
			finish()
			return
	next()


## 건너뛰기: 바꾸지 않고 다음 단계로
func next() -> void:
	if current() == "finish":
		finish()
		return
	_go(step + 1)


func back() -> void:
	if step > 0:
		_go(step - 1)


## 단계 넘기기: 지금 판이 옆으로 밀려 사라지고 새 판이 반대쪽에서 들어온다 (뒤로는 반대 방향)
func _go(i: int) -> void:
	Audio.sfx("tap")
	var to := clampi(i, 0, STEPS.size() - 1)
	if to == step:
		return
	var dir := 1.0 if to > step else -1.0
	step = to
	_update_dots(true)
	if _moving and _moving.is_valid():
		_moving.kill()
	if not UI.fancy():
		_page.position.x = 0
		_page.modulate.a = 1.0
		_show()
		return
	var d := 60.0
	_moving = create_tween()
	_moving.set_parallel(true)
	_moving.tween_property(_page, "position:x", -d * dir, UI.anim_time(0.14)).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	_moving.tween_property(_page, "modulate:a", 0.0, UI.anim_time(0.14))
	_moving.chain().tween_callback(func():
		_show()
		_page.position.x = d * dir)
	_moving.chain().tween_property(_page, "position:x", 0.0, UI.anim_time(0.24)).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_moving.parallel().tween_property(_page, "modulate:a", 1.0, UI.anim_time(0.2))


## 점 색·길이 (지금 단계는 길쭉한 강조색, 지난 단계는 강조색 점)
func _update_dots(animate := false) -> void:
	for i in _dots.get_child_count():
		var d: Panel = _dots.get_child(i)
		var on := i == step
		var c: Color = UI.ACCENT if i <= step else Color(UI.ON_DARK_DIM, 0.6)
		d.add_theme_stylebox_override("panel", UI.box(c, 4, Color(1, 1, 1, 0.18), 1))
		var w := 22.0 if on else 8.0
		if animate and UI.fancy():
			create_tween().tween_property(d, "custom_minimum_size:x", w, UI.anim_time(0.2)).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		else:
			d.custom_minimum_size.x = w


func finish() -> void:
	UI.setup_done = true
	UI.save_settings()
	done.emit()
	var d := 0.35 if UI.anim_enabled else 0.0
	var t := create_tween()
	t.tween_property(self, "modulate:a", 0.0, d)
	t.tween_callback(queue_free)


func _show() -> void:
	_update_dots()
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	_back.disabled = step == 0
	_next.text = tr("시작하기") if current() == "finish" else tr("다음")
	_next.get_parent().get_node("Skip").visible = current() != "finish"
	call("_step_" + current())


func _step_name() -> void:
	_title.text = tr("이름이 뭐예요?")
	_sub.text = tr("환영 화면과 셸에 보여요. 16자까지")
	_name_edit = LineEdit.new()
	_name_edit.name = "NameEdit"
	_name_edit.text = "" if UI.user_name == "guest" else UI.user_name
	_name_edit.placeholder_text = "guest"
	_name_edit.max_length = 16
	_name_edit.custom_minimum_size = Vector2(280, 46)
	_name_edit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_name_edit.add_theme_font_size_override("font_size", 20)
	_name_edit.text_submitted.connect(func(_t): confirm())
	_body.add_child(_name_edit)


func _choice_row(items: Array, selected: int, on_pick: Callable, prefix: String) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	for i in items.size():
		var b := UI.button(items[i], UI.BUTTON_OP if i == selected else UI.BUTTON, 15, 12)
		b.name = prefix + str(i)
		b.custom_minimum_size = Vector2(96, 40)
		b.pressed.connect(func():
			on_pick.call(i)
			_show())
		row.add_child(b)
	return row


func _step_theme() -> void:
	_title.text = tr("색을 골라요")
	_sub.text = tr("고르면 바로 바뀌어요. 나중에 설정 › 화면에서도 바꿀 수 있어요")
	_body.add_child(UI.wlabel("테마", 15, UI.ON_DARK_DIM, HORIZONTAL_ALIGNMENT_CENTER))
	_body.add_child(_choice_row(UI.THEMES.map(func(t): return tr(t[0])), UI.theme, func(i): UI.theme = i, "Theme_"))
	_body.add_child(UI.wlabel("강조색", 15, UI.ON_DARK_DIM, HORIZONTAL_ALIGNMENT_CENTER))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	for i in UI.ACCENTS.size():
		var b := Button.new()
		b.name = "Accent_" + str(i)
		b.custom_minimum_size = Vector2(44, 44)
		b.tooltip_text = tr(UI.ACCENTS[i][0])
		var col := Color(UI.ACCENTS[i][1])
		b.add_theme_stylebox_override("normal", UI.box(col, 22, Color.WHITE if i == UI.accent else Color(0, 0, 0, 0), 3))
		b.add_theme_stylebox_override("hover", UI.box(col.lightened(0.15), 22, Color.WHITE if i == UI.accent else Color(0, 0, 0, 0), 3))
		b.add_theme_stylebox_override("pressed", UI.box(col.darkened(0.1), 22))
		b.pressed.connect(func():
			UI.accent = i
			_show())
		row.add_child(b)
	_body.add_child(row)


func _step_wallpaper() -> void:
	_title.text = tr("바탕화면")
	_sub.text = tr("내 그림은 설정 › 화면에서 넣을 수 있어요")
	var grid := HFlowContainer.new()
	grid.alignment = FlowContainer.ALIGNMENT_CENTER
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	for i in UI.WALLPAPERS.size():
		var w: Array = UI.WALLPAPERS[i]
		var b := Button.new()
		b.name = "Wall_" + str(i)
		b.custom_minimum_size = Vector2(128, 72)
		b.tooltip_text = tr(w[0])
		var sel := i == UI.wallpaper
		b.add_theme_stylebox_override("normal", UI.box(UI.NIGHT, 16, UI.ACCENT if sel else Color(1, 1, 1, 0.2), 3 if sel else 1))
		b.add_theme_stylebox_override("hover", UI.box(UI.NIGHT.lightened(0.1), 16, UI.ACCENT, 2))
		if w[1] != "":
			var tr_ := TextureRect.new()
			tr_.texture = load(w[1])
			tr_.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr_.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			tr_.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			tr_.offset_left = 4; tr_.offset_top = 4; tr_.offset_right = -4; tr_.offset_bottom = -4
			tr_.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(tr_)
		else:
			b.text = tr(w[0])
		b.pressed.connect(func():
			UI.wallpaper = i
			get_node("Bg").texture = UI.wallpaper_blur()
			_show())
		grid.add_child(b)
	_body.add_child(grid)


func _step_lock() -> void:
	_title.text = tr("잠금 방식")
	_sub.text = tr("HigraOSg 안에서만 쓰는 잠금이에요. 진짜 보안은 아니에요")
	if UI.lock_mode != "swipe":
		_lock_pick = UI.lock_mode
	var names := ["밀어서 풀기", "PIN", "패턴"]
	var modes := ["swipe", "pin", "pattern"]
	_body.add_child(_choice_row(names.map(func(n): return tr(n)), modes.find(_lock_pick), func(i):
		_lock_pick = modes[i]
		_pin_first = ""
		if _lock_pick == "swipe":
			UI.set_lock("swipe", ""), "Lock_"))
	_lock_msg = UI.wlabel("", 14, UI.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	if _lock_pick == "pin":
		var pad := PinPad.new()
		pad.name = "Pin"
		pad.compact = UI.stage.y < 700
		_body.add_child(pad)
		pad.set_title(tr("PIN을 한 번 더 입력하세요") if _pin_first != "" else tr("새 PIN (4–6자리)"))
		pad.entered.connect(func(c: String): set_pin(c))
		if UI.lock_mode == "pin" and _pin_first == "":
			_lock_msg.text = tr("PIN이 정해져 있어요. 바꾸려면 새로 입력하세요")
	elif _lock_pick == "pattern":
		var pp := PatternPad.new()
		pp.name = "Pattern"
		pp.custom_minimum_size = Vector2(180, 180) if UI.stage.y < 700 else Vector2(240, 240)
		pp.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		pp.entered.connect(func(c: String): set_pattern(c))
		_body.add_child(pp)
		_lock_msg.text = tr("패턴을 한 번 더 그리세요") if _pin_first != "" else (
			tr("패턴이 정해져 있어요. 바꾸려면 새로 그리세요") if UI.lock_mode == "pattern" else tr("점을 4개 이상 이어 그리세요"))
	_body.add_child(_lock_msg)


## PIN 두 번 입력 (시험에서도 부름)
func set_pin(c: String) -> void:
	_confirm_code("pin", c)


func set_pattern(c: String) -> void:
	_confirm_code("pattern", c)


func _confirm_code(mode: String, c: String) -> void:
	if _pin_first == "":
		_pin_first = c
		_show()
		return
	if c == _pin_first:
		UI.set_lock(mode, c)
		_pin_first = ""
		_show()
		_lock_msg.text = tr("정했어요") + " ✓"
	else:
		_pin_first = ""
		_show()
		_lock_msg.text = tr("서로 달라요. 처음부터 다시")


func _step_hgai() -> void:
	_title.text = "HGAI"
	_sub.text = tr("HGAIMeow 모델로 대화해요. 끄면 간단한 규칙만 써서 가볍고 빨라요")
	var ch := TextureRect.new()
	ch.texture = load("res://assets/entry/hgai_char.png")
	ch.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ch.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ch.custom_minimum_size = Vector2(200, 130 if UI.stage.y < 600 else 200)
	ch.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_body.add_child(ch)
	_body.add_child(_choice_row([tr("모델 켜기"), tr("규칙만")], 0 if UI.hgai_model else 1, func(i): UI.hgai_model = i == 0, "Hgai_"))


func _step_finish() -> void:
	_title.text = tr("다 됐어요!")
	_sub.text = tr("모든 설정은 나중에 설정 앱에서 바꿀 수 있어요")
	var lock_names := {"swipe": "밀어서 풀기", "pin": "PIN", "pattern": "패턴"}
	var lines := [
		"%s: %s" % [tr("이름"), UI.user_name],
		"%s: %s · %s" % [tr("테마"), tr(UI.THEMES[UI.theme][0]), tr(UI.ACCENTS[UI.accent][0])],
		"%s: %s" % [tr("바탕화면"), tr(UI.WALLPAPERS[UI.wallpaper][0]) if UI.wallpaper < UI.WALLPAPERS.size() else tr("내 그림")],
		"%s: %s" % [tr("잠금"), tr(lock_names[UI.lock_mode])],
		"HGAI: %s" % (tr("모델") if UI.hgai_model else tr("규칙만")),
	]
	var l := UI.wlabel("\n".join(lines), 17, UI.ON_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	l.name = "Summary"
	_body.add_child(l)
