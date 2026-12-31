#!/bin/sh
# HgNotify.java → hgnotify.dex (Android SDK 없이). 받는 것: Robolectric android-all(컴파일용 안드로이드 클래스),
# AOSP dx (Jake Wharton이 Maven Central에 올린 dalvik-dx). 둘 다 repo1.maven.org.
set -e
cd "$(dirname "$0")"
W=${TMPDIR:-/tmp}/hgnotify-build
rm -rf "$W/cls"; mkdir -p "$W/cls"
[ -f "$W/android-all.jar" ] || curl -sSL --fail -o "$W/android-all.jar" https://repo1.maven.org/maven2/org/robolectric/android-all/14-robolectric-10818077/android-all-14-robolectric-10818077.jar
[ -f "$W/dx.jar" ] || curl -sSL --fail -o "$W/dx.jar" https://repo1.maven.org/maven2/com/jakewharton/android/repackaged/dalvik-dx/16.0.1/dalvik-dx-16.0.1.jar
javac --release 8 -nowarn -cp "$W/android-all.jar" -d "$W/cls" src/com/hgsoft/higraosg/HgNotify.java
java -cp "$W/dx.jar" com.android.dx.command.Main --dex --min-sdk-version=21 --output=hgnotify.dex "$W/cls"
echo "hgnotify.dex"
