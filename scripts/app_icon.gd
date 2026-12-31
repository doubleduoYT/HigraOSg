class_name AppIcon
extends Control
## 앱 아이콘. 1–7은 엔트리판 그림(assets/entry/icon_*.png), 8–12는 엔트리판 build.py 그림(assets/icons).
## 런처에서는 엔트리판처럼 둥근 바탕(icon_tile.png) 위에 놓는다.

signal tapped(id: int)
## 길게 누르거나 오른쪽 단추: 아이콘 메뉴 (열기·독에 고정·알림)
signal menu_requested(id: int, at: Vector2)

var _press_t := -1.0
var _press_pos := Vector2.ZERO
var _long_done := false

const TILE := preload("res://assets/entry/icon_tile.png")
const DOT := preload("res://assets/entry/dock_dot.png")

var app_id := 0
var dot := false        # 열린 앱 표시점 (엔트리판 616)
var tile := false
var _tex: Texture2D
var hover_grow := false   # 독: 마우스를 올리면 커짐
var band := -1            # 음악 스펙트럼 칸 (−1이면 안 튐). 독·런처 아이콘이 음악에 맞춰 튄다
var lift := 0.0
var _hover_tw: Tween


func setup(id: int, diameter: float, on_tile := false) -> void:
	app_id = id
	tile = on_tile
	custom_minimum_size = Vector2(diameter, diameter)
	size = custom_minimum_size
	tooltip_text = Apps.app_name(id)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_tex = texture_for(id)
	if not UI.settings_changed.is_connected(_on_setting):
		UI.settings_changed.connect(_on_setting)
	pivot_offset = size / 2.0
	mouse_entered.connect(_hover.bind(true))
	mouse_exited.connect(_hover.bind(false))


func _on_setting(k: String) -> void:
	if k == "theme":
		_tex = texture_for(app_id)
		queue_redraw()


func _hover(on: bool) -> void:
	if not hover_grow or not UI.fancy():
		return
	if _hover_tw:
		_hover_tw.kill()
	pivot_offset = Vector2(size.x / 2.0, size.y)
	_hover_tw = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_hover_tw.tween_property(self, "scale", Vector2.ONE * (1.22 if on else 1.0), 0.16)


## 앱을 열 때 독 아이콘이 통통 튄다
func bounce() -> void:
	if not UI.fancy():
		return
	var y := position.y
	var t := create_tween()
	t.tween_property(self, "position:y", y - 14, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "position:y", y, 0.32).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


## 앱 그림 (창 열기 애니메이션도 씀)
static var _custom := {}


static func clear_cache() -> void:
	_custom.clear()


static func texture_for(id: int) -> Texture2D:
	var info: Dictionary = Apps.LIST[Apps.base(id)]
	# 테마 팩 아이콘 (user://theme/icons/<이름>.png)
	var nm: String = info.get("icon", info.get("tex", ""))
	if not _custom.has(nm):
		var p := ThemePack.ICON_DIR + nm + ".png"
		var img := Image.load_from_file(ProjectSettings.globalize_path(p)) if FileAccess.file_exists(p) else null
		_custom[nm] = ImageTexture.create_from_image(img) if img and not img.is_empty() else null
	if _custom[nm] != null:
		return _custom[nm]
	if info.has("tex"):
		return load("res://assets/entry/icon_%s.png" % info["tex"])
	if info.has("icon"):
		return load("res://assets/icons/icon_%s.png" % info["icon"])
	return null


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		menu_requested.emit(app_id, global_position + event.position)
		accept_event()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_press_t = 0.0
		_press_pos = event.position
		_long_done = false
	elif event is InputEventMouseMotion and _press_t >= 0.0 and event.position.distance_to(_press_pos) > 10.0:
		_press_t = -1.0
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_press_t = -1.0
		if _long_done:
			_long_done = false
			accept_event()
			return
		if Rect2(Vector2.ZERO, size).has_point(event.position):
			tapped.emit(app_id)
			accept_event()


## 시험용: 길게 누른 것처럼
func long_press() -> void:
	_long_done = true
	UI.buzz(25)
	menu_requested.emit(app_id, global_position + size / 2.0)


func _process(_d: float) -> void:
	if _press_t >= 0.0:
		_press_t += _d
		if _press_t >= UI.long_press_ms / 1000.0:
			_press_t = -1.0
			long_press()
	var v := Audio.band(band) if band >= 0 and Audio.playing and UI.fancy() else 0.0
	if absf(v - lift) > 0.005:
		lift = v
		queue_redraw()


func _draw() -> void:
	# 음악에 맞춰: 위로 뜨고 살짝 커진다 (아래 가운데 기준)
	var s := 1.0 + lift * 0.14
	draw_set_transform(Vector2(size.x * (1.0 - s) / 2.0, size.y * (1.0 - s) - lift * 12.0), 0.0, Vector2(s, s))
	var r := Rect2(Vector2.ZERO, size)
	if tile:
		draw_texture_rect(TILE, r, false)
		r = r.grow(-size.x * 0.16)
	elif Apps.LIST[app_id].has("icon"):
		# 8–12 그림은 바탕이 없어서 독에 놓일 때도 바탕을 깐다
		draw_texture_rect(TILE, r, false)
		r = r.grow(-size.x * 0.16)
	if _tex:
		draw_texture_rect(_tex, r, false)
	draw_set_transform(Vector2.ZERO)
	if dot:
		draw_texture_rect(DOT, Rect2(Vector2(size.x / 2.0 - 3, size.y + 3), Vector2(6, 6)), false)


func set_dot(v: bool) -> void:
	if dot != v:
		dot = v
		queue_redraw()
