import Foundation
import XCTest

@testable import BPBridgeCore

final class MiBeaconDecoderTests: XCTestCase {
    private struct Document: Decodable {
        let deviceEpoch: Double
        let cases: [Vector]
    }

    private struct Vector: Decodable {
        let name: String
        let note: String
        let mac: String
        let bindkey: String
        let serviceData: String
        let expect: Expectation
    }

    private struct Expectation: Decodable {
        let kind: String
        let unix: Double?
        let systolic: Int?
        let diastolic: Int?
        let pulse: Int?
        let flags: UInt8?
        let objectID: UInt16?
        let irregular: Bool?
        let error: String?
        let pid: Int?
    }

    private func loadDocument() throws -> Document {
        guard let url = Bundle.module.url(forResource: "Fixtures/vectors", withExtension: "json") else {
            throw XCTSkip("找不到 Fixtures/vectors.json，先运行 scripts/mibeacon_fixture.py")
        }
        return try JSONDecoder().decode(Document.self, from: Data(contentsOf: url))
    }

    private func hexBytes(_ text: String, separator: Character?) -> [UInt8]? {
        let parts: [String]
        if let separator {
            parts = text.split(separator: separator).map(String.init)
        } else {
            guard text.count % 2 == 0 else { return nil }
            parts = stride(from: 0, to: text.count, by: 2).map { offset in
                let start = text.index(text.startIndex, offsetBy: offset)
                return String(text[start..<text.index(start, offsetBy: 2)])
            }
        }
        var out: [UInt8] = []
        for part in parts {
            guard part.count == 2, let value = UInt8(part, radix: 16) else { return nil }
            out.append(value)
        }
        return out
    }

    private func expectedError(_ expectation: Expectation) -> MiBeaconError {
        switch expectation.error {
        case "truncated": return .truncated
        case "decryptionFailed": return .decryptionFailed
        case "noMeasurementObject": return .noMeasurementObject
        case "unexpectedPlaintext": return .unexpectedPlaintext
        case "outOfRange": return .outOfRange
        case "wrongProductID": return .wrongProductID(UInt16(expectation.pid ?? 0))
        default: return .truncated
        }
    }

    func testAllVectors() throws {
        let document = try loadDocument()
        XCTAssertFalse(document.cases.isEmpty)
        XCTAssertEqual(document.deviceEpoch, MiBeaconDecoder.deviceEpoch)

        for vector in document.cases {
            let mac = try XCTUnwrap(hexBytes(vector.mac, separator: ":") as [UInt8]?, vector.name)
            let key = try XCTUnwrap(hexBytes(vector.bindkey, separator: nil) as [UInt8]?, vector.name)
            let frame = try XCTUnwrap(hexBytes(vector.serviceData, separator: nil) as [UInt8]?, vector.name)
            let decoder = try MiBeaconDecoder(bindkey: Data(key), deviceMAC: Data(mac))

            switch vector.expect.kind {
            case "measurement":
                let measurement = try decoder.decode(serviceData: Data(frame))
                XCTAssertEqual(measurement.systolic, vector.expect.systolic, vector.name)
                XCTAssertEqual(measurement.diastolic, vector.expect.diastolic, vector.name)
                XCTAssertEqual(measurement.pulse, vector.expect.pulse, vector.name)
                XCTAssertEqual(measurement.flags, vector.expect.flags, vector.name)
                XCTAssertEqual(measurement.objectID, vector.expect.objectID, vector.name)
                XCTAssertEqual(measurement.irregularHeartbeat, vector.expect.irregular, vector.name)
                let expected = try XCTUnwrap(vector.expect.unix, vector.name)
                XCTAssertEqual(measurement.measuredAt.timeIntervalSince1970, expected, accuracy: 0.5, vector.name)
            case "error":
                XCTAssertThrowsError(
                    try decoder.decode(serviceData: Data(frame)),
                    vector.name
                ) { error in
                    XCTAssertEqual(
                        error as? MiBeaconError,
                        self.expectedError(vector.expect),
                        "\(vector.name): \(vector.note) — 实际抛出 \(error)"
                    )
                }
            default:
                XCTFail("未知的期望类型: \(vector.expect.kind) (\(vector.name))")
            }
        }
    }

    func testRejectsInvalidConfiguration() {
        XCTAssertThrowsError(try MiBeaconDecoder(bindkey: Data(repeating: 0, count: 15), deviceMAC: Data(repeating: 0, count: 6))) {
            XCTAssertEqual($0 as? MiBeaconError, .invalidBindkey)
        }
        XCTAssertThrowsError(try MiBeaconDecoder(bindkey: Data(repeating: 0, count: 16), deviceMAC: Data(repeating: 0, count: 5))) {
            XCTAssertEqual($0 as? MiBeaconError, .invalidMAC)
        }
    }
}
