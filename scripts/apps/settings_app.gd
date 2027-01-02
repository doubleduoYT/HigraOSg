extends Control
## 설정 (앱 6, 엔트리판 619·621에서 시작). 왼쪽 분류 목록(사용자·화면·잠금·HGAI·소리·언어·정보)과 찾기 칸.
## 값은 UI에 있고 바뀌면 바로 저장된다. 좁은 창에서는 분류 목록을 위쪽 고르기 상자로 바꾼다.

const SECTIONS := [["user", "사용자"], ["display", "화면"], ["lock", "잠금"], ["hgai", "HGAI"],
	["notify", "알림"], ["auto", "자동화"], ["apps", "앱"], ["access", "접근성"], ["sound", "소리"], ["language", "언어"], ["about", "정보"]]
const LICENSES := [
	["HigraOSg 그림·소리·로고", "DoubDu · HGSoft"],
	["HGAIM 모델 (HGAIMeow)", "DoubDu"],
	["Comfortaa", "SIL OFL 1.1"],
	["Noto Sans KR · SC · Mono", "SIL OFL 1.1"],
	["Godot Engine", "MIT"],
	["음악 Luminous", "Roa"]]

var _switches := {}
var _wall: OptionButton
var _theme: OptionButton
var _accent: OptionButton
var _picker: FileDialog
var _lang: OptionButton
var _dev: Label
var _confirm := false
var _reset: Button
var section := "user"
var _pages := {}
var _nav_buttons := {}
var _nav: VBoxContainer
var _nav_pick: OptionButton
var _search: LineEdit
var _scroll: ScrollContainer
var _lock_mode: OptionButton
var _lock_dialog: Control
var _options := {}
var _change_code: Button


func _ready() -> void:
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.add_theme_constant_override("separation", 0)
	add_child(h)
	var navbg := PanelContainer.new()
	navbg.add_theme_stylebox_override("panel", UI.box(Color(0, 0, 0, 0.18), 0))
	h.add_child(navbg)
	# 왼쪽 메뉴도 넘치면 스크롤 (v1.3.0g)
	var nav_scroll := ScrollContainer.new()
	nav_scroll.name = "NavScroll"
	nav_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	nav_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	navbg.add_child(nav_scroll)
	_nav = VBoxContainer.new()
	_nav.custom_minimum_size.x = 118
	_nav.add_theme_constant_override("separation", 2)
	nav_scroll.add_child(_nav)
	for s in SECTIONS:
		var b := UI.button(s[1], Color.TRANSPARENT, 15, 8)
		ControlIcon.apply(b, s[0], "", 17)
		b.name = "Nav_" + s[0]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 36
		b.set_meta("pad", true)
		b.pressed.connect(show_section.bind(s[0]))
		_nav.add_child(b)
		_nav_buttons[s[0]] = b
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(right)
	var top := HBoxContainer.new()
	var tm := MarginContainer.new()
	for side in ["left", "right", "top"]:
		tm.add_theme_constant_override("margin_" + side, 10)
	tm.add_child(top)
	right.add_child(tm)
	_nav_pick = OptionButton.new()
	_nav_pick.focus_mode = Control.FOCUS_NONE
	_nav_pick.fit_to_longest_item = false
	_nav_pick.clip_text = true
	_nav_pick.custom_minimum_size.x = 110
	for s in SECTIONS:
		_nav_pick.add_item(s[1])
	_nav_pick.item_selected.connect(func(i: int): show_section(SECTIONS[i][0]))
	top.add_child(_nav_pick)
	_search = LineEdit.new()
	_search.name = "Search"
	_search.placeholder_text = tr("설정 찾기")
	_search.clear_button_enabled = true
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.text_changed.connect(func(_t): search(_search.text))
	top.add_child(_search)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(_scroll)
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 14)
	_scroll.add_child(m)
	var all := VBoxContainer.new()
	all.add_theme_constant_override("separation", 14)
	m.add_child(all)
	for s in SECTIONS:
		var p := VBoxContainer.new()
		p.name = "Page_" + s[0]
		p.add_theme_constant_override("separation", 6)
		p.add_child(UI.label(s[1], 15, UI.DIM))
		all.add_child(p)
		_pages[s[0]] = p
		call("_build_" + s[0], p)
	UI.settings_changed.connect(_refresh)
	resized.connect(_layout)
	_layout()
	show_section("user")
	_refresh("")


## 한 설정 묶음: 찾기에 쓰는 글(제목·설명)을 meta로
func _item(parent: Control, title: String, desc: String) -> VBoxContainer:
	var it := VBoxContainer.new()
	it.add_theme_constant_override("separation", 2)
	it.set_meta("search", (tr(title) + " " + tr(desc) + " " + title + " " + desc).to_lower())
	parent.add_child(it)
	return it


