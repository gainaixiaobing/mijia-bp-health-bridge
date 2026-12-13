#!/usr/bin/env python3
"""从自己的米家账号取「血压计」的 MAC + bindkey，并直接生成绑定二维码。

用法:
    python3 scripts/mijia_fetch_key.py            # 首次会弹二维码，用米家 App 扫
    python3 scripts/mijia_fetch_key.py --list     # 只列设备，不取密钥

产出:
    bp_bindkey.hex   （32 位 hex，仓库根目录，已 gitignore）
    out/pairing.png  （iPhone「血压桥」扫码绑定用）

安全: 默认只回显 MAC 的后 5 位，不把完整密钥打到终端。
"""
from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
AUTH = os.path.join(ROOT, "auth.json")
LOG = os.path.join(ROOT, "out", "mijia_fetch.log")

BP_KEYWORDS = ("血压", "blood", "bp", "hemodynam", "sphygmo")


def log(msg: str) -> None:
    line = f"[{time.strftime('%H:%M:%S')}] {msg}"
    print(line, flush=True)
    os.makedirs(os.path.dirname(LOG), exist_ok=True)
    with open(LOG, "a", encoding="utf-8") as f:
        f.write(line + "\n")


def show_qr_png(url: str) -> str:
    import qrcode

    path = os.path.join(ROOT, "out", "mijia_login.png")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img = qrcode.make(url)
    img.save(path)
    subprocess.run(["open", path], check=False)
    return path


def ensure_login(api) -> None:
    if api.available:
        log("已有有效登录态，跳过扫码")
        return
    data = api._get_qr_login_data()
    if data.get("refreshed"):
        log("token 刷新成功")
        return
    png = show_qr_png(data["loginUrl"])
    log(f"请用「米家」App 扫这个二维码：{png}")
    api._complete_qr_login(data)
    log("登录成功")


def pick_device(devices: list) -> dict | None:
    hits = []
    for d in devices:
        blob = " ".join(str(v) for v in d.values()).lower()
        if any(k in blob for k in BP_KEYWORDS):
            hits.append(d)
    return hits[0] if len(hits) >= 1 else None


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--auth", default=AUTH)
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--did", default=None, help="直接指定设备 DID（blt.3.xxx）")
    args = ap.parse_args()

    from mijiaAPI import mijiaAPI

    api = mijiaAPI(args.auth)
    ensure_login(api)

    devices = api.get_devices_list()
    log(f"设备总数 {len(devices)}")
    for d in devices:
        log("  - " + json.dumps({k: d.get(k) for k in ("name", "model", "did", "mac")}, ensure_ascii=False))

    if args.list:
        return

    target = None
    if args.did:
        target = next((d for d in devices if d.get("did") == args.did), {"did": args.did, "name": "指定设备", "mac": ""})
    else:
        target = pick_device(devices)
    if not target:
        log("没找到血压计，请在米家 App 里确认设备已绑定，或用 --did 指定")
        sys.exit(2)

    did = target.get("did")
    mac = (target.get("mac") or "").upper()
    log(f"目标设备: {target.get('name')} / {target.get('model')} / {did} / MAC …{mac[-5:]}")

    r = api._request("/v2/device/blt_get_beaconkey", {"did": did, "pdid": 1})
    key = r.get("beaconkey") if isinstance(r, dict) else None
    if not key:
        log(f"服务器没返回 beaconkey: {json.dumps(r, ensure_ascii=False)[:200]}")
        sys.exit(3)

    with open(os.path.join(ROOT, "bp_bindkey.hex"), "w", encoding="utf-8") as f:
        f.write(key.strip().lower() + "\n")
    log("bindkey 已写入 bp_bindkey.hex（已 gitignore）")

    if mac:
        subprocess.run(
            [sys.executable, os.path.join(ROOT, "scripts", "make_pairing_qr.py"),
             "--mac", mac, "--bindkey-file", os.path.join(ROOT, "bp_bindkey.hex"),
             "--out", os.path.join(ROOT, "out", "pairing.png")],
            check=False,
        )
        subprocess.run(["open", os.path.join(ROOT, "out", "pairing.png")], check=False)
        log("绑定二维码已生成并打开: out/pairing.png")
    else:
        log("设备没带 MAC 字段，需要手动从米家 App 抄 MAC 再生成二维码")


if __name__ == "__main__":
    main()
