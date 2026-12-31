class_name BootScreen
extends Control
## 부팅 → 환영 (엔트리판 boot·welcome 장면). 부팅은 엔트리판과 똑같이 60프레임/초로 한 프레임씩 계산한다:
##   1) HGLogo(무지개 HG, 지름 60): 50프레임 동안 나타나고(투명도 −2씩) 2초 있다가 20프레임 동안 사라짐(+5씩) → `boot`
##   2) logo1(파란 HG OS, 크기 100): 부팅 소리, 180°에서 매 프레임 (0 − 회전)/25 씩 돌아 0.5° 아래면 0°,
##      크기 1에서 매 프레임 (100 − 크기)/25 씩 커지고 투명도는 크기/25 씩 줄어듦. 크기가 100이 되면 `powerOn`
##   3) 로딩 막대(ldBar1, y −80, 배율 0.2): 숨은 엔트리봇 x가 0에서 (100 − x)/30 씩 가고 막대는 그 반올림 %를 보임.
##      10프레임 나타남 · 115프레임 그대로 · 25프레임 사라짐 → welcome
## (엔트리 좌표 1 = Godot 2픽셀, 크기 = (너비·배율 + 높이·배율)/2, 소수 첫째 자리로 읽음) 끝나면 환영 화면 "Welcome to HigraOSg / guest님, 반가워요! / > Swipe to start" — 위로 밀거나
## 누르거나 Space·Enter를 누르면 `finished`.

signal finished
signal swipe(progress: float)    # 환영 화면을 옆으로 미는 정도 0–1 (홈 시작 애니메이션이 따라감)

const FPS := 60.0
const HG_IN := 50
const HG_HOLD := 120       # 2초
const HG_OUT := 20
const BAR_FRAMES := [10, 115, 25]
const LOGO_W := 400.0       # logo1 그림 400×371, 크기 100 = 배율 200/771
const LOGO_H := 371.0
const TRACK := preload("res://assets/entry/ldbar_track.png")
const FILL := preload("res://assets/entry/ldbar_fill.png")

var progress := 0.0
var stage := "boot"     # boot · welcome · done
var _logo: TextureRect       # logo1 (HG OS)
var _hg: TextureRect         # HGLogo (무지개)
var _phase := ""             # hg · logo · bar
var _frame := 0
var _acc := 0.0
var _size := 1.0             # logo1의 엔트리 크기
var _rot := 180.0
var _rot_done := false
var _alpha := 0.0            # 엔트리 투명도 효과 (1 − 투명도/100), 자르지 않음
var _bot_x := 0.0            # 숨은 엔트리봇 x
var _wsize := 400.0          # welcome 바탕(bg6) 크기
var _fade: ColorRect         # welcome 위 검은 판(fade2)
## welcome 글: [글, 글꼴 크기(목표 크기에 비례), 시작 y, 목표 y, 목표 크기, 늦게 시작(프레임)] (엔트리 좌표)
const TEXTS := [["Welcome to HigraOSg", 42, 150.0, 75.0, 140.0, 3],
		["%s님, 반가워요!", 30, 150.0, 50.0, 100.0, 0],
		["> Swipe to start", 21, -150.0, -90.0, 70.0, 0]]
