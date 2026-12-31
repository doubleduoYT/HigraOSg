class_name Budget
extends RefCounted
## 가계부 (v1.4.0g, 앱 21): 가상 파일 ~/budget.txt 한 줄에 하나.
##   "2026-12-30 -8000 식비 점심"   (금액: 쓴 것은 -, 들어온 것은 +)
## 달마다 예산(UI.budget_limit)을 정하면 80%·100%를 넘을 때 알린다. HGAI "점심 8000원 썼어"로도 적는다.

const PATH := "/home/guest/budget.txt"
## 분류: [이름, 알아듣는 말들]. "수입"은 들어온 돈
const CATS := [
	["식비", ["점심", "저녁", "아침", "밥", "커피", "카페", "간식", "식당", "배달", "치킨", "피자", "라면", "편의점", "음료"]],
	["교통", ["버스", "지하철", "택시", "기차", "교통", "주유", "기름"]],
	["쇼핑", ["옷", "신발", "쇼핑", "선물", "책", "게임"]],
	["생활", ["월세", "관리비", "전기", "가스", "수도", "통신", "휴대폰", "병원", "약", "마트", "장보기"]],
	["여가", ["영화", "공연", "여행", "노래방", "운동", "취미"]],
	["기타", []],
	["수입", ["월급", "용돈", "급여", "보너스", "환불", "이자", "들어왔", "받았"]],
]
const INCOME := "수입"


static func cat_names() -> Array:
	return CATS.map(func(c): return c[0])


static func _parse(line: String, i: int) -> Dictionary:
	var p := line.strip_edges().split(" ", false, 3)
	if p.size() < 3 or Cal.parse_date(p[0]).is_empty() or not p[1].is_valid_int():
		return {}
	return {"i": i, "date": p[0], "amount": int(p[1]), "cat": p[2], "memo": p[3] if p.size() > 3 else ""}


static func _lines() -> PackedStringArray:
	if not UI.fs.exists(PATH):
		return PackedStringArray()
	return UI.fs.read(PATH).split("\n")


static func _write(lines: PackedStringArray) -> void:
	var keep := PackedStringArray()
	for l in lines:
		if l.strip_edges() != "":
			keep.append(l)
	UI.fs.write(PATH, "f", "\n".join(keep) + ("\n" if keep.size() > 0 else ""))


static func all() -> Array:
	var out: Array = []
	var lines := _lines()
	for i in lines.size():
		var it := _parse(lines[i], i)
		if not it.is_empty():
			out.append(it)
	return out


## 적기: 쓴 돈은 amount를 양수로 주고 cat이 수입이 아니면 -로 바꾼다
## ---- 고정 지출 (v1.5.0g) ----
const FIXED_TAG := "·고정"


## 이번 달에 아직 안 적힌 고정 지출을 그날이 됐으면 적는다. 적은 수
static func apply_fixed(today_s := "") -> int:
	if today_s == "":
		today_s = Cal.today()
	var ym := today_s.left(7)
	var day := int(today_s.substr(8, 2))
	var last := Cal.days_in(int(ym.left(4)), int(ym.substr(5, 2)))
	var have := month_items(ym).map(func(x): return str(x.memo))
	var n := 0
	for f in UI.budget_fixed:
		var due := mini(int(f.day), last)
		var memo := str(f.memo) + " " + FIXED_TAG
		if day >= due and not have.has(memo):
			add(int(f.amount), str(f.cat), memo, "%s-%02d" % [ym, due])
			n += 1
	return n


static func add_fixed(day: int, amount: int, cat: String, memo: String) -> bool:
	if amount <= 0 or memo.strip_edges() == "":
		return false
	var fs: Array = UI.budget_fixed.duplicate(true)
	fs = fs.filter(func(f): return f.memo != memo.strip_edges())
	fs.append({"day": day, "amount": amount, "cat": cat, "memo": memo.strip_edges()})
	UI.budget_fixed = fs
	return true


static func remove_fixed(memo: String) -> bool:
	var fs: Array = UI.budget_fixed.duplicate(true)
	var n := fs.size()
	fs = fs.filter(func(f): return f.memo != memo)
	UI.budget_fixed = fs
	return fs.size() != n


static func add(amount: int, cat: String, memo := "", date := "") -> Dictionary:
	if amount == 0:
		return {}
	if not cat in cat_names():
		cat = "기타"
	var signed := absi(amount) if cat == INCOME else -absi(amount)
	if date == "":
		date = Cal.today()
	var before := spent(date.substr(0, 7))
	var lines := _lines()
	var line := "%s %d %s %s" % [date, signed, cat, memo.replace("\n", " ").strip_edges()]
	lines.append(line.strip_edges())
	_write(lines)
	if signed < 0:
		_check_limit(date.substr(0, 7), before)
	return _parse(line, lines.size() - 1)


static func remove(i: int) -> void:
	var lines := _lines()
	if i >= 0 and i < lines.size():
		lines.remove_at(i)
		_write(lines)


