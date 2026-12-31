#!/usr/bin/env python3
"""내보낸 APK에 기기 알림(HgNotify)을 붙인다 (v1.4.0g). 서명 전에 쓴다:

    python3 tools/android_notify.py u.apk u2.apk
    python3 tools/sign_apk.py u2.apk HigraOSg-vX-arch.apk 키저장소 비밀번호

- android/notify/hgnotify.dex를 classesN.dex로 넣는다 (android/notify/build.sh로 HgNotify.java에서 만든 것)
- AndroidManifest.xml의 <application>에 <receiver android:name="com.hgsoft.higraosg.HgNotify" android:exported="false"/>
  (앱이 꺼져 있어도 AlarmManager가 이 수신기를 깨워 알림을 띄운다). 바이너리 매니페스트는 pyaxml로 고친다 (pip install pyaxml)

Godot 4.3의 gradle 없는 내보내기는 플러그인을 넣을 수 없어서 이렇게 한다.
"""
import os
import sys
import zipfile

import pyaxml
from lxml import etree

A = "{http://schemas.android.com/apk/res/android}"
RECEIVER = "com.hgsoft.higraosg.HgNotify"
BOOT = "com.hgsoft.higraosg.HgNotify$Boot"   # v1.5.0g: 다시 켜면 예약을 다시 건다
HERE = os.path.dirname(os.path.abspath(__file__))
DEX = os.path.join(HERE, "..", "android", "notify", "hgnotify.dex")


def patch_manifest(data: bytes) -> bytes:
    axml, _ = pyaxml.AXML.from_axml(data)
    xml = axml.to_xml()
    app = xml.find("application")
    if app is None:
        raise SystemExit("manifest has no <application>")
    have = {r.get(A + "name") for r in app.findall("receiver")}
    if RECEIVER in have and BOOT in have:
        return data  # 이미 있음
    if RECEIVER not in have:
        r = etree.SubElement(app, "receiver")
        r.set(A + "name", RECEIVER)
        r.set(A + "exported", "false")
    if BOOT not in have:
        b = etree.SubElement(app, "receiver")
        b.set(A + "name", BOOT)
        b.set(A + "exported", "true")   # 시스템이 보내는 BOOT_COMPLETED를 받으려면
        f = etree.SubElement(b, "intent-filter")
        for act in ("android.intent.action.BOOT_COMPLETED", "android.intent.action.MY_PACKAGE_REPLACED"):
            etree.SubElement(f, "action").set(A + "name", act)
    out = pyaxml.AXML()
    out.from_xml(xml)
    packed = out.pack()
    # 다시 읽어 확인
    back, _ = pyaxml.AXML.from_axml(packed)
    txt = etree.tostring(back.to_xml())
    if RECEIVER.encode() not in txt or BOOT.encode() not in txt or b"BOOT_COMPLETED" not in txt:
        raise SystemExit("manifest patch failed")
    return packed


def main(src, dst):
    zin = zipfile.ZipFile(src)
    names = zin.namelist()
    n = 2
    while f"classes{n}.dex" in names:
        n += 1
    dex_name = f"classes{n}.dex"
    with zipfile.ZipFile(dst, "w") as zout:
        for info in zin.infolist():
            if info.filename.startswith("META-INF/") and info.filename.split("/")[-1].split(".")[-1] in ("SF", "RSA", "MF", "EC", "DSA"):
                continue  # 옛 서명은 버림 (다시 서명함)
            data = zin.read(info.filename)
            if info.filename == "AndroidManifest.xml":
                data = patch_manifest(data)
            zi = zipfile.ZipInfo(info.filename, info.date_time)
            zi.compress_type = info.compress_type
            zi.external_attr = info.external_attr
            zout.writestr(zi, data)
        zi = zipfile.ZipInfo(dex_name, (2026, 1, 1, 0, 0, 0))
        zi.compress_type = zipfile.ZIP_DEFLATED
        zout.writestr(zi, open(DEX, "rb").read())
    print(f"{dst}: + {dex_name}, receivers {RECEIVER}, {BOOT}")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    main(sys.argv[1], sys.argv[2])