var _texts: Array[Label] = []
var _tsize: Array[float] = []
var _ty: Array[float] = []
var _bar: Control
var _welcome: Control
var _hint: Label
var _press := Vector2.INF
var _drag := 0.0                 # 옆으로 민 거리 (오른쪽 +, 왼쪽 −)
var _wp: TextureRect
var _night: ColorRect
const SWIPE_FULL := 260.0
const SWIPE_GO := 90.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	var black := ColorRect.new()
	black.name = "Black"
	black.color = Color.BLACK
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(black)
	_hg = TextureRect.new()
	_hg.name = "HGLogo"
	_hg.texture = preload("res://assets/entry/hg_logo.png")
	_hg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hg.size = Vector2(120, 120)            # 960 × 0.0625 = 60 → 120
	_hg.position = UI.stage / 2.0 - Vector2(60, 60)
	_hg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hg)
	_logo = TextureRect.new()
	_logo.name = "BootLogo"
	_logo.texture = preload("res://assets/entry/boot_logo.png")
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.size = Vector2(LOGO_W, LOGO_H)
	_logo.position = UI.stage / 2.0 - _logo.size / 2.0
	_logo.pivot_offset = _logo.size / 2.0
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_logo)
	_bar = Control.new()
	_bar.name = "LoadingBar"
	_bar.size = Vector2(772, 64) * 0.4      # 막대 772×64, 배율 0.2 → Godot ×2
	_bar.position = Vector2(UI.stage.x / 2.0, UI.stage.y / 2.0 + 160) - _bar.size / 2.0
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.draw.connect(_draw_bar)
	add_child(_bar)

	_fade = ColorRect.new()
	_fade.name = "Fade"
	_fade.color = Color.BLACK
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.hide()
	add_child(_fade)
	_welcome = Control.new()
	_welcome.name = "Welcome"
	_welcome.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_welcome.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_welcome.modulate.a = 0.0
	_welcome.visible = false
	add_child(_welcome)
	_night = ColorRect.new()
	_night.color = UI.NIGHT
	_night.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_night.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_welcome.add_child(_night)
	var wp := TextureRect.new()
	_wp = wp
	wp.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wp.stretch_mode = TextureRect.STRETCH_SCALE
	wp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_welcome.add_child(wp)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.35)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_welcome.add_child(dim)
	# 글 셋: 엔트리판처럼 크기 1000에서 매 프레임 (목표 − 지금)/15 씩 목표 크기·자리로 (150프레임)
	for d in TEXTS:
		var l := UI.wlabel(d[0], d[1], UI.ON_DARK, HORIZONTAL_ALIGNMENT_CENTER)
		l.size = Vector2(UI.stage.x, d[1] * 1.7)
		l.pivot_offset = l.size / 2.0
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_welcome.add_child(l)
		_texts.append(l)
	_hint = _texts[2]
	_hint.name = "SwipeHint"
	_hint.material = preload("res://scripts/shimmer.tres")   # 반짝이는 띠가 지나감


## 부팅 시작 (처음 켤 때, 다시 시작, 전원 끈 뒤 켤 때)
func start() -> void:
	show()
	move_to_front()
	grab_focus()
	stage = "boot"
	progress = 0.0
	_welcome.visible = false
	_welcome.modulate.a = 0.0
	get_node("Black").show()
	_hg.show()
	_hg.modulate.a = 0.0
	_fade.hide()
	_wp.scale = Vector2.ONE
	_logo.hide()
	_bar.hide()
	_bar.modulate.a = 1.0
	_phase = "hg"
	_frame = 0
	_acc = 0.0


func _process(delta: float) -> void:
	if _phase == "":
		return
	_acc = minf(_acc + delta, 0.25)
	while _acc >= 1.0 / FPS and _phase != "":
		_acc -= 1.0 / FPS
		_step()


## 엔트리 한 프레임
func _step() -> void:
	_frame += 1
	match _phase:
		"hg":
			if _frame <= HG_IN:
				_hg.modulate.a = _frame * 0.02
			elif _frame > HG_IN + HG_HOLD:
				_hg.modulate.a = 1.0 - (_frame - HG_IN - HG_HOLD) * 0.05
				if _frame >= HG_IN + HG_HOLD + HG_OUT:
					_hg.hide()
					_start_logo()
		"welcome":
			_welcome_frame()
		"logo":
			_logo_frame()
			if _r1(_size) >= 100.0:
				_start_bar()
		"bar":
			_logo_frame()
			var f := _frame
			var shown := roundf(_bot_x)
			_bot_x += (100.0 - _bot_x) / 30.0
			progress = shown / 100.0
			var a: float = _bar.modulate.a
			if f <= BAR_FRAMES[0]:
				a = f / float(BAR_FRAMES[0])
			elif f > BAR_FRAMES[0] + BAR_FRAMES[1]:
				a = 1.0 - (f - BAR_FRAMES[0] - BAR_FRAMES[1]) / float(BAR_FRAMES[2])
			_bar.modulate.a = clampf(a, 0.0, 1.0)
			_bar.queue_redraw()
			if f >= BAR_FRAMES[0] + BAR_FRAMES[1] + BAR_FRAMES[2]:
				_phase = ""
				_to_welcome()


## `boot` 신호: logo1이 180°에서 돌며 크기 1에서 커진다
func _start_logo() -> void:
	_phase = "logo"
	_frame = 0
	_size = 1.0      # 크기 0으로 정하기 → 엔트리는 1보다 작게 하지 않음
	_rot = 180.0
	_rot_done = false
	_alpha = 0.0
	_logo.show()
	_apply_logo()
	Audio.play_file("res://assets/entry/sounds/boot2.mp3")   # 엔트리판 v0.4.7 bootsound2