func _head(it: Control, title: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := UI.label(title, 18)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h.add_child(l)
	it.add_child(h)
	return h


func _desc(it: Control, desc: String) -> void:
	if desc != "":
		var d := UI.label(desc, 12, UI.DIM)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		it.add_child(d)


func _row(parent: Control, key: String, title: String, desc: String) -> void:
	var it := _item(parent, title, desc)
	var h := _head(it, title)
	var sw := UI.button("", UI.SWITCH_ON, 15, 14)
	sw.custom_minimum_size = Vector2(96, 32)
	sw.name = key
	sw.pressed.connect(func():
		UI.set(key, not UI.get(key))
		Audio.sfx("tap"))
	h.add_child(sw)
	_desc(it, desc)
	_switches[key] = sw


func _choice(parent: Control, title: String, items: Array, on_pick: Callable, desc := "") -> OptionButton:
	var it := _item(parent, title, desc)
	var h := _head(it, title)
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_ALL if UI.keyboard_nav else Control.FOCUS_NONE
	o.fit_to_longest_item = false   # 긴 이름(큰 글자·영어)이 창을 넓히지 않게
	o.clip_text = true
	o.custom_minimum_size.x = 96
	for x in items:
		o.add_item(x)
	o.item_selected.connect(on_pick)
	h.add_child(o)
	_desc(it, desc)
	return o


## UI 값 하나를 고르기 상자로 (values의 값이 그대로 UI.key에 들어감)
func _option(parent: Control, key: String, title: String, names: Array, values: Array, desc := "") -> OptionButton:
	var o := _choice(parent, title, names, func(i: int): UI.set(key, values[i]), desc)
	o.name = key
	_options[key] = [o, values]
	return o


func _button(parent: Control, text: String, desc: String, cb: Callable, color := UI.BUTTON) -> Button:
	var it := _item(parent, text, desc)
	var b := UI.button(text, color, 15)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # 긴 글(영어·큰 글자)은 두 줄로
	b.custom_minimum_size.x = 80
	b.pressed.connect(cb)
	it.add_child(b)
	_desc(it, desc)
	return b


func _build_user(v: VBoxContainer) -> void:
	var it := _item(v, "이름", "환영 화면·셸 프롬프트에 보이는 이름 (16자까지)")
	var nr := _head(it, "이름")
	var name_edit := LineEdit.new()
	name_edit.name = "UserName"
	name_edit.text = UI.user_name
	name_edit.max_length = 16
	name_edit.custom_minimum_size.x = 180
	name_edit.text_submitted.connect(func(t: String):
		UI.user_name = t
		name_edit.text = UI.user_name
		name_edit.release_focus())
	name_edit.focus_exited.connect(func():
		UI.user_name = name_edit.text
		name_edit.text = UI.user_name)
	nr.add_child(name_edit)
	_desc(it, "환영 화면·셸 프롬프트에 보이는 이름 (16자까지)")
	# 사용자 여러 명 (v1.5.0g)
	var pu := _item(v, "사용자 프로필 여러 명 바꾸기 더하기", "")
	pu.name = "Profiles"
	_head(pu, "사용자")
	_desc(pu, "사람마다 설정·메모·달력·할 일·가계부·일기·연락처를 따로 써요 (사진·음악·녹음·문자는 함께). 3명까지, 전원 메뉴에서 바꿔요")
	_profiles_box = VBoxContainer.new()
	_profiles_box.name = "ProfileList"
	pu.add_child(_profiles_box)
	var add_row := HBoxContainer.new()
	pu.add_child(add_row)
	_profile_name = LineEdit.new()
	_profile_name.name = "NewProfile"
	_profile_name.placeholder_text = tr("새 사용자 이름")
	_profile_name.max_length = 16
	_profile_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_profile_name.text_submitted.connect(func(_t): add_profile_from_input())
	add_row.add_child(_profile_name)
	var pb := UI.button("더하기", UI.BUTTON_OP, 14, 10)
	pb.name = "AddProfile"
	pb.pressed.connect(add_profile_from_input)
	add_row.add_child(pb)
	_fill_profiles()


var _profiles_box: VBoxContainer
var _profile_name: LineEdit


func _fill_profiles() -> void:
	for c in _profiles_box.get_children():
		_profiles_box.remove_child(c)
		c.queue_free()
	for p in UI.profiles:
		var id := int(p.id)
		var h := HBoxContainer.new()
		h.name = "P%d" % id
		var l := UI.label(("● " if id == UI.profile else "○ ") + UI.profile_name(id), 15)
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		if id != UI.profile:
			var sw := UI.button("바꾸기", UI.BUTTON, 13, 8)
			sw.name = "Switch"
			sw.pressed.connect(func():
				var main := get_tree().current_scene
				if main and main.has_method("switch_user"):
					main.switch_user(id)
				else:
					UI.switch_profile(id))
			h.add_child(sw)
			if id != 0:
				var del := UI.button("지우기", UI.BUTTON_CLEAR, 13, 8)
				del.name = "Remove"
				del.pressed.connect(func():
					if UI.remove_profile(id):
						UI.notify.emit("설정", "사용자를 지웠어요", 6)
					_fill_profiles())
				h.add_child(del)
		_profiles_box.add_child(h)


func add_profile_from_input() -> int:
	var id := UI.add_profile(_profile_name.text)
	if id < 0:
		UI.notify.emit("설정", "이름을 적어 주세요 (3명까지, 손님 모드에서는 안 돼요)", 6)
	else:
		_profile_name.clear()
		UI.notify_ex.emit("설정", tr("사용자를 더했어요: %s") % UI.profile_name(id), 6, {"quiet": true})
	_fill_profiles()
	return id


func _build_display(v: VBoxContainer) -> void:
	_row(v, "widgets_enabled", "홈 위젯", "홈 화면 오른쪽 위의 시계·날씨 위젯을 보이거나 숨겨요")
	_row(v, "clock_24h", "24시간 시계", "트레이·위젯·시계 앱의 시각을 13:05처럼 보여요")
	_row(v, "anim_enabled", "애니메이션", "창을 열고 닫고 줄일 때 움직이는 효과를 켜거나 꺼요")
	_row(v, "glass", "유리 효과", "창·독 뒤가 흐리게 비쳐요. 화면이 느려지면 저절로 꺼지고, 움직임 줄이기를 켜면 쉬어요")
	_row(v, "app_splash", "앱 인트로 애니메이션", "앱을 열 때 창 안에서 앱 아이콘이 떠올랐다 걷혀요 (애니메이션이 꺼져 있으면 함께 꺼져요)")
	_option(v, "splash_len", "앱 인트로 길이", ["짧게", "보통"], ["short", "normal"])
	_row(v, "splash_first_only", "앱마다 처음 열 때만", "켠 뒤 같은 앱을 다시 열 때는 인트로 없이 바로 열어요")
	_row(v, "portrait", "세로 모드", "화면을 세로(540×960)로 써요. 휴대폰은 세로로 돌아가요 (바꾸면 열린 창은 닫혀요)")
	_row(v, "restore_windows", "열려 있던 창 되살리기", "다시 켜면 끄기 전에 열려 있던 창을 다시 열어요 (데스크톱 자리도)")
	_option(v, "widget_size", "위젯 크기", ["작게", "크게 (세 줄)"], [0, 1], "더 놓는 위젯(음악·메모·달력·사용 시간·할 일)")
	_row(v, "auto_rotate", "화면 돌리면 따라가기", "휴대폰·웹에서 기기를 돌리면 가로·세로 모드를 저절로 바꿔요 (바뀔 때 열린 창은 닫혀요)")
	_wall = _choice(v, "바탕화면", [], func(i: int):
		if i == UI.WALLPAPERS.size() and not FileAccess.file_exists(UI.CUSTOM_WALL):
			pick_wallpaper()
		else:
			UI.wallpaper = i)
	_fill_walls()
	var pick := _button(v, "내 그림으로 바탕화면 만들기…", "", pick_wallpaper)
	pick.name = "PickWallpaper"
	_theme = _choice(v, "테마", UI.THEMES.map(func(t): return t[0]), func(i: int): UI.theme = i)
	_row(v, "theme_auto", "테마 예약", "낮(7–19시)에는 밝은 테마, 밤에는 고른 테마를 써요")
	_row(v, "snap_windows", "창 붙이기", "창을 화면 왼쪽·오른쪽 끝으로 끌면 반씩, 위로 끌면 가득 차요 (세로 모드는 위·아래 반)")
	_row(v, "drag_fade", "끌 때 투명하게", "창을 끄는 동안 살짝 투명해져 뒤가 보여요")
	var forget := _button(v, "창 자리 잊기", "앱마다 기억한 창 위치·크기를 처음대로", func():
		var main := get_tree().current_scene
		if main and "wm" in main:
			main.wm.forget_rects()
		UI.notify.emit("설정", "창 자리를 처음대로 했어요", 6))
	forget.name = "ForgetRects"
	var tp := _button(v, "테마 팩 입히기…", "테마·강조색·바탕화면을 묶은 .zip을 불러와요", func():
		UI.pick_file(self, PackedStringArray(["*.zip ; 테마 팩"]), ".zip,application/zip", import_theme_pack))
	tp.name = "ThemePack"
	var tit := _item(v, "테마 팩 만들기 이름 저장", "")
	_head(tit, "테마 팩 만들기")
	_desc(tit, "지금 테마·강조색·글자 크기·내 바탕화면·바꾼 아이콘과 효과음을 .zip 하나로 (다른 기기나 친구에게 줄 수 있어요)")
	var trow := HBoxContainer.new()
	tit.add_child(trow)
	_pack_name = LineEdit.new()
	_pack_name.name = "PackName"
	_pack_name.placeholder_text = tr("팩 이름")
	_pack_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pack_name.max_length = 40
	trow.add_child(_pack_name)
	var tx := UI.button("저장", UI.BUTTON_OP, 14, 10)
	tx.name = "ThemeExport"
	tx.pressed.connect(func():
		var nm := _pack_name.text.strip_edges()
		var fname := "higraosg-theme" + ("-" + nm.validate_filename() if nm != "" else "") + ".zip"
		UI.save_file(self, fname, ThemePack.make(nm), PackedStringArray(["*.zip ; 테마 팩"])))
	trow.add_child(tx)
	var tr2 := _button(v, "바꾼 아이콘·효과음 지우기", "테마 팩으로 바꾼 앱 아이콘과 효과음을 기본으로 되돌려요", func():
		ThemePack.reset_assets()
		UI.notify.emit("설정", "아이콘과 효과음을 기본으로 되돌렸어요", 6))
	tr2.name = "ThemeReset"
	var wit := _item(v, "위젯 더 놓기 음악 메모 달력 사용 시간 할 일", "")
	_head(wit, "위젯 더 놓기")
	_desc(wit, "시계·날씨 아래에 2개까지 (위젯을 길게 누르면 옮기거나 빼요)")
	for w in UI.EXTRA_WIDGETS:
		var h := HBoxContainer.new()
		var l := UI.label({"music": "음악", "memo": "메모", "calendar": "달력", "usage": "사용 시간", "todo": "할 일", "budget": "가계부"}[w], 16)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		var sw := UI.button("", UI.SWITCH_ON, 14, 14)
		sw.name = "Widget_" + w
		sw.custom_minimum_size = Vector2(90, 30)
		sw.pressed.connect(func():
			var a: Array = UI.extra_widgets.duplicate()
			if a.has(w):
				a.erase(w)
			elif a.size() >= 2:
				UI.notify.emit("설정", "위젯은 2개까지 더 놓을 수 있어요", 6)
				return
			else:
				a.append(w)
			UI.extra_widgets = a)
		h.add_child(sw)
		wit.add_child(h)
		_widget_sw[w] = sw
	_accent = _choice(v, "강조색", UI.ACCENTS.map(func(a): return a[0]), func(i: int): UI.accent = i,
		"창·독·단추의 색과 강조색 (새로 여는 앱부터 모두 바뀌어요)")
	for i in UI.ACCENTS.size():
		var sw := Image.create(14, 14, false, Image.FORMAT_RGBA8)
		sw.fill(Color(UI.ACCENTS[i][1]))
		_accent.set_item_icon(i, ImageTexture.create_from_image(sw))


func _build_lock(v: VBoxContainer) -> void:
	_lock_mode = _choice(v, "잠금 방식", ["밀어서 풀기", "PIN", "패턴"], func(i: int):
		var m: String = ["swipe", "pin", "pattern"][i]
		if m == "swipe":
			if UI.lock_mode != "swipe":
				ask_current(func(): UI.set_lock("swipe", ""))
				_refresh("")
		else:
			set_lock_dialog(m),
		"HigraOSg 안에서만 쓰는 잠금이에요 (진짜 보안은 아니에요). 잊으면 앱 데이터를 지워야 해요")
	_lock_mode.name = "LockMode"
	var change := _button(v, "PIN·패턴 바꾸기", "", func():
		if UI.lock_mode != "swipe":
			set_lock_dialog(UI.lock_mode))
	change.name = "ChangeCode"
	_change_code = change
	_option(v, "auto_lock_min", "자동 잠금", ["끔", "1분", "5분", "10분"], [0, 1, 5, 10], "손대지 않으면 잠가요 (휴대폰은 앱이 뒤로 가도 잠가요)")
	_row(v, "lock_on_boot", "켤 때 잠금", "부팅·환영 화면 뒤에 잠금 화면부터 보여요")
	_option(v, "lock_notes", "잠금 화면 알림", ["보임", "내용 숨김", "안 보임"], ["show", "hide", "off"])
	_row(v, "lock_music", "잠금 화면 음악 조작", "음악이 나오고 있으면 잠금 화면에서 넘기고 멈출 수 있어요")
	_option(v, "lock_clock", "잠금 화면 시계", ["가운데", "크게", "왼쪽"], [0, 1, 2])
	_row(v, "lock_agenda", "오늘 일정·할 일 개수", "잠금 화면 시계 아래에 개수만 보여요 (내용은 잠금을 풀어야 보여요)")
	_row(v, "lock_sound", "잠금·풀기 소리", "")
	_row(v, "lock_hgai", "잠금 화면에서 HGAI에 묻기", "시각·날짜·날씨·계산·간단한 대화만 답해요 (앱 열기·설정 바꾸기는 잠금을 풀어야 해요)")


## 접근성 (v1.2.0g): 글자 크기·고대비·움직임 줄이기·키보드로 쓰기
func _build_access(v: VBoxContainer) -> void:
	_option(v, "font_size", "글자 크기", ["보통", "크게", "아주 크게", "가장 크게"], [0, 1, 2, 3], "새로 여는 창부터 글자가 커져요")
	_row(v, "high_contrast", "고대비", "흐린 글과 테두리를 또렷하게 해요")
	var hc := _button(v, "고대비 테마 쓰기", "검정 바탕에 흰 글·노란 강조 (화면 › 테마에서 바꿀 수 있어요)", func():
		UI.theme_auto = false
		UI.theme = UI.CONTRAST_THEME)
	hc.name = "ContrastTheme"
	_row(v, "reduce_motion", "움직임 줄이기", "창 움직임을 짧게 하고, 아이콘이 음악에 맞춰 튀거나 커지는 효과를 꺼요")
	_row(v, "keyboard_nav", "키보드로 쓰기", "단추를 Tab으로 옮겨 다니고 Enter·Space로 눌러요 (고른 단추에 테두리). 새로 여는 창부터")
	var it := _item(v, "키보드 단축키 Ctrl Alt Tab", "")
	_head(it, "키보드 단축키")
	for kv in [["Ctrl+Space", "앱 목록"], ["Ctrl+K", "찾기"], ["Ctrl+Tab", "창 모아 보기"], ["Ctrl+Shift+W", "창 닫기"],
			["Alt+[ / Alt+]", "창 왼쪽·오른쪽 반"], ["Ctrl+Alt+← / →", "데스크톱"], ["Alt+←", "뒤로"], ["Esc", "닫기"]]:
		var l := UI.label(kv[0] + "   " + tr(kv[1]), 14, UI.DIM)
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		it.add_child(l)


## 앱 (v1.1.0g): 앱마다 저장 공간·데이터 지우기·권한, 글 파일을 열 앱
var _apps_box: VBoxContainer


func _build_apps(v: VBoxContainer) -> void:
	_option(v, "open_text_with", "글 파일 열기", ["메모", "파일 앱에서 보기"], [10, 11], "바탕화면 바로 가기·찾기에서 글 파일을 열 때")
	_option(v, "open_image_with", "그림 파일 열기", ["사진", "그림판"], [18, 13], "파일 앱에서 그림(png·jpg·webp)을 가져올 때. 음악 파일은 음악 앱으로 가요")
	var it := _item(v, "앱 저장 공간 데이터 지우기 권한 기기 파일", "")
	_head(it, "앱마다")
	_desc(it, "데이터를 지우면 그 앱이 처음처럼 돼요 (되돌릴 수 없어요)")
	_apps_box = VBoxContainer.new()
	_apps_box.name = "AppList"
	_apps_box.add_theme_constant_override("separation", 4)
	it.add_child(_apps_box)
	var lg := _item(v, "권한 기록 마이크 기기 파일", "")
	_head(lg, "권한 기록")
	_desc(lg, "최근에 앱이 마이크·기기 파일을 쓴 때")
	_perm_log_box = VBoxContainer.new()
	_perm_log_box.name = "PermLog"
	lg.add_child(_perm_log_box)
	_fill_apps()


var _perm_log_box: VBoxContainer


func _fill_apps() -> void:
	if _apps_box == null:
		return
	if _perm_log_box:
		for c in _perm_log_box.get_children():
			_perm_log_box.remove_child(c)
			c.queue_free()
		var rows: Array = UI.perm_log.slice(-6)
		rows.reverse()
		for e in rows:
			var l := UI.label(Perm.describe_log(e), 13, UI.DIM)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			_perm_log_box.add_child(l)
		if rows.is_empty():
			_perm_log_box.add_child(UI.label("아직 기록이 없어요", 13, UI.DIM))
	for c in _apps_box.get_children():
		_apps_box.remove_child(c)
		c.queue_free()
	for id in Apps.LIST:
		if not AppData.has_data(id) and not Perm.USES.has(id):
			continue
		var row := HFlowContainer.new()
		row.add_theme_constant_override("h_separation", 6)
		row.add_theme_constant_override("v_separation", 4)
		var n := UI.label(Apps.app_name(id), 15)
		n.custom_minimum_size.x = 90
		row.add_child(n)
		if AppData.has_data(id):
			var sz := Label.new()
			sz.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			sz.text = AppData.human(AppData.size_of(id))
			sz.add_theme_font_size_override("font_size", UI.font_px(13))
			sz.add_theme_color_override("font_color", UI.DIM)
			sz.custom_minimum_size.x = 64
			row.add_child(sz)
			var clr := UI.button("데이터 지우기", UI.BUTTON_CLEAR, 13, 10)
			clr.name = "Clear_%d" % id
			clr.pressed.connect(func():
				AppData.clear(id)
				UI.notify.emit("설정", tr("%s 데이터를 지웠어요") % tr(Apps.app_name(id)), 6)
				_fill_apps())
			row.add_child(clr)
		for perm in Perm.USES.get(id, []):
			var st := Perm.state(id, perm)
			var b := UI.button(("● " if st == "allow" else "○ ") + tr(Perm.NAMES[perm]), UI.SWITCH_ON if st == "allow" else UI.SWITCH_OFF, 13, 10)
			b.name = "Perm_%d_%s" % [id, perm]
			b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			b.tooltip_text = tr("물어보지 않음") if st == "" else ""
			b.pressed.connect(func():
				Perm.set_state(id, perm, "deny" if Perm.state(id, perm) == "allow" else "allow")
				_fill_apps())
			row.add_child(b)
		_apps_box.add_child(row)


func _build_hgai(v: VBoxContainer) -> void:
	_row(v, "hgai_model", "HGAIM 모델로 대화", "HGAIMeow 모델이 기기 안에서 답해요 (처음 쓸 때 불러오고, 메모리 약 250MB). 끄면 간단한 규칙으로만 답해요")


func _build_notify(v: VBoxContainer) -> void:
	_row(v, "dnd", "방해 금지", "알림을 띄우지 않고 소리도 내지 않아요. 알림 센터에는 쌓여요")
	if OS.get_name() == "Android" or DeviceNotify.test_mode:
		_row(v, "device_notify", "휴대폰 알림", "HigraOSg가 꺼져 있거나 뒤에 있어도 일정·할 일·알람·타이머를 휴대폰 알림으로 알려요. 휴대폰을 다시 켜도 남아요")
		# v1.5.0g: 안드로이드 12+에서 정확한 알람이 막혀 있으면 안내
		if not DeviceNotify.can_exact() or DeviceNotify.test_mode:
			var ex := _item(v, "정확한 알람 허용 알람 늦음", "")
			var eh := _head(ex, "정확한 알람")
			var eb := UI.button("허용하러 가기", UI.BUTTON_OP, 14, 10)
			eb.name = "ExactAlarm"
			eb.pressed.connect(func(): DeviceNotify.open_exact_settings())
			eh.add_child(eb)
			_desc(ex, "허용하지 않으면 휴대폰 알림이 몇 분 늦을 수 있어요")
	_row(v, "dnd_night", "밤에 방해 금지", "22시부터 7시까지 저절로 방해 금지")
	var it := _item(v, "앱 알림 앱마다 켜기 끄기 조용히", "")
	_head(it, "앱마다 알림")
	_desc(it, "누를 때마다 켜짐 → 조용히(소리·띄우기 없이 알림 센터에만) → 꺼짐")
	for id in [3, 4, 5, 9, 15, 16, 2, 6, 18]:
		var h := HBoxContainer.new()
		var l := UI.label(Apps.app_name(id), 16)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		var sw := UI.button("", UI.SWITCH_ON, 14, 14)
		sw.name = "Mute_%d" % id
		sw.custom_minimum_size = Vector2(90, 30)
		sw.custom_minimum_size.x = 110
		sw.pressed.connect(func(): cycle_app_notify(id))
		h.add_child(sw)
		it.add_child(h)
		_mutes[id] = sw


## 켜짐 → 조용히 → 꺼짐 → 켜짐
func cycle_app_notify(id: int) -> void:
	var m: Array = UI.muted_apps.duplicate()
	var q: Array = UI.silent_apps.duplicate()
	if m.has(id):
		m.erase(id)
	elif q.has(id):
		q.erase(id)
		m.append(id)
	else:
		q.append(id)
	UI.silent_apps = q
	UI.muted_apps = m


var _mutes := {}
var _widget_sw := {}
var _pack_name: LineEdit


func _build_sound(v: VBoxContainer) -> void:
	_row(v, "sound_enabled", "효과음", "창 열기·닫기, 알림, 잠금 소리를 켜거나 꺼요")
	_row(v, "haptics", "진동", "휴대폰에서 길게 누르기·잠금 풀기·PIN 틀림 때 살짝 떨려요")
	_option(v, "long_press_ms", "길게 누르기 시간", ["짧게 (0.4초)", "보통 (0.5초)", "길게 (0.7초)"], [400, 500, 700], "아이콘·바로 가기·위젯을 길게 눌러 메뉴를 열 때")


## 자동화 (AutoFlow 첫 판): 규칙 목록 + 새 규칙 만들기
var _rules_box: VBoxContainer
var _new_when: OptionButton
var _new_arg: LineEdit
var _new_app: OptionButton
var _new_do: OptionButton
const WHEN_NAMES := [["time", "정한 시각에"], ["boot", "켤 때"], ["open", "앱을 열 때"], ["lock", "잠글 때"], ["unlock", "잠금을 풀 때"]]
const DAY_NAMES := [["all", "매일"], ["weekday", "평일"], ["weekend", "주말"]]
## 설정 화면에서 고르는 동작: Flow.DOS + 앱 열기 + 알림 보내기
const EXTRA_DOS := [["open", "앱 열기"], ["notify", "알림 보내기"]]
var _new_days: OptionButton
var _new_do_app: OptionButton
var _new_note: LineEdit


func _build_auto(v: VBoxContainer) -> void:
	var it := _item(v, "자동화 규칙 AutoFlow 이럴 때 이렇게", "")
	_head(it, "규칙")
	_desc(it, "이럴 때 → 이렇게. HGAI에게 \"밤 10시에 방해 금지 켜 줘\"라고 해도 만들어져요")
	_rules_box = VBoxContainer.new()
	_rules_box.name = "Rules"
	it.add_child(_rules_box)
	var add := _item(v, "새 규칙 만들기 자동화", "")
	_head(add, "새 규칙")
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 6)
	f.add_theme_constant_override("v_separation", 6)
	add.add_child(f)
	_new_days = OptionButton.new()
	_new_days.name = "Days"
	for d in DAY_NAMES:
		_new_days.add_item(d[1])
	f.add_child(_new_days)
	_new_when = OptionButton.new()
	_new_when.name = "When"
	for w in WHEN_NAMES:
		_new_when.add_item(w[1])
	f.add_child(_new_when)
	_new_arg = LineEdit.new()
	_new_arg.name = "Arg"
	_new_arg.placeholder_text = "22:00"
	_new_arg.custom_minimum_size.x = 70
	f.add_child(_new_arg)
	_new_app = OptionButton.new()
	_new_app.name = "App"
	for id in Apps.LIST:
		_new_app.add_item(Apps.app_name(id), id)
	f.add_child(_new_app)
	_new_do = OptionButton.new()
	_new_do.name = "Do"
	for d in Flow.DOS:
		_new_do.add_item(Flow.do_name(d))
	for d in EXTRA_DOS:
		_new_do.add_item(d[1])
	f.add_child(_new_do)
	_new_do_app = OptionButton.new()
	_new_do_app.name = "DoApp"
	for id in Apps.LIST:
		_new_do_app.add_item(Apps.app_name(id), id)
	f.add_child(_new_do_app)
	_new_note = LineEdit.new()
	_new_note.name = "Note"
	_new_note.placeholder_text = tr("알림 글")
	_new_note.custom_minimum_size.x = 120
	f.add_child(_new_note)
	_new_do.item_selected.connect(func(_i): _rule_form())
	var ok := UI.button("만들기", UI.BUTTON_OP, 14, 10)
	ok.name = "AddRule"
	ok.pressed.connect(add_rule_from_form)
	f.add_child(ok)
	_new_when.item_selected.connect(func(_i): _rule_form())
	_rule_form()
	_fill_rules()


