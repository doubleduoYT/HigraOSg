class_name Diary
extends RefCounted
## 일기 (v1.5.0g): 가상 파일 /home/guest/diary.txt, 하루에 한 줄 "YYYY-MM-DD<TAB>기분<TAB>글" (글의 줄바꿈은 \n으로).
## 기분: 0 아주 좋음 … 4 힘듦. 한 달 요약은 쓴 날 수·기분·자주 쓴 말.

const PATH := "/home/guest/diary.txt"
const MOODS := ["아주 좋음", "좋음", "보통", "별로", "힘듦"]
const MOOD_COLORS := [Color("#3fbf6f"), Color("#8fd16a"), Color("#e8c84b"), Color("#e89a4b"), Color("#6a8fe8")]


static func _read() -> Dictionary:
	var out := {}
	if not UI.fs.exists(PATH):
		return out
	for line in UI.fs.read(PATH).split("\n", false):
		var f := line.split("\t")
		if f.size() >= 3 and not Cal.parse_date(f[0]).is_empty():
			out[f[0]] = {"date": f[0], "mood": clampi(int(f[1]), 0, MOODS.size() - 1), "text": f[2].replace("\\n", "\n")}
	return out


static func get_entry(date: String) -> Dictionary:
	return _read().get(date, {})


## 쓰기 (글이 비면 그날을 지움)
static func write(date: String, mood: int, text: String) -> void:
	var all := _read()
	if text.strip_edges() == "":
		all.erase(date)
	else:
		all[date] = {"date": date, "mood": clampi(mood, 0, MOODS.size() - 1), "text": text.strip_edges()}
	var keys := all.keys()
	keys.sort()
	var lines: Array = []
	for k in keys:
		var e: Dictionary = all[k]
		lines.append("%s\t%d\t%s" % [k, e.mood, str(e.text).replace("\t", " ").replace("\n", "\\n")])
	UI.fs.write(PATH, "f", "\n".join(lines) + ("\n" if not lines.is_empty() else ""))


## 그 달 (YYYY-MM) 일기, 날짜 차례
static func month(ym: String) -> Array:
	var out: Array = []
	var all := _read()
	var keys := all.keys()
	keys.sort()
	for k in keys:
		if str(k).begins_with(ym):
			out.append(all[k])
	return out


## 한 달 요약 글
static func month_summary(ym: String) -> String:
	var ts := TranslationServer
	var es := month(ym)
	if es.is_empty():
		return ts.translate("이 달에 쓴 일기가 없어요.")
	var counts := [0, 0, 0, 0, 0]
	var text := ""
	for e in es:
		counts[e.mood] += 1
		text += str(e.text) + "\n"
	var top := 0
	for i in counts.size():
		if counts[i] > counts[top]:
			top = i
	var avg := 0.0
	for e in es:
		avg += e.mood
	avg /= es.size()
	var s := ts.translate("%d일 썼어요. 가장 많은 기분은 '%s'(%d일)이에요.") % [es.size(), ts.translate(MOODS[top]), counts[top]]
	var words := AskBar._top_words(Array(text.split("\n", false)))
	if not words.is_empty():
		s += " " + ts.translate("자주 쓴 말: %s.") % ", ".join(words)
	var best := ""
	for e in es:
		if e.mood == 0:
			best = e.date
	if best != "":
		s += " " + ts.translate("가장 좋았던 날: %s.") % best
	if avg >= 3.0:
		s += " " + ts.translate("힘든 날이 많았네요. 푹 쉬어요.")
	return s
