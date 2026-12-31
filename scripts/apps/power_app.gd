extends Control
## 전원 메뉴 (앱 7, 엔트리판 powerMenu → 창 7): 잠금·로그아웃·다시 시작·전원 끄기·손님 모드(v1.2.0g).


func _ready() -> void:
	var g := GridContainer.new()
	g.columns = 2
	g.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	g.offset_left = 14
	g.offset_top = 14
	g.offset_right = -14
	g.offset_bottom = -14
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	add_child(g)
	for item in [["잠금", "lock", UI.BUTTON], ["로그아웃", "logout", UI.BUTTON], ["다시 시작", "reboot", UI.BUTTON_OP],
			["전원 끄기", "poweroff", UI.CLOSE], ["손님 모드 끝내기" if UI.guest else "손님 모드", "guest", UI.ACCENT_SOFT], ["사용자 바꾸기", "switch_user", UI.ACCENT_SOFT]]:
		var b := UI.button(item[0], item[2], 20, 14)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size.x = 60
		b.name = item[1]
		b.pressed.connect(func(): UI.request_power.emit(item[1]))
		g.add_child(b)
