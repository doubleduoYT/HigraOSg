extends Node
## 사용 시간 (v1.0.0g, Overuse Controller 첫 판): 앞에 있는 앱 창의 시간을 날마다 센다 (최근 7일).
## 설정 › 사용 시간에서 앱마다 하루 제한(분)을 두면, 넘을 때 알리고 창을 내린다 ("5분 더"로 늘릴 수 있음).

signal limit_reached(app_id: int)
## 계속 쓴 지 UI.break_every_min분 (v1.1.0g)
signal break_due(minutes: int)
## 집중 모드가 켜지고 꺼질 때
signal focus_changed(on: bool)

var continuous := 0.0   # 쉬지 않고 쓴 초 (1분 넘게 쉬면 0)
var _idle := 0.0
var focus_until_ms := 0
var _dnd_before := false
## 집중 모드에도 늘 열리는 앱 (설정·전원·작업 관리자·사용 시간)
const ALWAYS := [6, 7, 16, 17]

const PATH := "user://usage.json"
const KEEP_DAYS := 7

var days := {}        # "YYYY-MM-DD" → {"앱 번호": 초}
var extra := {}       # 오늘 "5분 더"로 늘린 분: {"앱 번호": 분}
var _warned := {}     # 오늘 이미 알린 앱
var _dirty := 0.0


func _ready() -> void:
	reload()


func reload() -> void:
	days = {}
	if UI.persist and FileAccess.file_exists(PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if d is Dictionary:
			for k in d:
				if d[k] is Dictionary:
					days[k] = d[k]


static func today() -> String:
	return Time.get_date_string_from_system()


## main이 매 프레임 앞 창의 앱으로 부른다 (잠금·부팅 중이면 0)
func tick(app_id: int, delta: float) -> void:
	if UI.guest:
		return   # 손님이 쓴 시간은 세지 않음
	if focus_until_ms > 0 and Time.get_ticks_msec() >= focus_until_ms:
		stop_focus()
	if app_id <= 0:
		_idle += delta
		if _idle >= 60.0:
			continuous = 0.0
		return
	_idle = 0.0
	continuous += delta
	if UI.break_every_min > 0 and continuous >= UI.break_every_min * 60:
		continuous = 0.0
		break_due.emit(UI.break_every_min)
	var t := today()
	if not days.has(t):
		days[t] = {}
		extra.clear()
		_warned.clear()
		_trim()
	var k := str(app_id)
	days[t][k] = float(days[t].get(k, 0.0)) + delta
	_dirty += delta
	if _dirty >= 30.0:
		save()
	var lim := limit_for(app_id)
	if lim > 0 and seconds(app_id) >= lim * 60 and not _warned.has(k):
		_warned[k] = true
		limit_reached.emit(app_id)


## ---- 집중 모드 (HyperFocus 첫 판): 정한 시간 동안 UI.focus_apps만 열리고 방해 금지 ----
func start_focus(minutes: int) -> void:
	if focus_until_ms <= 0:
		_dnd_before = UI.dnd
	focus_until_ms = Time.get_ticks_msec() + minutes * 60000
	UI.dnd = true
	focus_changed.emit(true)


func stop_focus() -> void:
	if focus_until_ms <= 0:
		return
	focus_until_ms = 0
	UI.dnd = _dnd_before
	focus_changed.emit(false)
	UI.notify.emit("사용 시간", "집중 모드가 끝났어요", 16)


func focusing() -> bool:
	return focus_until_ms > 0


func focus_left_sec() -> int:
	return maxi(0, (focus_until_ms - Time.get_ticks_msec()) / 1000) if focusing() else 0


## 집중 모드에 이 앱을 열 수 있는가
func focus_allows(app_id: int) -> bool:
	return not focusing() or app_id in ALWAYS or app_id in UI.focus_apps


func limit_for(app_id: int) -> int:
	var base := int(UI.usage_limits.get(str(app_id), 0))
	return base + int(extra.get(str(app_id), 0)) if base > 0 else 0


func over_limit(app_id: int) -> bool:
	var lim := limit_for(app_id)
	return lim > 0 and seconds(app_id) >= lim * 60


func add_minutes(app_id: int, m := 5) -> void:
	var k := str(app_id)
	extra[k] = int(extra.get(k, 0)) + m
	_warned.erase(k)


## 오늘(또는 그날) 앱 하나의 초
func seconds(app_id: int, day := "") -> float:
	return float(days.get(day if day != "" else today(), {}).get(str(app_id), 0.0))


## 그날 앱별 [앱 번호, 초]를 많이 쓴 차례로
func ranking(day := "") -> Array:
	var d: Dictionary = days.get(day if day != "" else today(), {})
	var out: Array = []
	for k in d:
		out.append([int(k), float(d[k])])
	out.sort_custom(func(a, b): return a[1] > b[1])
	return out


func total(day := "") -> float:
	var s := 0.0
	for r in ranking(day):
		s += r[1]
	return s


## 최근 n일 날짜 (오래된 것부터)
static func last_days(n := KEEP_DAYS) -> Array:
	var out: Array = []
	var now := int(Time.get_unix_time_from_system())
	for i in range(n - 1, -1, -1):
		out.append(Time.get_date_string_from_unix_time(now - i * 86400))
	return out


func _trim() -> void:
	var keep := last_days()
	for k in days.keys():
		if not k in keep:
			days.erase(k)


func save() -> void:
	_dirty = 0.0
	if UI.persist:
		UI.write_text(PATH, JSON.stringify(days))


func _exit_tree() -> void:
	if _dirty > 0:
		save()


static func fmt(secs: float) -> String:
	var m := int(secs) / 60
	if m >= 60:
		return TranslationServer.translate("%d시간 %d분") % [m / 60, m % 60]
	if m > 0:
		return TranslationServer.translate("%d분") % m
	return TranslationServer.translate("1분 미만")
