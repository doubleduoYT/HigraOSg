#!/usr/bin/env python3
"""HigraOSg 효과음(창 열기·닫기·알림 등)을 코드로 만든다.

    python3 tools/make_audio.py           # numpy, ffmpeg 필요 → assets/audio/sfx_*.ogg
    python3 tools/make_audio.py --songs   # 예비 합성곡 3개도 (assets/audio/trackN.ogg, 음악 앱 목록에는 안 넣음)

음악 앱의 곡은 엔트리판 음악 4곡(assets/music/, 목록은 assets/audio/tracks.json)이다 (DoubDu 요청, 2026-12-29).
"""
import json
import subprocess
import sys
import tempfile
import wave
from pathlib import Path

import numpy as np

SR = 32000
OUT = Path(__file__).resolve().parents[1] / "assets" / "audio"


def midi(n):
    return 440.0 * 2 ** ((n - 69) / 12)


def env(n, attack, release):
    e = np.ones(n)
    a = min(n, int(attack * SR))
    r = min(n - a, int(release * SR))
    if a:
        e[:a] = np.linspace(0, 1, a)
    if r:
        e[n - r:] *= np.linspace(1, 0, r)
    return e


def tone(freq, dur, kind="sine", attack=0.01, release=0.08, vol=1.0):
    n = int(dur * SR)
    t = np.arange(n) / SR
    ph = 2 * np.pi * freq * t
    if kind == "sine":
        w = np.sin(ph)
    elif kind == "tri":
        w = 2 / np.pi * np.arcsin(np.sin(ph))
    elif kind == "soft_square":
        w = np.tanh(3 * np.sin(ph)) * 0.6
    elif kind == "pluck":
        w = (np.sin(ph) + 0.5 * np.sin(2 * ph) + 0.25 * np.sin(3 * ph)) * np.exp(-t * 5)
    else:
        raise ValueError(kind)
    return w * env(n, attack, release) * vol


def kick(dur=0.25, vol=1.0):
    n = int(dur * SR)
    t = np.arange(n) / SR
    f = 110 * np.exp(-t * 18) + 42
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 11) * vol


def hat(dur=0.05, vol=0.25, rng=None):
    n = int(dur * SR)
    noise = rng.standard_normal(n)
    noise = np.diff(noise, prepend=0)  # 높은 소리 쪽으로
    return noise * np.exp(-np.arange(n) / SR * 70) * vol


def add(buf, at, sig):
    i = int(at * SR)
    j = min(len(buf), i + len(sig))
    if i < len(buf):
        buf[i:j] += sig[:j - i]


CHORDS = {"": [0, 4, 7], "m": [0, 3, 7], "maj7": [0, 4, 7, 11], "m7": [0, 3, 7, 10], "sus": [0, 5, 7], "add9": [0, 4, 7, 14]}


def song(seed, bpm, key, progression, bars_per_chord, loops, lead_kind, pad_kind, swing=0.0):
    rng = np.random.default_rng(seed)
    beat = 60 / bpm
    bar = beat * 4
    total = bar * bars_per_chord * len(progression) * loops
    buf = np.zeros(int((total + 2) * SR))
    t = 0.0
    scale = [0, 2, 4, 7, 9, 12, 14, 16]
    for loop in range(loops):
        for ci, (deg, q) in enumerate(progression):
            root = key + deg
            notes = [root + i for i in CHORDS[q]]
            for b in range(bars_per_chord):
                start = t
                # 패드: 마디 전체
                for n in notes:
                    add(buf, start, tone(midi(n + 12), bar, pad_kind, attack=0.25, release=0.4, vol=0.07))
                # 베이스: 1·3박 (+ 가끔 8분 당김)
                for k in (0, 2):
                    add(buf, start + k * beat, tone(midi(root - 12), beat * 0.9, "tri", release=0.15, vol=0.28))
                if rng.random() < 0.4:
                    add(buf, start + 3.5 * beat, tone(midi(root - 12 + 7), beat * 0.45, "tri", vol=0.2))
                # 북: 1·3박 킥, 8분 하이햇 (첫 바퀴 첫 두 마디는 조용히)
                if loop > 0 or ci > 0:
                    for k in range(4):
                        if k % 2 == 0:
                            add(buf, start + k * beat, kick(vol=0.55))
                        for h in (0, 0.5):
                            off = h * beat + (swing * beat if h else 0)
                            add(buf, start + k * beat + off, hat(rng=rng, vol=0.12 if h else 0.18))
                # 아르페지오: 8분
                if loop > 0 or b > 0:
                    for k in range(8):
                        n = notes[k % len(notes)] + 24
                        off = k * beat / 2 + (swing * beat if k % 2 else 0)
                        add(buf, start + off, tone(midi(n), beat * 0.45, "pluck", vol=0.10))
                # 선율: 두 바퀴째부터, 음계 안에서 조금씩 움직임
                if loop > 0:
                    pos = int(rng.integers(0, 4))
                    k = 0.0
                    while k < 4:
                        length = float(rng.choice([0.5, 0.5, 1, 1, 1.5, 2]))
                        length = min(length, 4 - k)
                        if rng.random() > 0.2:
                            pos = int(np.clip(pos + rng.integers(-2, 3), 0, len(scale) - 1))
                            n = key + 24 + scale[pos]
                            add(buf, start + k * beat, tone(midi(n), length * beat * 0.95, lead_kind, attack=0.02,
                                                             release=0.12, vol=0.13))
                        k += length
                t += bar
    # 끝: 부드럽게 줄이기
    buf = buf[: int((total + 1.5) * SR)]
    fade = int(1.5 * SR)
    buf[-fade:] *= np.linspace(1, 0, fade)
    # 간단한 메아리
    d = int(beat * 0.75 * SR)
    echo = np.zeros_like(buf)
    echo[d:] = buf[:-d] * 0.22
    buf = buf + echo
    return buf / (np.max(np.abs(buf)) + 1e-9) * 0.85


