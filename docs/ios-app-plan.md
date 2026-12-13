# iPhone App 方案（个人自用版）

> **状态（2026-12-13 更新）：已落地并真机跑通，且已改为「单人版」——第 3/4 节关于多人、改归属的设计作废，代码里没有 Person、没有人员切换。当前实现见 [../ios/README.md](../ios/README.md)。**
> 目标读者：在 Mac 上开发此 App 的 Agent / 后续维护者。
> 最后更新：2026-12-13

## 1. 背景

现有方案依赖一台 Mac 常驻监听蓝牙广播，再经 iCloud Drive + 快捷指令写入 Apple 健康。它适合家里有 Mac 常开的场景，但不够便携。

目标是把“接收血压计广播 + 解密 + 写入健康”收进一个原生 iPhone App：

- 不再依赖 Mac 中转；
- 测量时打开 App，测完立即看到读数；
- 读数自动写入 Apple 健康；
- 本人 + 家人（3 人起，不设上限）共用一台 iPhone，暂不上架 App Store。

## 2. 已确认的产品决策

| 项目 | 决定 |
|---|---|
| 使用范围 | 本人 + 家人共 3 人起（不设上限，可随时增删），暂不上架 |
| 使用方式 | 一台 iPhone 由多人共用；本地按「人员」分账，不依赖账号体系 |
| 分发方式 | Xcode 直接安装到自己的 iPhone；先用免费 Apple ID，长期使用再考虑付费开发者账号 |
| 最低系统 | iOS 17（建议值，Mac 端可按 Xcode 实际情况调整） |
| 设备 | 米家智能电子血压计 `ihealth.bpm.bpx1`，MiBeacon 产品 ID `8120`；多人共用**同一台**设备 |
| 连接方式 | 被动监听 `FE95` 广播，不建立 GATT 连接、不配对 |
| 首次绑定 | Mac 脚本生成二维码，iPhone 扫码导入 MAC + bindkey（**设备级**，与人员无关，只需绑一次） |
| 人员归属 | 测量前在首页选人；广播不含身份信息，归属只由 App 记录 |
| 小米账号 | App 内不做小米账号登录，不保存小米账号密码 |
| 数据 | 只存本机；**仅「机主」一人**写 Apple 健康；无后端、无云同步 |
| 测量模式 | 前台测量，90 秒扫描窗口，屏幕常亮 |
| 历史记录 | 按人筛选，**每人**最近 100 条 + CSV 导出；第一版不做趋势图 |
| 血压提示 | 显示「正常 / 正常高值 / 偏高」参考提示，标注依据 + 免责说明，不做诊断、不给建议 |
| 心律不齐 | 只显示设备标志位提示，不做诊断、不给医疗建议 |
| 界面 | 三屏：首页（设备状态 + 人员切换 + 上次读数 + 开始测量）、测量中、结果；信息层级参考米家 App 血压页，但更简 |
| App 名称 | 暂定「血压桥」（可最后改） |

## 3. 产品边界

一句话定义：

> 一个只在测量时打开的血压记录器：打开 → 开始测量 → 看到读数 → 自动写进 Apple 健康 → 关掉。

第一版只做五件事：

1. 首次扫码绑定血压计（设备级，一次即可）；
2. 维护人员列表（至少 3 人可用，可增删，不设上限）；
3. 选定人员后前台扫描、解密广播；
4. 结果页显示收缩压 / 舒张压 / 脉搏 / 时间 + 参考范围提示；
5. 机主自动写入 Apple 健康（家人只存本地），并按人保留最近记录。

明确不做：

- 小米账号登录、云端同步、用户系统；
- 后台常驻、锁屏自动采集；
- 从血压计同步历史记录（官方 App 已有）；
- 诊断、用药建议、风险分级（只做参考范围提示）；
- 家人各自的独立账号、跨设备同步；
- Android、Web、App Store 上架物料。

## 4. 用户流程

### 4.1 首次绑定（只做一次）