func _logo_frame() -> void:
	if not _rot_done:
		if _rot <= 0.5:
			_rot = 0.0
			_rot_done = true
		else:
			_rot += (0.0 - _rot) / 25.0
	if _r1(_size) < 100.0:
		var s := _r1(_size)
		_alpha += s / 2500.0
		_size += (100.0 - s) / 25.0
	_apply_logo()


func _apply_logo() -> void:
	var k := _size * 2.0 / (LOGO_W + LOGO_H) * 2.0   # 엔트리 배율 × 2 (Godot 픽셀)
	_logo.scale = Vector2(k, k)
	_logo.rotation_degrees = _rot
	_logo.modulate.a = clampf(_alpha, 0.0, 1.0)


## `powerOn`: 로딩 막대
func _start_bar() -> void:
	_phase = "bar"
	_frame = 0
	_bot_x = 0.0
	progress = 0.0
	_bar.modulate.a = 0.0
	_bar.show()
	_bar.queue_redraw()


static func _r1(v: float) -> float:
	return snappedf(v, 0.1)


func _to_welcome() -> void:
	if stage != "boot":
		return
	if UI.first_run:
		_show_language_picker()
		return
	if not UI.setup_done:
		show_setup()
		return
	stage = "welcome"
	_wp.texture = UI.wallpaper_blur()   # 홈과 같은 바탕화면을 흐리게
	_wp.visible = _wp.texture != null
	_drag = 0.0
	_welcome.position = Vector2.ZERO
	_welcome.visible = true
	get_node("Black").hide()   # 밀 때 뒤의 홈이 비쳐 보이게
	_hg.hide()
	_bar.hide()
	# 엔트리판 welcome 장면 시작: 화면은 곧바로 바뀌고, 그 위의 검은 판(fade2)이 50프레임 동안 걷히고,
	# 로고(logo2)는 매 프레임 크기 ×0.9로 작아지며 투명도 (100 − 크기)/10 씩 사라지고(크기 1 이하까지),
	# 바탕(bg6)은 크기 500에서 (400 − 크기)/10 씩 100프레임 동안 줄어든다.
	_welcome.modulate.a = 1.0
	_fade.color.a = 1.0
	_fade.show()
	move_child(_fade, -1)
	move_child(_logo, -1)
	_wsize = 500.0
	_wp.pivot_offset = UI.stage / 2.0
	_alpha = 1.0
	_tsize = [1000.0, 1000.0, 1000.0]
	_ty = [TEXTS[0][2], TEXTS[1][2], TEXTS[2][2]]
	_texts[1].text = tr(TEXTS[1][0]) % UI.user_name   # 설정 › 사용자 이름
	_apply_welcome()
	_phase = "welcome"
	_frame = 0


func _welcome_frame() -> void:
	if _frame <= 50:
		_fade.color.a = 1.0 - _frame * 0.02
	if _logo.visible:
		var s := _r1(_size)
		if s <= 1.0:
			_logo.hide()
		else:
			_alpha -= (100.0 - s) / 1000.0
			_size += (0.0 - s) / 10.0
			_apply_logo()
	if _frame <= 100:
		_wsize += (400.0 - _r1(_wsize)) / 10.0
	for i in 3:
		var d: Array = TEXTS[i]
		var f: int = _frame - d[5]
		if f >= 1 and f <= 150:
			_ty[i] += (d[3] - _ty[i]) / 15.0
			_tsize[i] += (d[4] - _r1(_tsize[i])) / 15.0
	_apply_welcome()
	if _frame >= 153 and not _logo.visible:
		_fade.hide()
		_phase = ""


func _apply_welcome() -> void:
	_wp.scale = Vector2.ONE * (_wsize / 400.0)
	for i in _texts.size():
		var l := _texts[i]
		l.scale = Vector2.ONE * (_tsize[i] / TEXTS[i][4])
		l.position = UI.entry(0, _ty[i]) - l.size / 2.0


## 시험·건너뛰기: 바로 환영 화면으로
var _picker: Control


