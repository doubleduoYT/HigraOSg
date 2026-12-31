class_name Backup
extends RefCounted
## 전체 백업·되살리기 (v1.0.0g, HigraSync 첫 판): 설정·가상 파일(메모·달력·셸 기록)·문자·HGAI 대화·그림판 그림·
## 직접 넣은 바탕화면·내 음악 목록·사용 시간을 JSON 파일 하나로. PIN·패턴은 빼고, 내 음악 파일 자체는 크기 때문에 목록만.

const MARK := "higraosg_backup"
const PAINT := "user://paint.png"
const USAGE := "user://usage.json"


static func make() -> String:
	var d := {MARK: 1, "version": UI.VERSION, "made": Time.get_datetime_string_from_system()}
	d["settings"] = JSON.parse_string(UI.export_settings())
	d["vfs"] = JSON.parse_string(UI.fs.to_json())
	d["messages"] = Comm.messages
	d["hgai"] = _json_file("user://hgai_history.json")
	d["usage"] = _json_file(USAGE)
	d["music"] = Audio.tracks.filter(func(t): return t.get("user", false)).map(func(t): return t.get("title", ""))
	for pair in [["paint", PAINT], ["wallpaper", UI.CUSTOM_WALL]]:
		if FileAccess.file_exists(pair[1]):
			d[pair[0]] = Marshalls.raw_to_base64(FileAccess.get_file_as_bytes(pair[1]))
	return JSON.stringify(d)


## ---- 비밀번호로 잠근 백업 (v1.5.0g): AES-256-CBC, 열쇠는 비밀번호+소금을 SHA-256으로 2만 번 ----
const ENC_MARK := "higraosg_backup_locked"
const ROUNDS := 20000


static func _key(pw: String, salt: PackedByteArray) -> PackedByteArray:
	var k := pw.to_utf8_buffer() + salt
	for i in ROUNDS:
		var h := HashingContext.new()
		h.start(HashingContext.HASH_SHA256)
		h.update(k)
		h.update(salt)
		k = h.finish()
	return k


static func is_locked(text: String) -> bool:
	return text.begins_with("{") and text.contains(ENC_MARK)


static func lock(text: String, pw: String) -> String:
	var crypto := Crypto.new()
	var salt := crypto.generate_random_bytes(16)
	var iv := crypto.generate_random_bytes(16)
	var data := text.to_utf8_buffer()
	var pad := 16 - data.size() % 16
	for i in pad:
		data.append(pad)
	var aes := AESContext.new()
	aes.start(AESContext.MODE_CBC_ENCRYPT, _key(pw, salt), iv)
	var enc := aes.update(data)
	aes.finish()
	return JSON.stringify({ENC_MARK: 1, "salt": Marshalls.raw_to_base64(salt), "iv": Marshalls.raw_to_base64(iv),
		"check": text.sha256_text(), "data": Marshalls.raw_to_base64(enc)})


## 풀기. 비밀번호가 틀리거나 망가졌으면 ""
static func unlock(text: String, pw: String) -> String:
	var d = JSON.parse_string(text)
	if not d is Dictionary or not d.has(ENC_MARK):
		return ""
	var salt := Marshalls.base64_to_raw(str(d.get("salt", "")))
	var iv := Marshalls.base64_to_raw(str(d.get("iv", "")))
	var enc := Marshalls.base64_to_raw(str(d.get("data", "")))
	if salt.size() != 16 or iv.size() != 16 or enc.is_empty() or enc.size() % 16 != 0:
		return ""
	var aes := AESContext.new()
	aes.start(AESContext.MODE_CBC_DECRYPT, _key(pw, salt), iv)
	var dec := aes.update(enc)
	aes.finish()
	var pad := dec[dec.size() - 1]
	if pad < 1 or pad > 16:
		return ""
	var out := dec.slice(0, dec.size() - pad).get_string_from_utf8()
	return out if out.sha256_text() == str(d.get("check", "")) else ""


static func _json_file(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))


## 되살리기. 되살린 묶음 이름들, 백업 파일이 아니면 빈 배열
static func restore(text: String) -> Array:
	var d = JSON.parse_string(text)
	if not d is Dictionary or not d.has(MARK):
		return []
	var done: Array = []
	if d.get("settings") is Dictionary and UI.import_settings(JSON.stringify(d.settings)) >= 0:
		done.append("settings")
	if d.get("vfs") != null:
		UI.fs.load_json(JSON.stringify(d.vfs))
		UI.fs.changed.emit()
		done.append("files")
	if d.get("messages") is Dictionary:
		Comm.messages = d.messages
		Comm._save()
		done.append("messages")
	if d.get("hgai") is Array:
		UI.write_text("user://hgai_history.json", JSON.stringify(d.hgai))
		done.append("hgai")
	if d.get("usage") is Dictionary:
		UI.write_text(USAGE, JSON.stringify(d.usage))
		Usage.reload()
		done.append("usage")
	for pair in [["paint", PAINT], ["wallpaper", UI.CUSTOM_WALL]]:
		if d.get(pair[0]) is String:
			var raw := Marshalls.base64_to_raw(d[pair[0]])
			if raw.size() > 8 and raw.slice(1, 4).get_string_from_ascii() == "PNG":
				UI.write_bytes(pair[1], raw)
				done.append(pair[0])
	if "wallpaper" in done:
		UI.settings_changed.emit("wallpaper")
	return done
