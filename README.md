# mijia-bp-health-bridge · 米家血压计 → Apple 健康

把 **米家智能电子血压计**（`ihealth.bpm.bpx1`）的每次测量送进 iPhone 的「健康」App。

现在的主力是 **iOS App「血压桥」**：手机直接监听血压计的蓝牙广播、解密、写入健康，**不经过 Mac、不连接设备、不改动血压计**。仓库里还保留早期的 Mac 中转方案作为备用。

> ⚠️ 非官方项目，与小米 / iHealth 无任何关联；仅用于读取使用者本人自有设备的数据。

---

## 现在是什么状态（2026-12）

| 部分 | 状态 |
|---|---|
| `ios/BPBridge`（SwiftUI App） | ✅ 真机可用：打开 App 即待命，按血压计就出读数并写进「健康」 |
| `ios/BPBridgeCore`（协议层） | ✅ 单测 12 条全绿（含 RFC 3610 向量）；与 App 共用 |
| `scripts/`（取密钥、Mac 扫描、协议向量） | ✅ 可用 |
| Mac 常驻 + 快捷指令中转 | ⚠️ 备用方案，保留但不推荐（iPhone 端已能独立完成） |
| 多人/家人共用 | ❌ 已移除，当前是单人版 |
| Android + 小米健康 | ❌ 暂不做：小米官方开放的数据类型里没有血压，无法写入小米运动健康 |

## App 怎么用（单人版）

1. **绑定一次**：在 Mac 上跑 `scripts/mijia_fetch_key.py`，用米家 App 扫一次登录二维码，脚本会自己找到血压计、取回 bindkey、生成绑定二维码；手机上的「血压桥」扫它（或在绑定页「手动输入 MAC 和密钥」）。
2. **日常**：打开 App → 自动进入 180 秒待命扫描（屏幕保持常亮）→ 按血压计物理按钮测量 → 测完弹出读数，自动写入「健康」（血压 + 心率）。

约束（系统限制，不是 App 能绕的）：

- 血压计**只在测完那 1~2 秒广播几帧，不补发**；
- App 必须在前台；息屏或切走就收不到，回前台会自动重新待命；
- 绑定需要设备 MAC + bindkey，二者只能从**你自己的**米家账号取。

## 工作原理

```
┌─────────────┐   BLE 加密广播（MiBeacon / FE95）   ┌──────────────────────┐
│ 米家血压计   │ ─────────────────────────────────▶ │ iPhone「血压桥」      │
│ 测完即广播   │      AES-CCM，密钥 = bindkey        │ 扫描 → 解密 → 去重    │
└─────────────┘                                     └──────────┬───────────┘
                                                               │ HealthKit
                                                               ▼
                                                   ┌──────────────────────┐
                                                   │ 「健康」血压 correlation │
                                                   │  + 心率（含测量时间）    │
                                                   └──────────────────────┘
```

- 血压计测量完成后，以 MiBeacon 广播突发发出加密帧；App 被动解码，全程不建立 GATT 连接；
- 解密要 16 字节 bindkey（每台设备唯一），绑定信息存在 iOS Keychain；
- 数据只写本机与「健康」，不上传任何服务器。

## 协议发现（逆向记录摘要）

| # | 发现 | 说明 |
|---|------|------|
| 1 | **测量数据是广播出来的** | 服务 UUID `FE95`（MiBeacon），产品 ID **8120**；平时只有无载荷心跳（每 20~30 秒） |
| 2 | **广播是加密的** | AES-CCM（4 字节 tag）：nonce = MAC 反序 + 产品号 + 计数器 + 随机数；AAD = `0x11`；密钥 = 16 字节 bindkey |
| 3 | **测量对象格式（TLV，长度 9）** | `时间 u32LE（2000-01-01 起秒）｜收缩压 u16LE｜舒张压 u8｜脉率 u8｜标志位 u8` |
| 4 | **bindkey 可从自己的账号获取** | 小米云接口 `/v2/device/blt_get_beaconkey`（data 中必须带 `"pdid": 1`） |
| 5 | **官方 App 通道完全不同** | 官方走需登录认证的私有 GATT 会话；本项目不需要它，零打扰 |
| 6 | **设备时间没有时区** | 设备把本地钟点当 UTC 存，整体差 8 小时；App 对偏差 >1 小时的值改用「收到广播的时刻」 |

逐字节解析与踩坑记录见 👉 **[docs/protocol-notes.md](docs/protocol-notes.md)**；iOS 侧结构与验证方法见 **[ios/README.md](ios/README.md)**。

## 自己构建 iOS App

