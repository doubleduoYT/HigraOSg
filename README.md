# HigraOSg

**HigraOSg**는 가상 운영체제를 흉내 낸 작품 HigraOS의 **Godot 4**판입니다.
떠 있는 창, 작은 독, 무지개 사분원 런처, 홈 위젯, 그리고 가상 파일 시스템을 가진 터미널이 있어요.

![홈 화면](docs/img/home.png)
![위젯](docs/img/widgets.png)

## 실행하기

1. [Godot 4.3](https://godotengine.org/download) 이상을 받습니다 (표준판, .NET 아님).
2. Godot에서 이 폴더의 `project.godot`를 열고 ▶(F5)를 누릅니다.

화면은 960×540이고 창 크기에 맞춰 늘어납니다.

## 쓰는 법

- **왼쪽 아래 HG 로고**: 누르면 앱 메뉴, 0.5초 누르고 있으면 열린 앱만 모아 보여 주는 창 전환 메뉴
- **독**: 전화, 문자, 셸, 설정, 전원. 열린 앱 아래에 점이 찍혀요
- **창**: 제목 표시줄을 끌어 옮기고, 두 번 누르면 최대화, `–`로 최소화, `×`로 닫기
- **셸**: `help`로 명령 목록을 볼 수 있어요 (`ls`, `cd`, `cat`, `mkdir`, `write`, `neofetch`, `reboot` …). 위·아래 화살표로 이전 명령
- **충전 아이콘**: 눌러 보세요
- **날씨 위젯**: 인터넷에 연결되어 있으면 서울 날씨를 [Open-Meteo](https://open-meteo.com/)에서 받아 와요 (서울 좌표만 보냄)

## 지금 상태 (0.5.0g 개발 중)

셸, 창 관리, 독, 런처, 트레이 시계, 홈 위젯, 충전 애니메이션이 동작합니다.
음악, 전화, 문자, HGAI, 설정, 계산기, 시계, 메모, 파일, 날씨 앱은 "준비 중" 창으로 열리며 차례로 옮기고 있어요.
바뀐 점은 [CHANGELOG.md](CHANGELOG.md)에 적습니다.

## 시험

```bash
godot --headless --import
godot --headless --path . res://tests/run_tests.tscn
```

## 글꼴·그림

- 화면 글꼴 Comfortaa, 한글 Noto Sans KR, 셸 Noto Sans Mono — SIL Open Font License 1.1 (`assets/fonts/OFL-*.txt`)
- `assets/entry/`, `assets/icons/`의 그림과 소리는 HigraOS 제작자(DoubDu)가 만든 것입니다.

라이선스는 아직 정하지 않았습니다. 정해지기 전까지 코드와 그림의 저작권은 제작자에게 있습니다(글꼴은 OFL).
