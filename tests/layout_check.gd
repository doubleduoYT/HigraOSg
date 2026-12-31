extends Node
## 가려지는 단추 찾기: 앱마다 · 언어마다 · 가로/세로/좁은 창에서 버튼·글 상자가 창 밖으로 나가는지 본다.
## godot --headless --path . res://tests/layout_check.tscn   (끝에 "layout: N problems")
## 빠르게 (v1.5.0g): 끝에 -- --apps=22,23 (그 앱만, 설정은 6을 넣을 때만) · -- --langs=ko,en · -- --no-big (큰 글자 건너뜀)

const LANGS := ["ko", "en", "ja", "zh"]
var problems := 0
var only_report := false


var only_apps: Array = []
var langs: Array = LANGS
var big := true


func _args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--apps="):
			only_apps = Array(a.substr(7).split(",")).map(func(x): return int(x))
		elif a.begins_with("--langs="):
			langs = Array(a.substr(8).split(","))
		elif a == "--no-big":
			big = false


func _apps() -> Array:
	return Apps.LIST.keys().filter(func(id): return only_apps.is_empty() or only_apps.has(id))


func _ready() -> void:
	await get_tree().process_frame
	_args()
	# 자리·크기만 재므로 그리지 않는다 (v1.5.0g, 몇 배 빠름). 프레임으로 기다리므로 --fixed-fps 60과 함께 돌린다.
	# GPU 파티클처럼 그려야 움직이는 것이 생기면 이 줄을 빼야 한다.
	RenderingServer.render_loop_enabled = false
	UI.anim_enabled = false
	var do_settings := only_apps.is_empty() or only_apps.has(6)
	for portrait in [false, true]:
		UI.stage = Vector2(540, 960) if portrait else UI.STAGE
		for lang in langs:
			UI.language = lang
			for id in _apps():
				var r := Apps.float_rect(id)
				await _check_app(id, r.size, "%s %s" % ["세로" if portrait else "가로", lang])
				if not portrait:
					await _check_app(id, Vector2(360, 300), "좁은창 %s" % lang)
			for sec in (["user", "display", "lock", "hgai", "notify", "auto", "apps", "access", "sound", "language", "about"] if do_settings else []):
				await _check_app(6, Apps.float_rect(6).size, "%s %s 설정:%s" % ["세로" if portrait else "가로", lang, sec], sec)
				if not portrait:
					await _check_app(6, Vector2(360, 300), "좁은창 %s 설정:%s" % [lang, sec], sec)
			if only_apps.is_empty():
				await _check_overlays("%s %s" % ["세로" if portrait else "가로", lang])
	# 큰 글자 (접근성, v1.2.0g): 아주 크게 + 가로·세로, 한국어·영어
	UI.font_size = 2
	for portrait in ([false, true] if big else []):
		UI.stage = Vector2(540, 960) if portrait else UI.STAGE
		for lang in ["ko", "en"].filter(func(l): return langs.has(l)):
			UI.language = lang
			for id in _apps():
				await _check_app(id, Apps.float_rect(id).size, "큰글자 %s %s" % ["세로" if portrait else "가로", lang])
			for sec in (["display", "apps", "access", "auto"] if do_settings else []):
				await _check_app(6, Apps.float_rect(6).size, "큰글자 %s %s 설정:%s" % ["세로" if portrait else "가로", lang, sec], sec)
	UI.font_size = 0
	UI.stage = UI.STAGE
	UI.language = "ko"
	print("layout: %d problems" % problems)
	get_tree().quit(1 if problems > 0 else 0)


func _check_app(id: int, sz: Vector2, tag: String, section := "") -> void:
	var w := OSWindow.new()
	w.setup(id, Apps.make_content(id))
	w.float_rect = Rect2(Vector2.ZERO, sz)
	w.position = Vector2.ZERO
	w.size = sz
	add_child(w)
	for i in 3:
		await get_tree().process_frame
	w.size = sz
	if section != "":
		w.content.show_section(section)
		await get_tree().process_frame
	await get_tree().process_frame
	_scan(w, Rect2(Vector2.ZERO, w.size), "%s app%d(%s) %dx%d" % [tag, id, Apps.app_name(id), sz.x, sz.y])
	w.free()


func _check_overlays(tag: String) -> void:
	var wiz := SetupWizard.new()
	add_child(wiz)
	for st in SetupWizard.STEPS.size():
		wiz.step = st
		wiz._show()
		await get_tree().process_frame
		await get_tree().process_frame
		_scan(wiz, Rect2(Vector2.ZERO, UI.stage), "%s 처음설정:%s" % [tag, wiz.current()])
	wiz.free()
	var nc := NotifCenter.new()
	nc.toasts = Toasts.new()
	add_child(nc.toasts)
	add_child(nc)
	nc.open()
	await get_tree().process_frame
	await get_tree().process_frame
	_scan(nc, Rect2(Vector2.ZERO, UI.stage), "%s 알림센터" % tag)
	nc.toasts.free()
	nc.free()
	var bs := BootScreen.new()
	add_child(bs)
	bs.size = UI.stage
	await get_tree().process_frame
	if true:
		bs._show_language_picker()
		await get_tree().process_frame
		await get_tree().process_frame
		_scan(bs, Rect2(Vector2.ZERO, UI.stage), "%s 언어고르기" % tag)
	bs.free()
	for mode in ["pin", "pattern"]:
		UI.set_lock(mode, "1235")
		var ls := LockScreen.new()
		add_child(ls)
		ls.size = UI.stage
		await get_tree().process_frame
		ls.lock()
		ls.unlock()
		await get_tree().process_frame
		await get_tree().process_frame
		_scan(ls, Rect2(Vector2.ZERO, UI.stage), "%s 잠금:%s" % [tag, mode])
		ls.free()
	UI.set_lock("swipe", "")
	var se := Search.new()
	add_child(se)
	se.open(null, "a")
	await get_tree().process_frame
	await get_tree().process_frame
	_scan(se, Rect2(Vector2.ZERO, UI.stage), "%s 찾기" % tag)
	se.free()


## 보이는 단추·글 상자·고르기 상자가 영역 밖이면 문제. 세로 스크롤 안은 가로만 본다
func _scan(root: Control, area: Rect2, tag: String) -> void:
	for n in _all(root):
		var c := n as Control
		if c == null or not c.is_visible_in_tree():
			continue
		if not (c is Button or c is LineEdit or c is Range or (c is Label and c.text != "" and not c.clip_text and c.autowrap_mode == TextServer.AUTOWRAP_OFF)):
			continue
		var r := c.get_global_rect()
		var a := area
		var sc := _scroll_parent(c)
		if sc:
			var sr := sc.get_global_rect()
			a = Rect2(Vector2(sr.position.x, -1e6), Vector2(sr.size.x, 2e6)) if sc.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED else sr
			if sc.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
				continue
		a = a.grow(2)
		if not a.encloses(r) and r.size.x > 0:
			problems += 1
			var t: String = c.text if "text" in c else ""
			print("  %s: %s '%s' %s outside %s" % [tag, c.get_class(), t.left(24).replace("\n", " "), r, a.grow(-2)])


func _scroll_parent(c: Node) -> ScrollContainer:
	var p := c.get_parent()
	while p:
		if p is ScrollContainer:
			return p
		p = p.get_parent()
	return null


func _all(n: Node) -> Array:
	var out := [n]
	for ch in n.get_children():
		out.append_array(_all(ch))
	return out
