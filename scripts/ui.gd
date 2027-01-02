extends Node
## 공용: 색·글꼴·좌표, 설정(저장됨), 가상 파일 시스템(저장됨), 앱 사이 요청·알림.
## 색은 엔트리판 patches/v0.4.7e/theme.json에서 옮김. 엔트리 좌표는 가운데 원점·위가 +y·480×270이라
## 여기서는 2배로 키우고 왼쪽 위 원점으로 바꾼다: entry(x, y) → (480 + 2x, 270 − 2y).

const STAGE := Vector2(960, 540)
const VERSION := "v1.6.0g"  # g = Godot (엔트리판은 0.5.0e). project.godot config/version과 같게

## 창 색은 설정 › 테마·강조색으로 바뀐다 (새로 그리는 창·단추부터)
var BODY := Color("#1b2433")
var TITLE := Color("#203454")
var TITLE_INACTIVE := Color("#26324a")
var BORDER := Color("#33496b")
var TEXT := Color("#ffffff")
var DIM := Color("#9fb0cc")
## 바탕화면 위에 바로 놓이는 것(잠금·부팅·알림·위젯)은 테마와 상관없이 흰 글
const ON_DARK := Color("#ffffff")
const ON_DARK_DIM := Color("#9fb0cc")
const CLOSE := Color("#e5484d")
const MIN := Color("#5a6b86")
var BUTTON := Color("#33496b")
var BUTTON_OP := Color("#4a6fa5")
const BUTTON_EQ := Color("#e58a3d")
const BUTTON_CLEAR := Color("#8a4b5a")
var DISPLAY := Color("#0f1622")
var ACCENT := Color("#ffb454")
var ACCENT_SOFT := Color("#7a5a2e")
const SWITCH_ON := Color("#3fae6a")
const SWITCH_OFF := Color("#5a6b86")
var DOCK := Color("#7b9adee5")
## [이름, 창 바탕, 제목, 흐린 제목, 테두리, 화면, 단추, 연산 단추, 독, (밝은 테마만) 글, 흐린 글]
const THEMES := [["남색 (기본)", "#1b2433", "#203454", "#26324a", "#33496b", "#0f1622", "#33496b", "#4a6fa5", "#7b9adee5"],
	["검정", "#161616", "#262626", "#1f1f1f", "#3a3a3a", "#0b0b0b", "#343434", "#555555", "#8a8a8ad0"],
	["보라", "#211a33", "#36285a", "#2c2444", "#52407a", "#140f22", "#46376a", "#6a52a5", "#b49adee5"],
	["숲", "#16261f", "#1f3a2e", "#1f2f28", "#2f5544", "#0c1712", "#2f4d40", "#3f7a5e", "#8fc9a8e0"],
	["밝음", "#f3f5f9", "#dfe6f0", "#e9edf3", "#c2ccda", "#ffffff", "#d6dde8", "#9db8e3", "#8fa8d4e0", "#1b2433", "#5b6880"],
	["고대비", "#000000", "#000000", "#141414", "#ffffff", "#000000", "#1e1e1e", "#3a3a3a", "#000000e8", "#ffffff", "#ffe066"]]
const CONTRAST_THEME := 5
const LIGHT_THEME := 4
## 글자 크기 배율 (보통·크게·아주 크게)
const FONT_SCALES := [1.0, 1.15, 1.3, 1.5]
const ACCENTS := [["주황", "#ffb454"], ["하늘", "#5ab4ff"], ["초록", "#4fd18b"], ["분홍", "#ff7ab6"], ["보라", "#b08cff"]]
signal stage_changed
## 지금 화면 크기 (가로 960×540, 세로 모드면 540×960)
var stage := STAGE
const TERMINAL_BG := Color("#000000")
const TERMINAL_FG := Color("#39ff14")

const TITLE_H := 40.0
const RADIUS := 16

const SETTINGS_PATH := "user://settings.cfg"
const VFS_PATH := "user://vfs.json"
## [이름, 바탕 그림, 흐린 그림(잠금·환영 화면)]. 빈 문자열이면 단색(NIGHT)
const WALLPAPERS := [
	["하늘·보라 (기본)", "res://assets/entry/wallpaper.png", "res://assets/entry/wallpaper_blur.png"],
	["푸른 물결", "res://assets/entry/lock_bg.png", "res://assets/entry/lock_bg_blur.png"],
	["노을", "res://assets/wallpapers/sunset.png", "res://assets/wallpapers/sunset_blur.png"],
	["숲", "res://assets/wallpapers/forest.png", "res://assets/wallpapers/forest_blur.png"],
	["별", "res://assets/wallpapers/stars.png", "res://assets/wallpapers/stars_blur.png"],
	["밤", "", ""],
]
## 직접 고른 그림 (WALLPAPERS 다음 번호)
const CUSTOM_WALL := "user://wallpaper.png"
const NIGHT := Color("#0c1226")

## 앱 사이 요청 (엔트리판 신호와 같은 일): 창 열기, 전원·잠금, 알림
signal request_open(id: int)
signal request_power(kind: String)
signal notify(title: String, body: String, app_id: int)
## 단추가 달린 알림 (답장·5분 더): opts는 Toasts.push와 같음
signal notify_ex(title: String, body: String, app_id: int, opts: Dictionary)
## 문자 앱에서 그 대화를 열어 달라 (알림의 "답장")
signal request_chat(key: String)
signal share_to_hgai(text: String)   # 보내기 › HGAI (v1.4.0g)
signal request_open_path(path: String)   # 가상 파일 열기 (main.open_vfs_path)
signal settings_changed(key: String)
signal widgets_toggled(on: bool)

var mono: Font
var fs := VFS.new()
## 셸·메모·파일이 함께 쓰는 가상 파일 시스템. 바뀌면 user://에 저장 (엔트리판은 실행 동안만 남았음)
var persist := true

var anim_enabled := true:
	set(v):
		anim_enabled = v
		_changed("anim_enabled")
var clock_24h := false:
	set(v):
		clock_24h = v
		_changed("clock_24h")
## 설정 › 홈 위젯 (엔트리판 변수 `위젯 켜짐`, 619)
var widgets_enabled := true:
	set(v):
		widgets_enabled = v
		widgets_toggled.emit(v)
		_changed("widgets_enabled")
var sound_enabled := true:
	set(v):
		sound_enabled = v
		_changed("sound_enabled")
var wallpaper := 0:
	set(v):
		wallpaper = clampi(v, 0, WALLPAPERS.size() if FileAccess.file_exists(CUSTOM_WALL) else WALLPAPERS.size() - 1)
		_custom_tex = null
		_changed("wallpaper")
## 세로 모드: 화면을 540×960으로 (휴대폰은 세로로 돌림). 바꾸면 홈을 새로 그린다 (열린 창은 닫힘)
var portrait := false:
	set(v):
		if v == portrait:
			return
		portrait = v
		apply_orientation()
		_changed("portrait")
