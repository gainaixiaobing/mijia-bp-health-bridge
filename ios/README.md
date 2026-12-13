# iOS 侧说明（M0 进度）

目标形态见 [`docs/ios-app-plan.md`](../docs/ios-app-plan.md)。这里只放**不依赖 UI、可先跑起来的部分**：
协议解析、AES-CCM 解密、配对包校验，以及它们的单元测试。

## 为什么先做 Core 而不先建 Xcode 工程

M0 的两个真正风险是「解密对不对」和「HealthKit 能不能签名」，跟界面无关。
把解码逻辑做成 Swift Package，可以直接在 Mac 上 `swift test` 验证，不用连真机、不用开模拟器；
等这两条通了，再套 SwiftUI 页面，返工成本最低。

## 结构

```
BPBridgeCore/
  Package.swift
  Sources/BPBridgeCore/
    AESCCM.swift        # RFC 3610 的最小实现（CommonCrypto AES-ECB 拼 CBC-MAC + CTR）
    MiBeacon.swift      # FE95 帧解析 + BPX1 测量对象解码
    PairingPayload.swift# 绑定二维码 JSON 的校验与转换
  Tests/BPBridgeCoreTests/
    AESCCMTests.swift   # RFC 3610 Packet Vector #1
    MiBeaconDecoderTests.swift
    PairingPayloadTests.swift
    Fixtures/vectors.json   # 由 scripts/mibeacon_fixture.py 生成
```

## 怎么跑

```bash
cd ios/BPBridgeCore
swift test
```

当前 12 个用例全绿：3 个 RFC 向量/往返、2 个解码器配置、7 个配对包校验，外加 14 条由 Python 生成的协议向量
（正常帧、带 MAC 的帧、带 capability 的帧、心律不齐标志、未知对象在前、时间戳为 0、心跳帧、别的产品 ID、
明文载荷、tag 被篡改、bindkey 不对、半截帧、超范围数值）。

## 两个容易踩的坑（已修，留作记录）

1. **CCM 的 tag 不是裸 CBC-MAC**：还要异或 `E(K, L-1 || nonce || 0^L)`（RFC 3610 §2.3 的 S_0）。
   漏掉这一步会得到一个“看着很像、怎么都对不上”的 tag。
2. **AAD 与消息必须分别补零到 16 字节边界**，不能拼成一段再补。
   两条都错过一次，最后是靠 RFC 3610 的公开向量定位的 —— 所以 `AESCCMTests` 会一直留着。

## 还没做的

- iOS App target（SwiftUI 三屏）与 CoreBluetooth 扫描；
- HealthKit 写入与免费签名验证（M0 的另一半，必须真机）；
- 真实设备抓帧入库（需要你的 bindkey 与血压计配合）。

## 用真实设备验证解码

```bash
# 1. 生成绑定二维码（不打印密钥）
python3 scripts/make_pairing_qr.py --mac 8C:D0:B2:xx:xx:xx --bindkey-file bp_bindkey.hex

# 2. Mac 上抓一帧，确认能解出读数
export BPX1_MAC=8C:D0:B2:xx:xx:xx
python3 scripts/bpx1_scan.py 90
```

拿到真实帧后，用同样的 `(mac, bindkey, serviceData)` 写进 `Fixtures/vectors.json`（或另建一个 fixture 文件），
iOS 端就能复现同一条读数。
