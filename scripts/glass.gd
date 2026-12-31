class_name Glass
extends ColorRect
## 유리 효과 (v1.3.0g, 설정 › 화면 › 유리 효과): 창·독·알림 센터 뒤 화면을 흐리게 비춘다.
## 부모를 꽉 채우고, 켜져 있을 때만 보인다 (UI.glass_on: 유리 효과 켬 + 움직임 줄이기 꺼짐).
## 화면이 느리면(초당 24장 아래가 4초) main이 저절로 끈다.

var radius := 12.0


static func make(r: float, tint := Color(0.06, 0.09, 0.16, 0.25), blur := 2.5) -> Glass:
	var g := Glass.new()
	g.name = "Glass"
	g.radius = r
	var m: ShaderMaterial = preload("res://scripts/glass.tres").duplicate()
	m.set_shader_parameter("radius_px", r)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("blur", blur)
	g.material = m
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.show_behind_parent = false
	return g


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(_fit)
	UI.settings_changed.connect(func(k: String):
		if k in ["glass", "reduce_motion", "", "guest"]:
			visible = UI.glass_on())
	visible = UI.glass_on()
	_fit()


func _fit() -> void:
	(material as ShaderMaterial).set_shader_parameter("rect_size", size)


## 둥근 모서리 바꾸기 (창 최대화)
func set_radius(r: float) -> void:
	radius = r
	(material as ShaderMaterial).set_shader_parameter("radius_px", maxf(r, 0.5))