## 세로 모드를 바꾸며 홈을 새로 그릴 때 부팅 화면을 건너뛴다
var skip_boot_once := false
## 사용자 이름: 환영 화면·로그아웃·셸 프롬프트 (집 폴더는 그대로 /home/guest)
var user_name := "guest":
	set(v):
		v = v.strip_edges().replace(" ", "_").left(16)
		user_name = v if v != "" else "guest"
		_changed("user_name")
var theme := 0:
	set(v):
		theme = clampi(v, 0, THEMES.size() - 1)
		_apply_theme()
		_changed("theme")
var accent := 0:
	set(v):
		accent = clampi(v, 0, ACCENTS.size() - 1)
		_apply_theme()
		_changed("accent")
## 설정 › HGAI: HGAIMeow 모델로 대화 (끄면 간단한 규칙만)
var hgai_model := true:
	set(v):
		hgai_model = v
		_changed("hgai_model")
## 처음 켰을 때 (설정 파일이 아직 없음): 부팅 뒤 언어 고르기 화면을 보인다
var first_run := false
## 설정 › 언어: "ko" 한국어, "en" English, "ja" 日本語, "zh" 中文 (I18n). 처음 켜면 기기 언어를 따른다
var language := "ko":
	set(v):
		language = v if I18n.LANGUAGES.any(func(l): return l[0] == v) else "ko"
		TranslationServer.set_locale(language)
		if language == "zh" and is_inside_tree():
			install_sc_font()
		_changed("language")

## 설정 › 화면 › 앱 인트로: 창 안에서 앱 아이콘이 떠올랐다 걷히는 애니메이션
var app_splash := true:
	set(v):
		app_splash = v
		_changed("app_splash")
## "short" 0.6초 · "normal" 1.1초
var splash_len := "normal":
	set(v):
		splash_len = v if v in ["short", "normal"] else "normal"
		_changed("splash_len")
## 켜고 나서 앱마다 처음 열 때만
var splash_first_only := false:
	set(v):
		splash_first_only = v
		_changed("splash_first_only")
## 설정 › 잠금: "swipe" 밀어서 풀기 · "pin" 숫자 4–6자리 · "pattern" 3×3 점 잇기.
## 흉내 OS 안의 잠금이라 진짜 보안은 아니다. 값은 소금 친 SHA-256으로만 저장한다.
var lock_mode := "swipe":
	set(v):
		lock_mode = v if v in ["swipe", "pin", "pattern"] else "swipe"
		_changed("lock_mode")
var lock_salt := ""
var lock_hash := ""
## 손대지 않으면 잠그기 (분, 0은 끔)
var auto_lock_min := 0:
	set(v):
		auto_lock_min = v if v in [0, 1, 5, 10] else 0
		_changed("auto_lock_min")
## 켤 때(부팅·환영 뒤) 잠금 화면부터
var lock_on_boot := false:
	set(v):
		lock_on_boot = v
		_changed("lock_on_boot")
## 잠금 화면 알림: "show" 보임 · "hide" 내용 숨김 · "off" 안 보임
var lock_notes := "show":
	set(v):
		lock_notes = v if v in ["show", "hide", "off"] else "show"
		_changed("lock_notes")
## 잠금 화면 시계 모양 (v1.2.0g): 0 가운데 · 1 크게 · 2 왼쪽
var lock_clock := 0:
	set(v):
		lock_clock = clampi(v, 0, 2)
		_changed("lock_clock")
## 잠금 화면에 오늘 일정·할 일 개수 (내용은 안 보임)
var lock_agenda := true:
	set(v):
		lock_agenda = v
		_changed("lock_agenda")
## 다시 켜면 열려 있던 창 되살리기, 그 목록 [[창 번호, 데스크톱], …]
var restore_windows := true:
	set(v):
		restore_windows = v
		_changed("restore_windows")
var open_windows: Array = []:
	set(v):
		var out: Array = []
		for x in v:
			if x is Array and x.size() in [2, 3] and Apps.LIST.has(Apps.base(int(x[0]))) and out.size() < 12:
				out.append([int(x[0]), clampi(int(x[1]), 0, 2), x.size() == 3 and bool(x[2])])   # 셋째: 항상 위 (v1.5.0g)
		open_windows = out
		_changed("open_windows")
## 파일 앱 (v1.5.0g): 최근 연 파일 10개, 즐겨찾기 (가상 파일 경로)
var recent_files: Array = []:
	set(v):
		recent_files = v.filter(func(x): return x is String).slice(0, 10)
		_changed("recent_files")
var fav_files: Array = []:
	set(v):
		fav_files = v.filter(func(x): return x is String).slice(0, 30)
		_changed("fav_files")
## 창 묶음 (v1.5.0g): 화면 나누기 한 두 앱을 저장해 한 번에 열기 [{"apps": [왼, 오], "ratio": 0.5}, …] (6개까지)
var window_groups: Array = []:
	set(v):
		var out: Array = []
		for g in v:
			if g is Dictionary and g.get("apps") is Array and g.apps.size() == 2 and out.size() < 6:
				var a: int = int(g.apps[0])
				var b: int = int(g.apps[1])
				if Apps.LIST.has(a) and Apps.LIST.has(b) and a != b:
					out.append({"apps": [a, b], "ratio": clampf(float(g.get("ratio", 0.5)), 0.25, 0.75)})
		window_groups = out
		_changed("window_groups")
## 바탕화면 위젯 크기: 0 작게 · 1 크게 (세 줄)
var widget_size := 0:
	set(v):
		widget_size = clampi(v, 0, 1)
		_changed("widget_size")
var lock_music := true:
	set(v):
		lock_music = v
		_changed("lock_music")
## 잠금·풀기 소리
var lock_sound := true:
	set(v):
		lock_sound = v
		_changed("lock_sound")
## 설정 › 화면 › 글자 크기: 0 보통 · 1 크게 · 2 아주 크게 (새로 여는 창부터)
var font_size := 0:
	set(v):
		font_size = clampi(v, 0, FONT_SCALES.size() - 1)
		_changed("font_size")
## 고대비: 흐린 글·테두리를 또렷하게
## 접근성 (v1.2.0g): 움직임 줄이기 · 키보드로 쓰기(단추에 Tab 포커스와 테두리)
var reduce_motion := false:
	set(v):
		reduce_motion = v
		_changed("reduce_motion")
var keyboard_nav := false:
	set(v):
		keyboard_nav = v
		_changed("keyboard_nav")
var high_contrast := false:
	set(v):
		high_contrast = v
		_apply_theme()
		_changed("high_contrast")
## 테마 예약: 낮엔 밝은 테마, 밤(19–7시)엔 고른 테마
var theme_auto := false:
	set(v):
		theme_auto = v
		_last_auto = -1
		_apply_theme()
		_changed("theme_auto")
## 창을 끌 때 살짝 투명하게
var drag_fade := true:
	set(v):
		drag_fade = v
		_changed("drag_fade")
## 창을 화면 끝으로 끌면 반씩 붙이기
var snap_windows := true:
	set(v):
		snap_windows = v
		_changed("snap_windows")
## 방해 금지: 알림을 띄우지 않고 소리도 없이 알림 센터에만
var dnd := false:
	set(v):
		dnd = v
		_changed("dnd")