1. 用户在 Mac 上运行 `scripts/make_pairing_qr.py`，生成包含 MAC + bindkey 的二维码。
2. iPhone App 首次打开，进入“绑定血压计”页。
3. 扫描二维码，校验格式，将 MAC + bindkey 存入 Keychain。
4. 请求蓝牙权限、Apple 健康写入权限。
5. 显示“已绑定”，回到首页。

二维码只在首次绑定时使用。App 内不提供“查看 bindkey”，只显示设备 MAC 后四位或“已绑定”。

### 4.2 日常测量（多人共用一台手机）

1. 打开 App，首页人员栏默认停在「上次使用的人」，点一下可切换（头像 + 名字）。
2. 确认是自己后点“开始测量”，进入测量页：屏幕常亮，开始扫描，显示 90 秒倒计时。
3. 用户按血压计开始测量；血压计测完后会突发广播 1~2 秒。
4. App 收到帧、解密、校验、去重，按当前选中的人员记归属。
5. 跳转结果页：大字号显示血压和脉搏，标题写明「机主 的测量」，并提供一键改成别人的入口（防止选错人）。
6. 如果这个人是「机主」，自动写 Apple 健康；否则只存本地，页面上写明“家人记录仅保存在本机”。
7. 用户可“再测一次”或返回首页。

### 4.3 人员管理（第一版就要有）

1. 首页人员栏右侧 → “管理人员”。
2. 新增：姓名（1–4 字）+ 头像底色；改名；删除（询问是否连带删除其历史）。
3. 必须有且仅有一个「机主」标记，可以转移；只有机主的记录写 Apple 健康。
4. 人数不设上限，至少保证 3 人可用；重装 App 后人员列表要能从本地恢复（随数据一起清除的情况除外）。

如果 90 秒内没有收到有效帧，显示“没有收到测量数据”，给出检查清单：血压计是否开机、是否在蓝牙范围内、是否在 App 前台、是否按了开始。

## 5. 页面与交互

### 5.1 首页（唯一的主界面）

自上而下：

- 设备状态行：`血压计已就绪` / `蓝牙未开` / `健康权限未授权`；
- 人员栏：圆形头像（取姓名首字，按人分配底色）+ 姓名 + `▾`，点击展开切换；右侧「管理」入口；
- 主信息：选中人员的**最近一次**读数，三列大数字 `118 / 80 / 56`，下方小字 `高压 / 低压 / 脉率` 和测量时间；无记录时显示“还没有测量记录”；
- 参考提示：一行浅色文字，如 `参考范围：正常`，固定带“仅供参考”；
- 主按钮：`开始测量`（全宽、圆角、主色）；
- 次要入口：`查看历史`。

米家 App 的「清晨血压 / 晚间血压 / 使用指导」三张卡第一版不做。

### 5.2 测量中

- 大标题：`请现在开始测量`
- 扫描脉冲动画
- 倒计时：`剩余 78 秒`
- 当前人员：`正在为 机主 记录`
- 提示：`保持 App 在前台，血压计只在测完后广播一次`
- 取消按钮

### 5.3 结果

- 人员：`机主`（可点开切换，改归属）
- 主数值：`118 / 80`（收缩压 / 舒张压）
- 副数值：`脉搏 56 次/分`
- 时间：`2026-10-10 16:34`
- 参考提示：`参考范围：正常`（浅色，附“仅供参考，不作诊断”）
- 状态：`已写入 Apple 健康`（绿色）/ `已保存到本机（家人记录不写入健康）` / `写入失败，点击重试`
- 心律不齐：`设备提示心律不齐，仅供参考`
- 操作：`再测一次` / `完成`

### 5.4 历史

- 顶部人员筛选：默认当前人员，可切「全部」；
- 列表：时间 + 收缩压/舒张压 + 脉率 + 人员色点；
- 单条删除、清空某人历史、导出 CSV（含 `person` 列）。

### 5.5 设置（轻量，从历史页右上角进）

- 设备：已绑定 `8C:D0:B2:xx:xx`，重新扫码绑定
- 权限：蓝牙状态、健康写入状态，提供前往系统设置的说明
- 数据：导出 CSV、清除本地数据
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
    Model/
      Person.swift
      Reading.swift
      ReferenceRange.swift
    Storage/
      PairingStore.swift
      ReadingStore.swift
      PersonStore.swift
    Views/
      HomeView.swift
      MeasuringView.swift
      ResultView.swift
      HistoryView.swift
      SettingsView.swift
      PairingView.swift
      PersonEditorView.swift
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

