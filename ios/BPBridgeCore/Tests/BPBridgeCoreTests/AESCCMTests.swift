import Foundation
import XCTest

@testable import BPBridgeCore

/// 用 RFC 3610 的公开测试向量锁住 AES-CCM 原语。
/// 这组测试不依赖我们自己生成的 fixtures，是独立第三方裁判。
final class AESCCMTests: XCTestCase {
    private func bytes(_ hex: String) -> [UInt8] {
        stride(from: 0, to: hex.count, by: 2).map { offset in
            let start = hex.index(hex.startIndex, offsetBy: offset)
            return UInt8(hex[start..<hex.index(start, offsetBy: 2)], radix: 16)!
        }
    }

    private func hex(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02x", $0) }.joined()
    }

    /// RFC 3610 Packet Vector #1：13 字节 nonce、8 字节 AAD、8 字节 tag、23 字节明文。
    func testRFC3610Vector1() throws {
        let key = bytes("c0c1c2c3c4c5c6c7c8c9cacbcccdcecf")
        let nonce = bytes("00000003020100a0a1a2a3a4a5")
        let aad = bytes("0001020304050607")
        let ciphertext = bytes("588c979a61c663d2f066d0c2c0f989806d5f6b61dac384")
        let tag = bytes("17e8d12cfdf926e0")
        let plaintext = try AESCCM.decrypt(
            key: key, nonce: nonce, ciphertext: ciphertext, tag: tag, aad: aad
        )
        XCTAssertEqual(hex(plaintext), "08090a0b0c0d0e0f101112131415161718191a1b1c1d1e")
    }

    func testRFC3610Vector1RoundTrip() throws {
        let key = bytes("c0c1c2c3c4c5c6c7c8c9cacbcccdcecf")
        let nonce = bytes("00000003020100a0a1a2a3a4a5")
        let aad = bytes("0001020304050607")
        let plaintext = bytes("08090a0b0c0d0e0f101112131415161718191a1b1c1d1e")
        let sealed = try AESCCM.encrypt(key: key, nonce: nonce, plaintext: plaintext, aad: aad)
        XCTAssertEqual(hex(sealed.ciphertext), "588c979a61c663d2f066d0c2c0f989806d5f6b61dac384")
    }

    /// 设备实际用的参数组合：12 字节 nonce（L=3）、4 字节 tag、1 字节 AAD。
    func testMiBeaconShape() throws {
        let key = bytes("00112233445566778899aabbccddeeff")
        let nonce = bytes("332211b2d08cb81f07a1b2c3")
        let aad = bytes("11")
        let plaintext = bytes("1b560914b55c327600503800")
        let sealed = try AESCCM.encrypt(key: key, nonce: nonce, plaintext: plaintext, aad: aad)
        let opened = try AESCCM.decrypt(
            key: key, nonce: nonce, ciphertext: sealed.ciphertext, tag: sealed.tag, aad: aad
        )
        XCTAssertEqual(opened, plaintext)
        XCTAssertEqual(sealed.tag.count, 4)
    }
}
