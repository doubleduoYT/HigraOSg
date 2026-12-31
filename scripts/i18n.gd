class_name I18n
## 언어 (설정 › 언어): 화면 글은 한국어를 열쇠로 쓰고, 영어·일본어·중국어(간체)는 번역표에서 찾는다.
## Godot의 Label·Button 등은 글이 표의 열쇠와 같으면 저절로 바꿔 보여 준다. 숫자가 들어가는 글은 tr()로 형식을 바꾼다.
## 셸 출력은 원래 영어라 그대로.

const LANGUAGES := [["ko", "한국어"], ["en", "English"], ["ja", "日本語"], ["zh", "中文"]]

## 번역표: assets/i18n/strings.json (tools/i18n_table.py가 만듦) — {한국어: {en, ja, zh}}
const TABLE_PATH := "res://assets/i18n/strings.json"

const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
const DAYS_EN := ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
const DAYS_KO := "일월화수목금토"


static func install() -> void:
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TABLE_PATH))
	for loc in ["en", "ja", "zh"]:
		var t := Translation.new()
		t.locale = loc
		for k in table:
			t.add_message(k, table[k][loc])
		TranslationServer.add_translation(t)


## 한 열쇠의 모든 번역 (HGAI가 "open calculator"·"電卓 開いて"도 알아듣게)
static func translations_of(key: String) -> Array:
	var out := []
	for loc in ["en", "ja", "zh"]:
		var t := TranslationServer.get_translation_object(loc)
		if t:
			var m := t.get_message(key)
			if m != StringName() and String(m) != key:
				out.append(String(m))
	return out


## 지금 화면 언어 코드 (ko · en · ja · zh)
static func lang() -> String:
	return TranslationServer.get_locale().substr(0, 2)


## 기기 언어에 맞는 화면 언어 (없으면 한국어)
static func device_language() -> String:
	var l := OS.get_locale_language()
	for x in LANGUAGES:
		if x[0] == l:
			return l
	return "ko"


static func is_en() -> bool:
	return TranslationServer.get_locale().begins_with("en")


## 12월 29일 화요일 / Tue, Dec 29 (year: 2026년 … / …, 2026)
static func date_text(t: Dictionary, weekday := true, year := false) -> String:
	if lang() == "ja" or lang() == "zh":
		var d := "%d月%d日" % [t.month, t.day]
		if year:
			d = "%d年" % t.year + d
		if weekday:
			d += ("(%s)" % "日月火水木金土"[t.weekday]) if lang() == "ja" else (" 星期" + "日一二三四五六"[t.weekday])
		return d
	if is_en():
		var s: String = "%s %d" % [MONTHS[t.month - 1], t.day]
		if weekday:
			s = DAYS_EN[t.weekday] + ", " + s
		if year:
			s += ", %d" % t.year
		return s
	var k := "%d월 %d일" % [t.month, t.day]
	if year:
		k = "%d년 " % t.year + k
	if weekday:
		k += " %s요일" % DAYS_KO[t.weekday]
	return k