## 처음 켰을 때: 언어 고르기 (기기 언어가 미리 골라져 있음). 고르면 환영 화면으로
func _show_language_picker() -> void:
	if _picker:
		return
	_picker = Control.new()
	_picker.name = "LanguagePicker"
	_picker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_picker)
	var bg := ColorRect.new()
	bg.color = Color("#0c1226")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_picker.add_child(bg)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 12)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_picker.add_child(v)
	var title := UI.wlabel("언어 · Language · 言語 · 语言", 28, UI.ON_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	v.add_child(title)
	var sub := UI.wlabel("나중에 설정 › 언어에서 바꿀 수 있어요", 15, UI.ON_DARK_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(sub)
	for l in I18n.LANGUAGES:
		var b := UI.button(l[1], UI.BUTTON_OP if l[0] == UI.language else UI.BUTTON, 22, 14)
		b.name = "Lang_" + l[0]
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.custom_minimum_size = Vector2(260, 52)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var code: String = l[0]
		b.pressed.connect(pick_language.bind(code))
		v.add_child(b)
	if UI.anim_enabled:
		_picker.modulate.a = 0.0
		create_tween().tween_property(_picker, "modulate:a", 1.0, 0.4)


func pick_language(code: String) -> void:
	UI.first_run = false
	UI.language = code   # 저장도 됨
	UI.save_settings()
	Audio.sfx("tap")
	var p := _picker
	_picker = null
	if UI.anim_enabled:
		var t := create_tween()
		t.tween_property(p, "modulate:a", 0.0, 0.3)
		t.tween_callback(p.queue_free)
	else:
		p.queue_free()
	_to_welcome()


var wizard: SetupWizard


## 처음 시작 설정 (언어 고르기 뒤). 마치면 환영 화면으로
func show_setup() -> void:
	if wizard:
		return
	wizard = SetupWizard.new()
	add_child(wizard)
	wizard.done.connect(func():
		wizard = null
		_to_welcome())


func skip_boot() -> void:
	progress = 1.0
	_to_welcome()


## 환영 화면을 끝내고 홈으로. `finished`는 곧바로 보내서 홈 시작 애니메이션이 화면이 걷히는 동안 돈다.
func finish() -> void:
	if stage != "welcome":
		return
	stage = "done"
	Audio.play_file("res://assets/entry/sounds/boot.mp3")   # 홈으로 들어갈 때 예전 부팅음 (엔트리판 v0.4.3e bootSound)
	finished.emit()
	var d := 0.45 if UI.anim_enabled else 0.0
	var t := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "modulate:a", 0.0, d)
	var dir := -1.0 if _drag < 0.0 else 1.0   # 민 쪽으로 (그냥 눌렀으면 오른쪽)
	t.tween_property(_welcome, "position:x", dir * UI.stage.x * 0.6, d)
	t.chain().tween_callback(func():
		hide()
		modulate.a = 1.0
		_welcome.position = Vector2.ZERO)


## 밀던 손을 덜 밀고 놓으면 제자리로
func _spring_back() -> void:
	var from := _drag
	_drag = 0.0
	if not UI.anim_enabled:
		_apply_drag(0.0)
		return
	var t := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_method(_apply_drag, from, 0.0, 0.3)


func _apply_drag(dx: float) -> void:
	var p := clampf(absf(dx) / SWIPE_FULL, 0.0, 1.0)
	_welcome.position.x = dx * 0.8
	modulate.a = 1.0 - p * 0.85
	swipe.emit(p)


func _draw_bar() -> void:
	var r := Rect2(Vector2.ZERO, _bar.size)
	_bar.draw_texture_rect(TRACK, r, false)
	var w := progress * FILL.get_width()
	if w > 1:
		_bar.draw_texture_rect_region(FILL, Rect2(0, 0, r.size.x * progress, r.size.y), Rect2(0, 0, w, FILL.get_height()))


func _gui_input(event: InputEvent) -> void:
	if stage != "welcome":
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press = event.position
			_drag = 0.0
		elif _press != Vector2.INF:
			_press = Vector2.INF
			# 옆으로 충분히 밀었거나 그냥 눌렀으면 시작, 조금만 밀다 놓으면 제자리로
			if absf(_drag) >= SWIPE_GO or absf(_drag) < 6.0:
				finish()
			else:
				_spring_back()
	elif event is InputEventMouseMotion and _press != Vector2.INF:
		_drag = event.position.x - _press.x
		_apply_drag(_drag)
	elif event is InputEventKey and event.pressed and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		finish()
		accept_event()
