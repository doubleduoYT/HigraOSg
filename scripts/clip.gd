class_name Clip
extends RefCounted
## 클립보드 기록 (v1.4.0g): 최근 복사한 글 10개 (기기에 저장하지 않음, 켜 있는 동안만).
## 복사는 Clip.copy로, 다른 곳(글 칸의 Ctrl+C 등)에서 복사한 것은 main이 2초마다 살펴 더한다 (웹은 못 읽어서 안 함).
## 찾기(Ctrl+K)에 "클립보드"를 치거나 알림 센터에서 다시 복사한다.

const MAX := 10
static var history: Array = []
static var _last := ""


static func add(t: String) -> void:
	t = t.strip_edges()
	if t == "" or t.length() > 2000:
		return
	history.erase(t)
	history.push_front(t)
	history = history.slice(0, MAX)
	_last = t


static func copy(t: String) -> void:
	DisplayServer.clipboard_set(t)
	add(t)


## main이 부름: 바깥에서 복사한 글이 바뀌었으면 더한다. 더했으면 true
static func poll() -> bool:
	if OS.has_feature("web") or DisplayServer.get_name() == "headless":
		return false
	var t := DisplayServer.clipboard_get()
	if t == _last or t.strip_edges() == "":
		return false
	_last = t
	add(t)
	return true


static func clear() -> void:
	history.clear()


## 한 줄로 보이기
static func short(t: String, n := 40) -> String:
	var s := " ".join(t.split("\n", false)).strip_edges()
	return s.left(n) + ("…" if s.length() > n else "")
