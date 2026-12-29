extends Control
## 아직 옮기지 않은 앱 자리 (docs/PORTING.md 차례대로 바꿔 넣는다).


func _ready() -> void:
	var l := Label.new()
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.text = "준비 중\nComing soon"
	l.add_theme_color_override("font_color", UI.DIM)
	l.add_theme_font_size_override("font_size", 22)
	add_child(l)
