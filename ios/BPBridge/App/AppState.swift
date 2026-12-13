import Combine
import CryptoKit
import Foundation
import BPBridgeCore

@MainActor
final class AppState: ObservableObject {
    @Published private(set) var people: [Person] = []
    @Published private(set) var readings: [Reading] = []
    @Published private(set) var pairing: PairingPayload?
    @Published private(set) var healthStatus = "未授权"
    @Published var selectedPersonID: UUID?

    /// 打开 App 后的「待命监听」：不点按钮也能接住测量广播。
    @Published private(set) var standbyEndsAt: Date?
    @Published private(set) var standbyFrames = 0
    @Published var pendingMeasurement: BPX1Measurement?
    private var standbyTimer: Task<Void, Never>?

    let scanner = BLEScanner()
    private var decoder: MiBeaconDecoder?

    var currentPerson: Person? {
        people.first { $0.id == selectedPersonID }
    }

    var isPaired: Bool { pairing != nil }

    var deviceLabel: String {
        guard let pairing else { return "未绑定" }
        return "已绑定 …" + pairing.mac.suffix(5)
    }

    func readings(for personID: UUID?) -> [Reading] {
        let list = readings.sorted { $0.measuredAt > $1.measuredAt }
        guard let personID else { return list }
        return list.filter { $0.personID == personID }
    }

    func lastReading(for personID: UUID?) -> Reading? {
        readings(for: personID).first
    }

    // MARK: - 启动

    /// 只在 Debug 下用的启动痕迹，真机排查“黑屏/闪退”时不必连 Mac 看日志。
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

        if let stored = JSONFileStore.load([Person].self, from: "people.json"), !stored.isEmpty {
            people = stored
        } else {
            people = [Person(name: "我", isOwner: true)]
            persistPeople()
        }

        if let stored = JSONFileStore.load([Reading].self, from: "readings.json") {
            readings = stored
        }

        pairing = PairingStore.load()
        rebuildDecoder()

        if let saved = UserDefaults.standard.string(forKey: "selectedPersonID"),
           let id = UUID(uuidString: saved),
           people.contains(where: { $0.id == id }) {
            selectedPersonID = id
        } else {
            selectedPersonID = people.first(where: \.isOwner)?.id ?? people.first?.id
        }

        Self.trace("state.ready people=\(people.count) paired=\(isPaired)")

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

    var isStandby: Bool { standbyEndsAt != nil }

    /// 打开 App 就自动扫一段时间：用户只要按一下血压计，不用先点按钮。
    func startStandby(seconds: Int = 180) {
        guard isPaired else { return }
        stopStandby()
        standbyFrames = scanner.framesSeen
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

    // MARK: - 人员

    func addPerson(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let person = Person(name: String(trimmed.prefix(4)))
        people.append(person)
        persistPeople()
        if selectedPersonID == nil { selectedPersonID = person.id }
    }

    func rename(_ person: Person, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = people.firstIndex(of: person) else { return }
        people[index].name = String(trimmed.prefix(4))
        persistPeople()
    }

    func delete(_ person: Person, removeReadings: Bool) {
        people.removeAll { $0.id == person.id }
        if people.isEmpty {
            people = [Person(name: "我", isOwner: true)]
        }
        if removeReadings {
            readings.removeAll { $0.personID == person.id }
            persistReadings()
        }
        if person.isOwner, !people.contains(where: \.isOwner), !people.isEmpty {
            people[0].isOwner = true
        }
        if selectedPersonID == person.id {
            selectedPersonID = people.first?.id
        }
        persistPeople()
    }

    func makeOwner(_ person: Person) {
        for index in people.indices {
            people[index].isOwner = (people[index].id == person.id)
        }
        persistPeople()
    }

    func select(_ person: Person) {
        selectedPersonID = person.id
        UserDefaults.standard.set(person.id.uuidString, forKey: "selectedPersonID")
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
        case localOnly
        case duplicate
        case failed(String)
    }

    func record(_ measurement: BPX1Measurement, for person: Person) async -> (Reading, HealthOutcome) {
        let externalID = Self.externalID(for: measurement, mac: pairing?.mac ?? "")
        if let existing = readings.first(where: { $0.externalID == externalID }) {
            return (existing, .duplicate)
        }

        var reading = Reading(
            personID: person.id,
            measuredAt: measurement.measuredAt,
            systolic: measurement.systolic,
            diastolic: measurement.diastolic,
            pulse: measurement.pulse,
            flags: measurement.flags,
            externalID: externalID
        )

        var outcome: HealthOutcome = .localOnly
        if person.isOwner, HealthKitWriter.isAvailable {
            do {
                try await HealthKitWriter.save(reading)
                reading.healthSaved = true
                outcome = .saved
            } catch {
                outcome = .failed(error.localizedDescription)
            }
        }

        readings.append(reading)
        persistReadings()
        return (reading, outcome)
    }

    /// 结果页改归属：机主 → 非机主删掉健康样本，非机主 → 机主补写一份。
    func reassign(_ reading: Reading, to person: Person) async {
        guard let index = readings.firstIndex(where: { $0.id == reading.id }) else { return }
        let previous = readings[index]
        guard previous.personID != person.id else { return }

        var updated = previous
        updated.personID = person.id

        if previous.healthSaved {
            try? await HealthKitWriter.delete(reading: previous)
            updated.healthSaved = false
        }
        if person.isOwner, !updated.healthSaved, HealthKitWriter.isAvailable {
            if (try? await HealthKitWriter.save(updated)) != nil {
                updated.healthSaved = true
            }
        }

        readings[index] = updated
        persistReadings()
    }

    func delete(_ reading: Reading) {
        readings.removeAll { $0.id == reading.id }
        persistReadings()
    }

    func clearReadings(for personID: UUID?) {
        if let personID {
            readings.removeAll { $0.personID == personID }
        } else {
            readings.removeAll()
        }
        persistReadings()
    }

    // MARK: - 开发自测

    #if DEBUG
    /// M0 验证用：不接血压计也能验证「结果 → Apple 健康」这条链路。
    func injectSample() async -> String {
        guard let person = currentPerson else { return "先选一个人" }
        var reading = Reading(
            personID: person.id,
            measuredAt: Date(),
            systolic: 122,
            diastolic: 78,
            pulse: 70,
            flags: 0,
            externalID: "sample-\(Int(Date().timeIntervalSince1970))"
        )
        var outcome = "仅存本机（非机主）"
        if person.isOwner, HealthKitWriter.isAvailable {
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
        var rows = ["person,measured_at,systolic,diastolic,pulse,flags,health_saved"]
        let nameByID = Dictionary(uniqueKeysWithValues: people.map { ($0.id, $0.name) })
        for reading in readings.sorted(by: { $0.measuredAt < $1.measuredAt }) {
            let name = (nameByID[reading.personID] ?? "?").replacingOccurrences(of: ",", with: " ")
            rows.append(
                "\(name),\(formatter.string(from: reading.measuredAt)),\(reading.systolic),\(reading.diastolic),\(reading.pulse),\(reading.flags),\(reading.healthSaved)"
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

    private func persistPeople() {
        JSONFileStore.save(people, to: "people.json")
    }

    private func persistReadings() {
        JSONFileStore.save(readings, to: "readings.json")
    }
}