```bash
cd ios && open BPBridge.xcodeproj      # 选自己的 Team，改 Bundle ID 后真机运行
cd ios/BPBridgeCore && swift test      # 协议层单测（不需要设备）
```

命令行验证编译：

```bash
cd ios && xcodebuild -scheme BPBridge -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
```

> 仓库里**不含**任何 Team ID、设备 MAC、bindkey 或登录态；打开工程后需要自己选一次签名 Team。

## 取 bindkey / 备用 Mac 方案

```bash
pip install mijiaAPI qrcode[pil]
python3 scripts/mijia_fetch_key.py          # 扫码登录 → 自动找血压计 → 生成绑定二维码
python3 scripts/bpx1_scan.py 90             # 可选：Mac 上直接扫一次验证解码
```

旧的中转方案（Mac 常驻 → iCloud Drive → 快捷指令 → 健康）仍在 `scripts/bpx1_daemon.py`、
`launchd/` 与 **[docs/iPhone快捷指令-导入血压.md](docs/iPhone快捷指令-导入血压.md)** 里，需要时可用。

## 目录结构

```
ios/
  BPBridge/            # SwiftUI App：首页 / 测量 / 结果 / 历史 / 设置 / 绑定
  BPBridgeCore/        # Swift Package：MiBeacon 解析 + AES-CCM + 配对校验 + 单测
scripts/
  mijia_fetch_key.py   # 一键：扫码登录 → 找设备 → 取 bindkey → 生成绑定二维码
  make_pairing_qr.py   # 只生成绑定二维码（MAC + bindkey）
  bpx1_scan.py         # Mac 上扫描 + 解密（验证用）
  bpx1_daemon.py       # Mac 常驻守护（备用方案）
  refill_inbox.py      # 把历史记录补写回 inbox
  mibeacon_fixture.py  # 生成 iOS 单测用的协议向量
launchd/               # 旧方案的 launchd 模板
docs/
  protocol-notes.md    # 协议逆向详细记录
  ios-app-plan.md      # iOS App 的方案与决策记录（多人部分已作废）
  iPhone快捷指令-导入血压.md
```

## 隐私与安全

- **绝不入库**：`bp_bindkey.hex`（设备密钥）、`auth.json`（米家登录态）、`out/`（二维码与日志）都在 `.gitignore` 里。
- 绑定信息（MAC + bindkey）只存在 **iOS Keychain**；测量记录存在 App 沙盒，且同步写入「健康」。
- App 不上传数据、不含统计 SDK、不请求小米账号登录。
- 二维码等于密钥：生成后不要截图外发，绑定完就删。
- 本仓库的示例 MAC（`8C:D0:B2:xx:xx:xx`）与示例密钥均为占位符，不是真实设备。

## 常见问题

- **没收到数据？** 广播只在测完 1~2 秒内发出、不补发；确认 App 在前台、屏幕没锁、血压计在 1 米内。
- **结果页说没写进健康？** iOS 设置 → 健康 → 数据访问与设备 → 「血压桥」→ 打开血压、心率写入。
- **时间差了 8 小时？** 历史遗留：早期版本直接用设备时钟；现在已按接收时刻校正，新记录不会再有。
- **其他型号？** 本方案针对 `ihealth.bpm.bpx1`；同系列大概率同构（产品 ID 不同，需自行验证并改 `PRODUCT_ID`）。

## 法律与免责

- 非官方项目，与小米科技、iHealth 无关联；相关商标归各自权利人所有，本项目仅作描述性使用。
- 仅用于读取**使用者本人自有设备**的广播数据；bindkey 须通过自己的账号获取。**请勿用于任何未授权设备。**
- 仓库不含任何小米 / iHealth 的专有代码、固件或反编译产物；协议信息为独立的互操作性研究结果。
- 数据仅供参考，不构成医疗建议；一切以设备与「健康」App 显示为准。

## 致谢

- [Do1e/mijia-api](https://github.com/Do1e/mijia-api) —— 小米云 API 登录与请求封装
- [PiotrMachowski/Xiaomi-cloud-tokens-extractor](https://github.com/PiotrMachowski/Xiaomi-cloud-tokens-extractor)（MIT）—— bindkey 云端接口的关键线索
- [Tinnci/anshin](https://github.com/Tinnci/anshin) —— BPX1 协议解析思路参考
- MiBeacon 格式的社区公开资料（ESPHome `xiaomi_ble` 等）
- [MiEcosystem/miio_open](https://github.com/MiEcosystem/miio_open) —— 官方 BLE 接入文档

## License

[MIT](LICENSE)
