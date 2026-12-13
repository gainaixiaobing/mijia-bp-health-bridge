import Foundation

/// 绑定二维码的内容，格式见 docs/ios-app-plan.md 第 9.2 节。
public struct PairingPayload: Codable, Equatable, Sendable {
    public let v: Int
    public let mac: String
    public let bindkey: String
    public let pid: Int

    public init(v: Int, mac: String, bindkey: String, pid: Int) {
        self.v = v
        self.mac = mac
        self.bindkey = bindkey
        self.pid = pid
    }

    public enum ValidationError: Error, Equatable {
        case unsupportedVersion
        case wrongProductID
        case invalidMAC
        case invalidBindkey
    }

    /// 校验并转成解码器需要的二进制形式。
    public func validated() throws -> (mac: Data, bindkey: Data) {
        guard v == 1 else { throw ValidationError.unsupportedVersion }
        guard pid == Int(MiBeaconDecoder.productID) else { throw ValidationError.wrongProductID }
        guard let macBytes = Self.hexBytes(mac, byteCount: 6, separator: ":") else {
            throw ValidationError.invalidMAC
        }
        guard let keyBytes = Self.hexBytes(bindkey, byteCount: 16, separator: nil) else {
            throw ValidationError.invalidBindkey
        }
        return (Data(macBytes), Data(keyBytes))
    }

    static func hexBytes(_ text: String, byteCount: Int, separator: Character?) -> [UInt8]? {
        let parts: [String]
        if let separator {
            parts = text.split(separator: separator).map(String.init)
            guard parts.count == byteCount else { return nil }
        } else {
            guard text.count == byteCount * 2 else { return nil }
            parts = stride(from: 0, to: text.count, by: 2).map { offset in
                let start = text.index(text.startIndex, offsetBy: offset)
                let end = text.index(start, offsetBy: 2)
                return String(text[start..<end])
            }
        }
        var out: [UInt8] = []
        for part in parts {
            guard part.count == 2, let value = UInt8(part, radix: 16) else { return nil }
            out.append(value)
        }
        return out
    }
}
