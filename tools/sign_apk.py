#!/usr/bin/env python3
"""APK에 v1(JAR)·v2 서명을 붙이고 zip을 맞춘다(zipalign과 같은 4바이트, .so는 4096바이트).

Android SDK의 apksigner·zipalign을 쓸 수 없는 곳(이 작업 환경)을 위한 도구. SDK가 있으면 그쪽을 쓰는 편이 낫다:
    zipalign -p 4 in.apk aligned.apk && apksigner sign --ks key.keystore aligned.apk

    python3 tools/sign_apk.py IN.apk OUT.apk KEYSTORE(.p12/.keystore, PKCS12) PASSWORD [ALIAS]

규격: https://source.android.com/docs/security/features/apksigning/v2
"""
import base64
import hashlib
import struct
import sys
import zipfile
import zlib

from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding
from cryptography.hazmat.primitives.serialization import pkcs7, pkcs12

CHUNK = 1024 * 1024
V2_ID = 0x7109871A
RSA_PKCS1_SHA256 = 0x0103


def load_key(path, password):
    key, cert, _ = pkcs12.load_key_and_certificates(open(path, "rb").read(), password.encode())
    return key, cert


# ---------------- v1 (JAR) ----------------

def b64sha256(data):
    return base64.b64encode(hashlib.sha256(data).digest()).decode()


def manifest_section(name, digest):
    return f"Name: {name}\r\nSHA-256-Digest: {digest}\r\n\r\n"


def v1_files(entries, key, cert):
    main = "Manifest-Version: 1.0\r\nCreated-By: HigraOSg sign_apk.py\r\n\r\n"
    sections = [manifest_section(n, b64sha256(d)) for n, d in entries]
    manifest = (main + "".join(sections)).encode()
    sf = ("Signature-Version: 1.0\r\nCreated-By: HigraOSg sign_apk.py\r\n"
          f"SHA-256-Digest-Manifest: {b64sha256(manifest)}\r\n"
          f"SHA-256-Digest-Manifest-Main-Attributes: {b64sha256(main.encode())}\r\n"
          "X-Android-APK-Signed: 2\r\n\r\n")
    sf += "".join(f"Name: {n}\r\nSHA-256-Digest: {b64sha256(s.encode())}\r\n\r\n"
                  for (n, _), s in zip(entries, sections))
    sf = sf.encode()
    rsa = (pkcs7.PKCS7SignatureBuilder().set_data(sf).add_signer(cert, key, hashes.SHA256())
           .sign(serialization.Encoding.DER, [pkcs7.PKCS7Options.DetachedSignature, pkcs7.PKCS7Options.NoCapabilities]))
    return [("META-INF/MANIFEST.MF", manifest), ("META-INF/CERT.SF", sf), ("META-INF/CERT.RSA", rsa)]


# ---------------- zip 쓰기 (맞춤 포함) ----------------

