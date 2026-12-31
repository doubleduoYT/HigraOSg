class_name Apps
extends RefCounted
## 앱 목록. 번호는 엔트리판과 같다(patches/_window.py APPS). float = 엔트리 창 자리 (원점 x, 원점 y, 배율).

const LIST := {
	1: {"name": "셸", "float": [0, 11, 0.76], "tex": "shell"},
	2: {"name": "음악", "float": [-55, 24, 0.66], "tex": "music"},
	3: {"name": "전화", "float": [55, 24, 0.66], "tex": "call"},
	4: {"name": "문자", "float": [30, 20, 0.66], "tex": "mesg"},
	5: {"name": "HGAI", "float": [0, 11, 0.76], "tex": "hgai"},
	6: {"name": "설정", "float": [-35, 20, 0.66], "tex": "more"},
	7: {"name": "전원", "float": [0, 35, 0.5], "tex": "power"},
	8: {"name": "계산기", "float": [-70, 18, 0.46, 0.64], "icon": "calc"},
	9: {"name": "시계", "float": [60, 16, 0.6, 0.8], "icon": "clock"},
	10: {"name": "메모", "float": [20, 16, 0.66], "icon": "memo"},
	11: {"name": "파일", "float": [-40, 18, 0.66], "icon": "files"},
	12: {"name": "날씨", "float": [45, 20, 0.62], "icon": "weather"},
	13: {"name": "그림판", "float": [-20, 14, 0.7, 0.76], "icon": "paint"},
	14: {"name": "별 받기", "float": [30, 14, 0.5, 0.78], "icon": "game"},
	15: {"name": "달력", "float": [40, 14, 0.56, 0.8], "icon": "calendar"},
	16: {"name": "사용 시간", "float": [-30, 16, 0.6, 0.72], "icon": "usage"},
	17: {"name": "작업 관리자", "float": [10, 16, 0.66, 0.72], "icon": "taskman"},
	18: {"name": "사진", "float": [-20, 12, 0.62, 0.78], "icon": "photos"},
	19: {"name": "할 일", "float": [35, 14, 0.56, 0.78], "icon": "todo"},
	20: {"name": "녹음기", "float": [-45, 18, 0.5, 0.62], "icon": "recorder"},
	21: {"name": "가계부", "float": [25, 12, 0.6, 0.82], "icon": "budget"},
	22: {"name": "연락처", "float": [-30, 14, 0.56, 0.8], "icon": "contacts"},
	23: {"name": "일기", "float": [30, 12, 0.58, 0.82], "icon": "diary"},
}
## tex: 엔트리판 그림(assets/entry/icon_*.png, 회색 둥근 네모 포함), icon: 엔트리판 build.py 그림(assets/icons)
## 독: 엔트리판 화면 순서 (전화, 문자, 셸, 설정, 전원)
const DOCK := [3, 4, 1, 6, 7]
## 런처 사분원 고리: (반지름, 앱들) — theme.json launcher.rings, 2배
const RINGS := [[126, [1, 3, 4]], [196, [2, 5, 6, 7]], [260, [8, 9, 10, 11, 12]], [322, [13, 14, 15, 16, 17, 18]], [386, [19, 20, 21, 22, 23]]]
## 셸 `open` 이름 → 앱 번호
const OPEN_NAMES := {"terminal": 1, "shell": 1, "music": 2, "phone": 3, "call": 3, "messages": 4, "mesg": 4,
	"hgai": 5, "settings": 6, "more": 6, "power": 7, "calc": 8, "calculator": 8, "clock": 9, "notes": 10,
	"memo": 10, "files": 11, "weather": 12, "paint": 13, "game": 14, "stars": 14,
	"calendar": 15, "cal": 15, "usage": 16, "screentime": 16, "taskman": 17, "top": 17, "tasks": 17,
	"photos": 18, "gallery": 18, "todo": 19, "todos": 19, "recorder": 20, "rec": 20,
	"budget": 21, "money": 21, "wallet": 21, "contacts": 22, "people": 22, "diary": 23, "journal": 23}
const SCRIPTS := {
	1: "res://scripts/apps/shell_app.gd", 2: "res://scripts/apps/music_app.gd", 3: "res://scripts/apps/phone_app.gd",
	4: "res://scripts/apps/messages_app.gd", 5: "res://scripts/apps/hgai_app.gd", 6: "res://scripts/apps/settings_app.gd",
	7: "res://scripts/apps/power_app.gd", 8: "res://scripts/apps/calc_app.gd", 9: "res://scripts/apps/clock_app.gd",
	10: "res://scripts/apps/notes_app.gd", 11: "res://scripts/apps/files_app.gd", 12: "res://scripts/apps/weather_app.gd",
	13: "res://scripts/apps/paint_app.gd", 14: "res://scripts/apps/game_app.gd",
	15: "res://scripts/apps/calendar_app.gd", 16: "res://scripts/apps/usage_app.gd", 17: "res://scripts/apps/taskman_app.gd",
	18: "res://scripts/apps/photos_app.gd", 19: "res://scripts/apps/todo_app.gd", 20: "res://scripts/apps/recorder_app.gd",
	21: "res://scripts/apps/budget_app.gd", 22: "res://scripts/apps/contacts_app.gd", 23: "res://scripts/apps/diary_app.gd",
}
## 창 최소 크기 (크기 바꾸기)
const MIN_SIZE := Vector2(300, 200)


## 같은 앱의 둘째 창부터는 창 번호가 앱 번호 + 100, 200 … (셸·메모처럼 여러 창을 여는 앱)
const MULTI := [1, 8, 10, 11]


static func base(id: int) -> int:
	return id % 100


static func app_name(id: int) -> String:
	return LIST[base(id)]["name"]   # 창 제목 등 Label은 저절로 번역됨 (I18n)


## 떠 있는 창의 자리: 엔트리 창(무대 크기 × 배율, 가운데 원점)을 2배 좌표로
static func float_rect(id: int) -> Rect2:
	var f: Array = LIST[base(id)]["float"]
	var size := UI.stage * float(f[2])
	if f.size() > 3:
		size.y = UI.stage.y * float(f[3])   # Godot판: 엔트리 비율보다 키가 필요한 앱 (계산기·시계)
	var center := UI.entry(f[0], f[1])
	return Rect2(center - size / 2.0, size)


static func make_content(id: int) -> Control:
	return load(SCRIPTS[base(id)]).new()
