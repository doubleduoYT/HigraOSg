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
	8: {"name": "계산기", "float": [-70, 22, 0.5], "icon": "calc"},
	9: {"name": "시계", "float": [60, 26, 0.55], "icon": "clock"},
	10: {"name": "메모", "float": [20, 16, 0.66], "icon": "memo"},
	11: {"name": "파일", "float": [-40, 18, 0.66], "icon": "files"},
	12: {"name": "날씨", "float": [45, 20, 0.62], "icon": "weather"},
}
## tex: 엔트리판 그림(assets/entry/icon_*.png, 회색 둥근 네모 포함), icon: 엔트리판 build.py 그림(assets/icons)
## 독: 엔트리판 화면 순서 (전화, 문자, 셸, 설정, 전원)
const DOCK := [3, 4, 1, 6, 7]
## 런처 사분원 고리: (반지름, 앱들) — theme.json launcher.rings, 2배
const RINGS := [[126, [1, 3, 4]], [196, [2, 5, 6, 7]], [260, [8, 9, 10, 11, 12]]]
## 지금 포팅된 앱 (나머지는 "준비 중" 창)
const PORTED := [1]


static func app_name(id: int) -> String:
	return LIST[id]["name"]


## 떠 있는 창의 자리: 엔트리 창(무대 크기 × 배율, 가운데 원점)을 2배 좌표로
static func float_rect(id: int) -> Rect2:
	var f: Array = LIST[id]["float"]
	var size := UI.STAGE * float(f[2])
	var center := UI.entry(f[0], f[1])
	return Rect2(center - size / 2.0, size)


static func make_content(id: int) -> Control:
	match id:
		1:
			return preload("res://scripts/apps/shell_app.gd").new()
		_:
			return preload("res://scripts/apps/placeholder_app.gd").new()
