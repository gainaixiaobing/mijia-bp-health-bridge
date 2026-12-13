#!/usr/bin/env python3
"""生成 MiBeacon / BPX1 的测试向量（fixtures），供 iOS 端解码器做单元测试。

为什么需要它：仓库里那条实测样例缺当时的 MAC 和 bindkey，没法直接当解密测试用。
这里用 Python 的 AES-CCM 独立造帧，Swift 端解出来必须逐字段对齐——两边实现互为裁判。

用法:
    .venv/bin/python scripts/mibeacon_fixture.py            # 写入测试目录
    .venv/bin/python scripts/mibeacon_fixture.py --print    # 只打印不落盘

输出:
    ios/BPBridgeCore/Tests/BPBridgeCoreTests/Fixtures/vectors.json
"""
from __future__ import annotations

import json
import os
import struct
import sys

from cryptography.hazmat.primitives.ciphers.aead import AESCCM

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(
    ROOT, "ios", "BPBridgeCore", "Tests", "BPBridgeCoreTests", "Fixtures", "vectors.json"
)

PRODUCT_ID = 8120
OBJECT_ID = 0x561B
DEVICE_EPOCH = 946_684_800  # 2000-01-01T00:00:00Z

MAC = bytes.fromhex("8CD0B2112233")
BINDKEY = bytes.fromhex("00112233445566778899aabbccddeeff")
AAD = b"\x11"


def tlv(object_id: int, value: bytes) -> bytes:
    return struct.pack("<H", object_id) + bytes([len(value)]) + value


def measurement_object(
    raw_time: int, systolic: int, diastolic: int, pulse: int, flags: int
) -> bytes:
    value = struct.pack("<I", raw_time) + struct.pack("<H", systolic)
    value += bytes([diastolic, pulse, flags])
    assert len(value) == 9
    return tlv(OBJECT_ID, value)


def build_frame(
    payload: bytes | None,
    *,
    counter: int = 7,
    mac: bytes = MAC,
    bindkey: bytes = BINDKEY,
    pid: int = PRODUCT_ID,
    include_mac: bool = False,
    capability: int | None = None,
    encrypted: bool = True,
    random3: bytes = b"\xa1\xb2\xc3",
) -> bytes:
    frame_control = 0x5000  # v5
    if include_mac:
        frame_control |= 0x10
    if capability is not None:
        frame_control |= 0x20
    if encrypted:
        frame_control |= 0x08
    if payload is not None:
        frame_control |= 0x40

    out = bytearray()
    out += struct.pack("<H", frame_control)
    out += struct.pack("<H", pid)
    out.append(counter)
    if include_mac:
        out += bytes(reversed(mac))
    if capability is not None:
        out.append(capability)
        if capability & 0x20:
            out.append(0x00)  # IO capability 额外 1 字节
    if payload is None:
        return bytes(out)

    if not encrypted:
        out += payload
        return bytes(out)

    nonce = bytes(reversed(mac)) + bytes([pid & 0xFF, pid >> 8, counter]) + random3
    sealed = AESCCM(bindkey, tag_length=4).encrypt(nonce, payload, AAD)
    ciphertext, tag = sealed[:-4], sealed[-4:]
    out += ciphertext
    out += random3
    out += tag
    return bytes(out)


# ---------- 独立解码器（与 Swift 实现分开写，用来交叉校验 fixture 本身） ----------


class DecodeError(Exception):
    def __init__(self, kind: str, pid: int | None = None):
        super().__init__(kind)
        self.kind = kind
        self.pid = pid


