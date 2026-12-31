class_name Search
extends Control
## 찾기 (v1.0.0g, Ctrl+K · 런처에서 글자를 치면): 앱·설정·가상 파일(메모·달력 포함)·문자·일정을 한 번에.
## 못 찾으면 맨 아래 "HGAI에게 묻기". 결과는 [{kind, title, sub, act: Callable}].
## 명령 막대 (v1.3.0g): ">"로 시작하면 명령만 (Ctrl+Shift+K·Ctrl+/). 계산식은 맨 위에 답 ("12*3" → "= 36", 누르면 복사).
## "할 일 우유 사기"는 바로 할 일에 넣는다.

signal closed

const MAX := 9
## 설정 스위치 (v1.4.0g, 설정 찾기를 명령 막대로): [UI 키, 설정에 보이는 이름]
const SETTING_SWITCHES := [
	["widgets_enabled", "홈 위젯"],
	["anim_enabled", "애니메이션"],
	["glass", "유리 효과"],
	["app_splash", "앱 인트로 애니메이션"],
	["splash_first_only", "앱마다 처음 열 때만"],
	["portrait", "세로 모드"],
	["restore_windows", "열려 있던 창 되살리기"],
	["auto_rotate", "화면 돌리면 따라가기"],
	["theme_auto", "테마 예약"],
	["snap_windows", "창 붙이기"],
	["drag_fade", "끌 때 투명하게"],
	["lock_on_boot", "켤 때 잠금"],
	["lock_music", "잠금 화면 음악 조작"],
	["lock_agenda", "오늘 일정·할 일 개수"],
	["lock_sound", "잠금·풀기 소리"],
	["lock_hgai", "잠금 화면에서 HGAI에 묻기"],
	["high_contrast", "고대비"],
	["reduce_motion", "움직임 줄이기"],
	["keyboard_nav", "키보드로 쓰기"],
	["hgai_model", "HGAIM 모델로 대화"],
	["dnd", "방해 금지"],
	["device_notify", "휴대폰 알림"],
	["dnd_night", "밤에 방해 금지"],
	["sound_enabled", "효과음"],
	["haptics", "진동"],
	["update_check", "새 버전 확인"],
]

var is_open := false
var input: LineEdit
var list: VBoxContainer
var results: Array = []
var panel: PanelContainer
var _main: Node


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed:
			close())
	add_child(dim)
	panel = PanelContainer.new()
	panel.name = "Panel"
	var st := UI.box(Color(0.08, 0.11, 0.2, 0.96), 16, Color(1, 1, 1, 0.2), 1)
	st.content_margin_left = 12
	st.content_margin_right = 12
	st.content_margin_top = 12
	st.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", st)
	add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)
	input = LineEdit.new()
	input.name = "Input"
	input.placeholder_text = tr("앱·설정·파일·일정 찾기 · > 명령 · 12*3")
	input.add_theme_font_size_override("font_size", UI.font_px(20))
	input.add_theme_color_override("font_color", UI.ON_DARK)
	input.text_changed.connect(func(t: String): find(t))
	input.text_submitted.connect(func(_t): choose(0))
	input.gui_input.connect(_on_key)
	v.add_child(input)
	list = VBoxContainer.new()
	list.add_theme_constant_override("separation", 2)
	v.add_child(list)


func _layout() -> void:
	var w := minf(560.0, UI.stage.x - 32)
	panel.size = Vector2(w, 0)
	panel.position = Vector2((UI.stage.x - w) / 2.0, 40 + UI.safe_insets().y)


func open(main: Node, text := "") -> void:
	_main = main
	is_open = true
	visible = true
	move_to_front()
	_layout()
	input.text = text
	input.caret_column = text.length()
	find(text)
	input.call_deferred("grab_focus")
	if UI.anim_enabled:
		panel.modulate.a = 0.0
		create_tween().tween_property(panel, "modulate:a", 1.0, 0.15)


func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	input.release_focus()
	closed.emit()