## 방해 금지 예약 (밤 22–7시)
var dnd_night := false:
	set(v):
		dnd_night = v
		_changed("dnd_night")
## 알림을 끈 앱 번호들
var silent_apps: Array = []:
	set(v):
		silent_apps = v.filter(func(x): return x is int or x is float).map(func(x): return int(x))
		_changed("silent_apps")
var muted_apps: Array = []:
	set(v):
		muted_apps = v.filter(func(x): return x is int or x is float).map(func(x): return int(x))
		_changed("muted_apps")
## 잠금 화면에서 HGAI에 짧게 묻기
var lock_hgai := true:
	set(v):
		lock_hgai = v
		_changed("lock_hgai")
## 독에 놓을 앱 (5개까지, 길게 눌러 고정·빼기)
const DOCK_MAX := 5
var dock_apps: Array = [3, 4, 1, 6, 7]:
	set(v):
		var out: Array = []
		for x in v:
			if (x is int or x is float) and Apps.LIST.has(int(x)) and not out.has(int(x)) and out.size() < DOCK_MAX:
				out.append(int(x))
		dock_apps = out
		_changed("dock_apps")
## 휴대폰 진동 (길게 누르기·잠금 풀기·PIN 틀림)
var haptics := true:
	set(v):
		haptics = v
		_changed("haptics")
## 시계·날씨 아래에 더 놓는 위젯 (2개까지): music · memo · calendar · usage (Godot 4에는 배터리 값을 읽는 기능이 없어 배터리 대신 사용 시간)
const EXTRA_WIDGETS := ["music", "memo", "calendar", "usage", "todo", "budget"]
var extra_widgets: Array = []:
	set(v):
		var out: Array = []
		for x in v:
			if x is String and x in EXTRA_WIDGETS and not out.has(x) and out.size() < 2:
				out.append(x)
		extra_widgets = out
		_changed("extra_widgets")
## 바탕화면 바로 가기: [{"kind": "app"|"file", "target": 앱 번호 또는 가상 파일 경로}, …] (8개까지)
var shortcuts: Array = []:
	set(v):
		var out: Array = []
		for x in v:
			if x is Dictionary and x.get("kind") in ["app", "file"] and x.has("target") and out.size() < 8:
				out.append({"kind": x.kind, "target": int(x.target) if x.kind == "app" else str(x.target)})
		shortcuts = out
		_changed("shortcuts")
## 자동화 규칙 (AutoFlow 첫 판): [{"when": "time"|"charge"|"open", "arg": …, "do": "dnd_on"|…, "on": bool}, …]
var auto_rules: Array = []:
	set(v):
		auto_rules = v.filter(func(x): return x is Dictionary and x.has("when") and x.has("do"))
		_changed("auto_rules")
## 앱 하루 사용 시간 제한(분): {"앱 번호": 분}
var usage_limits: Dictionary = {}:
	set(v):
		var out := {}
		for k in v:
			if (v[k] is int or v[k] is float) and int(v[k]) > 0:
				out[str(k)] = int(v[k])
		usage_limits = out
		_changed("usage_limits")
## v1.1.0g: 메모 고정 (맨 위에 보이는 메모 경로들)
var pinned_notes: Array = []:
	set(v):
		pinned_notes = v.filter(func(x): return x is String).slice(0, 20)
		_changed("pinned_notes")
## 길게 누르기 시간(밀리초): 400 · 500 · 700
var long_press_ms := 500:
	set(v):
		long_press_ms = v if v in [400, 500, 700] else 500
		_changed("long_press_ms")
## 휴대폰을 돌리면 가로·세로 따라가기 (세로 모드 설정을 자동으로)
var auto_rotate := false:
	set(v):
		auto_rotate = v
		_changed("auto_rotate")
		if is_inside_tree() and OS.has_feature("mobile"):
			apply_orientation()
## 쉬는 시간 알림: 계속 쓴 지 N분마다 (0 = 끔)
var break_every_min := 0:
	set(v):
		break_every_min = v if v in [0, 30, 60] else 0
		_changed("break_every_min")
## 집중 모드에서 열 수 있는 앱 (HyperFocus 첫 판)
var focus_apps: Array = [9, 10, 15]:
	set(v):
		var out: Array = []
		for x in v:
			if (x is int or x is float) and Apps.LIST.has(int(x)) and not out.has(int(x)):
				out.append(int(x))
		focus_apps = out
		_changed("focus_apps")
## 앱 권한: {"앱 번호:권한": "allow"|"deny"} — 권한 mic · files · notify
var permissions: Dictionary = {}:
	set(v):
		var out := {}
		for k in v:
			if v[k] in ["allow", "deny"]:
				out[str(k)] = v[k]
		permissions = out
		_changed("permissions")
## 글 파일을 열 앱: 10 메모 · 11 파일 앱에서 보기
var open_text_with := 10:
	set(v):
		open_text_with = v if v in [10, 11] else 10
		_changed("open_text_with")
## 새 버전 확인 (켜면 공개 릴리스를 하루 한 번 봄 — 공개 저장소가 생긴 뒤에 뜻이 있음)
## 그림 파일 열 앱 (v1.2.0g): 18 사진 · 13 그림판
var open_image_with := 18:
	set(v):
		open_image_with = v if v in [13, 18] else 18
		_changed("open_image_with")
## 유리 효과 (v1.3.0g): 창·독 뒤를 흐리게. 움직임 줄이기를 켜면 쉬고, 느린 기기에서는 main이 끔
## 사진 앨범 (v1.3.0g): {이름: [사진 경로, …]}
## 기기 알림 (v1.4.0g, 안드로이드): 앱이 뒤에 있거나 꺼져 있어도 알림
var device_notify := true:
	set(v):
		device_notify = v
		_changed("device_notify")
## 알람 (v1.4.0g): Alarm 참고
var alarms: Array = []:
	set(v):
		alarms = v.filter(func(x): return x is Dictionary and Cal._is_time(str(x.get("time", ""))))
		_changed("alarms")
## 가계부 한 달 예산 (v1.4.0g, 0이면 없음)
## 가계부 고정 지출 (v1.5.0g): 매달 그날 저절로 적힘 [{"day", "amount", "cat", "memo"}] (20개까지)
var budget_fixed: Array = []:
	set(v):
		var out: Array = []
		for f in v:
			if f is Dictionary and int(f.get("amount", 0)) > 0 and str(f.get("memo", "")) != "" and out.size() < 20:
				out.append({"day": clampi(int(f.get("day", 1)), 1, 31), "amount": int(f.amount), "cat": str(f.get("cat", "생활")), "memo": str(f.memo).left(30)})
		budget_fixed = out
		_changed("budget_fixed")