func _rule_form() -> void:
	var w: String = WHEN_NAMES[_new_when.selected][0]
	_new_arg.visible = w == "time"
	_new_app.visible = w == "open"
	var di := _new_do.selected - Flow.DOS.size()
	_new_do_app.visible = di == 0
	_new_note.visible = di == 1


func add_rule_from_form() -> bool:
	var w: String = WHEN_NAMES[_new_when.selected][0]
	var arg: Variant = ""
	if w == "time":
		var t := _new_arg.text.strip_edges()
		var p := t.split(":")
		if p.size() != 2 or not p[0].is_valid_int() or not p[1].is_valid_int() or int(p[0]) > 23 or int(p[1]) > 59:
			UI.notify.emit("자동화", "시각은 22:00처럼 적어요", 6)
			return false
		arg = "%02d:%02d" % [int(p[0]), int(p[1])]
	elif w == "open":
		arg = _new_app.get_item_id(_new_app.selected)
	var what := ""
	if _new_do.selected < Flow.DOS.size():
		what = Flow.DOS[_new_do.selected]
	elif _new_do.selected == Flow.DOS.size():
		what = "open:%d" % _new_do_app.get_item_id(_new_do_app.selected)
	else:
		if _new_note.text.strip_edges() == "":
			UI.notify.emit("자동화", "알림 글을 적어 주세요", 6)
			return false
		what = "notify:" + _new_note.text.strip_edges().left(80)
	Flow.add_rule(w, arg, what, DAY_NAMES[_new_days.selected][0])
	_new_arg.text = ""
	_new_note.text = ""
	return true