def sfx():
    out = {}
    out["open"] = np.concatenate([tone(midi(76), 0.05, "sine", 0.003, 0.03, 0.5), tone(midi(83), 0.09, "sine", 0.003, 0.07, 0.5)])
    out["close"] = np.concatenate([tone(midi(83), 0.05, "sine", 0.003, 0.03, 0.45), tone(midi(74), 0.09, "sine", 0.003, 0.07, 0.45)])
    out["minimize"] = tone(midi(79), 0.07, "sine", 0.003, 0.05, 0.4) + 0
    out["tap"] = tone(midi(88), 0.03, "sine", 0.002, 0.025, 0.35)
    out["notify"] = np.concatenate([tone(midi(81), 0.1, "pluck", 0.003, 0.05, 0.6), tone(midi(88), 0.22, "pluck", 0.003, 0.15, 0.6)])
    out["error"] = np.concatenate([tone(midi(62), 0.08, "soft_square", 0.003, 0.03, 0.35), tone(midi(58), 0.14, "soft_square", 0.003, 0.08, 0.35)])
    out["ring"] = np.concatenate([np.concatenate([tone(midi(84), 0.08, "sine", 0.003, 0.02, 0.4), tone(midi(88), 0.08, "sine", 0.003, 0.02, 0.4)])] * 4 + [np.zeros(int(0.9 * SR))])
    return out


TRACKS = [
    # 이름, 씨앗, BPM, 으뜸음, 진행, 화음당 마디, 바퀴, 선율 소리, 패드 소리, 스윙
    ("Quarter Circle", 2024, 96, 60, [(0, "maj7"), (9, "m7"), (5, "maj7"), (7, "sus")], 2, 3, "sine", "tri", 0.0),
    ("Rainbow Boot", 625, 112, 62, [(0, "add9"), (7, ""), (9, "m"), (5, "")], 1, 6, "soft_square", "sine", 0.08),
    ("Night Dock", 1225, 84, 57, [(0, "m7"), (5, "m7"), (10, ""), (3, "maj7")], 2, 3, "sine", "sine", 0.12),
]


def write_ogg(path, data):
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
        with wave.open(tmp.name, "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes((np.clip(data, -1, 1) * 32767).astype("<i2").tobytes())
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", tmp.name, "-c:a", "libvorbis", "-q:a", "3", str(path)],
                       check=True)
        Path(tmp.name).unlink()


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for name, data in sfx().items():
        write_ogg(OUT / f"sfx_{name}.ogg", data)
    if "--songs" not in sys.argv:
        return 0
    for i, (name, seed, bpm, key, prog, bpc, loops, lead, pad, swing) in enumerate(TRACKS, 1):
        data = song(seed, bpm, key, prog, bpc, loops, lead, pad, swing)
        f = OUT / f"track{i}.ogg"
        write_ogg(f, data)
        print(f.name, name, f"{len(data) / SR:.1f}s")
    return 0


if __name__ == "__main__":
    sys.exit(main())
