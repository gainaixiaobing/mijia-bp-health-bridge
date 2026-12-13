# iOS 侧说明（单人版）

> 2026-12-13 起改为**单人版**：删除人员体系，所有记录都属于这台手机的主人，测量完直接写 Apple 健康。家人相关代码（Person、PersonEditorView、改归属）已移除。

目标形态见 [`docs/ios-app-plan.md`](../docs/ios-app-plan.md)。这里有两部分：

- `BPBridgeCore/`：不依赖 UI 的协议层（解析、解密、配对校验），可以在 Mac 上 `swift test` 直接验证；
- `BPBridge.xcodeproj` + `BPBridge/`：SwiftUI 三屏 App（首页 / 测量中 / 结果）+ 历史 + 设置。

## 结构

```
BPBridge.xcodeproj          # 已提交，可直接用 Xcode 打开（没有用 XcodeGen）
project.yml                 # 同一份工程设置的可读版本，便于以后用 XcodeGen 重新生成
BPBridge/
  App/BPBridgeApp.swift     # 入口 + NavigationStack
  App/AppState.swift        # 记录/绑定/健康写入的唯一状态源
  Model/Models.swift        # Person、Reading
  Model/ReferenceRange.swift# 参考范围（只提示，不诊断）
  Storage/JSONFileStore.swift
  Storage/PairingStore.swift# Keychain：只存二维码里的 MAC + bindkey
  BLE/BLEScanner.swift      # 只监听 FE95，从不 connect
  Health/HealthKitWriter.swift
  Views/HomeView.swift      # 三列大数字 + 待命倒计时 + 立即测量
  Views/MeasuringView.swift # 90 秒倒计时、脉冲动画、屏幕常亮
  Views/ResultView.swift    # 读数、改归属、健康写入状态
  Views/HistoryView.swift   # 按人筛选 + CSV 导出
  Views/PersonEditorView.swift
  Views/PairingView.swift   # 扫码绑定（AVFoundation）
  Views/SettingsView.swift
  Info.plist                # 蓝牙/健康/相机用途说明
  BPBridge.entitlements     # HealthKit capability
```

## 怎么跑

```bash
cd ios/BPBridgeCore && swift test        # 协议层：12 个用例
open ios/BPBridge.xcodeproj              # 真机运行：选自己的 Team，改 Bundle ID
```

命令行验证能否编译（不需要签名）：

```bash
cd ios && xcodebuild -scheme BPBridge -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO build
```

## 已有行为

- 打开 App 自动进入 180 秒待命扫描，屏幕常亮，直接按血压计即可。
- 每条记录都会写 Apple 健康（血压 correlation + 心率）；失败时结果页会明说原因。
- 历史按人筛选，导出 CSV 带 `person` 列；删除人时可选择是否连带删除记录。
- 未绑定时主按钮是「绑定血压计」，绑定后变成「开始测量」。

## 两个容易踩的坑（已修，留作记录）

1. **CCM 的 tag 不是裸 CBC-MAC**：还要异或 `E(K, L-1 || nonce || 0^L)`（RFC 3610 §2.3 的 S₀）。
2. **AAD 与消息必须分别补零到 16 字节边界**，不能拼成一段再补。

靠 RFC 3610 Packet Vector #1 的公开中间值定位的，`AESCCMTests` 会一直留着。

## 还没验证的（都需要真机）

- HealthKit 在免费账号下能不能签名（M0 的另一半）；
- 真机能否收到完整的 `CBAdvertisementDataServiceDataKey`（和 Mac 上 bleak 抓的对照）；
- 90 秒窗口、屏幕常亮、扫码绑定在真机上的实际体验。

## 用真实设备验证解码

```bash
# 1. 生成绑定二维码（不打印密钥）
python3 scripts/make_pairing_qr.py --mac 8C:D0:B2:xx:xx:xx --bindkey-file bp_bindkey.hex

# 2. Mac 上抓一帧，确认能解出读数
export BPX1_MAC=8C:D0:B2:xx:xx:xx
python3 scripts/bpx1_scan.py 90
```

拿到真实帧后，把 `(mac, bindkey, serviceData)` 写进 `BPBridgeCore/Tests/BPBridgeCoreTests/Fixtures/`，
iOS 端就能复现同一条读数。