def decode(frame: bytes, *, mac: bytes = MAC, bindkey: bytes = BINDKEY) -> dict:
    if len(frame) < 5:
        raise DecodeError("truncated")
    frame_control, pid = struct.unpack("<HH", frame[:4])
    counter = frame[4]
    if pid != PRODUCT_ID:
        raise DecodeError("wrongProductID", pid)

    cursor = 5
    if frame_control & 0x10:
        cursor += 6
    if frame_control & 0x20:
        capability = frame[cursor]
        cursor += 1
        if capability & 0x20:
            cursor += 1
    if not frame_control & 0x40:
        raise DecodeError("noMeasurementObject")
    if not frame_control & 0x08:
        raise DecodeError("unexpectedPlaintext")
    if len(frame) < cursor + 8:
        raise DecodeError("truncated")

    ciphertext = frame[cursor:-7]
    random3 = frame[-7:-4]
    tag = frame[-4:]
    nonce = bytes(reversed(mac)) + frame[2:5] + random3
    try:
        payload = AESCCM(bindkey, tag_length=4).decrypt(nonce, ciphertext + tag, AAD)
    except Exception as exc:  # noqa: BLE001 - 统一归类
        raise DecodeError("decryptionFailed") from exc

    index = 0
    while index + 3 <= len(payload):
        object_id, length = struct.unpack("<H", payload[index:index + 2])[0], payload[index + 2]
        start = index + 3
        if start + length > len(payload):
            raise DecodeError("truncated")
        value = payload[start:start + length]
        if length == 9:
            raw_time = struct.unpack("<I", value[:4])[0]
            systolic = struct.unpack("<H", value[4:6])[0]
            diastolic, pulse, flags = value[6], value[7], value[8]
            if not (70 <= systolic <= 260 and 40 <= diastolic <= 160
                    and 30 <= pulse <= 220 and systolic > diastolic):
                raise DecodeError("outOfRange")
            return {
                "kind": "measurement",
                "unix": DEVICE_EPOCH + raw_time,
                "systolic": systolic,
                "diastolic": diastolic,
                "pulse": pulse,
                "flags": flags,
                "objectID": object_id,
                "irregular": bool(flags & 0x01),
            }
        index = start + length
    raise DecodeError("noMeasurementObject")


def case(
    name: str,
    note: str,
    frame: bytes,
    expect: dict,
    *,
    mac: bytes = MAC,
    bindkey: bytes = BINDKEY,
) -> dict:
    actual = None
    try:
        actual = decode(frame, mac=mac, bindkey=bindkey)
    except DecodeError as exc:
        actual = {"kind": "error", "error": exc.kind}
        if exc.pid is not None:
            actual["pid"] = exc.pid
    if actual != expect:
        raise SystemExit(f"fixture 自检失败: {name}\n  期望 {expect}\n  实际 {actual}")
    return {
        "name": name,
        "note": note,
        "mac": ":".join(f"{b:02X}" for b in mac),
        "bindkey": bindkey.hex(),
        "serviceData": frame.hex(),
        "expect": expect,
    }


