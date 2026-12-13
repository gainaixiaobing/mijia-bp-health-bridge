#!/usr/bin/env python3
"""生成「血压桥」绑定二维码：把设备 MAC + bindkey 一次性交给 iPhone。

用法:
    python3 scripts/make_pairing_qr.py --mac 8C:D0:B2:xx:xx:xx \
        --bindkey-file bp_bindkey.hex --out out/pairing.png

    # 也可以直接从环境变量取密钥（避免落盘）
    BPX1_BINDKEY=<32位hex> python3 scripts/make_pairing_qr.py --mac ...

安全约定:
    * 默认不把 bindkey 打印到终端，只回显 MAC 与文件路径；
    * 二维码等价于密钥，生成后请勿截图外发，绑完即删；
    * 输出目录默认 out/，已在 .gitignore 里。

依赖: pip install "qrcode[pil]"
"""
from __future__ import annotations

import argparse
import json
import os
import sys

import qrcode

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PRODUCT_ID = 8120
PAYLOAD_VERSION = 1


def normalize_mac(text: str) -> str | None:
    raw = text.strip().replace("-", ":").replace(".", ":").upper()
    parts = raw.split(":")
    if len(parts) != 6 or any(len(p) != 2 for p in parts):
        return None
    try:
        bytes(int(p, 16) for p in parts)
    except ValueError:
        return None
    return ":".join(parts)


def normalize_bindkey(text: str) -> str | None:
    key = text.strip().lower().replace(" ", "")
    if len(key) != 32:
        return None
    try:
        bytes.fromhex(key)
    except ValueError:
        return None
    return key


def load_bindkey(path: str | None) -> str | None:
    if path:
        if not os.path.exists(path):
            print(f"错误: 找不到密钥文件 {path}", file=sys.stderr)
            return None
        with open(path, encoding="utf-8") as handle:
            return handle.read()
    env = os.environ.get("BPX1_BINDKEY")
    if env:
        return env
    print(
        "错误: 没有提供 bindkey。用 --bindkey-file 指定文件，或设置 BPX1_BINDKEY 环境变量。",
        file=sys.stderr,
    )
    return None


def main() -> int:
    parser = argparse.ArgumentParser(description="生成血压计绑定二维码")
    parser.add_argument("--mac", required=True, help="设备 MAC，如 8C:D0:B2:11:22:33")
    parser.add_argument("--bindkey-file", help="存放 32 位 hex bindkey 的文件")
    parser.add_argument("--out", default=os.path.join(ROOT, "out", "pairing.png"))
    parser.add_argument(
        "--json",
        action="store_true",
        help="同时把二维码内容写到同目录 .json（含密钥，调试用，默认不做）",
    )
    args = parser.parse_args()

    mac = normalize_mac(args.mac)
    if not mac:
        print("错误: MAC 格式不对，应为 6 组两位十六进制、冒号分隔。", file=sys.stderr)
        return 2

    bindkey = load_bindkey(args.bindkey_file)
    if bindkey is None:
        return 2
    bindkey = normalize_bindkey(bindkey)
    if not bindkey:
        print("错误: bindkey 应为 32 位十六进制（16 字节）。", file=sys.stderr)
        return 2

    payload = {
        "v": PAYLOAD_VERSION,
        "mac": mac,
        "bindkey": bindkey,
        "pid": PRODUCT_ID,
    }
    text = json.dumps(payload, separators=(",", ":"))

    qr = qrcode.QRCode(
        version=None,
        error_correction=qrcode.constants.ERROR_CORRECT_M,
        box_size=10,
        border=4,
    )
    qr.add_data(text)
    qr.make(fit=True)
    image = qr.make_image(fill_color="black", back_color="white")

    out_dir = os.path.dirname(os.path.abspath(args.out))
    os.makedirs(out_dir, exist_ok=True)
    image.save(args.out)
    try:
        os.chmod(args.out, 0o600)
    except OSError:
        pass

    print(f"已生成: {args.out}")
    print(f"设备 MAC: {mac}")
    print(f"内容版本: v{PAYLOAD_VERSION} / 产品 ID: {PRODUCT_ID}")
    print("提醒: 这张图等于密钥，别截图外发；在 App 里绑定完成后删掉它。")

    if args.json:
        json_path = os.path.splitext(args.out)[0] + ".json"
        with open(json_path, "w", encoding="utf-8") as handle:
            json.dump(payload, handle, ensure_ascii=False, indent=2)
        os.chmod(json_path, 0o600)
        print(f"调试用 JSON 已写入: {json_path}（含密钥，用完请删除）")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