func _fill_rules() -> void:
	if _rules_box == null:
		return
	for c in _rules_box.get_children():
		c.queue_free()
	if UI.auto_rules.is_empty():
		_rules_box.add_child(UI.label("아직 규칙이 없어요", 14, UI.DIM))
	for i in UI.auto_rules.size():
		var r: Dictionary = UI.auto_rules[i]
		var row := HBoxContainer.new()
		var l := Label.new()
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		l.text = Flow.describe(r)
		l.add_theme_font_size_override("font_size", UI.font_px(15))
		l.add_theme_color_override("font_color", UI.TEXT if r.get("on", true) else UI.DIM)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 80
		row.add_child(l)
		var t := UI.button("● 켜짐" if r.get("on", true) else "○ 꺼짐", UI.SWITCH_ON if r.get("on", true) else UI.SWITCH_OFF, 13, 10)
		t.pressed.connect(Flow.toggle_rule.bind(i))
		row.add_child(t)
		var x := UI.button("×", UI.BUTTON_CLEAR, 14, 8)
		x.custom_minimum_size = Vector2(32, 30)
		x.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		x.name = "Del_%d" % i
		x.pressed.connect(Flow.remove_rule.bind(i))
		row.add_child(x)
		_rules_box.add_child(row)


func _build_language(v: VBoxContainer) -> void:
	_lang = _choice(v, "언어", I18n.LANGUAGES.map(func(l): return l[1]),
		func(i: int): UI.language = I18n.LANGUAGES[i][0], "화면에 보이는 글의 언어")
	_lang.name = "Language"
	_lang.selected = _lang_index()