## HGAI 루틴 (v1.5.0g): 이름 → 할 것 ["weather", "events", "todos", "alarms", "budget", "birthdays", "notifs"]
var routines: Dictionary = {"아침": ["weather", "events", "todos", "alarms"], "저녁": ["budget", "todos", "birthdays", "notifs"]}:
	set(v):
		var out := {}
		for k in v:
			if v[k] is Array and str(k).strip_edges() != "" and out.size() < 10:
				out[str(k).strip_edges().left(12)] = v[k].filter(func(x): return x in ["weather", "events", "todos", "alarms", "budget", "birthdays", "notifs"])
		routines = out
		_changed("routines")
var budget_limit := 0:
	set(v):
		budget_limit = maxi(0, v)
		_changed("budget_limit")
var photo_albums: Dictionary = {}:
	set(v):
		var out := {}
		for k in v:
			if v[k] is Array:
				out[str(k)] = v[k].filter(func(x): return x is String)
		photo_albums = out
		_changed("photo_albums")
var glass := false:
	set(v):
		glass = v
		_changed("glass")
var perm_log: Array = []:
	set(v):
		perm_log = v.filter(func(x): return x is Array and x.size() == 3 and Apps.LIST.has(int(x[1])))
		_changed("perm_log")
var update_check := false:
	set(v):
		update_check = v
		_changed("update_check")
## 처음 시작 설정을 마쳤거나 건너뜀
var setup_done := false:
	set(v):
		setup_done = v
		_changed("setup_done")

## 저장하는 설정과 처음 값 (불러오기·저장·초기화·내보내기가 함께 씀)
const DEFAULTS := {"anim_enabled": true, "clock_24h": false, "widgets_enabled": true, "sound_enabled": true,
	"wallpaper": 0, "language": "ko", "hgai_model": true, "theme": 0, "accent": 0, "portrait": false,
	"user_name": "guest", "app_splash": true, "splash_len": "normal", "splash_first_only": false,
	"lock_mode": "swipe", "lock_salt": "", "lock_hash": "", "auto_lock_min": 0, "lock_on_boot": false,
	"lock_notes": "show", "lock_music": true, "lock_sound": true, "setup_done": false,
	"font_size": 0, "high_contrast": false, "reduce_motion": false, "keyboard_nav": false,
	"lock_clock": 0, "lock_agenda": true, "restore_windows": true, "open_windows": [], "window_groups": [], "budget_fixed": [], "routines": {"아침": ["weather", "events", "todos", "alarms"], "저녁": ["budget", "todos", "birthdays", "notifs"]}, "recent_files": [], "fav_files": [], "widget_size": 0, "theme_auto": false, "drag_fade": true, "snap_windows": true,
	"dnd": false, "dnd_night": false, "muted_apps": [], "silent_apps": [], "lock_hgai": true, "dock_apps": [3, 4, 1, 6, 7],
	"haptics": true, "extra_widgets": [], "shortcuts": [], "auto_rules": [], "usage_limits": {},
	"pinned_notes": [], "long_press_ms": 500, "auto_rotate": false, "break_every_min": 0, "focus_apps": [9, 10, 15],
	"permissions": {}, "open_text_with": 10, "update_check": false, "open_image_with": 18, "perm_log": [], "glass": false, "photo_albums": {}, "budget_limit": 0, "alarms": [], "device_notify": true}
## 설정 파일 판 번호 (나중에 값의 뜻이 바뀌면 옮기는 데 씀)
const SETTINGS_VERSION := 2
## 설정·파일이 망가져 처음 값으로 켠 경우 (안전 모드) — 망가진 파일은 *.bad로 남긴다
var safe_mode := false
var safe_reason := ""
## 내보내기에서 빼는 값 (잠금 비밀값)
const PRIVATE_KEYS := ["lock_salt", "lock_hash", "lock_mode"]

## 시계 앱 타이머 (창을 닫아도 계속, 엔트리판 618)
var timer_end_ms := 0
var _loading := false


## 중국어 간체 글꼴 (GB2312·JIS 글자만 남긴 Light, 3.6MB). 앱판은 빌드 안에, 웹판은 중국어를 고를 때 fonts/에서 받는다.
const SC_RES := "res://assets/fonts/NotoSansSC.ttf"
const SC_WEB := "user://fonts/NotoSansSC.ttf"
var sc_font: Font = null
var _sc_fetching := false


func install_sc_font() -> bool:
	if sc_font:
		return true
	var f: Font = null
	if ResourceLoader.exists(SC_RES):
		f = load(SC_RES)
	elif FileAccess.file_exists(SC_WEB):
		var ff := FontFile.new()
		if ff.load_dynamic_font(SC_WEB) == OK:
			f = ff
	if f == null:
		if language == "zh" and not _sc_fetching:
			_fetch_sc()
		return false
	sc_font = f
	for base in [load("res://assets/fonts/ui_font.tres"), mono]:
		var fb: Array[Font] = base.fallbacks.duplicate()
		fb.append(f)
		base.fallbacks = fb
	return true


func _fetch_sc() -> void:
	_sc_fetching = true
	var ok: bool = await WebFetch.fetch(self, "fonts/NotoSansSC.ttf", SC_WEB)
	_sc_fetching = false
	if ok and install_sc_font():
		# 글자를 다시 그리게
		TranslationServer.set_locale(language)
		settings_changed.emit("language")


func _ready() -> void:
	# 화면 글꼴은 Comfortaa Light(사용자 요청 2026-12-29, project.godot → assets/fonts/ui_font.tres, 한글은 Noto Sans KR Light).
	# 셸은 줄 맞춤(neofetch 그림)을 위해 고정폭 Noto Sans Mono, 한글은 Noto Sans KR.
	var kr: Font = load("res://assets/fonts/NotoSansKR.ttf")
	var m: FontFile = load("res://assets/fonts/NotoSansMono.ttf")
	m.fallbacks = [kr]
	mono = m
	install_sc_font()
	I18n.install()
	TranslationServer.set_locale(language)
	if DisplayServer.get_name() == "headless" or "--no-save" in OS.get_cmdline_user_args():
		persist = false  # 시험·화면 찍기는 저장하지 않는다
	_load_profiles()
	load_settings()
	install_sc_font()
	_apply_theme()
	if persist and FileAccess.file_exists(vfs_path()):
		var vt := FileAccess.get_file_as_string(vfs_path())
		if JSON.parse_string(vt) is Array or JSON.parse_string(vt) is Dictionary:
			fs.load_json(vt)
		else:
			_enter_safe_mode(vfs_path(), "파일 시스템")
	var rot := Timer.new()
	rot.wait_time = 0.5
	rot.autostart = true
	rot.timeout.connect(check_rotation)
	add_child(rot)
	WebFetch.ask_persist()
	fs.empty_trash(VFS.TRASH_DAYS)   # 30일 지난 휴지통 비우기
	fs.changed.connect(save_vfs)


## 방해 금지가 지금 켜져 있는지 (직접 켰거나, 예약 시간)
func dnd_now() -> bool:
	if dnd:
		return true
	if dnd_night:
		var h: int = Time.get_datetime_dict_from_system().hour if _fake_hour < 0 else _fake_hour
		return h >= 22 or h < 7
	return false


func app_muted(id: int) -> bool:
	return muted_apps.has(id)


func glass_on() -> bool:
	return glass and not reduce_motion


