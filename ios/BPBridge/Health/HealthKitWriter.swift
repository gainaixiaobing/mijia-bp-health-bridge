import Foundation
import HealthKit

/// 只写「血压 correlation + 心率」，不读用户的其他健康数据。
enum HealthKitWriter {
    static let store = HKHealthStore()
    /// 血压用 correlation 存；但 HealthKit 不允许为 correlation 类型申请写入权限，
    /// 只能申请它的两个成员类型（收缩压 / 舒张压）。
    static let bloodPressure = HKCorrelationType(.bloodPressure)
    static let systolic = HKQuantityType(.bloodPressureSystolic)
    static let diastolic = HKQuantityType(.bloodPressureDiastolic)
    static let heartRate = HKQuantityType(.heartRate)

    static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    static var writeTypes: Set<HKSampleType> { [systolic, diastolic, heartRate] }
    /// 删除历史样本时需要能查到它们，因此读权限也只申请这三个量类型。
    static var readTypes: Set<HKObjectType> { [systolic, diastolic, heartRate] }

    enum Failure: LocalizedError {
        case unavailable
        case denied

        var errorDescription: String? {
            switch self {
            case .unavailable: return "这台设备不支持 Apple 健康"
            case .denied: return "未授权写入 Apple 健康"
            }
        }
    }

    static func requestAuthorization() async throws {
        guard isAvailable else { throw Failure.unavailable }
        try await store.requestAuthorization(toShare: writeTypes, read: readTypes)
    }

    /// 用户是否拒绝过写入（拒绝后不要反复弹窗）。
    static func writeDenied() -> Bool {
        store.authorizationStatus(for: systolic) == .sharingDenied
    }

    /// 首页展示用：已授权 / 待授权 / 未授权。
    static func writeStateText() -> String {
        switch store.authorizationStatus(for: systolic) {
        case .sharingAuthorized: return "已授权"
        case .sharingDenied: return "未授权"
        default: return "待授权"
        }
    }

    static func save(_ reading: Reading) async throws {
        guard isAvailable else { throw Failure.unavailable }
        guard !writeDenied() else { throw Failure.denied }

        let date = reading.measuredAt
        let metadata: [String: Any] = [HKMetadataKeyExternalUUID: reading.externalID]

        let systolicSample = HKQuantitySample(
            type: systolic,
            quantity: HKQuantity(unit: .millimeterOfMercury(), doubleValue: Double(reading.systolic)),
            start: date,
            end: date
        )
        let diastolicSample = HKQuantitySample(
            type: diastolic,
            quantity: HKQuantity(unit: .millimeterOfMercury(), doubleValue: Double(reading.diastolic)),
            start: date,
            end: date
        )
        let correlation = HKCorrelation(
            type: bloodPressure,
            start: date,
            end: date,
            objects: [systolicSample, diastolicSample],
            metadata: metadata
        )
        try await store.save(correlation)

        let pulseSample = HKQuantitySample(
            type: heartRate,
            quantity: HKQuantity(unit: HKUnit.count().unitDivided(by: .minute()), doubleValue: Double(reading.pulse)),
            start: date,
            end: date,
            metadata: metadata
        )
        try await store.save(pulseSample)
    }

    /// 回读：确认某条记录真的落进了健康库（Debug 自测用）。
    static func countSamples(externalID: String) async throws -> Int {
        guard isAvailable else { return 0 }
        let predicate = HKQuery.predicateForObjects(
            withMetadataKey: HKMetadataKeyExternalUUID,
            operatorType: .equalTo,
            value: externalID
        )
        var total = 0
        for type in [systolic, diastolic, heartRate] as [HKSampleType] {
            let count: Int = try await withCheckedThrowingContinuation { continuation in
                let query = HKSampleQuery(
                    sampleType: type,
                    predicate: predicate,
                    limit: HKObjectQueryNoLimit,
                    sortDescriptors: nil
                ) { _, samples, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume(returning: samples?.count ?? 0)
                    }
                }
                store.execute(query)
            }
            total += count
        }
        return total
    }

    /// 结果页改归属时，把刚写进去的那条撤掉。
    static func delete(reading: Reading) async throws {
        guard isAvailable else { return }
        let predicate = HKQuery.predicateForObjects(
            withMetadataKey: HKMetadataKeyExternalUUID,
            operatorType: .equalTo,
            value: reading.externalID
        )
        for type in [systolic, diastolic, heartRate] as [HKSampleType] {
            let samples: [HKSample] = try await withCheckedThrowingContinuation { continuation in
                let query = HKSampleQuery(
                    sampleType: type,
                    predicate: predicate,
                    limit: HKObjectQueryNoLimit,
                    sortDescriptors: nil
                ) { _, samples, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume(returning: samples ?? [])
                    }
                }
                store.execute(query)
            }
            if !samples.isEmpty {
                try await store.delete(samples)
            }
        }
    }
}
