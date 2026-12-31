#!/usr/bin/env python3
"""웹 빌드의 index.manifest.json에 앱 바로 가기(PWA shortcuts)를 더한다 (v1.1.0g).
홈 화면에 추가한 HigraOSg 아이콘을 길게 누르면 "HGAI에게 묻기"·"달력"·"메모"가 나온다.
쓰기: python3 tools/pwa_shortcuts.py build/web
"""
import json
import pathlib
import sys

SHORTCUTS = [
    ("HGAI", "HGAI에게 묻기", "hgai", "assets/entry/icon_hgai.png"),
    ("Calendar", "달력", "calendar", "assets/icons/icon_calendar.png"),
    ("Notes", "메모", "notes", "assets/icons/icon_memo.png"),
]


def main(web_dir: str) -> None:
    web = pathlib.Path(web_dir)
    root = pathlib.Path(__file__).resolve().parent.parent
    man = web / "index.manifest.json"
    data = json.loads(man.read_text(encoding="utf-8"))
    (web / "shortcuts").mkdir(exist_ok=True)
    out = []
    for name, short, app, icon in SHORTCUTS:
        src = root / icon
        dst = web / "shortcuts" / (app + ".png")
        dst.write_bytes(src.read_bytes())
        out.append({"name": name, "short_name": short, "url": "./index.html?open=" + app,
                    "icons": [{"src": "shortcuts/%s.png" % app, "sizes": "64x64", "type": "image/png"}]})
    data["shortcuts"] = out
    man.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
    print("shortcuts:", ", ".join(s[2] for s in SHORTCUTS))
    sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
    import pwa_offline
    pwa_offline.main(web_dir)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "build/web")
