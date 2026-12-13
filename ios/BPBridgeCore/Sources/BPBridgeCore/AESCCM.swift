import Foundation
import CommonCrypto

/// 最小化的 AES-CCM 实现（只覆盖 MiBeacon 用到的参数组合：任意 nonce 长度、tag 4~16 字节、单段 AAD）。
///
/// 之所以不用 CryptoKit：它只暴露 AES-GCM，没有 CCM，也没有裸 AES 分组。
/// 这里用 CommonCrypto 的 AES-ECB 做单分组原语，再按 RFC 3610 拼 CBC-MAC + CTR。
/// 逻辑与 Python 端 `cryptography` 的 AESCCM 输出逐字节对齐（见 Tests 里的 fixtures）。
enum AESCCM {
    struct Failure: Error {}

    static func aesBlock(key: [UInt8], block: [UInt8]) throws -> [UInt8] {
        guard key.count == 16, block.count == 16 else { throw Failure() }
        var out = [UInt8](repeating: 0, count: kCCBlockSizeAES128)
        var moved = 0
        let status: CCCryptorStatus = key.withUnsafeBytes { keyBuffer in
            block.withUnsafeBytes { blockBuffer in
                out.withUnsafeMutableBytes { outBuffer in
                    CCCrypt(
                        CCOperation(kCCEncrypt),
                        CCAlgorithm(kCCAlgorithmAES),
                        CCOptions(kCCOptionECBMode),
                        keyBuffer.baseAddress, key.count, nil,
                        blockBuffer.baseAddress, block.count,
                        outBuffer.baseAddress, kCCBlockSizeAES128,
                        &moved
                    )
                }
            }
        }
        guard status == CCCryptorStatus(kCCSuccess), moved == kCCBlockSizeAES128 else {
            throw Failure()
        }
        return out
    }

    static func xor(_ lhs: [UInt8], _ rhs: [UInt8]) -> [UInt8] {
        zip(lhs, rhs).map { $0 ^ $1 }
    }

    static func bigEndian(_ value: Int, width: Int) -> [UInt8] {
        (0..<width).reversed().map { UInt8((value >> (8 * $0)) & 0xFF) }
    }

    /// CBC-MAC，输出完整的 16 字节（调用方按需截断）。
    static func ccmTag(
        key: [UInt8],
        nonce: [UInt8],
        aad: [UInt8],
        message: [UInt8],
        tagLength: Int
    ) throws -> [UInt8] {
        let l = 15 - nonce.count
        guard (2...8).contains(l), tagLength >= 4, tagLength <= 16, tagLength % 2 == 0 else {
            throw Failure()
        }
        let flags = UInt8(((aad.isEmpty ? 0 : 1) << 6) | (((tagLength - 2) / 2) << 3) | (l - 1))
        var b0: [UInt8] = [flags]
        b0 += nonce
        b0 += bigEndian(message.count, width: l)

        var blocks: [[UInt8]] = []
        if !aad.isEmpty {
            guard aad.count < 0xFF00 else { throw Failure() }
            blocks += sixteenByteBlocks(bigEndian(aad.count, width: 2) + aad)
        }
        blocks += sixteenByteBlocks(message)

        var x = try aesBlock(key: key, block: b0)
        for block in blocks {
            x = try aesBlock(key: key, block: xor(x, block))
        }
        return Array(x.prefix(tagLength))
    }

    /// 按 16 字节切块，最后一块补零。AAD 与 message 必须**分别**补齐，
    /// 不能拼起来一起补——这是 CBC-MAC 最容易错的一处。
    private static func sixteenByteBlocks(_ bytes: [UInt8]) -> [[UInt8]] {
        guard !bytes.isEmpty else { return [] }
        var padded = bytes
        while padded.count % 16 != 0 { padded.append(0) }
        return stride(from: 0, to: padded.count, by: 16).map {
            Array(padded[$0..<($0 + 16)])
        }
    }

    static func keystream(key: [UInt8], nonce: [UInt8], length: Int) throws -> [UInt8] {
        let l = 15 - nonce.count
        guard (2...8).contains(l) else { throw Failure() }
        var out: [UInt8] = []
        var counter = 1
        while out.count < length {
            var block: [UInt8] = [UInt8(l - 1)]
            block += nonce
            block += bigEndian(counter, width: l)
            out += try aesBlock(key: key, block: block)
            counter += 1
        }
        return Array(out.prefix(length))
    }

    /// RFC 3610 §2.3 的 S_0：tag 不是裸的 CBC-MAC，还要异或 E(K, L-1 || nonce || 0^L)。
    /// 少了这一步，算出来的 tag 会“看起来合理但对不上”，是最常见的 CCM 实现错误。
    static func tagMask(key: [UInt8], nonce: [UInt8], length: Int) throws -> [UInt8] {
        let l = 15 - nonce.count
        guard (2...8).contains(l) else { throw Failure() }
        var block: [UInt8] = [UInt8(l - 1)]
        block += nonce
        block += [UInt8](repeating: 0, count: l)
        return Array(try aesBlock(key: key, block: block).prefix(length))
    }

    static func decrypt(
        key: [UInt8],
        nonce: [UInt8],
        ciphertext: [UInt8],
        tag: [UInt8],
        aad: [UInt8]
    ) throws -> [UInt8] {
        let stream = try keystream(key: key, nonce: nonce, length: ciphertext.count)
        let plaintext = xor(ciphertext, stream)
        let rawTag = try ccmTag(
            key: key, nonce: nonce, aad: aad, message: plaintext, tagLength: tag.count
        )
        let mask = try tagMask(key: key, nonce: nonce, length: tag.count)
        let expected = xor(rawTag, mask)
        /// 常数时间比较，避免把 tag 校验变成可测量的旁路。
        var diff: UInt8 = 0
        for (a, b) in zip(expected, tag) { diff |= a ^ b }
        guard diff == 0, expected.count == tag.count else { throw Failure() }
        return plaintext
    }

    /// 仅供 fixture 生成和自检使用；生产路径不需要加密。
    static func encrypt(
        key: [UInt8],
        nonce: [UInt8],
        plaintext: [UInt8],
        aad: [UInt8]
    ) throws -> (ciphertext: [UInt8], tag: [UInt8]) {
        let stream = try keystream(key: key, nonce: nonce, length: plaintext.count)
        let ciphertext = xor(plaintext, stream)
        let rawTag = try ccmTag(
            key: key, nonce: nonce, aad: aad, message: plaintext, tagLength: 4
        )
        let mask = try tagMask(key: key, nonce: nonce, length: 4)
        return (ciphertext, xor(rawTag, mask))
    }
}
