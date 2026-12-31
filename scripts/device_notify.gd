class_name DeviceNotify
extends RefCounted
## 기기 알림 (v1.4.0g, 안드로이드): 앱이 뒤로 가거나 꺼져 있어도 일정·할 일·알람·타이머 알림이 오게.
## 앱이 뒤로 갈 때 앞으로 이틀 동안 알릴 것을 기기(AlarmManager)에 예약하고, 다시 앞으로 오면 지운다
## (앱이 켜져 있을 때는 HigraOSg 안의 알림이 알리므로 겹치지 않게).
## 자바 쪽은 android/notify/HgNotify.java — tools/android_notify.py가 APK에 넣는다. 없으면 아무것도 안 한다.

const CLASS := "com.hgsoft.higraosg.HgNotify"
const BASE_ID := 4100
const MAX := 40
const DAYS := 2

static var _java: Variant = null
static var _tried := false
static var _scheduled: Array = []    # 예약한 id들
## 시험용: 예약 대신 여기에 모은다 [[id, 유닉스 초, 제목, 글, 종류], …]
## v1.5.0g: 종류("alarm"·"timer"·"todo"·"event")에 따라 알림 단추가 달라지고, 휴대폰을 다시 켜도 예약이 남는다
static var test_log: Array = []
static var test_mode := false


static func _cls() -> Variant:
	if not _tried:
		_tried = true
		if OS.get_name() == "Android" and Engine.has_singleton("JavaClassWrapper"):
			var w = JavaClassWrapper.wrap(CLASS)
			if w != null:
				_java = w
	return _java


## 기기 알림을 쓸 수 있는가 (APK에 HgNotify가 들어 있고 설정에서 켜 둠)
static func available() -> bool:
	return UI.device_notify and (test_mode or _cls() != null)


## 안드로이드 13+: 알림 권한 묻기 (한 번)
static func ask_permission() -> void:
	if OS.get_name() != "Android" or not UI.device_notify:
		return
	if Perm.android_sdk() >= 33 and not OS.get_granted_permissions().has("android.permission.POST_NOTIFICATIONS"):
		OS.request_permission("android.permission.POST_NOTIFICATIONS")


## 앞으로 알릴 것 [[유닉스 초, 제목, 글], …] (now_unix부터 DAYS일)
static func upcoming(now_unix: int) -> Array:
	var out: Array = []
	var bias := int(Time.get_time_zone_from_system().bias) * 60
	var today := Cal.today()
	var end := now_unix + DAYS * 86400
	var at := func(date: String, hm: String) -> int:
		var d := Cal.parse_date(date)
		return int(Time.get_unix_time_from_datetime_dict({"year": d.year, "month": d.month, "day": d.day,
			"hour": int(hm.substr(0, 2)), "minute": int(hm.substr(3, 2)), "second": 0})) - bias
	var ts := TranslationServer
	for x in Cal.upcoming(today, DAYS + 1):
		var e: Dictionary = x[1]
		if e.get("time", "") != "":
			out.append([at.call(x[0], e.time), ts.translate("달력"), Cal.describe(e), "event"])
	for it in Todo.all():
		if not it.done and it.due != "" and it.time != "":
			out.append([at.call(it.due, it.time), ts.translate("할 일"), it.text, "todo"])
	var d := today
	for i in DAYS + 1:
		for a in UI.alarms:
			if a.get("on", true) and Alarm.rings(a, d, a.time):
				out.append([at.call(d, a.time), ts.translate("알람"), ts.translate("%s 알람") % a.time + ("  · " + a.label if a.get("label", "") != "" else ""), "alarm"])
		d = Cal.add_days(d, 1)
	if UI.timer_end_ms > 0:
		out.append([now_unix + maxi(1, (UI.timer_end_ms - Time.get_ticks_msec()) / 1000), ts.translate("타이머"), ts.translate("시간이 다 됐어요"), "timer"])
	out = out.filter(func(x): return x[0] > now_unix and x[0] <= end)
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out.slice(0, MAX)


## 앱이 뒤로 갈 때: 다 지우고 다시 예약. 예약한 수
static func schedule_all() -> int:
	cancel_all()
	if not available():
		return 0
	var now := int(Time.get_unix_time_from_system())
	var list := upcoming(now)
	for i in list.size():
		var id := BASE_ID + i
		var x: Array = list[i]
		if test_mode:
			test_log.append([id, x[0], x[1], x[2], x[3]])
		elif java_version() >= 2:
			_java.schedule2(id, int(x[0]) * 1000, str(x[1]), str(x[2]), str(x[3]))
		else:
			_java.schedule(id, int(x[0]) * 1000, str(x[1]), str(x[2]))
		_scheduled.append(id)
	return list.size()


## 앱이 앞으로 올 때: 예약 지우기 (HigraOSg 안에서 알리니까)
static func cancel_all() -> void:
	for id in _scheduled:
		if test_mode:
			test_log = test_log.filter(func(x): return x[0] != id)
		elif _cls() != null:
			_java.cancel(id)
	_scheduled.clear()


static var _ver := -1


static func java_version() -> int:
	if _ver < 0:
		_ver = int(_cls().version()) if _cls() != null else 0
	return _ver


## 시험용: 알림에서 "끝냈어"를 누른 것처럼
static var test_done := ""


## 앱이 앞으로 올 때 (v1.5.0g): 알림에서 "끝냈어"를 누른 할 일을 끝냄으로. 끝낸 수
static func apply_done() -> int:
	var s := ""
	if test_mode:
		s = test_done
		test_done = ""
	elif _cls() != null and java_version() >= 2:
		s = str(_java.takeDone())
	var n := 0
	for text in s.split("\n", false):
		for it in Todo.all():
			if not it.done and it.text == text:
				Todo.set_done(int(it.i))
				n += 1
				break
	return n


## 안드로이드 12+: 정확한 알람이 막혀 있으면 false (설정에서 안내)
static func can_exact() -> bool:
	if _cls() == null or java_version() < 2:
		return true
	return bool(_java.canExact())


static func open_exact_settings() -> bool:
	if _cls() == null or java_version() < 2:
		return false
	return bool(_java.openExactSettings())


## 바로 기기 알림 하나 (앱이 뒤에 있을 때 HigraOSg 알림 대신)
static func show(title: String, body: String) -> bool:
	if not available() or test_mode:
		return false
	return bool(_java.show(BASE_ID + MAX + 1, title, body))


## Alarm이 부름: 알람이 바뀌면 다음에 뒤로 갈 때 다시 예약되므로 권한만 챙긴다
static func schedule_alarm(_a: Dictionary) -> void:
	ask_permission()


static func cancel_alarm(_a: Dictionary) -> void:
	pass
