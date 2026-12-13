# iPhone App 方案（个人自用版）

> 状态：方向已确认，尚未开始写 iOS 代码。
> 目标读者：在 Mac 上开发此 App 的 Agent / 后续维护者。
> 最后更新：2026-12-13

## 1. 背景

现有方案依赖一台 Mac 常驻监听蓝牙广播，再经 iCloud Drive + 快捷指令写入 Apple 健康。它适合家里有 Mac 常开的场景，但不够便携。

目标是把“接收血压计广播 + 解密 + 写入健康”收进一个原生 iPhone App：

- 不再依赖 Mac 中转；
- 测量时打开 App，测完立即看到读数；
- 读数自动写入 Apple 健康；
- 仅本人自用，暂不上架 App Store。

## 2. 已确认的产品决策

| 项目 | 决定 |
|---|---|
| 使用范围 | 本人自用，暂不上架 |
| 分发方式 | Xcode 直接安装到自己的 iPhone；先用免费 Apple ID，长期使用再考虑付费开发者账号 |
| 最低系统 | iOS 17（建议值，Mac 端可按 Xcode 实际情况调整） |
| 设备 | 米家智能电子血压计 `ihealth.bpm.bpx1`，MiBeacon 产品 ID `8120` |
| 连接方式 | 被动监听 `FE95` 广播，不建立 GATT 连接、不配对 |
| 首次绑定 | Mac 脚本生成二维码，iPhone 扫码导入 MAC + bindkey |
| 小米账号 | App 内不做小米账号登录，不保存小米账号密码 |
| 数据 | 只存本机 + Apple 健康；无后端、无云同步 |
| 测量模式 | 前台测量，90 秒扫描窗口，屏幕常亮 |
| 历史记录 | 最近 100 条 + CSV 导出；第一版不做趋势图（健康 App 自带图表） |
| 心律不齐 | 只显示设备标志位提示，不做诊断、不给医疗建议 |
| App 名称 | 暂定「血压桥」（可最后改） |

## 3. 产品边界

一句话定义：

> 一个只在测量时打开的血压记录器：打开 → 开始测量 → 看到读数 → 自动写进 Apple 健康 → 关掉。

第一版只做四件事：

1. 首次扫码绑定血压计；
2. 测量时前台扫描、解密广播；
3. 结果页显示收缩压 / 舒张压 / 脉搏 / 时间；
4. 自动写入 Apple 健康，并保留最近记录。

明确不做：

- 小米账号登录、云端同步、用户系统；
- 后台常驻、锁屏自动采集；
- 从血压计同步历史记录（官方 App 已有）；
- 血压分级、诊断、用药建议；
- 家人共享、多用户；
- Android、Web、App Store 上架物料。

## 4. 用户流程

### 4.1 首次绑定（只做一次）

1. 用户在 Mac 上运行 `scripts/make_pairing_qr.py`，生成包含 MAC + bindkey 的二维码。
2. iPhone App 首次打开，进入“绑定血压计”页。
3. 扫描二维码，校验格式，将 MAC + bindkey 存入 Keychain。
4. 请求蓝牙权限、Apple 健康写入权限。
5. 显示“已绑定”，回到首页。

二维码只在首次绑定时使用。App 内不提供“查看 bindkey”，只显示设备 MAC 后四位或“已绑定”。

### 4.2 日常测量

1. 打开 App，首页显示“开始测量”。
2. 点击后进入测量页：屏幕常亮，开始扫描，显示 90 秒倒计时。
3. 用户按血压计开始测量；血压计测完后会突发广播 1~2 秒。
4. App 收到帧、解密、校验、去重。
5. 跳转结果页：大字号显示血压和脉搏，显示“已写入 Apple 健康”。
6. 用户可“再测一次”或返回首页。

如果 90 秒内没有收到有效帧，显示“没有收到测量数据”，给出检查清单：血压计是否开机、是否在蓝牙范围内、是否在 App 前台、是否按了开始。