func _build_about(v: VBoxContainer) -> void:
	var it := _item(v, "HigraOSg 정보 버전 개발사", "")
	it.add_child(UI.label("HigraOSg Beta %s" % UI.VERSION, 18))
	_dev = UI.label("", 13, UI.DIM)
	it.add_child(_dev)
	var again := _button(v, "처음 설정 다시 하기", "이름·색·바탕화면·잠금·HGAI를 차례로 다시 골라요", run_setup)
	again.name = "SetupAgain"
	var ex := _button(v, "설정 내보내기", "설정을 파일 하나로 저장해요 (PIN·패턴은 빼고)", export_file)
	ex.name = "Export"
	var im := _button(v, "설정 가져오기…", "내보낸 설정 파일을 불러와요", import_file)
	im.name = "Import"
	var lic := _item(v, "오픈 소스 라이선스 출처 글꼴 모델 음악", "")
	_head(lic, "출처와 라이선스")
	for l in LICENSES:
		var r := UI.label("%s — %s" % [tr(l[0]), tr(l[1])], 13, UI.DIM)
		r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lic.add_child(r)
	_row(v, "update_check", "새 버전 확인", "하루 한 번 공개 저장소의 최신 릴리스를 보고 새 버전이 있으면 알려 줘요 (GitHub에 접속)")
	# 저장 공간 (v1.5.0g)
	var st := _item(v, "저장 공간 용량 지우기 정리", "")
	st.name = "Storage"
	_head(st, "저장 공간")
	_storage_box = VBoxContainer.new()
	_storage_box.name = "StorageList"
	st.add_child(_storage_box)
	var sr := UI.button("다시 재기", UI.BUTTON, 13, 8)
	sr.name = "StorageRefresh"
	sr.pressed.connect(fill_storage)
	st.add_child(sr)
	fill_storage()
	# 백업 비밀번호 (v1.5.0g)
	var bp := _item(v, "백업 비밀번호 잠그기 암호", "")
	var bph := _head(bp, "백업 비밀번호")
	_backup_pw = LineEdit.new()
	_backup_pw.name = "BackupPassword"
	_backup_pw.secret = true
	_backup_pw.placeholder_text = tr("비우면 잠그지 않음")
	_backup_pw.custom_minimum_size.x = 160
	bph.add_child(_backup_pw)
	_desc(bp, "적으면 전체 백업을 이 비밀번호로 잠가요 (AES-256). 되살릴 때도 같은 비밀번호를 적어요. 잊으면 열 수 없어요")
	var bk := _button(v, "전체 백업", "설정·파일·메모·달력·문자·HGAI 대화·그림을 파일 하나로 저장해요 (PIN·패턴, 내 음악 파일은 빼고)", backup_file)
	bk.name = "Backup"
	var rs := _button(v, "백업에서 되살리기…", "전체 백업 파일을 불러와 지금 것을 바꿔요", restore_file)
	rs.name = "Restore"
	_reset = _button(v, "파일·설정 초기화", "셸·메모의 파일과 설정을 처음 상태로 되돌려요 (두 번 눌러 확인)", _on_reset, UI.BUTTON_CLEAR)


