#!/usr/bin/env python3
"""HGAIMeow 모델(HGAIM v11 pi-ml, int8 npz)을 HigraOSg가 Godot 안에서 돌릴 수 있는 꼴로 바꾼다.

    python3 tools/export_hgaim.py HGAIMEOW_REPO hgai11_int8.npz [hgai11_spm.model]

HGAIMEOW_REPO는 doubleduoYT/HGAIMeow 저장소(hgai11 패키지가 있는 개발 브랜치)를 받은 폴더다.
만드는 것 (assets/hgaim/):
  weights.bin   선형층·임베딩의 int8(+128 해서 0–255) 값을 4×4 블록 순서로, 그 뒤에 float32 행 배율·정규화 값
  model.json    설정, 텐서마다 (오프셋, 모양), 시스템 프롬프트, 특수 토큰
  vocab.json    SentencePiece 조각 [조각, 점수, 종류]
  prefix_<lang>.bin  언어별 시스템 머리말([S] 시스템 [E])의 KV 캐시(float32) — 기기에서 다시 계산하지 않게
  check.json    시험용: 몇 문장의 토큰과 탐욕(temperature 0) 생성 결과 (Godot 쪽과 맞춰 본다)

4×4 블록: 행렬 W(출력 O × 입력 I)를 출력 4행 × 입력 4열씩 자르고, 한 블록의 16바이트는 열 j마다
(W[r0][j], W[r1][j], W[r2][j], W[r3][j]) — Godot Projection(열 4개)과 같은 순서. 블록은 출력 묶음, 입력 묶음 순.
"""
import json
import sys
from pathlib import Path

import numpy as np

LANGS = ["ko", "en", "ja", "zh-Hans"]
CHECK_TEXTS = ["안녕! 오늘 뭐 하고 놀까?", "Hello, what's 12*3+4?", "고양이는 왜 귀여워?", "ＡＢＣ　テスト  두  칸 "]


def blocks(q: np.ndarray) -> bytes:
    O, I = q.shape
    assert O % 4 == 0 and I % 4 == 0, q.shape
    b = (q.astype(np.int16) + 128).astype(np.uint8)          # [O, I]
    b = b.reshape(O // 4, 4, I // 4, 4)                        # [ob, r, ib, c]
    b = b.transpose(0, 2, 3, 1)                                # [ob, ib, c, r]
    return np.ascontiguousarray(b).tobytes()


def main():
    repo, npz = Path(sys.argv[1]), Path(sys.argv[2])
    sys.path.insert(0, str(repo))
    from hgai11.npmodel import NumpyLM, NpKVCache
    from hgai11.tokenizer import Tokenizer
    from hgai11.langs import system_prompt

    out = Path(__file__).resolve().parents[1] / "assets" / "hgaim"
    out.mkdir(parents=True, exist_ok=True)
    z = np.load(npz, allow_pickle=False)
    cfg = json.loads(bytes(z["config.json"]).decode())
    meta = json.loads(bytes(z["meta.json"]).decode())
    tensors = {}
    buf = bytearray()

    def put(name, data: bytes, shape, kind):
        tensors[name] = {"offset": len(buf), "shape": list(shape), "kind": kind}
        buf.extend(data)

    names = ["embed.weight"] + [f"blocks.{i}.{n}.weight" for i in range(cfg["n_layer"])
                                for n in ("attn.qkv", "attn.proj", "ff.gate", "ff.up", "ff.down")]
    for n in names:
        q = z[n + ".q"]
        put(n, blocks(q), q.shape, "q4x4")
    for n in names:
        s = z[n + ".s"].astype("<f4")
        put(n + ".s", s.tobytes(), s.shape, "f32")
    for i in range(cfg["n_layer"]):
        for k in ("n1", "n2"):
            w = z[f"blocks.{i}.{k}.weight"].astype("<f4")
            put(f"blocks.{i}.{k}.weight", w.tobytes(), w.shape, "f32")
    w = z["norm.weight"].astype("<f4")
    put("norm.weight", w.tobytes(), w.shape, "f32")
    (out / "weights.bin").write_bytes(bytes(buf))

    proto = bytes(z["tokenizer"])
    from sentencepiece import sentencepiece_model_pb2 as pb
    mp = pb.ModelProto()
    mp.ParseFromString(proto)
    (out / "vocab.json").write_text(json.dumps([[p.piece, round(p.score, 6), p.type] for p in mp.pieces],
                                               ensure_ascii=False, separators=(",", ":")), encoding="utf-8")

    tok = Tokenizer(model_proto=proto)
    special = {k: tok.token(k) for k in ("<|system|>", "<|context|>", "<|user|>", "<|assistant|>", "<|end|>")}
    lm = NumpyLM(str(npz), weights="fp32", kernel="numpy")
    systems = {}
    for lang in LANGS:
        text = system_prompt(lang, meta.get("profile"))
        ids = [special["<|system|>"]] + tok.encode(text) + [special["<|end|>"]]
        cache = NpKVCache(cfg["n_layer"])
        lm.forward(ids, cache)
        # [layer][k|v] → [T, n_embd] (머리 순서대로 이어 붙임)
        T = len(ids)
        arr = []
        for i in range(cfg["n_layer"]):
            for kv in (cache.k[i], cache.v[i]):
                arr.append(kv.transpose(1, 0, 2).reshape(T, cfg["n_embd"]))
        np.stack(arr).astype("<f4").tofile(out / f"prefix_{lang}.bin")
        systems[lang] = {"text": text, "tokens": len(ids)}

    model = {"format": "higraosg-hgaim-1", "config": cfg, "meta": meta, "tensors": tensors,
             "special": special, "systems": systems,
             "source": {"npz": npz.name, "sha256_note": "HGAIMeow 릴리스 v11-pi-ml-100k-rel11b-experimental-52250445708-rt2"}}
    (out / "model.json").write_text(json.dumps(model, ensure_ascii=False, indent=1), encoding="utf-8")

    # 맞춰 보기용: 토큰과 탐욕 생성
    checks = {"encode": {t: tok.encode(t) for t in CHECK_TEXTS}, "greedy": []}
    for lang, q in (("ko", "안녕! 너는 누구야?"), ("en", "Hi! Who are you?")):
        ids = ([special["<|system|>"]] + tok.encode(system_prompt(lang, meta.get("profile"))) + [special["<|end|>"]]
               + [special["<|user|>"]] + tok.encode(q) + [special["<|end|>"], special["<|assistant|>"]])
        g = lm.generate(ids, {special["<|end|>"]}, max_new_tokens=12, temperature=0, repetition_penalty=1.0,
                        use_prefix_cache=False)
        checks["greedy"].append({"lang": lang, "question": q, "tokens": [int(t) for t in g], "text": tok.decode(g)})
    (out / "check.json").write_text(json.dumps(checks, ensure_ascii=False, indent=1), encoding="utf-8")
    print("wrote", out, f"{len(buf) / 2**20:.1f} MB weights")


if __name__ == "__main__":
    main()