## 5. 页面与交互

### 5.1 首页

- 主按钮：`开始测量`
- 上次读数：`115 / 76 · 脉搏 69 · 10-10 16:34`
- 状态行：蓝牙已开 / 健康权限已授权
- 右上角：设置

### 5.2 测量页

- 大标题：`请现在开始测量`
- 扫描动画 / 脉冲动画
- 倒计时：`剩余 78 秒`
- 提示：`测量时请保持 App 在前台，血压计只在测完后广播一次`
- 取消按钮

### 5.3 结果页

- 主数值：`115 / 76`（收缩压 / 舒张压）
- 副数值：`脉搏 69 次/分`
- 时间：`2026-10-10 16:34`
- 状态：`已写入 Apple 健康`（绿色）或 `写入失败，点击重试`
- 如果设备标志位提示心律不齐：显示一行浅色提示 `设备提示心律不齐，仅供参考`
- 操作：`再测一次` / `完成`

### 5.4 设置页

- 设备：已绑定 `8C:D0:B2:xx:xx`，重新扫码绑定
- 权限：蓝牙状态、健康写入状态，提供前往系统设置的说明
- 数据：导出 CSV、清除本地历史
- 安全：清除绑定密钥
- 关于：版本、非官方声明、隐私说明

## 6. 技术架构

### 6.1 技术栈

- SwiftUI
- CoreBluetooth
- HealthKit
- Keychain（`Security.framework`）
- SwiftData（历史记录；若求简可先用 JSON 文件）
- AVFoundation（二维码扫描）
- 无后端、无第三方网络请求

### 6.2 建议工程结构

```
ios/
  BPBridge.xcodeproj/            # 或 XcodeGen 的 project.yml
  BPBridge/
    App/
      BPBridgeApp.swift
      AppState.swift
    BLE/
      BLEScanner.swift
      AdvertisementParser.swift
    Protocol/
      MiBeaconDecoder.swift
      AESCCM.swift
      BPX1Measurement.swift
    Health/
      HealthKitWriter.swift
    Storage/
      PairingStore.swift
      ReadingStore.swift
    Views/
      HomeView.swift
      MeasuringView.swift
      ResultView.swift
      SettingsView.swift
      PairingView.swift
    Resources/
      Assets.xcassets
      Info.plist
  BPBridgeTests/
    FrameDecoderTests.swift
    TimestampTests.swift
    DeduplicationTests.swift
scripts/
  make_pairing_qr.py             # 新增：生成绑定二维码
docs/
  ios-app-plan.md                # 本文档
```

如果使用 XcodeGen，提交 `project.yml` 并注明生成命令；不要只提交生成出来的工程而丢掉配置源文件。

### 6.3 数据流

```
CBAdvertisementDataServiceDataKey (FE95)
        ↓
AdvertisementParser（取 frameControl / productId / counter / ciphertext / random / tag）
        ↓
MiBeaconDecoder（AES-CCM 解密，检查 productId == 8120）
        ↓
BPX1Measurement（时间 / 收缩压 / 舒张压 / 脉率 / flags）
        ↓
校验（范围、重复）
        ↓
ReadingStore（SwiftData） + HealthKitWriter（血压 correlation + 心率）
        ↓
ResultView
```

## 7. 蓝牙扫描实现要点

- 使用 `CBCentralManager`，仅在测量页开始扫描，结果出来或超时后立即停止。
- 扫描服务 UUID：`0000FE95-0000-1000-8000-00805F9B34FB`。
- 设置 `CBCentralManagerScanOptionAllowDuplicatesKey: true`，因为一次测量会重复广播多帧，系统默认会合并。
- 从 `didDiscover` 的 `advertisementData[CBAdvertisementDataServiceDataKey]` 取 service data；它是 `[CBUUID: Data]`，按 `FE95` 取。
- **不调用 `connect`**，本项目只监听广播。
- 前台测量时设置 `UIApplication.shared.isIdleTimerDisabled = true`，结束后恢复。
- 第一版不支持后台/锁屏采集；如用户切到后台，提示可能漏收。
- 设备 MAC 不在广播帧里（该设备 frameControl 的 MAC 位为 0），所以绑定阶段必须由二维码提供 MAC；不要尝试从 `CBPeripheral.identifier` 推导 MAC。