def dos_time(info):
    y, mo, d, h, mi, s = info.date_time
    return ((h << 11) | (mi << 5) | (s // 2)), (((y - 1980) << 9) | (mo << 5) | d)


def write_zip(items):
    """items: (ZipInfo-like dict) → bytes of entries + central directory, 각 저장(stored) 항목 맞춤."""
    out = bytearray()
    central = bytearray()
    for it in items:
        name = it["name"].encode()
        method, raw, crc, usize = it["method"], it["raw"], it["crc"], it["usize"]
        t, d = it["time"]
        offset = len(out)
        extra = b""
        if method == 0:
            align = 4096 if it["name"].endswith(".so") else 4
            data_at = offset + 30 + len(name)
            pad = (-data_at) % align
            if pad:
                pad = pad if pad >= 4 or pad == 0 else pad + align  # extra 필드는 머리 4바이트 이상
                extra = struct.pack("<HH", 0xD935, pad - 4) + b"\0" * (pad - 4)
        out += struct.pack("<IHHHHHIIIHH", 0x04034B50, 20, 0x0800, method, t, d, crc, len(raw), usize,
                           len(name), len(extra)) + name + extra + raw
        central += struct.pack("<IHHHHHHIIIHHHHHII", 0x02014B50, 20, 20, 0x0800, method, t, d, crc, len(raw),
                               usize, len(name), 0, 0, 0, 0, 0, offset) + name
    return bytes(out), bytes(central)


def eocd(count, cd_size, cd_offset):
    return struct.pack("<IHHHHIIH", 0x06054B50, 0, 0, count, count, cd_size, cd_offset, 0)


# ---------------- v2 ----------------

def lp(b):
    return struct.pack("<I", len(b)) + b


def chunk_digest(sections):
    digests = []
    for sec in sections:
        for i in range(0, len(sec), CHUNK):
            c = sec[i:i + CHUNK]
            digests.append(hashlib.sha256(b"\xa5" + struct.pack("<I", len(c)) + c).digest())
    return hashlib.sha256(b"\x5a" + struct.pack("<I", len(digests)) + b"".join(digests)).digest()


def v2_block(entries_bytes, cd, eocd_bytes, key, cert):
    # 디지스트 계산 때 EOCD의 중앙 디렉터리 위치 = 서명 블록 시작 (= 항목 끝)
    e = bytearray(eocd_bytes)
    struct.pack_into("<I", e, 16, len(entries_bytes))
    digest = chunk_digest([entries_bytes, cd, bytes(e)])
    digests = lp(lp(struct.pack("<I", RSA_PKCS1_SHA256) + lp(digest)))
    certs = lp(lp(cert.public_bytes(serialization.Encoding.DER)))
    signed = digests + certs + lp(b"")
    sig = key.sign(signed, padding.PKCS1v15(), hashes.SHA256())
    signatures = lp(lp(struct.pack("<I", RSA_PKCS1_SHA256) + lp(sig)))
    pub = key.public_key().public_bytes(serialization.Encoding.DER, serialization.PublicFormat.SubjectPublicKeyInfo)
    signer = lp(signed) + signatures + lp(pub)
    value = lp(lp(signer))
    pair = struct.pack("<Q", 4 + len(value)) + struct.pack("<I", V2_ID) + value
    size = len(pair) + 8 + 16
    return struct.pack("<Q", size) + pair + struct.pack("<Q", size) + b"APK Sig Block 42"


def main():
    src, dst, ks, pw = sys.argv[1:5]
    key, cert = load_key(ks, pw)
    z = zipfile.ZipFile(src)
    raw_file = open(src, "rb").read()
    items, plain = [], []
    for info in z.infolist():
        if info.filename.upper().startswith("META-INF/") and info.filename.upper().split("/")[-1].split(".")[-1] in (
                "SF", "RSA", "DSA", "EC", "MF"):
            continue  # 예전 서명은 버린다
        h = raw_file[info.header_offset:info.header_offset + 30]
        n, x = struct.unpack("<HH", h[26:30])
        start = info.header_offset + 30 + n + x
        data = z.read(info.filename)
        plain.append((info.filename, data))
        items.append({"name": info.filename, "method": info.compress_type, "raw": raw_file[start:start + info.compress_size],
                      "crc": info.CRC, "usize": info.file_size, "time": dos_time(info)})
    meta = []
    for name, data in v1_files(plain, key, cert):
        co = zlib.compressobj(9, zlib.DEFLATED, -15)
        raw = co.compress(data) + co.flush()
        meta.append({"name": name, "method": 8, "raw": raw, "crc": zlib.crc32(data), "usize": len(data),
                     "time": (0, (1980 - 1980) << 9 | 1 << 5 | 1)})
    items = meta + items  # 서명 파일을 앞에 (JarInputStream도 읽게)
    entries, cd = write_zip(items)
    end = eocd(len(items), len(cd), len(entries))
    block = v2_block(entries, cd, end, key, cert)
    final_eocd = eocd(len(items), len(cd), len(entries) + len(block))
    with open(dst, "wb") as f:
        f.write(entries + block + cd + final_eocd)
    print(f"signed {dst}: {len(items)} entries, v1 + v2")


if __name__ == "__main__":
    main()
