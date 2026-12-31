class_name Perm
extends RefCounted
## 앱 권한 (v1.1.0g, 진짜 OS의 권한 모델 연습): 앱이 처음 기기 파일을 읽으려 하면 "허용할까요?"를 묻고
## UI.permissions에 기억한다. 설정 › 앱에서 바꿀 수 있다.

const NAMES := {"files": "기기 파일 읽기", "photos": "사진·그림 읽기", "mic": "마이크"}
## 권한을 쓰는 앱: {앱 번호: [권한…]}
const USES := {2: ["files"], 11: ["files"], 18: ["photos"], 20: ["mic"]}
## v1.3.0g: 안드로이드에서는 HigraOSg 안의 "허용" 뒤에 기기의 진짜 권한도 받는다 (거절하면 쓰지 않음).
## 안드로이드 13(API 33)부터는 사진·음악 권한이 따로, 12까지는 저장소 읽기 하나.

## 시험용: "allow"·"deny"면 묻지 않고 그 답
static var auto_answer := ""


static func state(app_id: int, perm: String) -> String:
	return str(UI.permissions.get("%d:%s" % [Apps.base(app_id), perm], ""))


static func set_state(app_id: int, perm: String, v: String) -> void:
	var d: Dictionary = UI.permissions.duplicate()
	if v == "":
		d.erase("%d:%s" % [Apps.base(app_id), perm])
	else:
		d["%d:%s" % [Apps.base(app_id), perm]] = v
	UI.permissions = d


## 권한 기록 (v1.2.0g): 언제 어떤 앱이 권한을 썼는지 [[유닉스 시각, 앱, 권한], …] 30개까지
static func log_use(app_id: int, perm: String) -> void:
	var l: Array = UI.perm_log.duplicate()
	l.append([int(Time.get_unix_time_from_system()), Apps.base(app_id), perm])
	UI.perm_log = l.slice(-30)


static func describe_log(e: Array) -> String:
	var t := Time.get_datetime_dict_from_unix_time(int(e[0]) + int(Time.get_time_zone_from_system().bias) * 60)
	return "%d/%d %02d:%02d  %s · %s" % [t.month, t.day, t.hour, t.minute,
		TranslationServer.translate(Apps.app_name(int(e[1]))), TranslationServer.translate(NAMES.get(e[2], e[2]))]


## 이 앱·권한에 필요한 안드로이드 권한 이름들 (안드로이드가 아니면 빈 배열)
static func android_names(app_id: int, perm: String, sdk := -1) -> PackedStringArray:
	if sdk < 0:
		if OS.get_name() != "Android":
			return PackedStringArray()
		sdk = android_sdk()
	if perm == "mic":
		return PackedStringArray(["android.permission.RECORD_AUDIO"])
	if sdk < 33:
		return PackedStringArray(["android.permission.READ_EXTERNAL_STORAGE"])
	match Apps.base(app_id):
		2:
			return PackedStringArray(["android.permission.READ_MEDIA_AUDIO"])
		18:
			return PackedStringArray(["android.permission.READ_MEDIA_IMAGES"])
	return PackedStringArray(["android.permission.READ_MEDIA_IMAGES", "android.permission.READ_MEDIA_AUDIO"])


## 안드로이드 API 단계 (버전 글 "13" → 33 정도로 어림. 모르면 33)
static func android_sdk() -> int:
	var v := OS.get_version().get_slice(".", 0)
	if not v.is_valid_int():
		return 33
	var major := int(v)
	const MAP := {8: 26, 9: 28, 10: 29, 11: 30, 12: 31, 13: 33, 14: 34, 15: 35, 16: 36}
	return MAP.get(major, 36 if major > 16 else 26)


## 기기 권한이 다 있으면 true
static func device_granted(names: PackedStringArray) -> bool:
	var got := OS.get_granted_permissions()
	for n in names:
		if not got.has(n):
			return false
	return true


## HigraOSg 안에서 허용된 뒤: 기기 권한도 받고 나서 on_ok (안드로이드가 아니면 바로)
static func _device_then(host: Node, app_id: int, perm: String, on_ok: Callable) -> void:
	var names := android_names(app_id, perm)
	if names.is_empty() or device_granted(names):
		log_use(app_id, perm)
		on_ok.call()
		return
	var tree := host.get_tree()
	var left := Array(names)
	var cb := [Callable()]
	cb[0] = func(p: String, granted: bool):
		if not left.has(p):
			return
		left.erase(p)
		if not granted:
			left.clear()
			tree.on_request_permissions_result.disconnect(cb[0])
			UI.notify.emit(Apps.app_name(app_id), "기기에서 권한을 허용하지 않았어요. 휴대폰 설정 › 앱 › HigraOSg에서 켤 수 있어요", 6)
			return
		if left.is_empty():
			tree.on_request_permissions_result.disconnect(cb[0])
			log_use(app_id, perm)
			on_ok.call()
	tree.on_request_permissions_result.connect(cb[0])
	for n in names:
		if OS.request_permission(n):
			cb[0].call(n, true)   # 이미 있으면 바로


## 허용돼 있으면 바로 on_ok, 거부돼 있으면 안내, 처음이면 묻는다
static func ask(host: Node, app_id: int, perm: String, on_ok: Callable) -> void:
	var st := state(app_id, perm)
	if st == "" and auto_answer != "":
		st = auto_answer
		set_state(app_id, perm, st)
	if st == "allow":
		_device_then(host, app_id, perm, on_ok)
		return
	if st == "deny":
		UI.notify.emit(Apps.app_name(app_id), "권한이 꺼져 있어요. 설정 › 앱에서 켤 수 있어요", 6)
		return
	_dialog(host, app_id, perm, on_ok)


static func _dialog(host: Node, app_id: int, perm: String, on_ok: Callable) -> void:
	var ts := TranslationServer
	var layer := Control.new()
	layer.name = "PermissionAsk"
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var p := PanelContainer.new()
	var st := UI.box(Color(0.1, 0.13, 0.22, 0.98), 16, Color(1, 1, 1, 0.2), 1)
	for side in ["left", "right", "top", "bottom"]:
		st.set("content_margin_" + side, 16)
	p.add_theme_stylebox_override("panel", st)
	layer.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var icon := TextureRect.new()
	icon.texture = AppIcon.texture_for(app_id)
	icon.custom_minimum_size = Vector2(48, 48)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	v.add_child(icon)
	var q := UI.wlabel(ts.translate("%s에서 %s을(를) 허용할까요?") % [ts.translate(Apps.app_name(app_id)), ts.translate(NAMES.get(perm, perm))], 17)
	q.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	q.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	q.custom_minimum_size.x = minf(320, UI.stage.x - 80)
	v.add_child(q)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	var no := UI.button("허용 안 함", UI.BUTTON, 15, 12)
	no.name = "Deny"
	var yes := UI.button("허용", UI.BUTTON_OP, 15, 12)
	yes.name = "Allow"
	for b in [no, yes]:
		b.custom_minimum_size = Vector2(110, 38)
		row.add_child(b)
	no.pressed.connect(func():
		set_state(app_id, perm, "deny")
		layer.queue_free())
	yes.pressed.connect(func():
		set_state(app_id, perm, "allow")
		layer.queue_free()
		_device_then(host, app_id, perm, on_ok))
	host.get_tree().root.add_child(layer)
	await host.get_tree().process_frame
	if is_instance_valid(p):
		p.position = (UI.stage - p.size) / 2.0