## 8. 协议与解密

协议细节以 [`docs/protocol-notes.md`](protocol-notes.md) 为准。实现时需要覆盖：

- MiBeacon 帧：`frameControl u16`、`productId u16`、`counter u8`、可选字段、密文、`random 3B`、`tag 4B`。
- 本设备产品 ID：`8120`（帧内小端 `B8 1F`）。
- 加密：AES-CCM，tag 4 字节，key = 16 字节 bindkey。
- nonce（12 字节）：`MAC 反序(6B) | productId+counter(3B) | random(3B)`。
- AAD：`0x11`。
- 密文范围：偏移 5 到 `总长度 - 7`。
- 解密后 TLV：`objectId u16 | length u8 | value`；血压对象 `0x561B`，长度 9。
- value：时间 `u32LE`、收缩压 `u16LE`、舒张压 `u8`、脉率 `u8`、flags `u8`。

### 8.1 时间戳基准（重要）

实测样例表明：时间字段是 **自 2000-01-01 00:00:00 UTC 起的秒数**，不是 UTC+8 起算。

验证：

```
raw = 0x325CB514 = 844,936,468
Unix = 946,684,800 + 844,936,468 = 1,791,621,268
→ 2026-10-10 16:34:28 UTC+8
```

Swift 转换：

```swift
let date = Date(timeIntervalSince1970: 946_684_800 + Double(rawTimestamp))
```

显示时使用设备本地时区格式化。`docs/protocol-notes.md` 里旧的“(UTC+8)”标注已按此修正。

### 8.2 解密实现建议

- 优先用系统 `CommonCrypto` 的 AES-ECB 基础能力自行组合 CCM（CBC-MAC + CTR），或引入一个经过验证的轻量 CCM 实现；不要用 AES-GCM 替代。
- 把解密逻辑放在独立文件，输入 `Data`，输出 `BPX1Measurement?`，方便单测。
- 先用协议文档中的样例帧做解密/解析测试；如果样例缺少当时的 MAC，先用 `bpx1_scan.py` 重新抓一帧并记录 MAC，生成可复现的 fixture。
- 解密失败时不要崩溃、不要猜值；计入“解密失败”状态，继续等下一帧。

## 9. 绑定二维码

### 9.1 生成脚本

新增 `scripts/make_pairing_qr.py`：

```bash
python3 scripts/make_pairing_qr.py \
  --mac 8C:D0:B2:xx:xx:xx \
  --bindkey-file bp_bindkey.hex \
  --out out/pairing.png
```

要求：

- 校验 MAC 格式（6 组十六进制，冒号分隔）。
- 校验 bindkey 为 32 位十六进制（16 字节）。
- 生成 PNG 二维码；默认输出到 `out/`（已在 `.gitignore`）。
- 不把 bindkey 打印到终端；失败时只提示格式错误。
- 可选 `--json` 输出调试用，但不要默认打印密钥。

### 9.2 二维码内容

```json
{
  "v": 1,
  "mac": "8C:D0:B2:xx:xx:xx",
  "bindkey": "0123456789abcdef0123456789abcdef",
  "pid": 8120
}
```

字段说明：

| 字段 | 必填 | 说明 |
|---|---|---|
| `v` | 是 | 协议版本，当前为 1 |
| `mac` | 是 | 设备 MAC，冒号分隔 |
| `bindkey` | 是 | 32 位 hex，16 字节 |
| `pid` | 是 | 产品 ID，当前为 8120 |