## 조용히 받는 앱 (v1.2.0g): 소리·띄우기 없이 알림 센터에만
func app_silent(id: int) -> bool:
	return silent_apps.has(id)


func _process(_d: float) -> void:
	if Engine.get_process_frames() % 120 == 0:
		_check_auto_theme()
	if timer_end_ms > 0 and Time.get_ticks_msec() >= timer_end_ms:
		timer_end_ms = 0
		notify_ex.emit("타이머", "시간이 다 됐어요", 9, {"actions": [["5분 더", func(): timer_end_ms = Time.get_ticks_msec() + 300000]]})


func _changed(key: String) -> void:
	settings_changed.emit(key)
	if not _loading:
		save_settings()


func load_settings() -> void:
	if not persist:
		setup_done = true   # 시험·화면 찍기는 처음 시작 설정 없이
		return
	var c := ConfigFile.new()
	if not FileAccess.file_exists(settings_path()):
		first_run = true
		language = I18n.device_language()
		return
	if c.load(settings_path()) != OK:
		_enter_safe_mode(settings_path(), "설정 파일")
		setup_done = true
		return
	_loading = true
	for k in DEFAULTS:
		set(k, c.get_value("ui", k, DEFAULTS[k]))
	# 이 설정이 생기기 전에 쓰던 사람은 처음 시작 설정을 건너뛴다
	if not c.has_section_key("ui", "setup_done"):
		setup_done = true
	_loading = false


## ---- 사용자 프로필 (v1.5.0g): 첫 사용자(0)는 원래 파일, 다른 사람은 user://profiles/p<번호>/에
## 설정·가상 파일(메모·달력·할 일·가계부·일기·연락처)을 따로 둔다. 사진·음악·녹음·문자는 함께 쓴다. 3명까지.
const PROFILES_PATH := "user://profiles.cfg"
const PROFILES_MAX := 3
signal profile_changed
var profile := 0
var profiles: Array = [{"id": 0, "name": ""}]


func settings_path() -> String:
	return SETTINGS_PATH if profile == 0 else "user://profiles/p%d/settings.cfg" % profile


func vfs_path() -> String:
	return VFS_PATH if profile == 0 else "user://profiles/p%d/vfs.json" % profile


func _load_profiles() -> void:
	if not persist or not FileAccess.file_exists(PROFILES_PATH):
		return
	var c := ConfigFile.new()
	if c.load(PROFILES_PATH) != OK:
		return
	var list = c.get_value("p", "list", [])
	if list is Array and not list.is_empty():
		profiles = list.filter(func(x): return x is Dictionary and x.has("id"))
	var cur := int(c.get_value("p", "current", 0))
	profile = cur if profiles.any(func(x): return int(x.id) == cur) else 0


func _save_profiles() -> void:
	if not persist:
		return
	var c := ConfigFile.new()
	c.set_value("p", "list", profiles)
	c.set_value("p", "current", profile)
	write_text(PROFILES_PATH, c.encode_to_text())


func profile_name(id: int) -> String:
	for p in profiles:
		if int(p.id) == id:
			return str(p.name) if str(p.name) != "" else (user_name if id == profile else TranslationServer.translate("나"))
	return ""


## 프로필 더하기. 새 번호 (못 더하면 -1)
func add_profile(name: String) -> int:
	name = name.strip_edges().left(16)
	if name == "" or profiles.size() >= PROFILES_MAX or guest:
		return -1
	var id := 1
	while profiles.any(func(x): return int(x.id) == id):
		id += 1
	profiles.append({"id": id, "name": name})
	_save_profiles()
	return id


## 프로필 지우기 (첫 사용자·지금 쓰는 사람은 못 지움)
func remove_profile(id: int) -> bool:
	if id == 0 or id == profile:
		return false
	var n := profiles.size()
	profiles = profiles.filter(func(x): return int(x.id) != id)
	if profiles.size() == n:
		return false
	for f in ["settings.cfg", "vfs.json"]:
		var p := "user://profiles/p%d/%s" % [id, f]
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://profiles/p%d" % id))
	_mem_profiles.erase(id)
	_save_profiles()
	return true


## 저장하지 않을 때(시험) 프로필 내용을 메모리에 둔다: id → {"settings": {...}, "vfs": json}
var _mem_profiles := {}


## 다른 사람으로 바꾸기: 지금 것을 저장하고 그 사람의 설정·가상 파일을 불러온다
func switch_profile(id: int) -> bool:
	if id == profile or not profiles.any(func(x): return int(x.id) == id):
		return false
	if guest:
		exit_guest()
	save_settings()
	save_vfs()
	if not persist:
		var snap := {}
		for k in DEFAULTS:
			var v = get(k)
			snap[k] = v.duplicate(true) if v is Array or v is Dictionary else v
		_mem_profiles[profile] = {"settings": snap, "vfs": fs.to_json()}
	profile = id
	_save_profiles()
	_loading = true
	for k in DEFAULTS:
		var d = DEFAULTS[k]
		set(k, d.duplicate(true) if d is Array or d is Dictionary else d)
	_loading = false
	var newcomer := false
	if persist:
		DirAccess.make_dir_recursive_absolute("user://profiles/p%d" % id)
		newcomer = not FileAccess.file_exists(settings_path())
		if not newcomer:
			load_settings()
	elif _mem_profiles.has(id):
		_loading = true
		for k in _mem_profiles[id].settings:
			set(k, _mem_profiles[id].settings[k])
		_loading = false
	else:
		newcomer = true
	if fs.changed.is_connected(save_vfs):
		fs.changed.disconnect(save_vfs)
	fs = VFS.new()
	var vt := ""
	if persist and FileAccess.file_exists(vfs_path()):
		vt = FileAccess.get_file_as_string(vfs_path())
	elif not persist and _mem_profiles.has(id):
		vt = _mem_profiles[id].vfs
	if vt != "" and (JSON.parse_string(vt) is Array or JSON.parse_string(vt) is Dictionary):
		fs.load_json(vt)
	fs.changed.connect(save_vfs)
	if newcomer:
		setup_done = true
		var nm := profile_name(id)
		user_name = nm if nm != "" else "guest"
		save_settings()
		save_vfs()
	_apply_theme()
	TranslationServer.set_locale(language)
	profile_changed.emit()
	settings_changed.emit("profile")
	settings_changed.emit("")
	return true


## ---- 손님 모드 (v1.2.0g): 따로 빈 가상 파일, 설정은 나가면 되돌림, 아무것도 저장 안 함 ----
var guest := false
## 손님은 못 여는 앱: 전화·문자(연락처)·설정·그림판(내 그림)·사용 시간·녹음기
const GUEST_BLOCKED := [3, 4, 6, 13, 16, 20, 21, 22, 23]
var _owner_fs: VFS
var _owner_settings := {}


func enter_guest() -> void:
	if guest:
		return
	_owner_settings = {}
	for k in DEFAULTS:
		var v = get(k)
		_owner_settings[k] = v.duplicate(true) if v is Array or v is Dictionary else v
	_owner_fs = fs
	fs = VFS.new()
	guest = true
	settings_changed.emit("guest")