func _on_key(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
		close()
		accept_event()


## 찾기 (시험도 부름). 결과 수
func find(q: String) -> int:
	results = collect(q)
	for c in list.get_children():
		c.queue_free()
	for i in results.size():
		var r: Dictionary = results[i]
		var b := Button.new()
		b.name = "R%d" % i
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text = "%s  %s" % [r.title, ("· " + r.sub) if r.sub != "" else ""]
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.clip_text = true
		b.add_theme_font_size_override("font_size", UI.font_px(16))
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(k, UI.ON_DARK)
		var sb := UI.box(Color(1, 1, 1, 0.06), 8)
		sb.content_margin_left = 10
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", UI.box(Color(UI.ACCENT, 0.35), 8))
		b.add_theme_stylebox_override("focus", UI.box(Color(UI.ACCENT, 0.35), 8))
		b.custom_minimum_size.y = 36
		b.pressed.connect(choose.bind(i))
		list.add_child(b)
	_layout()
	return results.size()


func choose(i: int) -> void:
	if i < 0 or i >= results.size():
		return
	var act: Callable = results[i].act
	close()
	act.call()


func collect(q: String) -> Array:
	var out: Array = []
	var s := q.strip_edges().to_lower()
	var t := TranslationServer
	# 명령 막대: ">" 뒤는 명령만
	if s.begins_with(">"):
		var c := s.substr(1).strip_edges()
		out = commands(c)
		var td := _todo_result(q.strip_edges().substr(1).strip_edges())
		if not td.is_empty():
			out.push_front(td)
		if c != "":
			out.append({"kind": "ask", "title": t.translate("HGAI에게 시키기") + ": " + c, "sub": "", "act": func(): _ask(c)})
		return out.slice(0, MAX)
	if s == "":
		return out
	# 클립보드 기록 (v1.4.0g)
	if s.begins_with("클립보드") or s.begins_with("clipboard") or s.begins_with("클립"):
		for c in Clip.history:
			var txt: String = c
			out.append({"kind": "clip", "title": Clip.short(txt), "sub": t.translate("누르면 복사"), "act": func():
				Clip.copy(txt)
				UI.notify_ex.emit("클립보드", t.translate("복사했어요: %s") % Clip.short(txt, 20), 0, {"quiet": true})})
		if Clip.history.is_empty():
			out.append({"kind": "clip", "title": t.translate("복사한 글이 없어요"), "sub": "", "act": func(): pass})
		return out.slice(0, MAX)
	var calc := calc_result(s)
	if calc != "":
		out.append({"kind": "calc", "title": "= " + calc, "sub": t.translate("누르면 복사"), "act": func():
			Clip.copy(calc)
			UI.notify_ex.emit("계산", t.translate("복사했어요: %s") % calc, 0, {"quiet": true})})
	var td2 := _todo_result(q.strip_edges())
	if not td2.is_empty():
		out.append(td2)
	out.append_array(commands(s).slice(0, 3))
	# 앱 (지금 언어 이름, 한국어 이름, 영어 open 이름)
	for id in Apps.LIST:
		var names := [t.translate(Apps.app_name(id)).to_lower(), Apps.app_name(id).to_lower()]
		for k in Apps.OPEN_NAMES:
			if Apps.OPEN_NAMES[k] == id:
				names.append(k)
		if names.any(func(n): return n.contains(s)):
			out.append({"kind": "app", "title": t.translate(Apps.app_name(id)), "sub": t.translate("앱"),
				"act": func(): UI.request_open.emit(id)})
	# 설정 스위치는 바로 켜고 끄기 (v1.4.0g)
	for sw in SETTING_SWITCHES:
		if out.size() >= MAX - 2:
			break
		var key: String = sw[0]
		var title: String = sw[1]
		if title.to_lower().contains(s) or t.translate(title).to_lower().contains(s) or key.contains(s):
			var on := bool(UI.get(key))
			out.append({"kind": "setting", "title": "⚙ %s: %s" % [t.translate(title), t.translate("켜짐" if on else "꺼짐")],
				"sub": t.translate("누르면 끄기" if on else "누르면 켜기"), "act": func(): UI.set(key, not bool(UI.get(key)))})
	# 설정 칸 (설정 앱의 그 칸으로)
	for sec in preload("res://scripts/apps/settings_app.gd").SECTIONS:
		if out.size() >= MAX - 2:
			break
		var sk: String = sec[0]
		var sn: String = sec[1]
		if s.length() >= 2 and (sn.to_lower() == s or t.translate(sn).to_lower() == s or ("설정 " + sn).begins_with(s) and s.begins_with("설정 ")):
			out.append({"kind": "settings", "title": t.translate("설정") + " › " + t.translate(sn), "sub": "", "act": func(): _open_settings_section(sk)})
	# 설정 (설정 앱의 찾기로)
	var settings_hit := false
	for k in UI.DEFAULTS:
		if k.contains(s):
			settings_hit = true
	for word in ["테마", "잠금", "언어", "바탕화면", "알림", "방해 금지", "글자", "위젯", "자동화", "백업", "진동", "소리", "이름"]:
		if word.contains(s) or t.translate(word).to_lower().contains(s):
			settings_hit = true
	if settings_hit:
		out.append({"kind": "settings", "title": t.translate("설정에서 찾기") + ": " + q, "sub": "",
			"act": func(): _open_settings(q)})
	# 일정
	for e in Cal.all_events():
		if out.size() >= MAX - 1:
			break
		if str(e.text).to_lower().contains(s):
			var date: String = e.date
			out.append({"kind": "event", "title": Cal.describe(e), "sub": date, "act": func(): _open_calendar(date)})
	# 문자 (손님 모드에서는 안 찾음)
	for key in ({} if UI.guest else Comm.messages):
		for m in Comm.messages[key]:
			if out.size() >= MAX - 1:
				break
			if str(m.text).to_lower().contains(s):
				var c := Comm.contact(key)
				out.append({"kind": "message", "title": str(m.text).left(40), "sub": t.translate(c.get("name", key)),
					"act": func(): _open_messages(key)})
				break
	# 파일 (이름 또는 내용)
	for p in UI.fs.order:
		if out.size() >= MAX - 1:
			break
		if p == "/" or p.get_file().begins_with("."):
			continue
		var by_name: bool = p.get_file().to_lower().contains(s)
		var by_text: bool = not UI.fs.is_dir(p) and UI.fs.read(p).to_lower().contains(s)
		if by_name or by_text:
			var path: String = p
			out.append({"kind": "file", "title": p.get_file() + ("/" if UI.fs.is_dir(p) else ""), "sub": VFS.parent(p),
				"act": func(): _open_file(path)})
	out = out.slice(0, MAX - 1)
	out.append({"kind": "ask", "title": t.translate("HGAI에게 묻기") + ": " + q, "sub": "", "act": func(): _ask(q)})
	return out


## 계산식이면 답 글 (아니면 ""). 숫자·+−×÷·괄호·%만
static func calc_result(s: String) -> String:
	var e := s.replace("×", "*").replace("÷", "/").replace("x", "*").replace(" ", "").trim_suffix("=")
	if e == "" or not RegEx.create_from_string("^[0-9.+\\-*/()%^]+$").search(e) or not RegEx.create_from_string("[0-9][+\\-*/%^]").search(e):
		return ""
	if e.contains("^"):
		e = e.replace("^", "**")
	var ex := Expression.new()
	# 정수 나눗셈을 피하려고 숫자를 실수로
	var f := RegEx.create_from_string("([0-9]+(?:\\.[0-9]+)?)").sub(e, "$1.0", true).replace(".0.0", ".0")
	f = RegEx.create_from_string("([0-9]+\\.[0-9]+)\\.0").sub(f, "$1", true)
	if ex.parse(f) != OK:
		return ""
	var r = ex.execute()
	if ex.has_execute_failed() or not (r is float or r is int) or is_nan(float(r)) or is_inf(float(r)):
		return ""
	var v := float(r)
	if is_equal_approx(v, roundf(v)) and absf(v) < 1e15:
		return str(int(roundf(v)))
	return String.num(v, 6).rstrip("0").rstrip(".")


## "할 일 우유 사기" / "todo milk" → 바로 할 일에 넣는 결과
func _todo_result(q: String) -> Dictionary:
	var low := q.to_lower()
	var body := ""
	for p in ["할 일 ", "할일 ", "todo "]:
		if low.begins_with(p):
			body = q.substr(p.length()).strip_edges()
	if body == "":
		return {}
	var t := TranslationServer
	return {"kind": "cmd", "title": t.translate("할 일에 넣기") + ": " + body, "sub": t.translate("명령"), "act": func():
		var p := Todo.parse_add(body + " 할 일 더해 줘")
		var text: String = p.get("text", body)
		Todo.add(text if text != "" else body, p.get("due", ""), p.get("repeat", ""), p.get("time", ""))
		UI.notify_ex.emit("할 일", t.translate("할 일에 넣었어요: %s") % (text if text != "" else body), 19, {"quiet": true})}


## 명령 목록 (v1.3.0g): [이름, 찾는 말, 할 일]. 켜고 끄는 것은 지금 상태에 맞춘 이름
func command_list() -> Array:
	var m := _main
	var out: Array = []
	var onoff := func(key: String, name: String, words: String) -> Array:
		var on := bool(UI.get(key))
		return [name + " " + ("끄기" if on else "켜기"), words, func(): UI.set(key, not on)]
	out.append(onoff.call("dnd", "방해 금지", "dnd do not disturb 알림 조용"))
	out.append(onoff.call("glass", "유리 효과", "glass blur 흐림 투명"))
	out.append(onoff.call("reduce_motion", "움직임 줄이기", "motion animation 애니메이션"))
	out.append(onoff.call("keyboard_nav", "키보드로 쓰기", "keyboard tab 키보드"))
	out.append(["고대비 테마", "contrast theme 테마", func(): UI.theme = UI.CONTRAST_THEME])
	out.append(["다음 테마", "theme next 테마 색", func(): UI.theme = (UI.theme + 1) % UI.THEMES.size()])
	out.append(["잠그기", "lock 잠금", func(): m._on_power("lock")])
	out.append(["손님 모드 끝내기" if UI.guest else "손님 모드", "guest 손님", func(): m._on_power("guest")])
	out.append(["창 모아 보기", "windows switcher 창", func(): m.switcher.open()])
	out.append(["데스크톱 모아 보기", "desktops overview 데스크톱 데스크탑", func(): m.desk_overview.open()])
	for i in WindowManager.DESKS:
		out.append([TranslationServer.translate("데스크톱 %d로 가기") % (i + 1), "desktop %d 데스크톱 데스크탑" % (i + 1), func(): m.wm.switch_desk(i)])
	out.append(["모든 창 닫기", "close all 창 닫기", func(): m.wm.close_all()])
	if Usage.focus_until_ms > 0:
		out.append(["집중 모드 끝내기", "focus 집중", func(): Usage.stop_focus()])
	else:
		out.append(["집중 모드 25분", "focus 집중 포모도로", func(): Usage.start_focus(25)])
	out.append(["바탕화면 바꾸기", "wallpaper 바탕 배경", func(): UI.request_open.emit(18)])
	out.append(["하루 요약", "summary briefing 오늘 요약", func(): _ask("오늘 어때?")])
	out.append(["클립보드 기록", "clipboard copy paste 복사 붙여", func(): m.call_deferred("open_search", "클립보드")])
	# v1.5.0g: 창 묶음·작은 창·단축키
	for i in UI.window_groups.size():
		var gi: int = i
		out.append([TranslationServer.translate("묶음 열기: %s") % WindowManager.group_name(UI.window_groups[i]), "group 묶음 창", func(): m.wm.open_group(gi)])
	out.append(["작은 창: 음악", "mini music 음악 작은", func(): m.open_mini("music")])
	out.append(["작은 창: 시계", "mini clock timer 시계 타이머 작은", func(): m.open_mini("clock")])
	out.append(["단축키 안내", "shortcuts keys help 단축키 도움", func(): m.shortcut_help.open()])
	for pr in UI.profiles:
		var pid := int(pr.id)
		if pid != UI.profile:
			out.append([TranslationServer.translate("사용자 바꾸기: %s") % UI.profile_name(pid), "user profile switch 사용자 바꾸기", func(): m.switch_user(pid)])
	return out


func commands(s: String) -> Array:
	var out: Array = []
	var t := TranslationServer
	for c in command_list():
		var name: String = c[0]
		var shown: String = t.translate(name) if not name.contains(" ") or t.translate(name) != name else _tr_words(name)
		if s == "" or shown.to_lower().contains(s) or name.to_lower().contains(s) or str(c[1]).to_lower().contains(s):
			out.append({"kind": "cmd", "title": "› " + shown, "sub": t.translate("명령"), "act": c[2]})
	return out


## "방해 금지 켜기"처럼 두 낱말로 된 이름은 앞·뒤를 따로 번역
static func _tr_words(name: String) -> String:
	var t := TranslationServer
	for tail in [" 켜기", " 끄기"]:
		if name.ends_with(tail):
			return t.translate(name.trim_suffix(tail)) + " " + t.translate(tail.strip_edges())
	return t.translate(name)


func _win(id: int) -> Control:
	if _main == null or not "wm" in _main:
		return null
	_main.wm.open(id)
	var w = _main.wm.windows.get(id)
	return w.content if w else null


func _open_settings(q: String) -> void:
	var c := _win(6)
	if c and c.has_method("search"):
		c._search.text = q
		c.search(q)


func _open_settings_section(key: String) -> void:
	var c := _win(6)
	if c and c.has_method("show_section"):
		c.show_section(key)


func _open_calendar(date: String) -> void:
	var c := _win(15)
	if c:
		var d := Cal.parse_date(date)
		c.year = d.year
		c.month = d.month
		c.select(date)


func _open_messages(key: String) -> void:
	var c := _win(4)
	if c and c.has_method("open_chat"):
		c.open_chat(key)


func _open_file(p: String) -> void:
	var c := _win(11)
	if c and c.has_method("show_path"):
		c.show_path(p)


func _ask(q: String) -> void:
	var c := _win(5)
	if c and "input" in c:
		c.input.text = q
		c.ask_from_input()
