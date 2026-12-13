import Foundation
import XCTest

@testable import BPBridgeCore

final class PairingPayloadTests: XCTestCase {
    private func payload(
        v: Int = 1,
        mac: String = "8C:D0:B2:11:22:33",
        bindkey: String = "00112233445566778899aabbccddeeff",
        pid: Int = 8120
    ) -> PairingPayload {
        PairingPayload(v: v, mac: mac, bindkey: bindkey, pid: pid)
    }

    func testValidPayload() throws {
        let parsed = try payload().validated()
        XCTAssertEqual([UInt8](parsed.mac), [0x8C, 0xD0, 0xB2, 0x11, 0x22, 0x33])
        XCTAssertEqual(parsed.bindkey.count, 16)
    }

    func testRejectsWrongVersion() {
        XCTAssertThrowsError(try payload(v: 2).validated()) {
            XCTAssertEqual($0 as? PairingPayload.ValidationError, .unsupportedVersion)
        }
    }

    func testRejectsWrongProduct() {
        XCTAssertThrowsError(try payload(pid: 9999).validated()) {
            XCTAssertEqual($0 as? PairingPayload.ValidationError, .wrongProductID)
        }
    }

    func testRejectsShortMAC() {
        XCTAssertThrowsError(try payload(mac: "8C:D0:B2:11:22").validated()) {
            XCTAssertEqual($0 as? PairingPayload.ValidationError, .invalidMAC)
        }
    }

    func testRejectsNonHexMAC() {
        XCTAssertThrowsError(try payload(mac: "8C:D0:B2:11:22:ZZ").validated()) {
            XCTAssertEqual($0 as? PairingPayload.ValidationError, .invalidMAC)
        }
    }

    func testRejectsShortBindkey() {
        XCTAssertThrowsError(try payload(bindkey: "00112233").validated()) {
            XCTAssertEqual($0 as? PairingPayload.ValidationError, .invalidBindkey)
        }
    }

    func testDecodesFromJSON() throws {
        let json = #"{"v":1,"mac":"8C:D0:B2:11:22:33","bindkey":"00112233445566778899aabbccddeeff","pid":8120}"#
        let decoded = try JSONDecoder().decode(PairingPayload.self, from: Data(json.utf8))
        XCTAssertNoThrow(try decoded.validated())
    }
}