### 9.3 App 端处理

- 用 AVFoundation 扫码，解析 JSON。
- 校验 `v == 1`、`pid == 8120`、MAC 格式、bindkey 长度。
- 存入 Keychain：
  - `kSecClassGenericPassword`
  - service：`com.gainaixiaobing.bpbridge.pairing`
  - account：设备 MAC
  - `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`
  - 不启用 iCloud Keychain 同步。
- 扫码页提示：二维码含密钥，不要截图、不要发给别人；扫完删除图片。
- 不在日志、崩溃上报、界面中输出 bindkey。

## 10. Apple 健康写入

### 10.1 权限与配置

- Xcode 打开 HealthKit capability，添加 `com.apple.developer.healthkit` entitlement。
- `Info.plist`：
  - `NSHealthShareUsageDescription`：说明读取健康数据的用途（第一版尽量不读，或只读确认）。
  - `NSHealthUpdateUsageDescription`：说明写入血压/心率的用途。
  - `NSBluetoothAlwaysUsageDescription`：说明蓝牙用于接收血压计广播。
- 只申请需要的类型，不要申请无关健康数据。

### 10.2 写入方式

- 血压：用 `HKCorrelationType(.bloodPressure)`，包含：
  - `HKQuantityType(.bloodPressureSystolic)`
  - `HKQuantityType(.bloodPressureDiastolic)`
  - 单位：`mmHg`
- 心率：`HKQuantityType(.heartRate)`，单位：`count/min`。
- 时间：血压 correlation 与心率 sample 使用同一个测量时间。
- 去重 metadata：`HKMetadataKeyExternalUUID`，值为稳定哈希（如 `SHA256(mac|timestamp|sys|dia|pulse)`）。
- 保存前检查 `HKHealthStore.authorizationStatus(for:)`；被拒绝时不要反复弹窗，显示设置指引。
- 保存失败时保留本地记录，结果页显示“写入失败，重试”，不要假装成功。

### 10.3 心律不齐标志

- `flags` bit0 为设备提示的心律不齐标志。
- 只在结果页显示“设备提示心律不齐，仅供参考”，不写入诊断、不做风险分级。
- 是否写入 HealthKit metadata 可后续再定；第一版不必写。

## 11. 数据模型与规则

