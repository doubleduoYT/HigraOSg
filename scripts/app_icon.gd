class_name AppIcon
extends Control
## 앱 아이콘. 1–7은 엔트리판 그림(assets/entry/icon_*.png), 8–12는 엔트리판 build.py 그림(assets/icons).
## 런처에서는 엔트리판처럼 둥근 바탕(icon_tile.png) 위에 놓는다.

signal tapped(id: int)

const TILE := preload("res://assets/entry/icon_tile.png")
const DOT := preload("res://assets/entry/dock_dot.png")

var app_id := 0
var dot := false        # 열린 앱 표시점 (엔트리판 616)
var tile := false
var _tex: Texture2D


func setup(id: int, diameter: float, on_tile := false) -> void:
	app_id = id
	tile = on_tile
	custom_minimum_size = Vector2(diameter, diameter)
	size = custom_minimum_size
	tooltip_text = Apps.app_name(id)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var info: Dictionary = Apps.LIST[id]
	if info.has("tex"):
		_tex = load("res://assets/entry/icon_%s.png" % info["tex"])
	elif info.has("icon"):
		_tex = load("res://assets/icons/icon_%s.png" % info["icon"])


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		if Rect2(Vector2.ZERO, size).has_point(event.position):
			tapped.emit(app_id)
			accept_event()


func _draw() -> void:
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
	if dot:
		draw_texture_rect(DOT, Rect2(Vector2(size.x / 2.0 - 3, size.y + 3), Vector2(6, 6)), false)


func set_dot(v: bool) -> void:
	if dot != v:
		dot = v
		queue_redraw()
