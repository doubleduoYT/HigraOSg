extends Node
## 전화·문자 공용 상태 (엔트리판 docs/COMMUNICATIONS_ENTRY.md의 계약을 Godot으로): 가상 연락처, 문자, 통화 기록.
## 연락처는 모두 가상이다(HG OS 2의 계정·메시지 목록은 남의 데이터라 옮기지 않음). 문자는 user://에 저장.

signal messages_changed(contact: String)
signal call_changed

const CONTACTS := [
	{"key": "sim-info", "name": "가상 안내", "number": "010-0000-0000"},
	{"key": "sim-test", "name": "가상 테스트", "number": "010-1234-5678"},
	{"key": "hgsoft", "name": "HGSoft", "number": "1588-2024"},
]
const PATH := "user://messages.json"
const MAX_MESSAGES := 100
const MAX_LOG := 20

var messages := {}     # key → [{"me": bool, "text": String, "time": String, "read": bool}]
var call_log: Array = []   # [{"key", "number", "dir", "result", "secs"}]
var call_state := "idle"   # idle · outgoing · connected
var call_number := ""
var call_started_ms := 0
var _ring_timer: SceneTreeTimer


func _ready() -> void:
	if UI.persist and FileAccess.file_exists(PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if d is Dictionary:
			messages = d
	if messages.is_empty():
		messages = {"sim-info": [{"me": false, "text": "HigraOSg에 오신 것을 환영해요! 문자를 보내 보세요.", "time": _now(), "read": false}],
			"sim-test": [], "hgsoft": []}


## 가상 연락처 + 내가 더한 연락처 (v1.5.0g, Contacts). 손님은 가상만
func all_contacts() -> Array:
	var out: Array = CONTACTS.duplicate(true)
	if not UI.guest:
		out.append_array(Contacts.all())
	return out


func contact(key: String) -> Dictionary:
	for c in all_contacts():
		if c.key == key:
			return c
	return {}


func by_number(number: String) -> Dictionary:
	var n := Contacts.digits(number)
	for c in all_contacts():
		if Contacts.digits(c.number) == n:
			return c
	return {}


func unread(key := "") -> int:
	var n := 0
	for k in messages:
		if key == "" or k == key:
			for m in messages[k]:
				if not m.me and not m.read:
					n += 1
	return n


func mark_read(key: String) -> void:
	for m in messages.get(key, []):
		m.read = true
	_save()
	messages_changed.emit(key)


func send(key: String, text: String) -> void:
	text = text.strip_edges().left(100)
	if text == "":
		return
	_add(key, true, text)
	# 가상 연락처의 답장
	var reply := ""
	match key:
		"sim-test":
			reply = tr("받았어요: ") + text
		"sim-info":
			reply = "가상 안내입니다. 셸에서 help를 입력하면 명령을 볼 수 있어요."
		"hgsoft":
			reply = "HGSoft입니다. HigraOSg를 써 주셔서 고마워요!"
	if reply != "":
		get_tree().create_timer(1.2).timeout.connect(func():
			_add(key, false, reply)
			UI.notify_ex.emit(contact(key).name, reply, 4, {"actions": [["답장", func(): UI.request_chat.emit(key)],
				["읽음", func(): mark_read(key)]]}))   # 알림이 이름을 tr()로


func _add(key: String, me: bool, text: String) -> void:
	var list: Array = messages.get(key, [])
	list.append({"me": me, "text": text, "time": _now(), "read": me})
	while list.size() > MAX_MESSAGES:
		list.pop_front()
	messages[key] = list
	_save()
	messages_changed.emit(key)


func _save() -> void:
	if not UI.persist:
		return
	UI.write_text(PATH, JSON.stringify(messages))


static func _now() -> String:
	var t := Time.get_datetime_dict_from_system()
	return "%d/%d %02d:%02d" % [t.month, t.day, t.hour, t.minute]


## 전화 걸기: 가상 연락처는 2초 뒤 받고, 없는 번호는 1.5초 뒤 끊긴다
func dial(number: String) -> void:
	if call_state != "idle" or number.strip_edges() == "":
		return
	call_number = number
	call_state = "outgoing"
	Audio.pause_for_call()
	Audio.sfx("ring")
	call_changed.emit()
	var known := not by_number(number).is_empty()
	_ring_timer = get_tree().create_timer(2.0 if known else 1.5)
	_ring_timer.timeout.connect(func():
		if call_state != "outgoing" or call_number != number:
			return
		if known:
			call_state = "connected"
			call_started_ms = Time.get_ticks_msec()
			call_changed.emit()
		else:
			_end("no_answer"))


func hang_up() -> void:
	if call_state == "connected":
		_end("ended")
	elif call_state == "outgoing":
		_end("cancelled")


func call_seconds() -> int:
	return (Time.get_ticks_msec() - call_started_ms) / 1000 if call_state == "connected" else 0


func _end(result: String) -> void:
	var c := by_number(call_number)
	call_log.push_front({"key": c.get("key", ""), "number": call_number, "dir": "out", "result": result, "secs": call_seconds()})
	while call_log.size() > MAX_LOG:
		call_log.pop_back()
	call_state = "idle"
	call_number = ""
	Audio.resume_after_call()
	call_changed.emit()
