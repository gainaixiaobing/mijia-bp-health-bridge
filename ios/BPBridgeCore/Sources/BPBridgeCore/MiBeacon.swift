import Foundation

/// 一次血压测量。字段含义见 docs/protocol-notes.md 第 4 节。
public struct BPX1Measurement: Equatable, Sendable {
    public let measuredAt: Date
    public let rawTimestamp: UInt32
    public let systolic: Int
    public let diastolic: Int
    public let pulse: Int
    public let flags: UInt8
    public let objectID: UInt16

    /// bit0 = 设备提示的心律不齐；其余位未验证，不要据此下任何结论。
    public var irregularHeartbeat: Bool { flags & 0x01 == 0x01 }

    public init(
        measuredAt: Date,
        rawTimestamp: UInt32,
        systolic: Int,
        diastolic: Int,
        pulse: Int,
        flags: UInt8,
        objectID: UInt16
    ) {
        self.measuredAt = measuredAt
        self.rawTimestamp = rawTimestamp
        self.systolic = systolic
        self.diastolic = diastolic
        self.pulse = pulse
        self.flags = flags
        self.objectID = objectID
    }
}

public enum MiBeaconError: Error, Equatable {
    case invalidBindkey
    case invalidMAC
    /// 帧短于最小长度，或声明的字段超出实际长度
    case truncated
    /// 不是本项目支持的设备（productId 不匹配）
    case wrongProductID(UInt16)
    /// 未加密的帧：本设备不应出现，视为协议异常
    case unexpectedPlaintext
    /// AES-CCM 校验失败：MAC 或 bindkey 不对，或帧被截断
    case decryptionFailed
    /// 解开了，但没有测量对象（心跳帧、或本版本不认识的对象）
    case noMeasurementObject
    /// 数值超出合理范围（见 docs/ios-app-plan.md 11.2）
    case outOfRange
}

/// MiBeacon（FE95）帧解析 + BPX1 测量对象解码。
///
/// 只做纯解析，不碰 CoreBluetooth、不碰存储，方便单测。
public struct MiBeaconDecoder: Sendable {
    public static let productID: UInt16 = 8120
    /// 2000-01-01T00:00:00Z，设备时间字段的起点（不是 UTC+8）。
    public static let deviceEpoch: TimeInterval = 946_684_800

    public let bindkey: Data
    public let deviceMAC: Data

    public init(bindkey: Data, deviceMAC: Data) throws {
        guard bindkey.count == 16 else { throw MiBeaconError.invalidBindkey }
        guard deviceMAC.count == 6 else { throw MiBeaconError.invalidMAC }
        self.bindkey = bindkey
        self.deviceMAC = deviceMAC
    }

    /// 从 CoreBluetooth 的 `CBAdvertisementDataServiceDataKey` 里取出的 FE95 载荷
    /// （不含 UUID，直接从 frameControl 开始）。
    public func decode(serviceData: Data) throws -> BPX1Measurement {
        let bytes = [UInt8](serviceData)
        guard bytes.count >= 5 else { throw MiBeaconError.truncated }

        let frameControl = UInt16(bytes[0]) | UInt16(bytes[1]) << 8
        let productID = UInt16(bytes[2]) | UInt16(bytes[3]) << 8
        guard productID == Self.productID else { throw MiBeaconError.wrongProductID(productID) }
        let counter = bytes[4]

        var cursor = 5
        if frameControl & 0x10 != 0 {  // 帧内含 MAC（反序）
            guard bytes.count >= cursor + 6 else { throw MiBeaconError.truncated }
            cursor += 6
        }
        if frameControl & 0x20 != 0 {  // capability
            guard bytes.count > cursor else { throw MiBeaconError.truncated }
            let capability = bytes[cursor]
            cursor += 1
            if capability & 0x20 != 0 {  // 带 IO capability 时额外 1 字节
                cursor += 1
            }
        }
        guard frameControl & 0x40 != 0 else { throw MiBeaconError.noMeasurementObject }
        guard frameControl & 0x08 != 0 else { throw MiBeaconError.unexpectedPlaintext }
        guard bytes.count >= cursor + 7 + 1 else { throw MiBeaconError.truncated }

        let ciphertext = Array(bytes[cursor..<(bytes.count - 7)])
        let random = Array(bytes[(bytes.count - 7)..<(bytes.count - 4)])
        let tag = Array(bytes[(bytes.count - 4)...])

        var nonce = [UInt8](deviceMAC.reversed())
        nonce += [bytes[2], bytes[3], counter]
        nonce += random

        let plaintext: [UInt8]
        do {
            plaintext = try AESCCM.decrypt(
                key: [UInt8](bindkey),
                nonce: nonce,
                ciphertext: ciphertext,
                tag: tag,
                aad: [0x11]
            )
        } catch {
            throw MiBeaconError.decryptionFailed
        }

        return try Self.parseMeasurement(plaintext)
    }

    static func parseMeasurement(_ payload: [UInt8]) throws -> BPX1Measurement {
        var index = 0
        while index + 3 <= payload.count {
            let objectID = UInt16(payload[index]) | UInt16(payload[index + 1]) << 8
            let length = Int(payload[index + 2])
            let start = index + 3
            guard start + length <= payload.count else { throw MiBeaconError.truncated }
            let value = Array(payload[start..<(start + length)])
            if length == 9 {
                let rawTimestamp = UInt32(value[0])
                    | UInt32(value[1]) << 8
                    | UInt32(value[2]) << 16
                    | UInt32(value[3]) << 24
                let systolic = Int(value[4]) | Int(value[5]) << 8
                let diastolic = Int(value[6])
                let pulse = Int(value[7])
                let flags = value[8]
                guard (70...260).contains(systolic),
                      (40...160).contains(diastolic),
                      (30...220).contains(pulse),
                      systolic > diastolic
                else { throw MiBeaconError.outOfRange }

                let date = Date(
                    timeIntervalSince1970: Self.deviceEpoch + TimeInterval(rawTimestamp)
                )
                return BPX1Measurement(
                    measuredAt: date,
                    rawTimestamp: rawTimestamp,
                    systolic: systolic,
                    diastolic: diastolic,
                    pulse: pulse,
                    flags: flags,
                    objectID: objectID
                )
            }
            index = start + length
        }
        throw MiBeaconError.noMeasurementObject
    }
}
