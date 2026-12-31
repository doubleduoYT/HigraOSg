class_name ChargeIcon
extends Control
## 충전 아이콘 (엔트리판 home chargeIcon): 홈이 열리면 왼쪽에서 미끄러져 들어오고, 누르는 동안 작아지며 반투명,
## 손을 떼면 chargingStarted 소리와 함께 화면 전체 충전 애니메이션(57장, 엔트리판 0001_0.png9)을 한 번 튼다.
## 음악이 재생 중이면 낮은 음 세기(Audio.bands[0])에 맞춰 위아래로 튄다(엔트리판 `음악 박자 세기`).

const HOME := Vector2(-200, 45)      # 엔트리 좌표
const SIZE := 120.0                  # 엔트리 60 (366 × 0.164)
const PRESSED := 80.0                # 엔트리 40
const FRAMES := 57
const FPS := 60.0                    # 엔트리는 한 틱에 한 장

var beat := 0.0                      # 음악 박자 세기 (0이면 가만히)
var _pressed := false
var _cur := SIZE
var _anim: TextureRect
var _frames: Array[Texture2D] = []
var _frame := -1.0
var _sound: AudioStreamPlayer
var _base_y := 0.0


func _home() -> Vector2:
	return UI.portrait_pick(HOME, Vector2(-80, 40))


func _ready() -> void:
	size = Vector2(SIZE, SIZE)
	pivot_offset = size / 2.0
	var c := UI.entry(_home().x, _home().y)
	_base_y = c.y - SIZE / 2.0
	position = Vector2((-SIZE if UI.portrait else UI.entry(-300, 0).x) - SIZE / 2.0, _base_y)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var pic := TextureRect.new()
	pic.texture = preload("res://assets/entry/charge_icon.png")
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_SCALE
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(pic)
	slide_in()
	for i in FRAMES:
		_frames.append(load("res://assets/entry/charge/%02d.png" % (i + 1)))
	_sound = AudioStreamPlayer.new()
	_sound.stream = preload("res://assets/entry/sounds/charging_started.mp3")
	add_child(_sound)


## 충전 애니메이션을 그릴 층 (main이 맨 위에 만들어 준다)
## 왼쪽 밖에서 미끄러져 들어옴 (처음, 그리고 홈 시작 애니메이션마다)
func slide_in() -> void:
	var c := UI.entry(_home().x, _home().y)
	position.x = (-SIZE if UI.portrait else UI.entry(-300, 0).x) - SIZE / 2.0
	var t := create_tween().set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "position:x", c.x - SIZE / 2.0, 0.6 if UI.anim_enabled else 0.0)


func set_overlay(layer: TextureRect) -> void:
	_anim = layer
	_anim.visible = false


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pressed = true
		elif _pressed:
			_pressed = false
			if Rect2(Vector2.ZERO, size).has_point(event.position):
				play_charge()
		accept_event()


func play_charge() -> void:
	_sound.play()
	if _anim:
		_frame = 0.0
		_anim.texture = _frames[0]
		_anim.visible = true


func _process(delta: float) -> void:
	# 누르면 40, 떼면 60으로 (1/5씩 다가감, 엔트리판과 같음)
	var target := PRESSED if _pressed else SIZE
	_cur += (target - _cur) * minf(1.0, delta * 60.0 / 5.0)
	scale = Vector2.ONE * (_cur / SIZE)
	modulate.a = 0.5 if _pressed else 1.0
	if beat > 0.0:
		position.y = lerpf(position.y, _base_y - beat * 1.9, minf(1.0, delta * 60.0 / 2.7))
		scale = Vector2.ONE * (_cur / SIZE) * (1.0 + beat * 0.012)
	else:
		position.y = lerpf(position.y, _base_y, minf(1.0, delta * 60.0 / 3.0))
	if _frame >= 0.0 and _anim:
		_frame += delta * FPS
		if _frame >= FRAMES:
			_frame = -1.0
			_anim.visible = false
		else:
			_anim.texture = _frames[int(_frame)]


func playing() -> bool:
	return _frame >= 0.0
