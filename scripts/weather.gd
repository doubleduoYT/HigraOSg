extends Node
## 날씨 서비스: Open-Meteo(키 없음)에서 도시별 오늘·내일·모레 최저/최고와 하늘. 홈 위젯(619)·날씨 앱(624)이 같이 쓴다.
## 엔트리판은 엔트리 날씨 블록을 썼고, 같은 도시 10곳·같은 한국어 하늘 글을 쓴다. 보내는 것은 도시 좌표뿐.
## 못 받으면 빈 값 → "정보 없음" (가짜 날씨를 보이지 않는다, 엔트리판 규칙).

signal updated(city: int)

const CITIES := [
	["서울", 37.5665, 126.978], ["부산", 35.1796, 129.0756], ["대구", 35.8714, 128.6014],
	["인천", 37.4563, 126.7052], ["광주", 35.1595, 126.8526], ["대전", 36.3504, 127.3845],
	["울산", 35.5384, 129.3114], ["세종", 36.48, 127.289], ["강원", 37.8813, 127.7298], ["제주", 33.4996, 126.5312],
]
const REFRESH_MS := 600000

var data := {}        # city → [{"sky", "min", "max"} × 3]
var _fetched := {}    # city → ticks
var _queue: Array[int] = []
var _http: HTTPRequest
var _busy := -1


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.timeout = 10.0
	_http.request_completed.connect(_done)
	add_child(_http)
	var t := Timer.new()
	t.wait_time = 60.0
	t.autostart = true
	t.timeout.connect(func():
		for c in _fetched.keys():
			fetch(c))
	add_child(t)


func days(city: int) -> Array:
	return data.get(city, [])


func fetch(city: int, force := false) -> void:
	if not force and _fetched.has(city) and Time.get_ticks_msec() - _fetched[city] < REFRESH_MS:
		return
	if city == _busy or city in _queue:
		return
	_queue.append(city)
	_next()


func _next() -> void:
	if _busy >= 0 or _queue.is_empty():
		return
	_busy = _queue.pop_front()
	var c: Array = CITIES[_busy]
	var url := "https://api.open-meteo.com/v1/forecast?latitude=%s&longitude=%s&daily=weather_code,temperature_2m_max,temperature_2m_min&timezone=Asia%%2FSeoul&forecast_days=3" % [c[1], c[2]]
	if _http.request(url) != OK:
		_finish([])


func _done(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	var out := []
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		var j = JSON.parse_string(body.get_string_from_utf8())
		if j is Dictionary and j.get("daily") is Dictionary:
			var d: Dictionary = j["daily"]
			for i in mini(3, d["weather_code"].size()):
				out.append({"sky": sky_from_code(int(d["weather_code"][i])),
					"min": roundi(d["temperature_2m_min"][i]), "max": roundi(d["temperature_2m_max"][i])})
	_finish(out)


func _finish(out: Array) -> void:
	var c := _busy
	_busy = -1
	_fetched[c] = Time.get_ticks_msec()
	if out.is_empty():
		_fetched[c] -= REFRESH_MS - 30000  # 실패하면 30초 뒤 다시
		data.erase(c)
	else:
		data[c] = out
	updated.emit(c)
	_next()


## WMO 날씨 코드 → 엔트리판 하늘 글
static func sky_from_code(c: int) -> String:
	if c == 0:
		return "맑음"
	if c <= 2:
		return "구름조금"
	if c == 3 or c == 45 or c == 48:
		return "흐림"
	if c in [56, 57, 66, 67]:
		return "눈비"
	if (c >= 71 and c <= 77) or c == 85 or c == 86:
		return "눈"
	if c >= 95:
		return "뇌우"
	if c >= 80:
		return "소나기"
	return "비"
