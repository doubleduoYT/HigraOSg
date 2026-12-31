#!/usr/bin/env python3
"""웹 빌드를 오프라인에서도 열리게 다듬는다 (v1.5.0g).
- 서비스 워커가 처음 열 때 manifest·아이콘·바로 가기 그림까지 담게 한다 (index.wasm·index.pck는 원래대로 처음 열 때 담음).
- 인터넷이 없고 아직 담지 못했을 때 보이는 오프라인 안내 쪽을 HigraOSg 모양으로 바꾼다 (한국어·영어).
받은 음악·글꼴·HGAIM은 user://(브라우저 저장소)에 있어서 원래 오프라인에서 쓴다.
쓰기: python3 tools/pwa_offline.py build/web   (pwa_shortcuts.py가 부른다)
"""
import json
import pathlib
import re
import sys

OFFLINE_HTML = """<!DOCTYPE html>
<html lang="ko"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>HigraOSg — 오프라인</title>
<style>html,body{margin:0;height:100%;background:#0c1226;color:#e8ecf8;font-family:sans-serif}
main{height:100%;display:flex;flex-direction:column;align-items:center;justify-content:center;text-align:center;padding:0 24px}
img{width:96px;height:96px;margin-bottom:18px}h1{font-size:22px;margin:0 0 10px}p{color:#9aa6c4;margin:4px 0}
button{margin-top:18px;padding:10px 22px;border:0;border-radius:10px;background:#3d6bff;color:#fff;font-size:15px}</style></head>
<body><main><img src="index.icon.png" alt="">
<h1>인터넷이 없어요</h1><p>HigraOSg를 처음 열려면 인터넷이 한 번 필요해요. 한 번 열면 다음부터는 오프라인에서도 열려요.</p>
<p lang="en">HigraOSg needs the internet once to load. After that it works offline.</p>
<button onclick="location.reload()">다시 해 보기 · Retry</button></main></body></html>
"""


def main(web_dir: str) -> None:
    web = pathlib.Path(web_dir)
    sw = next(web.glob("*.service.worker.js"))
    text = sw.read_text(encoding="utf-8")
    m = re.search(r"const CACHED_FILES = (\[.*?\]);", text)
    files = json.loads(m.group(1))
    extra = ["index.manifest.json"] + sorted(p.name for p in web.glob("index.*.png"))
    extra += ["shortcuts/" + p.name for p in sorted((web / "shortcuts").glob("*.png"))]
    for f in extra:
        if f not in files:
            files.append(f)
    # 없는 파일이 하나라도 있으면 cache.addAll이 실패해 서비스 워커가 설치되지 않는다
    # (Godot 4.3 스레드 없는 판도 index.worker.js를 넣어 둠)
    dropped = [f for f in files if not (web / f).exists()]
    files = [f for f in files if (web / f).exists()]
    if dropped:
        print("offline: dropped missing", ", ".join(dropped))
    text = text.replace(m.group(0), "const CACHED_FILES = %s;" % json.dumps(files))
    m2 = re.search(r"const CACHABLE_FILES = (\[.*?\]);", text)
    if m2:
        cachable = [f for f in json.loads(m2.group(1)) if (web / f).exists()]
        text = text.replace(m2.group(0), "const CACHABLE_FILES = %s;" % json.dumps(cachable))
    # 첫 방문 때는 서비스 워커가 아직 페이지를 맡기 전이라 index.wasm·index.pck가 캐시에 안 담긴다.
    # 켜질 때(activate) 이미 받은 것을 브라우저 HTTP 캐시에서 가져와 담아, 두 번째부터는 오프라인에서도 열리게 한다.
    if "hg-offline-fill" not in text:
        text += """
// hg-offline-fill (HigraOSg tools/pwa_offline.py)
self.addEventListener('activate', (event) => {
	event.waitUntil(caches.open(CACHE_NAME).then((cache) => Promise.all(CACHABLE_FILES.map(
		(f) => cache.match(f).then((m) => m || cache.add(f).catch((e) => console.warn('offline cache', f, e)))
	))));
});
"""
    sw.write_text(text, encoding="utf-8")
    (web / "index.offline.html").write_text(OFFLINE_HTML, encoding="utf-8")
    print("offline: %d files cached on install" % len(files))


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "build/web")
