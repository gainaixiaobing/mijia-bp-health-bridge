import Combine
import CryptoKit
import Foundation
import BPBridgeCore

/// 单人版：没有人员体系，所有测量都属于这台手机的主人。
@MainActor
final class AppState: ObservableObject {
    @Published private(set) var readings: [Reading] = []
    @Published private(set) var pairing: PairingPayload?
    @Published private(set) var healthStatus = "未授权"

    /// 打开 App 后的「待命监听」：不点按钮也能接住测量广播。
    @Published private(set) var standbyEndsAt: Date?
    @Published private(set) var standbyFrames = 0
    @Published var pendingMeasurement: BPX1Measurement?

    let scanner = BLEScanner()
    private var decoder: MiBeaconDecoder?
    private var standbyTimer: Task<Void, Never>?

    var isPaired: Bool { pairing != nil }
    var isStandby: Bool { standbyEndsAt != nil }

    var deviceLabel: String {
        guard let pairing else { return "未绑定" }
        return "已绑定 …" + pairing.mac.suffix(5)
    }

    var latest: Reading? {
        readings.max { $0.measuredAt < $1.measuredAt }
    }

    // MARK: - 启动

    /// 只在 Debug 下用的启动痕迹，真机排查「黑屏/闪退」时不必连 Mac 看日志。
    private static func trace(_ step: String) {
        #if DEBUG
        let dir = JSONFileStore.directory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("launch.log")
        let line = Data("\(Date().ISO8601Format()) \(step)\n".utf8)
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(line)
            try? handle.close()
        } else {
            try? line.write(to: url)
        }
        #endif
    }

    func bootstrap() async {
        Self.trace("bootstrap.start")

        if let stored = JSONFileStore.load([Reading].self, from: "readings.json") {
            readings = stored
        }

        pairing = PairingStore.load()
        rebuildDecoder()

        Self.trace("state.ready readings=\(readings.count) paired=\(isPaired)")

        await requestHealth()
    }

    func requestHealth() async {
        guard HealthKitWriter.isAvailable else {
            healthStatus = "设备不支持"
            Self.trace("health.unavailable")
            return
        }
        do {
            try await HealthKitWriter.requestAuthorization()
            healthStatus = HealthKitWriter.writeStateText()
            Self.trace("health.done \(healthStatus)")
        } catch {
            healthStatus = "未授权"
            Self.trace("health.error \(error.localizedDescription)")
        }
    }

    // MARK: - 待命监听

    /// 打开 App 就自动扫一段时间：用户只要按一下血压计，不用先点按钮。
    func startStandby(seconds: Int = 180) {
        guard isPaired else { return }
        stopStandby()
        standbyEndsAt = Date().addingTimeInterval(Double(seconds))
        scanner.start { [weak self] measurement in
            guard let self else { return }
            self.pendingMeasurement = measurement
            self.stopStandby()
        }
        standbyTimer = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, let end = self.standbyEndsAt else { return }
                if Date() >= end { self.stopStandby(); return }
            }
        }
        Self.trace("standby.start \(seconds)s")
    }

    func stopStandby() {
        standbyTimer?.cancel()
        standbyTimer = nil
        standbyEndsAt = nil
        scanner.stop()
    }

    // MARK: - 绑定

    func applyPairing(_ payload: PairingPayload) throws {
        _ = try payload.validated()
        try PairingStore.save(payload)
        pairing = payload
        rebuildDecoder()
    }

    func unpair() {
        PairingStore.clear()
        pairing = nil
        decoder = nil
        scanner.bind(decoder: nil)
    }

    private func rebuildDecoder() {
        guard let pairing else { decoder = nil; scanner.bind(decoder: nil); return }
        do {
            let material = try pairing.validated()
            decoder = try MiBeaconDecoder(bindkey: material.bindkey, deviceMAC: material.mac)
        } catch {
            decoder = nil
        }
        scanner.bind(decoder: decoder)
    }

    // MARK: - 记录

    enum HealthOutcome {
        case saved
        case duplicate
        case failed(String)
    }

    func record(_ measurement: BPX1Measurement) async -> (Reading, HealthOutcome) {
        let externalID = Self.externalID(for: measurement, mac: pairing?.mac ?? "")
        if let existing = readings.first(where: { $0.externalID == externalID }) {
            return (existing, .duplicate)
        }

        // 血压计没有时区概念，设备时间按本地钟点存成 UTC，会整体偏 8 小时。
        // 偏差超过 1 小时就以“收到广播的时刻”为准，保证写进健康的时间是对的。
        var measured = measurement.measuredAt
        if abs(measured.timeIntervalSinceNow) > 3600 {
            measured = Date()
        }

        var reading = Reading(
            measuredAt: measured,
            systolic: measurement.systolic,
            diastolic: measurement.diastolic,
            pulse: measurement.pulse,
            flags: measurement.flags,
            externalID: externalID
        )

        var outcome: HealthOutcome = .saved
        if HealthKitWriter.isAvailable {
            do {
                try await HealthKitWriter.save(reading)
                reading.healthSaved = true
            } catch {
                outcome = .failed(error.localizedDescription)
            }
        } else {
            outcome = .failed("这台设备不支持 Apple 健康")
        }

        readings.append(reading)
        persistReadings()
        return (reading, outcome)
    }

    func delete(_ reading: Reading) {
        readings.removeAll { $0.id == reading.id }
        persistReadings()
    }

    func clearReadings() {
        readings.removeAll()
        persistReadings()
    }

    // MARK: - 开发自测

    #if DEBUG
    /// M0 验证用：不接血压计也能验证「结果 → Apple 健康」这条链路。
    func injectSample() async -> String {
        var reading = Reading(
            measuredAt: Date(),
            systolic: 122,
            diastolic: 78,
            pulse: 70,
            flags: 0,
            externalID: "sample-\(Int(Date().timeIntervalSince1970))"
        )
        var outcome = "仅存本机"
        if HealthKitWriter.isAvailable {
            do {
                try await HealthKitWriter.save(reading)
                reading.healthSaved = true
                let count = (try? await HealthKitWriter.countSamples(externalID: reading.externalID)) ?? -1
                outcome = count >= 0 ? "已写入 Apple 健康，回读 \(count) 条" : "已写入 Apple 健康"
            } catch {
                outcome = "写入失败：\(error.localizedDescription)"
            }
        }
        readings.append(reading)
        persistReadings()
        Self.trace("sample.\(outcome)")
        return outcome
    }
    #endif

    // MARK: - 导出

    func exportCSV() -> URL? {
        let formatter = ISO8601DateFormatter()
        var rows = ["measured_at,systolic,diastolic,pulse,flags,health_saved"]
        for reading in readings.sorted(by: { $0.measuredAt < $1.measuredAt }) {
            rows.append(
                "\(formatter.string(from: reading.measuredAt)),\(reading.systolic),\(reading.diastolic),\(reading.pulse),\(reading.flags),\(reading.healthSaved)"
            )
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("bp-readings.csv")
        do {
            try rows.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }

    // MARK: - 工具

    static func externalID(for measurement: BPX1Measurement, mac: String) -> String {
        let raw = "\(mac)|\(measurement.rawTimestamp)|\(measurement.systolic)|\(measurement.diastolic)|\(measurement.pulse)"
        let digest = SHA256.hash(data: Data(raw.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private func persistReadings() {
        JSONFileStore.save(readings, to: "readings.json")
    }
}