func _layout() -> void:
	var narrow := size.x < 460
	_nav.get_parent().get_parent().visible = not narrow
	_nav_pick.visible = narrow


func show_section(key: String) -> void:
	section = key
	if _nav_buttons.has(key):
		(_nav.get_parent() as ScrollContainer).call_deferred("ensure_control_visible", _nav_buttons[key])
	if _search.text != "":
		_search.text = ""
	for k in _pages:
		_pages[k].visible = k == key
		for it in _pages[k].get_children():
			it.visible = true
		var b: Button = _nav_buttons[k]
		var c := UI.ACCENT_SOFT if k == key else Color.TRANSPARENT
		for st_name in ["normal", "hover", "pressed", "focus"]:
			var st := UI.box(c if st_name != "hover" or k == key else Color(1, 1, 1, 0.08), 8)
			st.content_margin_left = 12
			b.add_theme_stylebox_override(st_name, st)
	for i in SECTIONS.size():
		if SECTIONS[i][0] == key:
			_nav_pick.selected = i
	_scroll.scroll_vertical = 0


## 찾기: 모든 분류에서 제목·설명이 맞는 것만 보임. 빈 글이면 지금 분류로
func search(q: String) -> int:
	q = q.strip_edges().to_lower()
	if q == "":
		var s := section
		show_section(s)
		return 0
	var n := 0
	for k in _pages:
		var page: VBoxContainer = _pages[k]
		var any := false
		for it in page.get_children():
			if it.has_meta("search"):
				it.visible = (it.get_meta("search") as String).contains(q)
				any = any or it.visible
				n += 1 if it.visible else 0
		page.visible = any
	return n


func _fill_walls() -> void:
	_wall.clear()
	for w in UI.WALLPAPERS:
		_wall.add_item(w[0])
	_wall.add_item("내 그림" if FileAccess.file_exists(UI.CUSTOM_WALL) else "내 그림 고르기…")


## ---- 잠금 PIN·패턴 정하기 ----

## 지금 코드를 먼저 묻고(있으면) then 실행
func ask_current(then: Callable) -> void:
	if UI.lock_hash == "":
		then.call()
		return
	_open_lock_dialog(UI.lock_mode, "지금 %s을 입력하세요" % ("PIN" if UI.lock_mode == "pin" else "패턴"), func(c: String) -> String:
		if UI.check_lock(c):
			_close_lock_dialog()
			then.call()
			return ""
		return "틀렸어요")