## 그 달("2026-12")의 항목들 (최근 먼저)
static func month_items(ym: String) -> Array:
	var out := all().filter(func(x): return x.date.begins_with(ym))
	out.sort_custom(func(a, b): return a.date > b.date if a.date != b.date else a.i > b.i)
	return out


static func spent(ym: String) -> int:
	var s := 0
	for x in all():
		if x.date.begins_with(ym) and x.amount < 0:
			s -= x.amount
	return s


static func income(ym: String) -> int:
	var s := 0
	for x in all():
		if x.date.begins_with(ym) and x.amount > 0:
			s += x.amount
	return s


## 분류별 쓴 돈 {분류: 금액} (수입 빼고)
static func by_cat(ym: String) -> Dictionary:
	var d := {}
	for x in all():
		if x.date.begins_with(ym) and x.amount < 0:
			d[x.cat] = int(d.get(x.cat, 0)) - x.amount
	return d


## ym에서 n달 앞
static func shift_month(ym: String, n: int) -> String:
	var y := int(ym.substr(0, 4))
	var m := int(ym.substr(5, 2)) - 1 + n
	y += floori(m / 12.0)
	m = posmod(m, 12)
	return "%04d-%02d" % [y, m + 1]


static func this_month() -> String:
	return Cal.today().substr(0, 7)


## 12345 → "12,345원"
static func won(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out + TranslationServer.translate("원")


## 예산을 넘었는지 알리기 (적기 전 쓴 돈 before → 지금)
static func _check_limit(ym: String, before: int) -> void:
	var lim: int = UI.budget_limit
	if lim <= 0:
		return
	var now := spent(ym)
	var ts := TranslationServer
	if before < lim and now >= lim:
		UI.notify.emit("가계부", ts.translate("이번 달 예산 %s을 넘었어요") % won(lim), 21)
	elif before < lim * 0.8 and now >= lim * 0.8:
		UI.notify.emit("가계부", ts.translate("이번 달 예산의 80%%를 썼어요 (%s 남음)") % won(lim - now), 21)


## "8000원", "8천원", "1만 2천원", "250만원", "3.5만원", "12,000" → 정수 (없으면 0). 날짜·시각 숫자는 뺀다
static func parse_amount(q: String) -> int:
	var s := q.replace(",", "")
	var re := RegEx.new()
	re.compile("([0-9]+(?:\\.[0-9]+)?)\\s*(억|만|천|백)?")
	var total := 0.0
	for m in re.search_all(s):
		var unit := m.get_string(2)
		var after := s.substr(m.get_end(), 1)
		if unit == "" and after in ["시", "일", "월", "분", "개", "명", "살", "주", "년", "번", "초", "%", ":", "-", "/", "."]:
			continue
		var v := float(m.get_string(1))
		match unit:
			"억":
				v *= 100000000
			"만":
				v *= 10000
			"천":
				v *= 1000
			"백":
				v *= 100
		total += v
	if total == 0.0:
		for w in [["만원", 10000], ["천원", 1000]]:
			if s.contains(w[0]):
				return w[1]
	return int(round(total))


## 말에서 분류 고르기
static func guess_cat(q: String) -> String:
	for c in CATS:
		for w in c[1]:
			if q.contains(w):
				return c[0]
	for c in CATS:
		if q.contains(c[0]):
			return c[0]
	return "기타"


## HGAI: "점심 8000원 썼어" → {amount, cat, memo, date}. 금액이 없으면 {}
static func parse_say(q: String, today_s := "") -> Dictionary:
	var amount := parse_amount(q)
	if amount <= 0:
		return {}
	var cat := guess_cat(q)
	if cat == "기타" and (q.contains("들어") or q.contains("받았") or q.contains("벌었")):
		cat = INCOME
	var t := today_s if today_s != "" else Cal.today()
	var date := t
	var wd := Cal.word_date(q, t)
	if wd.get("date", "") != "":
		date = wd.date
	elif q.contains("어제"):
		date = Cal.add_days(t, -1)
	# 메모: 금액·말끝을 뺀 나머지
	var memo := q
	var re := RegEx.new()
	re.compile("[0-9][0-9,\\.]*\\s*(억|만|천|백)?\\s*(원)?")
	memo = re.sub(memo, " ", true)
	for w in ["가계부에", "가계부", "적어 줘", "적어줘", "적어", "썼어요", "썼어", "썼다", "씀", "지출", "들어왔어요", "들어왔어", "들어왔다", "받았어요", "받았어", "벌었어", "어제", "오늘", "만원", "천원"]:
		memo = memo.replace(w, " ")
	var words := PackedStringArray()
	for wd2 in memo.split(" ", false):
		# 낱말 끝 조사 떼기 (점심에 → 점심, 택시로 → 택시)
		for j in ["으로", "에서", "에", "로", "을", "를", "값"]:
			if wd2.length() > j.length() + 1 and wd2.ends_with(j):
				wd2 = wd2.substr(0, wd2.length() - j.length())
				break
		words.append(wd2)
	memo = " ".join(words).strip_edges()
	return {"amount": amount, "cat": cat, "memo": memo, "date": date}