def main() -> None:
    # 2026-10-10 16:34:28 UTC+8 —— 与 docs/protocol-notes.md 的实测量级一致
    base_unix = 1_791_621_268
    base_raw = base_unix - DEVICE_EPOCH
    normal = measurement_object(base_raw, 118, 80, 56, 0x00)

    cases = [
        case(
            "valid-basic",
            "最典型的一帧：v5、加密、不含 MAC、含测量对象",
            build_frame(normal),
            {
                "kind": "measurement",
                "unix": base_unix,
                "systolic": 118,
                "diastolic": 80,
                "pulse": 56,
                "flags": 0,
                "objectID": OBJECT_ID,
                "irregular": False,
            },
        ),
        case(
            "valid-mac-in-frame",
            "帧内带 MAC（反序存储），解码器要能跳过这 6 字节",
            build_frame(normal, include_mac=True),
            {
                "kind": "measurement",
                "unix": base_unix,
                "systolic": 118,
                "diastolic": 80,
                "pulse": 56,
                "flags": 0,
                "objectID": OBJECT_ID,
                "irregular": False,
            },
        ),
        case(
            "valid-capability",
            "带 capability 字段，且置了 0x20（后面还有 1 字节 IO 能力）",
            build_frame(normal, capability=0x20),
            {
                "kind": "measurement",
                "unix": base_unix,
                "systolic": 118,
                "diastolic": 80,
                "pulse": 56,
                "flags": 0,
                "objectID": OBJECT_ID,
                "irregular": False,
            },
        ),
        case(
            "valid-irregular-flag",
            "flags bit0 置位：结果页要提示心律不齐",
            build_frame(measurement_object(base_raw, 132, 88, 71, 0x01)),
            {
                "kind": "measurement",
                "unix": base_unix,
                "systolic": 132,
                "diastolic": 88,
                "pulse": 71,
                "flags": 1,
                "objectID": OBJECT_ID,
                "irregular": True,
            },
        ),
        case(
            "valid-unknown-object-first",
            "测量对象前面还有一个不认识的对象，TLV 循环要能跳过",
            build_frame(tlv(0x1234, b"\x01\x02") + normal),
            {
                "kind": "measurement",
                "unix": base_unix,
                "systolic": 118,
                "diastolic": 80,
                "pulse": 56,
                "flags": 0,
                "objectID": OBJECT_ID,
                "irregular": False,
            },
        ),
        case(
            "timestamp-epoch-zero",
            "时间字段为 0：应换算成 2000-01-01T00:00:00Z，而不是 1970",
            build_frame(measurement_object(0, 120, 79, 60, 0x00)),
            {
                "kind": "measurement",
                "unix": DEVICE_EPOCH,
                "systolic": 120,
                "diastolic": 79,
                "pulse": 60,
                "flags": 0,
                "objectID": OBJECT_ID,
                "irregular": False,
            },
        ),
        case(
            "heartbeat",
            "心跳帧：没有对象载荷，应当安静地忽略",
            build_frame(None),
            {"kind": "error", "error": "noMeasurementObject"},
        ),
        case(
            "wrong-product-id",
            "别的米家设备（pid=9999）混进来，必须直接拒掉",
            build_frame(normal, pid=9999),
            {"kind": "error", "error": "wrongProductID", "pid": 9999},
        ),
        case(
            "plaintext-payload",
            "未加密却有载荷：本设备不会这样发，按协议异常处理",
            build_frame(normal, encrypted=False),
            {"kind": "error", "error": "unexpectedPlaintext"},
        ),
        case(
            "tampered-tag",
            "tag 被改了一个字节，AES-CCM 校验必须失败（不能猜值）",
            build_frame(normal)[:-1] + bytes([build_frame(normal)[-1] ^ 0xFF]),
            {"kind": "error", "error": "decryptionFailed"},
        ),
        case(
            "wrong-bindkey",
            "用别人的 bindkey 解，必须失败",
            build_frame(normal),
            {"kind": "error", "error": "decryptionFailed"},
            bindkey=bytes.fromhex("ffeeddccbbaa99887766554433221100"),
        ),
        case(
            "truncated",
            "只收到半截帧（密文还没传完），不能崩、要报 truncated",
            build_frame(normal)[:10],
            {"kind": "error", "error": "truncated"},
        ),
        case(
            "too-short",
            "只有 4 个字节的碎片，连 productId 都读不全",
            b"\x48\x58\xb8\x1f",
            {"kind": "error", "error": "truncated"},
        ),
        case(
            "systolic-out-of-range",
            "收缩压 300，超出 70–260，结果页应提示重测而不是入账",
            build_frame(measurement_object(base_raw, 300, 80, 56, 0x00)),
            {"kind": "error", "error": "outOfRange"},
        ),
    ]

    document = {
        "_comment": "由 scripts/mibeacon_fixture.py 生成，请勿手改。Swift 与 Python 两套实现互为裁判。",
        "deviceEpoch": DEVICE_EPOCH,
        "cases": cases,
    }
    text = json.dumps(document, ensure_ascii=False, indent=2) + "\n"

    if "--print" in sys.argv:
        print(text)
        return

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8") as handle:
        handle.write(text)
    print(f"已写入 {os.path.relpath(OUT, ROOT)}（{len(cases)} 个向量，自检全部通过）")


if __name__ == "__main__":
    main()
