extends Node
## 색·글꼴·좌표 (엔트리판 patches/v0.4.7e/theme.json에서 옮김). 엔트리 좌표는 가운데 원점·위가 +y·480×270이라
## 여기서는 2배로 키우고 왼쪽 위 원점으로 바꾼다: entry(x, y) → (480 + 2x, 270 − 2y).

const STAGE := Vector2(960, 540)
const VERSION := "0.5.0g"  # g = Godot (엔트리판은 0.5.0e)

const BODY := Color("#1b2433")
const TITLE := Color("#203454")
const BORDER := Color("#33496b")
const TEXT := Color("#ffffff")
const DIM := Color("#9fb0cc")
const CLOSE := Color("#e5484d")
const MIN := Color("#5a6b86")
const BUTTON := Color("#33496b")
const BUTTON_OP := Color("#4a6fa5")
const DISPLAY := Color("#0f1622")
const ACCENT := Color("#ffb454")
const DOCK := Color("#7b9adee5")
const TERMINAL_BG := Color("#000000")
const TERMINAL_FG := Color("#39ff14")

const TITLE_H := 40.0
const RADIUS := 16

## 앱 사이 요청 (엔트리판 신호와 같은 일): 창 열기, 전원·잠금
signal request_open(id: int)
signal request_power(kind: String)

signal widgets_toggled(on: bool)

var mono: Font
var anim_enabled := true
var clock_24h := false
## 설정 › 홈 위젯 (엔트리판 변수 `위젯 켜짐`, 619)
var widgets_enabled := true:
	set(v):
		widgets_enabled = v
		widgets_toggled.emit(v)


func _ready() -> void:
	# 화면 글꼴은 Comfortaa Light(사용자 요청 2026-12-29, project.godot → assets/fonts/ui_font.tres, 한글은 Noto Sans KR Light).
	# 셸은 줄 맞춤(neofetch 그림)을 위해 고정폭 Noto Sans Mono, 한글은 Noto Sans KR.
	var kr: Font = load("res://assets/fonts/NotoSansKR.ttf")
	var m: FontFile = load("res://assets/fonts/NotoSansMono.ttf")
	m.fallbacks = [kr]
	mono = m


static func entry(x: float, y: float) -> Vector2:
	return Vector2(480.0 + 2.0 * x, 270.0 - 2.0 * y)


static func box(color: Color, radius: int = RADIUS, border := Color(0, 0, 0, 0), width := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	if width > 0:
		s.border_color = border
		s.set_border_width_all(width)
	s.anti_aliasing = true
	return s


func clock_text(t: Dictionary) -> String:
	if clock_24h:
		return "%02d:%02d" % [t.hour, t.minute]
	var h: int = t.hour % 12
	if h == 0:
		h = 12
	return "%s %d:%02d" % ["오전" if t.hour < 12 else "오후", h, t.minute]
