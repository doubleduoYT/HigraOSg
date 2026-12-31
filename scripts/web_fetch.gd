class_name WebFetch
extends RefCounted
## 웹판에서 큰 파일을 처음 쓸 때 받기 (v1.1.0g): 음악(music/)·중국어 글꼴(fonts/).
## 페이지 옆 폴더에서 HTTP로 받아 user://(브라우저 저장소)에 두고 다음부터는 바로 쓴다.
## 받는 동안 on_progress(0–1)를 부른다. 성공하면 true.

const SIZES_MB := {"music/luminous.mp3": 4.1, "fonts/NotoSansSC.ttf": 3.6}


## 페이지 기준 주소 (웹이 아니면 상대 경로 그대로 — 시험용)
static func url(rel: String) -> String:
	if OS.has_feature("web"):
		return str(JavaScriptBridge.eval("new URL('%s', location.href).href" % rel.replace("'", "")))
	return rel


## 인터넷이 되는지 (웹: navigator.onLine, 다른 곳은 늘 true). 시험은 test_offline으로 끈다
static var test_offline := false


static func online() -> bool:
	if test_offline:
		return false
	if OS.has_feature("web"):
		return bool(JavaScriptBridge.eval("navigator.onLine"))
	return true


## 브라우저가 저장소(받은 음악·HGAIM·파일)를 지우지 않게 부탁 (v1.5.0g, 웹 오프라인)
static func ask_persist() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("navigator.storage && navigator.storage.persist && navigator.storage.persist()")


static func fetch(host: Node, rel: String, dst: String, on_progress := Callable()) -> bool:
	if FileAccess.file_exists(dst):
		return true
	if not online():
		UI.notify_ex.emit("인터넷", "오프라인이라 받을 수 없어요. 인터넷이 되면 다시 해 봐요", 0, {"quiet": true})
		return false
	DirAccess.make_dir_recursive_absolute(dst.get_base_dir())
	var req := HTTPRequest.new()
	req.download_file = dst + ".part"
	host.add_child(req)
	if req.request(url(rel)) != OK:
		req.queue_free()
		return false
	var total: float = SIZES_MB.get(rel, 5.0) * 1e6
	var t := Timer.new()
	t.wait_time = 0.25
	t.autostart = true
	if on_progress.is_valid():
		t.timeout.connect(func(): on_progress.call(clampf(req.get_downloaded_bytes() / total, 0.0, 0.99)))
	host.add_child(t)
	var r: Array = await req.request_completed
	t.queue_free()
	req.queue_free()
	if r[0] != HTTPRequest.RESULT_SUCCESS or r[1] != 200:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(dst + ".part"))
		return false
	DirAccess.rename_absolute(dst + ".part", dst)
	if on_progress.is_valid():
		on_progress.call(1.0)
	return true