### 10.4 多人写入策略（重要）

- 只有 `Person.isOwner == true` 的那一个人的记录写 Apple 健康；其他人员一律只存本地，结果页明确提示“家人记录仅保存在本机”。
- Apple 健康里没有“家庭成员”维度，混写会把三个人的血压画成一条曲线，属于错误数据。宁可少写，不要混写。
- 切人不会产生重复写入：去重 UUID 仍按 `mac|timestamp|sys|dia|pulse` 生成，与人员无关。
- 结果页允许当次改归属：从 A 改到 B 时，若 A 是机主则删除刚写的 HealthKit 样本；若 B 是机主则补写一条。历史列表不允许改归属。
- 删除某位家人的历史，不动健康数据（本来就没写进去）；删除机主历史时提示“Apple 健康中的记录需在健康 App 里单独删除”。

## 11. 数据模型与规则

### 11.0 Person

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` | UUID | 本地主键 |
| `name` | String | 显示名，1–4 字 |
| `colorHex` | String | 头像底色 |
| `isOwner` | Bool | 机主标记，全局唯一；只有机主的记录写 Apple 健康 |
| `createdAt` | Date | 创建时间 |

人数不设上限，至少保证 3 人可用；首次启动时若有历史数据而无人员，迁移为「我」+ 机主标记。

### 11.1 Reading

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` | UUID | 本地主键 |
| `personId` | UUID | 归属人员 |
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
- 人员可新增 / 切换 / 删除，至少 3 人可用，重启后保留；
- 前台测量 90 秒内能收到并显示读数；
- 机主自动写入健康，重复帧不产生多条记录；家人记录只存本地且有明确提示；
- 结果页可一键改归属，改完健康数据不错账；
- 历史列表按人筛选并显示最近记录；
- 蓝牙关闭、权限拒绝、无数据、解密失败都有明确提示。

### M2：个人可用版

- CSV 导出；
- 清除历史/清除绑定；
- 结果页心律不齐提示；
- 图标、启动页、关于页；
- 连续 10 次真实测量稳定性检查。

### M3：可选

- 后台尽力扫描（必须实测，不承诺必达）；
- 多台血压计；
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

## 16. 已定与待定

已定（2026-12-13 确认）：

| 问题 | 决定 |
|---|---|
| 使用范围 | 本人 + 家人，3 人起、不设上限；**同一台 iPhone 共用** |
| 健康写入 | 只有机主写 Apple 健康，家人仅存本地 |
| 人员归属 | 测量前选人；结果页允许一键改归属 |
| 血压提示 | 显示参考范围提示，标注依据 + 免责，不做诊断 |
| 首次绑定 | 接受 Mac 生成二维码、iPhone 扫码 |
| 界面 | 三屏（首页 / 测量中 / 结果）+ 历史，参照米家血压页信息层级但更简 |

仍待定：

| 问题 | 当前默认 |
|---|---|
| App 名称 | 暂定「血压桥」 |
| 最低 iOS | iOS 17 |
| 参考范围依据 | 暂用《中国高血压防治指南》诊室血压阈值：<120/80 正常、120–139/80–89 正常高值、≥140/90 偏高；M1 定稿并在界面注明出处与“仅供参考” |
| 历史保留 | 每人展示最近 100 条，存储保留全部，可清除 |
| 是否做趋势图 | 第一版不做 |

## 17. 参考资料

- 现有协议记录：[`docs/protocol-notes.md`](protocol-notes.md)
- 现有 Mac 守护进程：[`README.md`](../README.md)
- Apple HealthKit：<https://developer.apple.com/documentation/healthkit>
- Apple CoreBluetooth：<https://developer.apple.com/documentation/corebluetooth>
- Apple 支持的功能（HealthKit 与免费账号）：<https://developer.apple.com/cn/help/account/reference/supported-capabilities-ios>
