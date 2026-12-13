# AGENTS.md — Mac 开发交接

本仓库现有部分是 **Python + macOS 守护进程**（蓝牙广播监听 → iCloud Drive → 快捷指令 → Apple 健康）。

下一步要在 **Mac + Xcode** 上新增一个原生 iPhone App，个人自用，暂不上架 App Store。

## 开始前必须阅读

1. [`docs/ios-app-plan.md`](docs/ios-app-plan.md) — 产品决策、页面、技术方案、里程碑
2. [`docs/protocol-notes.md`](docs/protocol-notes.md) — MiBeacon / BPX1 协议事实
3. [`README.md`](README.md) — 现有 Mac 方案，不要破坏

## 硬约束

- **只做个人自用版**：不接小米账号登录、不做云同步、不接后端、不做用户系统。
- **不建立 GATT 连接**：只监听 `FE95` 广播；不要尝试连接设备或走官方私有会话协议。
- **bindkey 只来自二维码**：由 Mac 脚本 `scripts/make_pairing_qr.py` 生成；App 存 Keychain，不打印、不上传、不写日志。
- **不做后台常驻承诺**：第一版只支持前台测量；后台扫描只能作为后续实验项。
- **不做医疗诊断**：不写血压分级、风险判断、用药建议；心律不齐只做设备标志位提示。
- **不要破坏现有 Python 守护进程**：新增 iOS 代码放在 `ios/`，协议文档作为共享事实源。
- **先验证再写 UI**：M0 必须先跑通“真机扫到 FE95 + 解出一帧 + 写一条假数据进健康”。

## 建议的第一步

1. 在 Mac 上创建 `ios/` 工程（SwiftUI，iOS 17+）。
2. 用 `scripts/bpx1_scan.py` 抓一帧，记录 MAC，生成可复现 fixture。
3. 实现 `AdvertisementParser` + `MiBeaconDecoder`，用 fixture 做单元测试。
4. 写一条测试血压 + 心率进 HealthKit，确认健康 App 可见。
5. 再做扫码绑定和四个页面。

## 关键协议注意

时间字段基准是 **2000-01-01 00:00:00 UTC 起的秒数**，不是 UTC+8。转换：

```swift
let date = Date(timeIntervalSince1970: 946_684_800 + Double(rawTimestamp))
```

详见 `docs/ios-app-plan.md` 第 8.1 节。

## 交付顺序

M0 技术验证 → M1 MVP（绑定/测量/结果/健康/历史）→ M2 个人可用版（导出/设置/稳定性）→ M3 可选（后台/多设备/上架评估）。

任何与 `docs/ios-app-plan.md` 冲突的实现，先在文档里改决策，再写代码。
