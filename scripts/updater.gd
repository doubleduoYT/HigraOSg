class_name Updater
extends RefCounted
## 새 버전 확인 (v1.1.0g, 설정 › 정보에서 켤 때만): 하루 한 번 공개 저장소의 최신 릴리스 태그를 읽어
## 지금 버전보다 새것이면 알린다. 이름·기기 정보 같은 것은 보내지 않는다 (주소 하나를 GET).

const URL := "https://api.github.com/repos/doubleduoYT/HigraOSg/releases/latest"
const PAGE := "https://github.com/doubleduoYT/HigraOSg/releases/latest"
const STAMP := "user://update_check.txt"


## "v1.10.2g" → [1, 10, 2] (못 읽으면 빈 배열)
static func parse(v: String) -> Array:
	var m := RegEx.create_from_string("v?([0-9]+)\\.([0-9]+)\\.([0-9]+)").search(v)
	return [int(m.get_string(1)), int(m.get_string(2)), int(m.get_string(3))] if m else []


static func newer(remote: String, local: String) -> bool:
	var a := parse(remote)
	var b := parse(local)
	if a.is_empty() or b.is_empty():
		return false
	for i in 3:
		if a[i] != b[i]:
			return a[i] > b[i]
	return false


## 오늘 이미 봤으면 안 봄. 새 버전 태그 (없으면 "")
static func check(host: Node, force := false) -> String:
	if not UI.update_check and not force:
		return ""
	var today := Time.get_date_string_from_system()
	if not force and FileAccess.file_exists(STAMP) and FileAccess.get_file_as_string(STAMP).strip_edges() == today:
		return ""
	UI.write_text(STAMP, today)
	var req := HTTPRequest.new()
	req.timeout = 15
	host.add_child(req)
	if req.request(URL, PackedStringArray(["Accept: application/vnd.github+json", "User-Agent: HigraOSg"])) != OK:
		req.queue_free()
		return ""
	var r: Array = await req.request_completed
	req.queue_free()
	if r[0] != HTTPRequest.RESULT_SUCCESS or r[1] != 200:
		return ""
	var d = JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8())
	if not d is Dictionary:
		return ""
	var tag := str(d.get("tag_name", ""))
	return tag if newer(tag, UI.VERSION) else ""
