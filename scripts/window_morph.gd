class_name WindowMorph
extends Control
## 아이콘 ↔ 창 사이를 이어 주는 모양 (창 열기·닫기·최소화·되돌리기 애니메이션).
## t = 0이면 아이콘(둥근 바탕 + 앱 그림), t = 1이면 창(몸통 + 제목 표시줄). 그 사이에서 자리·크기·모서리·색이
## 함께 바뀌어서, 아이콘이 커지며 그대로 창이 되는 것처럼 보인다. 진짜 창은 끝 무렵에 그 위로 서서히 나타난다.

const TILE := preload("res://assets/entry/icon_tile.png")
const ICON := 52.0

var app_id := 0
var from_rect := Rect2()     # 아이콘
var to_rect := Rect2()       # 창
var t := 0.0
var _tex: Texture2D
var _style := StyleBoxFlat.new()
var _bar := StyleBoxFlat.new()


func setup(id: int, icon_center: Vector2, window_rect: Rect2) -> void:
	app_id = id
	from_rect = Rect2(icon_center - Vector2(ICON, ICON) / 2.0, Vector2(ICON, ICON))
	to_rect = window_rect
	_tex = AppIcon.texture_for(id)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_style.border_color = UI.BORDER
	_style.shadow_color = Color(0, 0, 0, 0.35)
	_style.shadow_offset = Vector2(0, 5)
	_bar.bg_color = UI.TITLE


func set_t(v: float) -> void:
	t = v
	queue_redraw()


func current_rect() -> Rect2:
	# t가 1을 살짝 넘으면(스프링) 창보다 조금 커졌다 돌아온다
	var p := from_rect.position.lerp(to_rect.position, t)
	var s := from_rect.size.lerp(to_rect.size, t).max(Vector2(8, 8))
	return Rect2(p, s)


func _draw() -> void:
	var r := current_rect()
	var k := clampf(t, 0.0, 1.0)
	var body := clampf(k * 2.2, 0.0, 1.0)            # 아이콘 바탕 → 창 몸통
	var radius := lerpf(minf(r.size.x, r.size.y) * 0.5, UI.RADIUS, clampf(k * 1.6, 0.0, 1.0))
	# 아이콘의 둥근 바탕 (처음에만)
	if body < 1.0:
		draw_texture_rect(TILE, r, false, Color(1, 1, 1, 1.0 - body))
	# 창 몸통
	_style.bg_color = Color(UI.BODY, body)
	_style.border_color = Color(UI.BORDER, body)
	_style.set_border_width_all(2 if body > 0.5 else 0)
	_style.set_corner_radius_all(int(radius))
	_style.shadow_size = int(14 * k)
	draw_style_box(_style, r)
	# 제목 표시줄이 위에서 자라난다
	var bar_h := UI.TITLE_H * clampf((k - 0.25) / 0.6, 0.0, 1.0)
	if bar_h > 1.0:
		_bar.bg_color = Color(UI.TITLE, body)
		_bar.corner_radius_top_left = int(radius)
		_bar.corner_radius_top_right = int(radius)
		draw_style_box(_bar, Rect2(r.position, Vector2(r.size.x, bar_h)))
	# 앱 그림: 가운데에서 조금 커지다가 창이 되면서 사라진다
	if _tex:
		var a := 1.0 - clampf((k - 0.35) / 0.45, 0.0, 1.0)
		if a > 0.0:
			var side := lerpf(ICON * 0.68, minf(minf(r.size.x, r.size.y) * 0.35, 110.0), k)
			var c := r.get_center()
			draw_texture_rect(_tex, Rect2(c - Vector2(side, side) / 2.0, Vector2(side, side)), false, Color(1, 1, 1, a))