## 새 PIN·패턴 정하기 (지금 코드 확인 → 새 코드 두 번)
func set_lock_dialog(mode: String) -> void:
	ask_current(func():
		var first := [""]
		var title := "새 PIN (4–6자리)" if mode == "pin" else "새 패턴 (점 4개 이상)"
		_open_lock_dialog(mode, title, func(c: String) -> String:
			if first[0] == "":
				first[0] = c
				return "한 번 더"
			if first[0] != c:
				first[0] = ""
				return "서로 달라요. 처음부터 다시"
			UI.set_lock(mode, c)
			_close_lock_dialog()
			UI.notify.emit("설정", "잠금을 바꿨어요", 6)
			return ""))


## 판 안의 입력이 끝나면 check(code)를 부르고, 돌려준 글을 보임 (빈 글이면 닫힘)
func _open_lock_dialog(mode: String, title: String, check: Callable) -> void:
	_close_lock_dialog()
	_lock_dialog = Control.new()
	_lock_dialog.name = "LockDialog"
	_lock_dialog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lock_dialog.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lock_dialog.add_child(dim)
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lock_dialog.add_child(c)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	c.add_child(v)
	var t := UI.wlabel(title, 16, UI.ON_DARK, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(t)
	var msg := UI.wlabel("", 13, UI.ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	var on_code := func(code: String):
		var r: String = check.call(code)
		if r != "" and is_instance_valid(msg):
			msg.text = tr(r)
	if mode == "pin":
		var p := PinPad.new()
		p.name = "Pin"
		p.compact = true
		p.entered.connect(on_code)
		v.add_child(p)
	else:
		var pp := PatternPad.new()
		pp.name = "Pattern"
		pp.custom_minimum_size = Vector2(190, 190)
		pp.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		pp.entered.connect(func(code: String):
			on_code.call(code)
			if is_instance_valid(pp):
				pp.clear())
		v.add_child(pp)
	v.add_child(msg)
	var cancel := UI.button("취소", UI.BUTTON, 14, 10)
	cancel.name = "Cancel"
	cancel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cancel.pressed.connect(func():
		_close_lock_dialog()
		_refresh(""))
	v.add_child(cancel)
	add_child(_lock_dialog)


func _close_lock_dialog() -> void:
	if _lock_dialog:
		_lock_dialog.queue_free()
	_lock_dialog = null


## 시험용: 열린 잠금 판에 코드 넣기
func enter_code(code: String) -> void:
	if not _lock_dialog:
		return
	var p := _lock_dialog.find_child("Pin", true, false)
	if p:
		p.entered.emit(code)
	else:
		_lock_dialog.find_child("Pattern", true, false).entered.emit(code)


## ---- 처음 설정·내보내기·가져오기 ----

func run_setup() -> void:
	var w := SetupWizard.new()
	get_tree().current_scene.add_child(w)


func export_file() -> void:
	var text := UI.export_settings()
	var fname := "higraosg-settings.json"
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(text.to_utf8_buffer(), fname, "application/json")
		return
	var d := FileDialog.new()
	d.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	d.access = FileDialog.ACCESS_FILESYSTEM
	d.use_native_dialog = true
	d.current_file = fname
	d.filters = PackedStringArray(["*.json ; JSON"])
	d.size = Vector2i(720, 440)
	d.file_selected.connect(func(path: String):
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f:
			f.store_string(text)
			UI.notify.emit("설정", "설정을 내보냈어요", 6)
		d.queue_free())
	d.canceled.connect(d.queue_free)
	add_child(d)
	d.popup_centered()


func import_file() -> void:
	if OS.has_feature("web"):
		_pick_web(".json,application/json", "text", func(t: String): import_text(t))
		return
	var d := FileDialog.new()
	d.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	d.access = FileDialog.ACCESS_FILESYSTEM
	d.use_native_dialog = true
	d.filters = PackedStringArray(["*.json ; JSON"])
	d.size = Vector2i(720, 440)
	d.file_selected.connect(func(path: String):
		import_text(FileAccess.get_file_as_string(path))
		d.queue_free())
	d.canceled.connect(d.queue_free)
	add_child(d)
	d.popup_centered()


func import_text(t: String) -> int:
	var n := UI.import_settings(t)
	if n < 0:
		UI.notify.emit("설정", "설정 파일이 아니에요", 6)
	else:
		UI.notify.emit("설정", "설정 %d개를 불러왔어요" % n, 6)
	_fill_walls()
	_refresh("")
	return n


## 그림 파일 고르기: 웹은 브라우저 파일 창, 그 밖은 파일 대화 상자
func pick_wallpaper() -> void:
	if OS.has_feature("web"):
		_pick_web("image/*", "dataurl", func(b64: String): _use_bytes(Marshalls.base64_to_raw(b64)))
		return
	if _picker == null:
		_picker = FileDialog.new()
		_picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_picker.access = FileDialog.ACCESS_FILESYSTEM
		_picker.use_native_dialog = true
		_picker.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp, *.bmp ; 그림"])
		_picker.title = tr("바탕화면 그림 고르기")
		_picker.size = Vector2i(720, 440)
		_picker.file_selected.connect(func(path: String): _use_bytes(FileAccess.get_file_as_bytes(path)))
		_picker.canceled.connect(func(): _refresh(""))
		add_child(_picker)
	_picker.popup_centered()


var _web_cb: JavaScriptObject


## 브라우저 파일 창. kind "dataurl"이면 base64, "text"면 글 그대로 cb로
func _pick_web(accept: String, kind: String, cb: Callable) -> void:
	_web_cb = JavaScriptBridge.create_callback(func(args: Array): cb.call(str(args[0])))
	var win := JavaScriptBridge.get_interface("window")
	win.hgPickDone = _web_cb
	JavaScriptBridge.eval("""
		(function(){
			var i = document.createElement('input'); i.type = 'file'; i.accept = '%s';
			i.onchange = function(){
				var f = i.files[0]; if (!f) return;
				var r = new FileReader();
				r.onload = function(){ window.hgPickDone('%s' == 'text' ? r.result : r.result.split(',')[1]); };
				if ('%s' == 'text') r.readAsText(f); else r.readAsDataURL(f);
			};
			i.click();
		})();
	""" % [accept, kind, kind])


func _use_bytes(bytes: PackedByteArray) -> void:
	if bytes.is_empty() or not UI.set_custom_wallpaper(bytes):
		UI.notify.emit("설정", "그림을 읽지 못했어요", 0)
	_fill_walls()
	_refresh("")


var _storage_box: VBoxContainer
var _backup_pw: LineEdit


func fill_storage() -> void:
	for c in _storage_box.get_children():
		_storage_box.remove_child(c)
		c.queue_free()
	var us := Storage.usage()
	var top := 1
	for u in us:
		top = maxi(top, u[1])
	var tl := UI.label(tr("모두 %s") % Storage.fmt(Storage.total()), 14)
	tl.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_storage_box.add_child(tl)
	for u in us:
		var h := HBoxContainer.new()
		var l := UI.label(u[0], 13)
		l.custom_minimum_size.x = 150
		l.clip_text = true
		h.add_child(l)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.max_value = top
		bar.value = u[1]
		bar.custom_minimum_size = Vector2(60, 10)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(bar)
		var sz := UI.label(Storage.fmt(u[1]), 13, UI.DIM)
		sz.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		sz.custom_minimum_size.x = 64
		sz.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		h.add_child(sz)
		if u[2] != "" and u[1] > 0:
			var cb := UI.button("지우기", UI.BUTTON_CLEAR, 12, 6)
			cb.name = "Clear_" + u[2]
			var key: String = u[2]
			cb.pressed.connect(func():
				var n := Storage.clear(key)
				UI.notify.emit("설정", tr("%s 비웠어요") % Storage.fmt(n), 6)
				fill_storage())
			h.add_child(cb)
		_storage_box.add_child(h)
	for s in Storage.suggestions():
		var t := UI.label(tr("추천: '%s'를 지우면 %s 비워져요") % [tr(s[0]), Storage.fmt(s[1])], 12, UI.DIM)
		t.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_storage_box.add_child(t)


## 백업 글 (비밀번호가 있으면 잠근 것)
func backup_text() -> String:
	var t := Backup.make()
	var pw := _backup_pw.text if _backup_pw else ""
	return Backup.lock(t, pw) if pw != "" else t


func backup_file() -> void:
	var d := Time.get_date_string_from_system()
	var locked := _backup_pw and _backup_pw.text != ""
	UI.save_file(self, "higraosg-backup-%s%s.json" % [d, "-locked" if locked else ""], backup_text().to_utf8_buffer(), PackedStringArray(["*.json ; JSON"]))


func restore_file() -> void:
	UI.pick_file(self, PackedStringArray(["*.json ; JSON"]), ".json,application/json", func(_n: String, b: PackedByteArray):
		restore_text(b.get_string_from_utf8()))


func restore_text(t: String) -> Array:
	if Backup.is_locked(t):
		var pw := _backup_pw.text if _backup_pw else ""
		if pw == "":
			UI.notify.emit("설정", "잠긴 백업이에요. 백업 비밀번호 칸에 비밀번호를 적고 다시 불러와요", 6)
			return []
		var plain := Backup.unlock(t, pw)
		if plain == "":
			UI.notify.emit("설정", "비밀번호가 틀렸거나 백업 파일이 망가졌어요", 6)
			return []
		t = plain
	var done := Backup.restore(t)
	if done.is_empty():
		UI.notify.emit("설정", "백업 파일이 아니에요", 6)
	else:
		UI.notify.emit("설정", tr("백업에서 되살렸어요 (%d묶음)") % done.size(), 6)
	_fill_walls()
	_refresh("")
	return done


## 테마 팩 (.zip): theme.json {"higraos_theme": 1, "name", "theme", "accent", "font_size"} + 바탕화면 wallpaper.png(있으면)
func import_theme_pack(name: String, data: PackedByteArray) -> bool:
	var ok := ThemePack.apply(data)
	UI.notify.emit("설정", tr("테마 팩을 입혔어요: %s") % ok if ok != "" else tr("테마 팩이 아니에요"), 6)
	_fill_walls()
	_refresh("")
	return ok != ""


func _refresh(_k: String) -> void:
	if _k == "auto_rules" or _k == "":
		_fill_rules()
	if _k == "permissions" or _k == "perm_log":
		_fill_apps()
	for key in _switches:
		var on: bool = UI.get(key)
		var sw: Button = _switches[key]
		sw.text = "● 켜짐" if on else "○ 꺼짐"
		var c := UI.SWITCH_ON if on else UI.SWITCH_OFF
		sw.add_theme_stylebox_override("normal", UI.box(c, 14))
		sw.add_theme_stylebox_override("hover", UI.box(c.lightened(0.12), 14))
	for id in _mutes:
		var on: bool = not UI.app_muted(id)
		var b: Button = _mutes[id]
		var quiet := on and UI.app_silent(id)
		b.text = tr("◐ 조용히") if quiet else (tr("● 켜짐") if on else tr("○ 꺼짐"))
		b.add_theme_stylebox_override("normal", UI.box(UI.BUTTON_OP if quiet else (UI.SWITCH_ON if on else UI.SWITCH_OFF), 14))
	for w in _widget_sw:
		var on2: bool = UI.extra_widgets.has(w)
		var b2: Button = _widget_sw[w]
		b2.text = "● 켜짐" if on2 else "○ 꺼짐"
		b2.add_theme_stylebox_override("normal", UI.box(UI.SWITCH_ON if on2 else UI.SWITCH_OFF, 14))
	for key in _options:
		var o: OptionButton = _options[key][0]
		o.selected = maxi(0, (_options[key][1] as Array).find(UI.get(key)))
	# 전체 애니메이션이 꺼지면 앱 인트로 설정은 흐리게
	for k in ["app_splash", "splash_first_only"]:
		if _switches.has(k):
			_switches[k].disabled = not UI.anim_enabled
	if _options.has("splash_len"):
		_options["splash_len"][0].disabled = not UI.anim_enabled or not UI.app_splash
	if _lock_mode:
		_lock_mode.selected = ["swipe", "pin", "pattern"].find(UI.lock_mode)
		_change_code.disabled = UI.lock_mode == "swipe"
	if _wall:
		_wall.selected = UI.wallpaper
		_theme.selected = UI.theme
		_accent.selected = UI.accent
	if _lang:
		_lang.selected = _lang_index()
	if _dev:
		_dev.text = tr("개발사 HGSoft · Godot %s") % Engine.get_version_info()["string"]


func _lang_index() -> int:
	for i in I18n.LANGUAGES.size():
		if I18n.LANGUAGES[i][0] == UI.language:
			return i
	return 0


func _on_reset() -> void:
	if not _confirm:
		_confirm = true
		_reset.text = "정말 초기화할까요? 한 번 더 누르세요"
		get_tree().create_timer(3.0).timeout.connect(func():
			_confirm = false
			if is_instance_valid(_reset):
				_reset.text = "파일·설정 초기화")
		return
	_confirm = false
	UI.reset_all()
	_reset.text = "초기화했어요"
	UI.notify.emit("설정", "파일과 설정을 처음 상태로 되돌렸어요", 0)


func switch(key: String) -> Button:
	return _switches[key]