func exit_guest() -> void:
	if not guest:
		return
	fs = _owner_fs
	_owner_fs = null
	guest = false
	_loading = true
	for k in _owner_settings:
		set(k, _owner_settings[k])
	_loading = false
	_owner_settings = {}
	settings_changed.emit("guest")
	settings_changed.emit("")


func save_settings() -> void:
	if not persist or guest:
		return
	var c := ConfigFile.new()
	c.set_value("meta", "version", SETTINGS_VERSION)
	for k in DEFAULTS:
		c.set_value("ui", k, get(k))
	write_text(settings_path(), c.encode_to_text())


func save_vfs() -> void:
	if not persist or guest:
		return
	write_text(vfs_path(), fs.to_json())


## 안전하게 쓰기: 옆 임시 파일에 다 쓴 다음 바꿔 넣는다 (쓰는 중에 꺼져도 원래 파일은 그대로)
static func write_text(path: String, text: String) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	return write_done(tmp, path)


static func write_bytes(path: String, data: PackedByteArray) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(data)
	f.close()
	return write_done(tmp, path)


static func write_done(tmp: String, path: String) -> bool:
	var a := ProjectSettings.globalize_path(tmp)
	var b := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(b)
	return DirAccess.rename_absolute(a, b) == OK


func _enter_safe_mode(path: String, what: String) -> void:
	safe_mode = true
	safe_reason = what
	var g := ProjectSettings.globalize_path(path)
	var bad := ProjectSettings.globalize_path(path + ".bad")
	if FileAccess.file_exists(path + ".bad"):
		DirAccess.remove_absolute(bad)
	DirAccess.rename_absolute(g, bad)


## 휴대폰 진동 (설정에서 끔)
func buzz(ms := 30) -> void:
	if haptics and OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)


## 설정 › 초기화: 파일·설정을 처음으로
func reset_all() -> void:
	if FileAccess.file_exists(CUSTOM_WALL):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CUSTOM_WALL))
	fs.reset()
	fs.changed.emit()
	_loading = true
	for k in DEFAULTS:
		if k != "setup_done":
			set(k, DEFAULTS[k])
	_loading = false
	save_settings()


## 잠금 PIN·패턴 정하기 (code: 숫자열 또는 점 번호열). 빈 code면 밀어서 풀기로
func set_lock(mode: String, code: String) -> void:
	if mode == "swipe" or code == "":
		lock_salt = ""
		lock_hash = ""
		lock_mode = "swipe"
		return
	var c := Crypto.new()
	lock_salt = c.generate_random_bytes(12).hex_encode()
	lock_hash = (lock_salt + ":" + code).sha256_text()
	lock_mode = mode


func check_lock(code: String) -> bool:
	return lock_hash != "" and (lock_salt + ":" + code).sha256_text() == lock_hash


## 설정 내보내기 (JSON, 잠금 비밀값 빼고)
func export_settings() -> String:
	var d := {"higraosg_settings": 1, "version": VERSION}
	for k in DEFAULTS:
		if not k in PRIVATE_KEYS:
			d[k] = get(k)
	return JSON.stringify(d, "  ")


## 설정 가져오기: 알려진 열쇠만, 형이 맞는 값만. 바꾼 개수 (-1은 형식 틀림)
func import_settings(text: String) -> int:
	var d = JSON.parse_string(text)
	if not d is Dictionary or not d.has("higraosg_settings"):
		return -1
	var n := 0
	for k in DEFAULTS:
		if k in PRIVATE_KEYS or k == "setup_done" or not d.has(k):
			continue
		var v = d[k]
		if DEFAULTS[k] is int and v is float:
			v = int(v)
		if typeof(v) != typeof(DEFAULTS[k]):
			continue
		set(k, v)
		n += 1
	save_settings()
	return n


## 화면 돌리기 따라가기 (휴대폰·웹): 창이 세로로 길면 세로 모드로
func check_rotation() -> bool:
	if not auto_rotate or not (OS.has_feature("mobile") or OS.has_feature("web")):
		return false
	var ws := DisplayServer.window_get_size()
	if ws.x <= 0 or ws.y <= 0:
		return false
	var tall := ws.y > ws.x * 1.1
	var wide := ws.x > ws.y * 1.1
	if (tall and not portrait) or (wide and portrait):
		portrait = tall
		return true
	return false


func apply_orientation() -> void:
	stage = Vector2(540, 960) if portrait else STAGE
	if not is_inside_tree():
		return
	var root := get_tree().root
	root.content_scale_size = Vector2i(stage)
	if OS.has_feature("mobile"):
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR if auto_rotate else
			(DisplayServer.SCREEN_SENSOR_PORTRAIT if portrait else DisplayServer.SCREEN_SENSOR_LANDSCAPE))
	elif not OS.has_feature("web") and DisplayServer.get_name() != "headless":
		var ws := DisplayServer.window_get_size()
		var long_side := maxi(ws.x, ws.y)
		var short_side := mini(ws.x, ws.y)
		if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED:
			var want := Vector2i(short_side, long_side) if portrait else Vector2i(long_side, short_side)
			var scr := DisplayServer.screen_get_usable_rect()
			if want.y > scr.size.y:
				want = Vector2i(Vector2(want) * (scr.size.y * 0.9 / want.y))
			DisplayServer.window_set_size(want)
			DisplayServer.window_set_position(scr.position + (scr.size - want) / 2)
	stage_changed.emit()


func portrait_pick(land, port):
	return port if portrait else land


func _apply_theme() -> void:
	var t: Array = THEMES[theme_now()]
	BODY = Color(t[1])
	TITLE = Color(t[2])
	TITLE_INACTIVE = Color(t[3])
	BORDER = Color(t[4])
	DISPLAY = Color(t[5])
	BUTTON = Color(t[6])
	BUTTON_OP = Color(t[7])
	DOCK = Color(t[8])
	TEXT = Color(t[9]) if t.size() > 9 else Color("#ffffff")
	DIM = Color(t[10]) if t.size() > 10 else Color("#9fb0cc")
	ACCENT = Color(ACCENTS[accent][1])
	ACCENT_SOFT = ACCENT.lightened(0.55) if is_light() else ACCENT.darkened(0.45)
	_apply_root_theme()
	if high_contrast:
		DIM = TEXT.lerp(DIM, 0.35)
		BORDER = TEXT.lerp(BORDER, 0.4)
		BODY = BODY.lightened(0.06) if is_light() else BODY.darkened(0.35)
		DISPLAY = DISPLAY.lightened(0.1) if is_light() else Color.BLACK


## 기본 컨트롤(글 상자·목록·고르기 상자·창 제목)의 색을 테마에 맞게: 화면 전체 Theme
var root_theme: Theme