### 11.1 Reading

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` | UUID | 本地主键 |
| `measuredAt` | Date | 设备测量时间 |
| `systolic` | Int | 收缩压 mmHg |
| `diastolic` | Int | 舒张压 mmHg |
| `pulse` | Int | 脉率 bpm |
| `irregularFlag` | Bool | 设备标志位 |
| `sourceMac` | String | 绑定设备 MAC |
| `createdAt` | Date | 写入本地时间 |
| `healthSaved` | Bool | 是否已写健康 |
| `healthExternalID` | String | 去重 UUID |

### 11.2 校验范围

- 收缩压：70–260 mmHg
- 舒张压：40–160 mmHg
- 脉率：30–220 bpm
- 收缩压必须大于舒张压
- 超出范围：显示“读数异常，请重测”，不写入健康、不保存为正式记录。

### 11.3 去重

- 一次测量会收到 6–30 帧重复数据。
- 去重键：`mac + measuredAt + systolic + diastolic + pulse`，取 SHA256。
- 同一去重键在本次测量窗口内只处理一次；跨窗口重复（用户重测但设备时间相同）也按同一记录处理。
- 写入 HealthKit 前再按 `healthExternalID` 查本地记录，避免重试造成重复。

## 12. 错误状态与文案

| 场景 | 页面表现 | 处理 |
|---|---|---|
| 蓝牙关闭 | “请先打开蓝牙” + 打开设置说明 | 不开始扫描 |
| 蓝牙权限拒绝 | “需要蓝牙权限才能接收血压计数据” | 引导到系统设置 |
| 90 秒无数据 | “没有收到测量数据” + 检查清单 | 可重试 |
| 解密失败 | “收到数据但无法解密，请确认绑定的是这台血压计” | 继续等下一帧，超时后提示重新绑定 |
| 读数异常 | “读数异常，请重新测量” | 不保存、不写健康 |
| 健康权限拒绝 | “未授权写入 Apple 健康” | 结果仍显示，提供设置指引 |
| 健康写入失败 | “写入失败，点击重试” | 保留本地记录 |
| App 进入后台 | “测量已暂停，请保持 App 在前台” | 停止扫描或提示可能漏收 |

## 13. 里程碑与验收

### M0：技术验证（先做，不写完整 UI）

验收：

- 在真机上能扫描到 `FE95` 广播；
- 能解出一帧真实测量数据；
- 能用样例帧/新 fixture 跑通单元测试；
- 能写一条假血压 + 心率进 Apple 健康，健康 App 可见；
- 确认免费签名下 HealthKit 能正常工作。

### M1：MVP

验收：

- 扫码绑定成功，重启 App 后仍能读取绑定信息；
- 前台测量 90 秒内能收到并显示读数；
- 自动写入健康，重复帧不产生多条记录；
- 历史列表显示最近记录；
- 蓝牙关闭、权限拒绝、无数据、解密失败都有明确提示。

### M2：个人可用版

- CSV 导出；
- 清除历史/清除绑定；
- 结果页心律不齐提示；
- 图标、启动页、关于页；
- 连续 10 次真实测量稳定性检查。

### M3：可选

- 后台尽力扫描（必须实测，不承诺必达）；
- 多设备/家人；
- 付费开发者账号、TestFlight；
- 如上架 App Store，再单独评估隐私政策、商标、医疗资质与国内备案。

## 14. 测试计划

- **单元测试**：帧解析、AES-CCM 解密、时间戳换算、范围校验、去重键。
- **集成测试**：用录制的 advertisement data 注入解析器；模拟重复帧、截断帧、错误 productId。
- **真机测试**：10 次真实测量；测量中切后台；蓝牙关闭；权限拒绝；绑定错误 MAC；绑定错误 bindkey。
- **HealthKit 测试**：写入后到健康 App 查看血压 correlation 与心率；重试不重复；删除 App 后健康数据仍在。
- **边界测试**：血压 70/40、260/160、脉率 30/220；时间跨年；时区变化。

## 15. 签名与安装

- 第一版用免费 Apple ID + Xcode Personal Team：
  - 7 天有效；
  - 每台设备最多 3 个自签 App；
  - 到期后 App 打不开，需要重新安装。
- 长期使用建议 Apple Developer Program（99 美元/年），签名 1 年。
- 真机首次运行需在 iPhone 设置中开启开发者模式，并信任开发者证书。
- 免费签名下如果 HealthKit capability 签名失败，优先检查 Xcode 的 Signing & Capabilities；仍失败则改用付费账号，或临时退回“App 导出 JSON + 快捷指令写健康”的备用方案。

## 16. 待确认

| 问题 | 当前默认 |
|---|---|
| App 名称 | 暂定「血压桥」 |
| 最低 iOS | iOS 17 |
| 是否显示心律不齐提示 | 显示，仅提示不诊断 |
| 历史保留 | 展示最近 100 条，存储保留全部，可清除 |
| 是否做趋势图 | 第一版不做 |
| 是否支持家人/多设备 | 第一版不做，数据模型预留多设备 |

## 17. 参考资料

- 现有协议记录：[`docs/protocol-notes.md`](protocol-notes.md)
- 现有 Mac 守护进程：[`README.md`](../README.md)
- Apple HealthKit：<https://developer.apple.com/documentation/healthkit>
- Apple CoreBluetooth：<https://developer.apple.com/documentation/corebluetooth>
- Apple 支持的功能（HealthKit 与免费账号）：<https://developer.apple.com/cn/help/account/reference/supported-capabilities-ios>