func _apply_root_theme() -> void:
	# 뿌리 창의 theme은 자식에게 잘 안 퍼져서, 기본 테마를 바로 고친다 (각 노드의 override가 여전히 먼저)
	root_theme = ThemeDB.get_default_theme()
	var t := root_theme
	for type in ["Label", "LineEdit", "TextEdit", "ItemList", "OptionButton", "PopupMenu", "CheckBox", "SpinBox"]:
		t.set_color("font_color", type, TEXT)
	t.set_color("default_color", "RichTextLabel", TEXT)
	for type in ["LineEdit", "TextEdit"]:
		t.set_color("font_placeholder_color", type, Color(DIM, 0.8))
		t.set_color("caret_color", type, TEXT)
		t.set_color("font_selected_color", type, TEXT)
		var n := box(DISPLAY, 8, BORDER, 1)
		n.content_margin_left = 8
		n.content_margin_right = 8
		t.set_stylebox("normal", type, n)
		var f := box(DISPLAY, 8, ACCENT, 2)
		f.content_margin_left = 8
		f.content_margin_right = 8
		t.set_stylebox("focus", type, f)
		t.set_stylebox("read_only", type, n)
	for st in ["normal", "hover", "pressed", "focus"]:
		var b := box(BUTTON if st != "hover" else BUTTON.lightened(0.1), 8)
		b.content_margin_left = 10
		b.content_margin_right = 10
		t.set_stylebox(st, "OptionButton", b)
	for c in ["font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, "OptionButton", text_on(BUTTON))
	t.set_color("font_color", "OptionButton", text_on(BUTTON))
	t.set_stylebox("panel", "PopupMenu", box(BODY, 8, BORDER, 1))
	t.set_color("font_hover_color", "PopupMenu", TEXT)
	t.set_stylebox("hover", "PopupMenu", box(ACCENT_SOFT, 6))
	t.set_color("font_disabled_color", "PopupMenu", Color(DIM, 0.6))
	t.set_stylebox("panel", "ItemList", box(DISPLAY, 10))
	t.set_color("font_selected_color", "ItemList", TEXT)


func is_light() -> bool:
	return theme_now() == LIGHT_THEME


## 지금 쓰는 테마: 테마 예약이 켜져 있으면 낮(7–19시)은 밝음, 밤은 고른 테마
func theme_now() -> int:
	if theme_auto:
		var h: int = Time.get_datetime_dict_from_system().hour if _fake_hour < 0 else _fake_hour
		return LIGHT_THEME if h >= 7 and h < 19 else (theme if theme != LIGHT_THEME else 0)
	return theme


var _fake_hour := -1
var _last_auto := -1


func _check_auto_theme() -> void:
	if not theme_auto:
		return
	var now := theme_now()
	if now != _last_auto:
		_last_auto = now
		_apply_theme()
		settings_changed.emit("theme")


func anim_time(t: float) -> float:
	if not anim_enabled:
		return 0.0
	return t * 0.4 if reduce_motion else t


## 꾸미는 움직임(아이콘 튀기·음악 스펙트럼·마우스 올리면 커지기)을 해도 되나
func fancy() -> bool:
	return anim_enabled and not reduce_motion


static func entry(x: float, y: float) -> Vector2:
	return Vector2(UI.stage.x / 2.0 + 2.0 * x, UI.stage.y / 2.0 - 2.0 * y)


static func box(color: Color, radius: int = RADIUS, border := Color(0, 0, 0, 0), width := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	if width > 0:
		s.border_color = border
		s.set_border_width_all(width)
	s.anti_aliasing = true
	return s


## 앱 안의 둥근 단추 (엔트리판 글상자 단추와 같은 색)
static func button(text: String, color := Color.TRANSPARENT, px := 18, radius := 10) -> Button:
	if color == Color.TRANSPARENT:
		color = UI.BUTTON
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL if UI.keyboard_nav else Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", UI.font_px(px))
	style_button(b, color, radius)
	b.add_theme_stylebox_override("focus", UI.focus_ring(radius) if UI.keyboard_nav else StyleBoxEmpty.new())
	return b


static func style_button(b: Button, color: Color, radius: int) -> void:
	var hover := color.lightened(0.12)
	var pressed := color.darkened(0.18)
	b.add_theme_color_override("font_color", UI.text_on(color))
	b.add_theme_color_override("font_focus_color", UI.text_on(color))
	b.add_theme_color_override("font_hover_color", UI.text_on(hover))
	b.add_theme_color_override("font_pressed_color", UI.text_on(pressed))
	b.add_theme_color_override("font_hover_pressed_color", UI.text_on(pressed))
	b.add_theme_color_override("font_disabled_color", Color(UI.text_on(color.darkened(0.35)), 0.5))
	b.add_theme_stylebox_override("normal", box(color, radius))
	b.add_theme_stylebox_override("hover", box(hover, radius))
	b.add_theme_stylebox_override("pressed", box(pressed, radius))
	b.add_theme_stylebox_override("disabled", box(color.darkened(0.35), radius))


## 키보드 포커스 테두리 (강조색 3px)
static func focus_ring(radius := 10) -> StyleBoxFlat:
	var f := StyleBoxFlat.new()
	f.draw_center = false
	f.set_border_width_all(3)
	f.border_color = UI.ACCENT if UI.theme_now() != UI.CONTRAST_THEME else Color("#ffe066")
	f.set_corner_radius_all(radius + 2)
	f.expand_margin_left = 3
	f.expand_margin_right = 3
	f.expand_margin_top = 3
	f.expand_margin_bottom = 3
	return f


static func label(text: String, px := 18, color := Color.TRANSPARENT, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	if color == Color.TRANSPARENT:
		color = UI.TEXT
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", UI.font_px(px))
	l.add_theme_color_override("font_color", color)
	return l


## 휴대폰 노치·둥근 모서리 여백 (무대 좌표, x 왼쪽 · y 위 · z 오른쪽 · w 아래). 휴대폰이 아니면 0
func safe_insets() -> Vector4:
	if not OS.has_feature("mobile"):
		return Vector4.ZERO
	var win := Vector2(DisplayServer.window_get_size())
	var safe := Rect2(DisplayServer.get_display_safe_area())
	if win.x <= 0 or safe.size.x <= 0:
		return Vector4.ZERO
	var k := minf(win.x / stage.x, win.y / stage.y)   # 창 픽셀 / 무대
	var off := (win - stage * k) / 2.0                 # 맞추고 남은 띠
	return Vector4(maxf(0, safe.position.x - off.x) / k, maxf(0, safe.position.y - off.y) / k,
		maxf(0, win.x - safe.end.x - off.x) / k, maxf(0, win.y - safe.end.y - off.y) / k)


## 파일 하나 고르기: PC·휴대폰은 파일 대화 상자, 웹은 브라우저 파일 창. cb(파일 이름, 내용)
var _web_pick_cb: JavaScriptObject


func pick_file(parent: Node, filters: PackedStringArray, accept: String, cb: Callable) -> void:
	if OS.has_feature("web"):
		_web_pick_cb = JavaScriptBridge.create_callback(func(args: Array):
			cb.call(str(args[0]), Marshalls.base64_to_raw(str(args[1]))))
		JavaScriptBridge.get_interface("window").hgPickFile = _web_pick_cb
		JavaScriptBridge.eval("""
			(function(){
				var i = document.createElement('input'); i.type = 'file'; i.accept = '%s';
				i.onchange = function(){
					var f = i.files[0]; if (!f) return;
					var r = new FileReader();
					r.onload = function(){ window.hgPickFile(f.name, r.result.split(',')[1]); };
					r.readAsDataURL(f);
				};
				i.click();
			})();
		""" % accept)
		return
	var d := FileDialog.new()
	d.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	d.access = FileDialog.ACCESS_FILESYSTEM
	d.use_native_dialog = true
	d.filters = filters
	d.size = Vector2i(720, 440)
	# 기기에서는 사진·음악·내려받기 폴더에서 시작 (v1.3.0g)
	var start := ""
	var f := " ".join(filters)
	if f.contains("*.png"):
		start = OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	elif f.contains("*.mp3"):
		start = OS.get_system_dir(OS.SYSTEM_DIR_MUSIC)
	if start == "" or not DirAccess.dir_exists_absolute(start):
		start = OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	if start != "" and DirAccess.dir_exists_absolute(start):
		d.current_dir = start
	d.file_selected.connect(func(path: String):
		cb.call(path.get_file(), FileAccess.get_file_as_bytes(path))
		d.queue_free())
	d.canceled.connect(d.queue_free)
	parent.add_child(d)
	d.popup_centered()


## 파일 저장하기: 웹은 내려받기, 그 밖은 저장 대화 상자
func save_file(parent: Node, fname: String, data: PackedByteArray, filters := PackedStringArray()) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(data, fname)
		return
	if DisplayServer.get_name() == "headless":
		return
	var d := FileDialog.new()
	d.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	d.access = FileDialog.ACCESS_FILESYSTEM
	d.use_native_dialog = true
	d.current_file = fname
	d.filters = filters
	d.size = Vector2i(720, 440)
	d.file_selected.connect(func(p: String):
		var f := FileAccess.open(p, FileAccess.WRITE)
		if f:
			f.store_buffer(data)
		d.queue_free())
	d.canceled.connect(d.queue_free)
	parent.add_child(d)
	d.popup_centered()


## 전체 화면 켜고 끄기 (웹은 브라우저 전체 화면, 단추를 누를 때만 됨)
func toggle_fullscreen() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var full := DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)


## 바탕화면 위 글 (테마와 상관없이 흰색)
static func wlabel(text: String, px := 18, color := ON_DARK, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	return label(text, px, color, align)


## 글자 크기 설정을 따른 크기
func font_px(px: int) -> int:
	return roundi(px * FONT_SCALES[font_size])


## 단추 바탕색에 맞는 글색: 밝은 바탕이면 진한 글
func text_on(bg: Color) -> Color:
	if bg.a < 0.3:
		# 흰 반투명 단추는 잠금 화면·알림 등 어두운 판에 놓인다.
		return ON_DARK if bg.a > 0.0 else TEXT
	# sRGB를 선형으로 변환해 일반 글자 대비 4.5:1을 확보한다.
	var luminance := bg.srgb_to_linear().get_luminance()
	var ink := Color("#1b2433")
	if (luminance + 0.05) >= 4.5 * (ink.srgb_to_linear().get_luminance() + 0.05):
		return ink
	return Color.BLACK if luminance >= 0.175 else Color.WHITE


## 앱 바탕: 여백 있는 세로 상자
## 이 노드가 들어 있는 창 번호 (없으면 0) — 끌어 놓기에서 "끈 창"
static func window_id_of(n: Node) -> int:
	while n:
		if n is OSWindow:
			return n.app_id
		n = n.get_parent()
	return 0


## 끌 때 따라오는 작은 표시
static func drag_chip(text: String) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(Color(0.1, 0.13, 0.22, 0.9), 10))
	var l := wlabel(text.left(30), 14)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	p.add_child(l)
	return p


static func app_root(parent: Control, margin := 14, sep := 10) -> VBoxContainer:
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, margin)
	parent.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	m.add_child(v)
	return v


var _custom_tex: Texture2D
var _custom_blur: Texture2D


func is_custom_wall() -> bool:
	return wallpaper >= WALLPAPERS.size()


## 지금 고른 바탕화면 (없으면 null → 단색)
func wallpaper_texture() -> Texture2D:
	if is_custom_wall():
		_load_custom()
		return _custom_tex
	var path: String = WALLPAPERS[wallpaper][1]
	return load(path) if path != "" else null


## 지금 고른 바탕화면의 흐린 그림 (잠금·환영 화면)
func wallpaper_blur() -> Texture2D:
	if is_custom_wall():
		_load_custom()
		return _custom_blur
	var path: String = WALLPAPERS[wallpaper][2]
	return load(path) if path != "" else null


func _load_custom() -> void:
	if _custom_tex:
		return
	var img := Image.load_from_file(ProjectSettings.globalize_path(CUSTOM_WALL))
	if img == null or img.is_empty():
		return
	_custom_tex = ImageTexture.create_from_image(img)
	var b := img.duplicate()
	b.resize(160, 90, Image.INTERPOLATE_LANCZOS)
	b.resize(40, 23, Image.INTERPOLATE_BILINEAR)   # 줄였다 키우면 흐려진다
	b.resize(960, 540, Image.INTERPOLATE_CUBIC)
	_custom_blur = ImageTexture.create_from_image(b)


## 고른 그림 파일(PNG·JPG 등 바이트)을 바탕화면으로. 화면 비율에 맞게 가운데를 잘라 1920×1080 이하로 저장.
func set_custom_wallpaper(bytes: PackedByteArray) -> bool:
	var img := Image.new()
	var ok := FAILED
	for f in [img.load_png_from_buffer, img.load_jpg_from_buffer, img.load_webp_from_buffer, img.load_bmp_from_buffer]:
		ok = f.call(bytes)
		if ok == OK:
			break
	if ok != OK or img.is_empty():
		return false
	var want := STAGE.x / STAGE.y
	var w := img.get_width()
	var h := img.get_height()
	if float(w) / h > want:
		var nw := int(h * want)
		img = img.get_region(Rect2i((w - nw) / 2, 0, nw, h))
	else:
		var nh := int(w / want)
		img = img.get_region(Rect2i(0, (h - nh) / 2, w, nh))
	if img.get_width() > 1920:
		img.resize(1920, 1080, Image.INTERPOLATE_LANCZOS)
	img.save_png(CUSTOM_WALL)
	_custom_tex = null
	wallpaper = WALLPAPERS.size()
	_changed("wallpaper")
	return true


func clock_text(t: Dictionary, seconds := false) -> String:
	var tail := (":%02d" % t.second) if seconds else ""
	if clock_24h:
		return "%02d:%02d%s" % [t.hour, t.minute, tail]
	var h: int = t.hour % 12
	if h == 0:
		h = 12
	var ampm := tr("오전" if t.hour < 12 else "오후")
	if I18n.is_en():
		return "%d:%02d%s %s" % [h, t.minute, tail, ampm]
	return "%s %d:%02d%s" % [ampm, h, t.minute, tail]
